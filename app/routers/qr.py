"""Labs 9-11: QR ticket of a booking, car hand-over/return, dashboard statistics.

Each booking has its own random qr_token. The QR image shown to the customer
encodes only "AR1:<token>" -- no name, phone or licence number. Staff look the
ticket up, then the admin confirms the actual pick-up and return; the time and
the admin's login are recorded on the booking.
"""
from collections import Counter
from datetime import date, datetime, timedelta

from fastapi import APIRouter, Depends, HTTPException, Response
from sqlalchemy import text
from sqlmodel import Session, select

from app.database.db import get_session
from app.database.models import Car, Category, Client, Extra, Maintenance, Rental, RentalExtra, Review
from app.routers.rules import LATE_FEE_RATE, late_fee
from app.security import require_admin, require_staff

router = APIRouter(tags=['qr'])
QR_PREFIX = 'AR1:'


def qr_payload(rental: Rental) -> str:
    return QR_PREFIX + rental.qr_token


def status_of(rental: Rental, today: date | None = None) -> str:
    """booked -> active (picked up) -> returned; overdue / expired when dates pass."""
    today = today or date.today()
    if rental.returned_at:
        return 'returned'
    if rental.picked_up_at:
        return 'overdue' if today > rental.end_date else 'active'
    if today >= rental.end_date:
        return 'expired'  # never picked up
    return 'booked'


def ticket(session: Session, rental: Rental) -> dict:
    car = session.get(Car, rental.car_id)
    client = session.get(Client, rental.client_id)
    extras = session.exec(select(RentalExtra, Extra).join(Extra, Extra.id == RentalExtra.extra_id)
                          .where(RentalExtra.rental_id == rental.id)).all()
    review = session.exec(select(Review).where(Review.rental_id == rental.id)).first()
    return {
        'extras': [{'id': e.id, 'name': e.name, 'daily_price': link.daily_price} for link, e in extras],
        'review': review.model_dump(mode='json') if review else None,
        'late_days': max(0, ((rental.returned_at.date() if rental.returned_at else date.today()) - rental.end_date).days)
                     if rental.picked_up_at else 0,
        'rental': rental.model_dump(mode='json'),
        'qr': qr_payload(rental),
        'status': status_of(rental),
        'days': (rental.end_date - rental.start_date).days,
        'total': rental.total,
        'car': car.model_dump(mode='json') if car else None,
        'client': client.model_dump(mode='json') if client else None,
    }


@router.get('/rentals/qr/{code}')
def find_by_qr(code: str, session: Session = Depends(get_session), user=Depends(require_staff)):
    """Accepts the scanned text "AR1:<token>" or the bare token typed by hand."""
    token = code.strip()
    if token.upper().startswith(QR_PREFIX):
        token = token[len(QR_PREFIX):]
    rental = session.exec(select(Rental).where(Rental.qr_token == token)).first()
    if rental is None:
        raise HTTPException(404, 'QR-талон табылмады')
    return ticket(session, rental)


def _locked(session: Session, rental_id: int) -> Rental:
    session.execute(text('BEGIN IMMEDIATE'))  # one hand-over at a time
    rental = session.get(Rental, rental_id)
    if rental is None:
        raise HTTPException(404, 'Запись не найдена')
    return rental


@router.post('/rentals/{rental_id}/pickup')
def pickup(rental_id: int, session: Session = Depends(get_session), user=Depends(require_admin)):
    rental = _locked(session, rental_id)
    if rental.picked_up_at:
        raise HTTPException(409, 'Көлік бұл бронь бойынша бұрын берілген')
    if date.today() >= rental.end_date:
        raise HTTPException(409, 'Броньның мерзімі өтіп кеткен')
    busy = session.exec(select(Rental).where(Rental.car_id == rental.car_id, Rental.id != rental.id,
                                             Rental.picked_up_at.is_not(None), Rental.returned_at.is_(None))).first()
    if busy:
        raise HTTPException(409, 'Көлік әлі алдыңғы клиенттен қайтарылмаған')
    rental.picked_up_at = datetime.now().astimezone().replace(microsecond=0)
    session.add(rental)
    session.commit()
    session.refresh(rental)
    return ticket(session, rental)


@router.post('/rentals/{rental_id}/return')
def give_back(rental_id: int, session: Session = Depends(get_session), user=Depends(require_admin)):
    rental = _locked(session, rental_id)
    if not rental.picked_up_at:
        raise HTTPException(409, 'Көлік әлі берілмеген, қайтаруға болмайды')
    if rental.returned_at:
        raise HTTPException(409, 'Көлік бұрын қайтарылған')
    rental.returned_at = datetime.now().astimezone().replace(microsecond=0)
    rental.late_fee = late_fee(rental, rental.returned_at.date())  # 150 % of the daily price per late day
    session.add(rental)
    session.commit()
    session.refresh(rental)
    return ticket(session, rental)


@router.get('/stats')
def stats(days: int = 30, session: Session = Depends(get_session), user=Depends(require_staff)):
    """Numbers for the admin dashboards (web and mobile)."""
    days = max(1, min(days, 365))
    today = date.today()
    rentals = session.exec(select(Rental)).all()
    reviews = session.exec(select(Review)).all()
    cars = session.exec(select(Car)).all()
    categories = {c.id: c for c in session.exec(select(Category)).all()}
    car_by_id = {c.id: c for c in cars}
    statuses = Counter(status_of(r, today) for r in rentals)
    on_road = {r.car_id for r in rentals if status_of(r, today) in ('active', 'overdue')}

    revenue_by_category = Counter()
    revenue_by_car = Counter()
    for r in rentals:
        car = car_by_id.get(r.car_id)
        if car:
            revenue_by_category[categories[car.category_id].name] += r.total
            revenue_by_car[f'{car.brand} {car.model}'] += r.total

    start = today - timedelta(days=days - 1)
    per_day = Counter(r.start_date for r in rentals if start <= r.start_date <= today)
    return {
        'cars_total': len(cars),
        'cars_on_road': len(on_road),
        'clients_total': len(session.exec(select(Client)).all()),
        'rentals_total': len(rentals),
        'revenue_total': sum(r.total for r in rentals),
        'statuses': {s: statuses.get(s, 0) for s in ('booked', 'active', 'overdue', 'returned', 'expired')},
        'revenue_by_category': dict(revenue_by_category.most_common()),
        'top_cars': [{'car': k, 'revenue': v} for k, v in revenue_by_car.most_common(5)],
        'rentals_per_day': [{'date': (start + timedelta(days=i)).isoformat(),
                             'count': per_day.get(start + timedelta(days=i), 0)} for i in range(days)],
        'pickups_today': sum(1 for r in rentals if r.start_date == today and not r.picked_up_at),
        'returns_today': sum(1 for r in rentals if r.end_date == today and r.picked_up_at and not r.returned_at),
        'cars_in_service': len({m.car_id for m in session.exec(select(Maintenance)).all()
                                if m.start_date <= today < m.end_date}),
        'late_fees_total': sum(r.late_fee for r in rentals),
        'extras_total': sum((r.end_date - r.start_date).days * r.extras_daily for r in rentals),
        'rating_avg': round(sum(x.rating for x in reviews) / len(reviews), 2) if reviews else None,
        'reviews_total': len(reviews),
        'late_fee_rate': LATE_FEE_RATE,
    }


@router.get('/reviews')
def all_reviews(session: Session = Depends(get_session), user=Depends(require_staff)):
    rows = session.exec(select(Review, Client, Car).join(Client, Client.id == Review.client_id)
                        .join(Car, Car.id == Review.car_id).order_by(Review.created_at.desc())).all()
    return [{**r.model_dump(mode='json'), 'client': c.full_name, 'car': f'{car.brand} {car.model}', 'plate': car.plate}
            for r, c, car in rows]


@router.delete('/reviews/{review_id}', status_code=204)
def delete_review(review_id: int, session: Session = Depends(get_session), user=Depends(require_admin)):
    review = session.get(Review, review_id)
    if review is None:
        raise HTTPException(404, 'Запись не найдена')
    session.delete(review)
    session.commit()
    return Response(status_code=204)
