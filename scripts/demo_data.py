"""Richer demo data for the defence: cars, clients and bookings over the last 30 days.

Run once after seed.py:  python -m scripts.demo_data
Bookings get random QR tokens; finished ones get pick-up/return times. Dates are
relative to today, so the dashboard always shows recent activity.
"""
from datetime import date, datetime, time, timedelta

from sqlmodel import Session, select

from app.database.db import engine, init_db
from app.database.models import Car, Category, Client, Extra, Maintenance, Rental, RentalExtra, Review
from app.routers.rules import car_conflict, late_fee

CARS = [("Hyundai", "Elantra", "101ABA02", "Эконом"), ("Kia", "Rio", "202BCA02", "Эконом"),
        ("Toyota", "RAV4", "303CDA01", "Комфорт"), ("Chevrolet", "Tracker", "404DEA02", "Комфорт"),
        ("Lexus", "ES 250", "505EFA01", "Бизнес"), ("Mercedes-Benz", "E 200", "606FGA01", "Бизнес")]
CLIENTS = [("Асанов Ерлан", "KZ-1001"), ("Сапарова Дана", "KZ-1002"), ("Нұрланұлы Арман", "KZ-1003"),
           ("Ким Виктория", "KZ-1004"), ("Төлеуова Айгерім", "KZ-1005"), ("Петров Алексей", "KZ-1006")]
# (car index, client index, start offset, days, state): state = returned / active / booked / expired
PLAN = [(0, 0, -28, 3, "returned"), (2, 1, -26, 4, "returned"), (4, 2, -24, 2, "returned"),
        (1, 3, -21, 5, "returned"), (3, 4, -19, 3, "returned"), (5, 5, -17, 2, "returned"),
        (0, 1, -15, 2, "returned"), (2, 0, -13, 3, "returned"), (4, 3, -11, 4, "returned"),
        (6, 2, -9, 2, "returned"), (7, 4, -8, 3, "returned"), (1, 5, -6, 2, "expired"),
        (3, 0, -5, 3, "returned"), (5, 1, -4, 6, "active"), (8, 3, -2, 4, "active"),
        (0, 4, -1, 3, "active"), (6, 5, 0, 2, "booked"), (2, 2, 1, 3, "booked"),
        (7, 0, 2, 2, "booked"), (4, 1, 3, 4, "booked")]


def at(d: date, hour: int) -> datetime:
    return datetime.combine(d, time(hour, 0)).astimezone()


def main():
    init_db()
    with Session(engine) as s:
        if s.exec(select(Client).where(Client.license_number == "KZ-1001")).first():
            print("Demo data already present; skipped.")
            feature_demo(s)
            return
        cats = {c.name: c for c in s.exec(select(Category)).all()}
        cars = list(s.exec(select(Car).order_by(Car.id)).all())
        for brand, model, plate, cat in CARS:
            car = Car(brand=brand, model=model, plate=plate, category_id=cats[cat].id)
            s.add(car)
            cars.append(car)
        clients = [Client(full_name=n, license_number=l) for n, l in CLIENTS]
        s.add_all(clients)
        s.flush()
        today = date.today()
        for car_i, client_i, offset, days, state in PLAN:
            car = cars[car_i]
            start = today + timedelta(days=offset)
            r = Rental(car_id=car.id, client_id=clients[client_i].id, start_date=start,
                       end_date=start + timedelta(days=days), daily_rate=s.get(Category, car.category_id).daily_rate)
            if state in ("returned", "active"):
                r.picked_up_at = at(start, 10)
            if state == "returned":
                r.returned_at = at(r.end_date, 18)
            s.add(r)
        # Seed bookings from seed.py are in the past: mark them as completed hand-overs.
        for old in s.exec(select(Rental).where(Rental.picked_up_at.is_(None), Rental.end_date < today,
                                                Rental.id <= 3)).all():
            old.picked_up_at, old.returned_at = at(old.start_date, 10), at(old.end_date, 18)
            s.add(old)
        s.commit()
        print(f"Demo data: +{len(CARS)} cars, +{len(CLIENTS)} clients, +{len(PLAN)} bookings")
        feature_demo(s)


COMMENTS = ["Көлік таза, жанармай толық болды. Рақмет!", "Бәрі жақсы, тек беру кезінде 10 минут күттім.",
            "Өте ыңғайлы, тағы аламын.", "Салонында иіс болды, бірақ жүрісі керемет.",
            "QR-талон арқылы тез алдым, ұнады.", "Баға мен сапа сәйкес.", "Кондиционер әлсіз жұмыс істеді."]
RATINGS = [5, 4, 5, 3, 5, 4, 3]


def feature_demo(s):
    """Reviews, extras, one late return and workshop visits; runs once (when there are no reviews)."""
    if s.exec(select(Review)).first():
        return
    today = date.today()
    returned = s.exec(select(Rental).where(Rental.returned_at.is_not(None)).order_by(Rental.start_date)).all()
    for i, r in enumerate(returned[:len(COMMENTS)]):
        s.add(Review(rental_id=r.id, car_id=r.car_id, client_id=r.client_id, rating=RATINGS[i], comment=COMMENTS[i],
                     created_at=r.returned_at))
    if len(returned) > len(COMMENTS):  # one customer brought the car back a day late
        late = returned[len(COMMENTS)]
        late.returned_at = at(late.end_date + timedelta(days=1), 12)
        late.late_fee = late_fee(late, late.returned_at.date())
        s.add(late)
    extras = s.exec(select(Extra).order_by(Extra.id)).all()
    upcoming = s.exec(select(Rental).where(Rental.picked_up_at.is_(None), Rental.start_date >= today)).all()
    for r, chosen in zip(upcoming, [extras[:1], extras[1:3], extras[2:3]]):
        r.extras_daily = sum(e.daily_price for e in chosen)
        s.add(r)
        s.add_all(RentalExtra(rental_id=r.id, extra_id=e.id, daily_price=e.daily_price) for e in chosen)
    s.flush()
    cars = s.exec(select(Car).order_by(Car.id)).all()
    now = next((c for c in cars if car_conflict(s, c.id, today - timedelta(days=1), today + timedelta(days=3)) is None), None)
    if now:
        s.add(Maintenance(car_id=now.id, start_date=today - timedelta(days=1), end_date=today + timedelta(days=3),
                          reason="Жоспарлы ТҚ: май мен сүзгілерді ауыстыру", cost=45000))
    s.add(Maintenance(car_id=cars[0].id, start_date=today - timedelta(days=40), end_date=today - timedelta(days=38),
                      reason="Қысқы дөңгелектерді орнату", cost=30000))
    s.commit()
    print(f"Feature demo: +{min(len(returned), len(COMMENTS))} reviews, extras on {min(len(upcoming), 3)} bookings, "
          f"{'1 car' if now else 'no car'} in service")


if __name__ == "__main__":
    main()
