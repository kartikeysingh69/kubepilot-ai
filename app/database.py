"""Database engine + session factory.

Production (local Docker MySQL / AWS RDS MySQL) -> mysql+pymysql://... built from DB_* env vars.
Tests -> in-memory SQLite via DATABASE_URL so pytest needs no MySQL server.
"""

from collections.abc import Generator

from sqlalchemy import Engine, create_engine
from sqlalchemy.engine import URL
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker
from sqlalchemy.pool import StaticPool

from app.config import get_settings


class Base(DeclarativeBase):
    """Declarative base for all ORM models."""


def _is_sqlite(url: str | URL) -> bool:
    if isinstance(url, URL):
        return url.get_backend_name() == "sqlite"
    return str(url).startswith("sqlite")


def build_engine(url: str | URL | None = None) -> Engine:
    target = url or get_settings().sqlalchemy_url
    if _is_sqlite(target):
        # In-memory SQLite (tests): keep one shared connection alive for the whole run.
        return create_engine(
            target,
            connect_args={"check_same_thread": False},
            poolclass=StaticPool,
        )
    return create_engine(
        target,
        pool_pre_ping=True,  # drop dead connections instead of failing a request
        pool_recycle=280,  # MySQL wait_timeout is 28800s by default - stay well below
    )


engine = build_engine()
SessionLocal = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def get_db() -> Generator[Session, None, None]:
    """FastAPI dependency: one session per request."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def init_db() -> None:
    """Create tables if they do not exist yet (Phase 1: simple create_all)."""
    from app import models  # noqa: F401  # register models on Base.metadata

    Base.metadata.create_all(bind=engine)
