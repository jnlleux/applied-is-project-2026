import os
from pathlib import Path
from sqlalchemy import event
from sqlalchemy.pool import NullPool
from sqlmodel import SQLModel, Session, create_engine
from app.database import models

DB_PATH = Path(__file__).resolve().parents[2] / "database.db"
# File-backed SQLite: avoid QueuePool starvation under concurrent sync requests.
# Each session opens its own connection and closes it on exit.
engine = create_engine(os.getenv("DATABASE_URL", f"sqlite:///{DB_PATH}"), echo=os.getenv("SQL_ECHO") == "1", poolclass=NullPool, connect_args={"check_same_thread": False, "timeout": 30})

@event.listens_for(engine, "connect")
def enable_foreign_keys(connection, _):
    cursor = connection.cursor()
    cursor.execute("PRAGMA foreign_keys=ON")
    cursor.close()

def init_db():
    SQLModel.metadata.create_all(engine)
    migrate_rental_qr()
    seed_extras()


EXTRAS = [("Балалар орындығы", 2000, "0–7 жас балаларға арналған орындық"),
          ("GPS-навигатор", 1500, "Офлайн карталары бар навигатор"),
          ("Толық сақтандыру", 5000, "Зақымдану кезінде клиент төлемейді")]


def seed_extras():
    """The three standard extra services exist in every database."""
    from sqlmodel import select
    with Session(engine) as s:
        if s.exec(select(models.Extra)).first() is None:
            s.add_all(models.Extra(name=n, daily_price=p, description=d) for n, p, d in EXTRAS)
            s.commit()

def migrate_rental_qr():
    """Adds QR/hand-over columns to a database created before labs 9-11 (SQLite only).

    create_all() never alters existing tables, so older databases get the new
    columns here; every existing booking receives its own random QR token.
    """
    import secrets
    from sqlalchemy import inspect, text
    if engine.dialect.name != "sqlite" or "rental" not in inspect(engine).get_table_names():
        return
    columns = {c["name"] for c in inspect(engine).get_columns("rental")}
    with engine.begin() as conn:
        for name, sql_type in [("qr_token", "VARCHAR"), ("picked_up_at", "DATETIME"), ("returned_at", "DATETIME"),
                               ("extras_daily", "INTEGER NOT NULL DEFAULT 0"), ("late_fee", "INTEGER NOT NULL DEFAULT 0")]:
            if name not in columns:
                conn.execute(text(f"ALTER TABLE rental ADD COLUMN {name} {sql_type}"))
        for (rental_id,) in conn.execute(text("SELECT id FROM rental WHERE qr_token IS NULL")).all():
            conn.execute(text("UPDATE rental SET qr_token = :t WHERE id = :i"),
                         {"t": secrets.token_urlsafe(12), "i": rental_id})
        conn.execute(text("CREATE UNIQUE INDEX IF NOT EXISTS ix_rental_qr_token ON rental (qr_token)"))

def get_session():
    with Session(engine) as session:
        yield session
