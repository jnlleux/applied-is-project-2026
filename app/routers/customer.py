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
from app.database.models import Car, Category, Client, Rental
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
    query = select(Rental).where(Rental.car_id == car_id, Rental.end_date > date.today()).order_by(Rental.start_date)
    return [BusyOut(start_date=r.start_date, end_date=r.end_date) for r in session.exec(query).all()]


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
    clash = select(Rental).where(Rental.car_id == car.id, Rental.start_date < payload.end_date,
                                 Rental.end_date > payload.start_date)
    if session.exec(clash).first():
        raise HTTPException(409, 'Автомобиль уже арендован на эти даты')
    rate = session.get(Category, car.category_id).daily_rate
    rental = Rental(car_id=car.id, client_id=user['client_id'], start_date=payload.start_date,
                    end_date=payload.end_date, daily_rate=rate)
    session.add(rental)
    session.commit()
    session.refresh(rental)
    return rental


@router.delete('/me/rentals/{rental_id}', status_code=204)
def cancel(rental_id: int, user=Depends(require_client), session: Session = Depends(get_session)):
    rental = session.get(Rental, rental_id)
    # Someone else's booking looks exactly like a missing one.
    if rental is None or rental.client_id != user['client_id']:
        raise HTTPException(404, 'Запись не найдена')
    if rental.start_date <= date.today():
        raise HTTPException(409, 'Начавшуюся аренду отменяет только менеджер')
    session.delete(rental)
    session.commit()
    return Response(status_code=204)
