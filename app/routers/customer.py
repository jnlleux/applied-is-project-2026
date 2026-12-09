"""Lab 9: customer self-service API for the mobile app (role "client").

A customer registers with a licence number, browses the public catalogue,
sees when a car is busy (dates only, no personal data), books a car for
themselves and cancels a booking that has not started yet. The price is
always taken from the car's category on the server, never from the request.
"""
from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Response
from pydantic import BaseModel, Field, model_validator
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.database.db import get_session
from app.database.models import Car, Category, Client, Extra, Maintenance, Rental, RentalExtra, Review
from app.routers.rules import car_conflict
from app.schemas import Input
from app.security import accounts_lock, hash_password, read_accounts, require_client, require_user, write_accounts

router = APIRouter(tags=['customer'])
MAX_DAYS = 90


class RegisterIn(Input):
    username: str = Field(min_length=3, max_length=40, pattern=r'^[A-Za-z0-9_.-]+$')
    password: str = Field(min_length=1, max_length=128)
    full_name: str = Field(min_length=1, max_length=200)
    license_number: str = Field(min_length=1, max_length=50)


class BookingIn(Input):
    car_id: int = Field(gt=0)
    start_date: date
    end_date: date
    extra_ids: list[int] = Field(default_factory=list, max_length=10)

    @model_validator(mode='after')
    def dates(self):
        if self.end_date <= self.start_date:
            raise ValueError('Дата окончания должна быть позже начала')
        return self


class BusyOut(BaseModel):
    start_date: date
    end_date: date


@router.post('/auth/register', status_code=201)
def register(payload: RegisterIn, session: Session = Depends(get_session)):
    try:
        password_hash = hash_password(payload.password)
    except ValueError as exc:
        raise HTTPException(422, str(exc))
    with accounts_lock:
        users = read_accounts()
        if payload.username in users:
            raise HTTPException(409, 'Логин уже занят')
        client = Client(full_name=payload.full_name, license_number=payload.license_number.upper())
        session.add(client)
        try:
            session.commit()
        except IntegrityError:
            session.rollback()
            raise HTTPException(409, 'Номер удостоверения уже зарегистрирован')
        session.refresh(client)
        users[payload.username] = {'role': 'client', 'password_hash': password_hash, 'client_id': client.id}
        try:
            write_accounts(users)
        except OSError:
            session.delete(client)
            session.commit()
            raise HTTPException(500, 'Не удалось сохранить учётную запись')
    return {'username': payload.username, 'role': 'client', 'client_id': client.id}


@router.get('/cars/{car_id}/busy', response_model=list[BusyOut])
def busy_dates(car_id: int, session: Session = Depends(get_session), user=Depends(require_user)):
    """Current and future busy intervals of a car; no client names are exposed."""
    if session.get(Car, car_id) is None:
        raise HTTPException(404, 'Запись не найдена')
    today = date.today()
    query = select(Rental).where(Rental.car_id == car_id, Rental.end_date > today, Rental.returned_at.is_(None))
    service = select(Maintenance).where(Maintenance.car_id == car_id, Maintenance.end_date > today)
    periods = [(r.start_date, r.end_date) for r in session.exec(query).all()]
    periods += [(m.start_date, m.end_date) for m in session.exec(service).all()]
    return [BusyOut(start_date=a, end_date=b) for a, b in sorted(periods)]


@router.get('/me/client', response_model=Client)
def my_client(user=Depends(require_client), session: Session = Depends(get_session)):
    client = session.get(Client, user['client_id'])
    if client is None:
        raise HTTPException(404, 'Запись не найдена')
    return client


@router.get('/me/rentals', response_model=list[Rental])
def my_rentals(user=Depends(require_client), session: Session = Depends(get_session)):
    query = select(Rental).where(Rental.client_id == user['client_id']).order_by(Rental.start_date.desc())
    return session.exec(query).all()


@router.post('/me/rentals', response_model=Rental, status_code=201)
def book(payload: BookingIn, user=Depends(require_client), session: Session = Depends(get_session)):
    if payload.start_date < date.today():
        raise HTTPException(422, 'Нельзя бронировать прошедшие даты')
    if payload.end_date - payload.start_date > timedelta(days=MAX_DAYS):
        raise HTTPException(422, f'Максимальный срок аренды — {MAX_DAYS} дней')
    # Reserve the writer before the overlap check (same approach as the admin API).
    session.execute(text('BEGIN IMMEDIATE'))
    car = session.get(Car, payload.car_id)
    if car is None:
        raise HTTPException(422, 'Не найдена связанная запись: car_id')
    reason = car_conflict(session, car.id, payload.start_date, payload.end_date)
    if reason:
        raise HTTPException(409, reason)
    extras = []
    for extra_id in sorted(set(payload.extra_ids)):
        extra = session.get(Extra, extra_id)
        if extra is None:
            raise HTTPException(422, 'Не найдена связанная запись: extra_ids')
        extras.append(extra)
    rate = session.get(Category, car.category_id).daily_rate
    rental = Rental(car_id=car.id, client_id=user['client_id'], start_date=payload.start_date,
                    end_date=payload.end_date, daily_rate=rate, extras_daily=sum(e.daily_price for e in extras))
    session.add(rental)
    session.flush()
    session.add_all(RentalExtra(rental_id=rental.id, extra_id=e.id, daily_price=e.daily_price) for e in extras)
    session.commit()
    session.refresh(rental)
    return rental


@router.delete('/me/rentals/{rental_id}', status_code=204)
def cancel(rental_id: int, user=Depends(require_client), session: Session = Depends(get_session)):
    rental = session.get(Rental, rental_id)
    # Someone else's booking looks exactly like a missing one.
    if rental is None or rental.client_id != user['client_id']:
        raise HTTPException(404, 'Запись не найдена')
    if rental.picked_up_at or rental.start_date <= date.today():
        raise HTTPException(409, 'Начавшуюся аренду отменяет только менеджер')
    for link in session.exec(select(RentalExtra).where(RentalExtra.rental_id == rental.id)).all():
        session.delete(link)
    session.flush()
    session.delete(rental)
    session.commit()
    return Response(status_code=204)


# ---------------------------------------------------------------- Lab 11+: extend, reviews, extras
class ExtendIn(Input):
    end_date: date


class ReviewIn(Input):
    rating: int = Field(ge=1, le=5)
    comment: str = Field(default='', max_length=500)


def own_rental(session: Session, rental_id: int, user) -> Rental:
    rental = session.get(Rental, rental_id)
    if rental is None or rental.client_id != user['client_id']:
        raise HTTPException(404, 'Запись не найдена')
    return rental


@router.post('/me/rentals/{rental_id}/extend', response_model=Rental)
def extend(rental_id: int, payload: ExtendIn, user=Depends(require_client), session: Session = Depends(get_session)):
    """Moves the return date later if the car is free on the extra days."""
    session.execute(text('BEGIN IMMEDIATE'))
    rental = own_rental(session, rental_id, user)
    if rental.returned_at:
        raise HTTPException(409, 'Аренда уже завершена')
    if not rental.picked_up_at and rental.end_date <= date.today():
        raise HTTPException(409, 'Срок брони истёк')
    if payload.end_date <= rental.end_date:
        raise HTTPException(422, 'Новая дата возврата должна быть позже текущей')
    if payload.end_date - rental.start_date > timedelta(days=MAX_DAYS):
        raise HTTPException(422, f'Максимальный срок аренды — {MAX_DAYS} дней')
    reason = car_conflict(session, rental.car_id, rental.end_date, payload.end_date, rental.id)
    if reason:
        raise HTTPException(409, reason)
    rental.end_date = payload.end_date
    session.add(rental)
    session.commit()
    session.refresh(rental)
    return rental


@router.post('/me/rentals/{rental_id}/review', response_model=Review, status_code=201)
def leave_review(rental_id: int, payload: ReviewIn, user=Depends(require_client), session: Session = Depends(get_session)):
    rental = own_rental(session, rental_id, user)
    if not rental.returned_at:
        raise HTTPException(409, 'Пікірді көлікті қайтарғаннан кейін қалдыруға болады')
    if session.exec(select(Review).where(Review.rental_id == rental.id)).first():
        raise HTTPException(409, 'Бұл бронь бойынша пікір бұрын қалдырылған')
    review = Review(rental_id=rental.id, car_id=rental.car_id, client_id=rental.client_id,
                    rating=payload.rating, comment=payload.comment)
    session.add(review)
    session.commit()
    session.refresh(review)
    return review


@router.get('/me/reviews', response_model=list[Review])
def my_reviews(user=Depends(require_client), session: Session = Depends(get_session)):
    return session.exec(select(Review).where(Review.client_id == user['client_id'])).all()


@router.get('/rentals/{rental_id}/extras')
def rental_extras(rental_id: int, user=Depends(require_user), session: Session = Depends(get_session)):
    """Extras of a booking: its owner or staff only."""
    rental = session.get(Rental, rental_id)
    if rental is None or (user['role'] == 'client' and rental.client_id != user.get('client_id')):
        raise HTTPException(404, 'Запись не найдена')
    rows = session.exec(select(RentalExtra, Extra).join(Extra, Extra.id == RentalExtra.extra_id)
                        .where(RentalExtra.rental_id == rental_id)).all()
    return [{'id': e.id, 'name': e.name, 'daily_price': link.daily_price} for link, e in rows]


@router.get('/cars/available', response_model=list[Car])
def available(start_date: date, end_date: date, session: Session = Depends(get_session)):
    """Cars free for the whole period (no booking, no workshop visit)."""
    if end_date <= start_date:
        raise HTTPException(422, 'Дата окончания должна быть позже начала')
    cars = session.exec(select(Car).order_by(Car.id)).all()
    return [c for c in cars if car_conflict(session, c.id, start_date, end_date) is None]


@router.get('/cars/ratings')
def ratings(session: Session = Depends(get_session)):
    """Average rating per car: {car_id: {"avg": 4.5, "count": 2}}."""
    result = {}
    for review in session.exec(select(Review)).all():
        item = result.setdefault(review.car_id, {'sum': 0, 'count': 0})
        item['sum'] += review.rating
        item['count'] += 1
    return {car_id: {'avg': round(v['sum'] / v['count'], 1), 'count': v['count']} for car_id, v in result.items()}


@router.get('/cars/{car_id}/reviews')
def car_reviews(car_id: int, session: Session = Depends(get_session)):
    """Public reviews of a car; only the reviewer's first name is shown."""
    rows = session.exec(select(Review, Client).join(Client, Client.id == Review.client_id)
                        .where(Review.car_id == car_id).order_by(Review.created_at.desc())).all()
    return [{'id': r.id, 'rating': r.rating, 'comment': r.comment, 'created_at': r.created_at.isoformat(),
             'author': (c.full_name.split() + [''])[1] or c.full_name.split()[0]} for r, c in rows]
