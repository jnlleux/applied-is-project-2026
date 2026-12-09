from app.security import require_admin, require_staff
from fastapi import APIRouter, Depends, HTTPException, Query, Response
from sqlalchemy import or_, text
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select
from app.database.db import get_session
from app.database.models import Category, Car, Client, Extra, Maintenance, Rental, RentalExtra, Review
from app.routers.rules import car_conflict
from app.schemas import *
from pydantic import ValidationError

router = APIRouter()

def register(path, model, create_schema, patch_schema, search_fields):
    def fetch(session, item_id):
        obj = session.get(model, item_id)
        if obj is None:
            raise HTTPException(404, "Запись не найдена")
        return obj

    def validate(session, data, item_id=None):
        try:
            validated = create_schema.model_validate(data).model_dump()
        except ValidationError as exc:
            raise HTTPException(422, "Данные не соответствуют схеме")
        refs = {Car: [("category_id", Category)], Rental: [("car_id", Car), ("client_id", Client)],
                Maintenance: [("car_id", Car)]}
        for field, target in refs.get(model, []):
            if session.get(target, validated[field]) is None:
                raise HTTPException(422, f"Не найдена связанная запись: {field}")
        if model is Rental:
            reason = car_conflict(session, validated["car_id"], validated["start_date"], validated["end_date"], item_id)
            if reason:
                raise HTTPException(409, reason)
        if model is Maintenance:
            clash = select(Rental).where(Rental.car_id == validated["car_id"], Rental.returned_at.is_(None),
                                         Rental.start_date < validated["end_date"], Rental.end_date > validated["start_date"])
            other = select(Maintenance).where(Maintenance.car_id == validated["car_id"],
                                              Maintenance.start_date < validated["end_date"],
                                              Maintenance.end_date > validated["start_date"])
            if item_id is not None:
                other = other.where(Maintenance.id != item_id)
            if session.exec(clash).first():
                raise HTTPException(409, "На эти даты у автомобиля есть бронь")
            if session.exec(other).first():
                raise HTTPException(409, "Обслуживание на эти даты уже записано")
        return validated

    def commit(session):
        try:
            session.commit()
        except IntegrityError:
            session.rollback()
            raise HTTPException(409, "Дубликат или запись используется в другой таблице")

    def listing(search: str = "", min_price: int | None = Query(None, ge=0),
                max_price: int | None = Query(None, ge=0), session: Session = Depends(get_session)):
        if min_price is not None and max_price is not None and min_price > max_price:
            raise HTTPException(422, "Минимальная цена больше максимальной")
        q = select(model)
        if search and search_fields:
            q = q.where(or_(*(getattr(model, f).contains(search, autoescape=True) for f in search_fields)))
        price = getattr(model, "daily_rate", None)
        if model is Car:
            q = q.join(Category)
            price = Category.daily_rate
        if price is not None:
            if min_price is not None: q = q.where(price >= min_price)
            if max_price is not None: q = q.where(price <= max_price)
        return session.exec(q.order_by(model.id)).all()

    def get_one(item_id: int, session: Session = Depends(get_session)):
        return fetch(session, item_id)

    def create(payload: create_schema, session: Session = Depends(get_session)):
        # SQLite reserves the writer before overlap checks, preventing concurrent double bookings.
        session.execute(text("BEGIN IMMEDIATE"))
        obj = model(**validate(session, payload.model_dump()))
        session.add(obj); commit(session); session.refresh(obj)
        return obj

    def patch(item_id: int, payload: patch_schema, session: Session = Depends(get_session)):
        session.execute(text("BEGIN IMMEDIATE"))
        obj = fetch(session, item_id)
        # Only editable fields: server-managed ones (qr_token, picked_up_at, ...) stay untouched.
        data = obj.model_dump(include=set(create_schema.model_fields))
        data.update(payload.model_dump(exclude_unset=True))
        for key, value in validate(session, data, item_id).items():
            setattr(obj, key, value)
        session.add(obj); commit(session); session.refresh(obj)
        return obj

    def replace(item_id: int, payload: create_schema, session: Session = Depends(get_session)):
        session.execute(text("BEGIN IMMEDIATE"))
        obj = fetch(session, item_id)
        for key, value in validate(session, payload.model_dump(), item_id).items():
            setattr(obj, key, value)
        session.add(obj); commit(session); session.refresh(obj)
        return obj

    def delete(item_id: int, session: Session = Depends(get_session)):
        obj = fetch(session, item_id)
        references = {Category: (Car.category_id,), Car: (Rental.car_id, Maintenance.car_id),
                      Client: (Rental.client_id,), Extra: (RentalExtra.extra_id,)}
        for column in references.get(model, ()):
            if session.exec(select(column).where(column == item_id)).first() is not None:
                raise HTTPException(409, "Сначала удалите связанные записи")
        if model is Rental:  # a booking owns its extras and its review
            for link in session.exec(select(RentalExtra).where(RentalExtra.rental_id == item_id)).all():
                session.delete(link)
            for review in session.exec(select(Review).where(Review.rental_id == item_id)).all():
                session.delete(review)
            session.flush()
        session.delete(obj); commit(session)
        return Response(status_code=204)

    for suffix, endpoint, methods, response, status in [
        ("", listing, ["GET"], list[model], 200),
        ("/{item_id}", get_one, ["GET"], model, 200),
        ("", create, ["POST"], model, 201),
        ("/{item_id}", replace, ["PUT"], model, 200),
        ("/{item_id}", patch, ["PATCH"], model, 200),
        ("/{item_id}", delete, ["DELETE"], None, 204)]:
        staff_only = model in (Client, Rental, Maintenance)
        dependencies = [Depends(require_admin)] if methods[0] != "GET" else ([Depends(require_staff)] if staff_only else [])
        router.add_api_route(path + suffix, endpoint, methods=methods,
            response_model=response, status_code=status, dependencies=dependencies, tags=[path[1:]], name=methods[0]+path)

register("/categories", Category, CategoryCreate, CategoryPatch, ["name"])
register("/cars", Car, CarCreate, CarPatch, ["brand", "model", "plate"])
register("/clients", Client, ClientCreate, ClientPatch, ["full_name", "license_number"])
register("/rentals", Rental, RentalCreate, RentalPatch, [])
register("/extras", Extra, ExtraCreate, ExtraPatch, ["name"])
register("/maintenance", Maintenance, MaintenanceCreate, MaintenancePatch, ["reason"])
