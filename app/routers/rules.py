"""Shared booking rules: a car is free when no booking and no workshop visit overlaps the dates."""
from datetime import date

from sqlmodel import Session, select

from app.database.models import Maintenance, Rental

LATE_FEE_RATE = 1.5  # late day costs 150 % of the daily price


def car_conflict(session: Session, car_id: int, start: date, end: date, rental_id: int | None = None) -> str | None:
    """Returns the reason the car is unavailable for [start, end) or None when it is free."""
    clash = select(Rental).where(Rental.car_id == car_id, Rental.start_date < end, Rental.end_date > start,
                                 Rental.returned_at.is_(None))
    if rental_id is not None:
        clash = clash.where(Rental.id != rental_id)
    if session.exec(clash).first():
        return 'Автомобиль уже арендован на эти даты'
    service = select(Maintenance).where(Maintenance.car_id == car_id, Maintenance.start_date < end,
                                        Maintenance.end_date > start)
    if session.exec(service).first():
        return 'Автомобиль на техническом обслуживании в эти даты'
    return None


def late_fee(rental: Rental, returned_on: date) -> int:
    late_days = max(0, (returned_on - rental.end_date).days)
    return int(late_days * (rental.daily_rate + rental.extras_daily) * LATE_FEE_RATE)
