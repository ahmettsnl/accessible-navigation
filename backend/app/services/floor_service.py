
from sqlalchemy import select
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError
from fastapi import HTTPException

from app.services.integrity_service import is_building_available
from app.models.building import Building
from app.models.floor import Floor
from app.schemas.floor import FloorCreate
from fastapi import HTTPException
from sqlalchemy.exc import IntegrityError
from app.models.area import Area
from app.schemas.floor import FloorUpdate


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

    if not is_building_available(db, building):
        raise HTTPException(
            status_code=400,
            detail="Parent building is unavailable"
        )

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


def update_floor(
    db: Session,
    floor_id: int,
    data: FloorUpdate
):

    floor = db.get(Floor, floor_id)

    if floor is None:
        raise HTTPException(
            status_code=404,
            detail="Floor not found"
        )

    update_data = data.model_dump(
        exclude_unset=True
    )

    required_fields = {
        "name",
        "level",
        "is_active"
    }

    for field, value in update_data.items():

        if field in required_fields and value is None:
            raise HTTPException(
                status_code=422,
                detail=f"{field} cannot be null"
            )

        if field == "name":
            value = value.strip()

            if not value:
                raise HTTPException(
                    status_code=422,
                    detail="Name cannot be empty"
                )

        if field == "is_active" and value is True:

            building = db.get(
                Building,
                floor.building_id
            )

            if building is None or not building.is_active:
                raise HTTPException(
                    status_code=400,
                    detail="Parent building is inactive"
                )

            area = db.get(Area, building.area_id)

            if area is None or not area.is_active:
                raise HTTPException(
                    status_code=400,
                    detail="Parent area is inactive"
                )

        setattr(floor, field, value)

    try:
        db.commit()
        db.refresh(floor)

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Floor level already exists in this building"
        )

    return floor

def deactivate_floor(
    db: Session,
    floor_id: int
):

    floor = db.get(Floor, floor_id)

    if floor is None:
        raise HTTPException(
            status_code=404,
            detail="Floor not found"
        )

    floor.is_active = False

    db.commit()
    db.refresh(floor)

    return floor
