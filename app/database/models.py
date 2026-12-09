import secrets
from datetime import date, datetime
from typing import Optional, List
from sqlalchemy import CheckConstraint
from sqlmodel import Field, Relationship, SQLModel

class Category(SQLModel, table=True):
    __table_args__ = (CheckConstraint("daily_rate > 0"),)
    id: Optional[int] = Field(default=None, primary_key=True)
    name: str = Field(unique=True, index=True)
    daily_rate: int
    cars: List["Car"] = Relationship(back_populates="category")

class Car(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    brand: str
    model: str
    plate: str = Field(unique=True)
    category_id: int = Field(foreign_key="category.id")
    category: Category = Relationship(back_populates="cars")
    rentals: List["Rental"] = Relationship(back_populates="car")

class Client(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    full_name: str
    license_number: str = Field(unique=True)
    rentals: List["Rental"] = Relationship(back_populates="client")

class Rental(SQLModel, table=True):
    __table_args__ = (
        CheckConstraint("end_date > start_date"),
        CheckConstraint("daily_rate > 0"),
    )
    id: Optional[int] = Field(default=None, primary_key=True)
    car_id: int = Field(foreign_key="car.id")
    client_id: int = Field(foreign_key="client.id")
    start_date: date
    end_date: date
    daily_rate: int
    # Lab 9-11: random QR ticket value (no personal data) and actual hand-over times.
    qr_token: Optional[str] = Field(default_factory=lambda: secrets.token_urlsafe(12), unique=True, index=True)
    picked_up_at: Optional[datetime] = None
    returned_at: Optional[datetime] = None
    # Lab 11+: sum of chosen extra services per day (price snapshot) and the late-return fine.
    extras_daily: int = Field(default=0, ge=0)
    late_fee: int = Field(default=0, ge=0)
    car: Car = Relationship(back_populates="rentals")
    client: Client = Relationship(back_populates="rentals")

    @property
    def total(self) -> int:
        return (self.end_date - self.start_date).days * (self.daily_rate + self.extras_daily) + self.late_fee


class Extra(SQLModel, table=True):
    """Optional service added to a booking: child seat, GPS, full insurance."""
    __table_args__ = (CheckConstraint("daily_price > 0"),)
    id: Optional[int] = Field(default=None, primary_key=True)
    name: str = Field(unique=True)
    daily_price: int
    description: str = ""


class RentalExtra(SQLModel, table=True):
    """Booking <-> extra (many-to-many) with the price fixed at booking time."""
    rental_id: int = Field(foreign_key="rental.id", primary_key=True)
    extra_id: int = Field(foreign_key="extra.id", primary_key=True)
    daily_price: int


class Review(SQLModel, table=True):
    """Customer feedback after a returned booking; one review per booking."""
    __table_args__ = (CheckConstraint("rating BETWEEN 1 AND 5"),)
    id: Optional[int] = Field(default=None, primary_key=True)
    rental_id: int = Field(foreign_key="rental.id", unique=True)
    car_id: int = Field(foreign_key="car.id", index=True)
    client_id: int = Field(foreign_key="client.id")
    rating: int
    comment: str = ""
    created_at: datetime = Field(default_factory=lambda: datetime.now().astimezone().replace(microsecond=0))


class Maintenance(SQLModel, table=True):
    """Car service period; the car cannot be booked while it is in the workshop."""
    __table_args__ = (CheckConstraint("end_date > start_date"), CheckConstraint("cost >= 0"))
    id: Optional[int] = Field(default=None, primary_key=True)
    car_id: int = Field(foreign_key="car.id", index=True)
    start_date: date
    end_date: date
    reason: str
    cost: int = 0
