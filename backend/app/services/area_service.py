
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.area import Area
from app.schemas.area import AreaCreate


def create_area(db: Session, data: AreaCreate):
    area = Area(**data.model_dump())

    db.add(area)
    db.commit()
    db.refresh(area)

    return area


def get_areas(db: Session):
    statement = select(Area).where(
        Area.is_active.is_(True)
    )

    return db.scalars(statement).all()


def get_area(db: Session, area_id: int):
    return db.get(Area, area_id)
