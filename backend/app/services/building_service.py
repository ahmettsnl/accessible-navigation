
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.area import Area
from app.models.building import Building
from app.schemas.building import BuildingCreate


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
        return None

    building = Building(**data.model_dump())

    db.add(building)
    db.commit()
    db.refresh(building)

    return building
