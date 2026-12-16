
from sqlalchemy import select
from sqlalchemy.orm import Session
from fastapi import HTTPException

from app.models.area import Area
from app.models.building import Building
from app.schemas.building import BuildingCreate
from app.schemas.building import BuildingUpdate


def get_buildings(db: Session, area_id: int | None = None):
    query = select(Building)

    if area_id is not None:
        query = query.where(Building.area_id == area_id)

    return db.scalars(query.order_by(Building.id)).all()


def get_building(db: Session, building_id: int):
    return db.get(Building, building_id)



def create_building(db: Session, data: BuildingCreate):

    area = db.get(Area, data.area_id)

    if area is None:
        raise HTTPException(
            status_code=404,
            detail="Area not found"
        )

    if not area.is_active:
        raise HTTPException(
            status_code=400,
            detail="Parent area is inactive"
        )

    building = Building(**data.model_dump())

    db.add(building)
    db.commit()
    db.refresh(building)

    return building

def update_building(
    db: Session,
    building_id: int,
    data: BuildingUpdate
):

    building = db.get(Building, building_id)

    if building is None:
        raise HTTPException(
            status_code=404,
            detail="Building not found"
        )

    update_data = data.model_dump(
        exclude_unset=True
    )

    required_fields = {"name", "is_active"}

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

            area = db.get(Area, building.area_id)

            if area is None or not area.is_active:
                raise HTTPException(
                    status_code=400,
                    detail="Parent area is inactive"
                )

        setattr(building, field, value)

    db.commit()
    db.refresh(building)

    return building

def deactivate_building(
    db: Session,
    building_id: int
):

    building = db.get(Building, building_id)

    if building is None:
        raise HTTPException(
            status_code=404,
            detail="Building not found"
        )

    building.is_active = False

    db.commit()
    db.refresh(building)

    return building
