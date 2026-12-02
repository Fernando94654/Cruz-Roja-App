from datetime import datetime, timezone

from fastapi import HTTPException
from sqlalchemy import Select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def point_wkt(latitude: float, longitude: float) -> str:
    """PostGIS point; WKT puts longitude first."""
    return f"SRID=4326;POINT({longitude} {latitude})"


def read_all(db: Session, query: Select, schema, unavailable: str) -> list:
    """Every row of a read-only catalog, or 503 when the database can't be reached."""
    try:
        rows = db.scalars(query).all()
    except SQLAlchemyError:
        raise HTTPException(503, detail=unavailable) from None
    return [schema.model_validate(row) for row in rows]
