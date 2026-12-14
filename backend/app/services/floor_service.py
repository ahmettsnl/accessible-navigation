
from sqlalchemy import select
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError
from fastapi import HTTPException

from app.models.building import Building
from app.models.floor import Floor
from app.schemas.floor import FloorCreate


def get_floors(db: Session, building_id: int | None = None):
    query = select(Floor)

    if building_id is not None:
        query = query.where(Floor.building_id == building_id)

    return db.scalars(query.order_by(Floor.level)).all()


def get_floor(db: Session, floor_id: int):
    return db.get(Floor, floor_id)


def create_floor(db: Session, data: FloorCreate):
    building = db.get(Building, data.building_id)

    if building is None:
        raise HTTPException(
            status_code=404,
            detail="Building not found"
        )

    floor = Floor(**data.model_dump())

    db.add(floor)

    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="Floor already exists or data conflict"
        )

    db.refresh(floor)

    return floor
