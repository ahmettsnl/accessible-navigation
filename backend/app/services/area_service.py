
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.area import Area
from app.schemas.area import AreaCreate
from app.schemas.area import AreaUpdate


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

def update_area(
    db: Session,
    area_id: int,
    data: AreaUpdate
):

    area = db.get(Area, area_id)

    if area is None:
        raise HTTPException(
            status_code=404,
            detail="Area not found"
        )

    update_data = data.model_dump(
        exclude_unset=True
    )

    required_fields = {
        "name",
        "area_type",
        "is_active"
    }

    for field, value in update_data.items():

        if field in required_fields and value is None:
            raise HTTPException(
                status_code=422,
                detail=f"{field} cannot be null"
            )

        if field in {"name", "area_type"}:
            value = value.strip()

            if not value:
                raise HTTPException(
                    status_code=422,
                    detail=f"{field} cannot be empty"
                )

        setattr(area, field, value)

    db.commit()
    db.refresh(area)

    return area

def deactivate_area(
    db: Session,
    area_id: int
):

    area = db.get(Area, area_id)

    if area is None:
        raise HTTPException(
            status_code=404,
            detail="Area not found"
        )

    area.is_active = False

    db.commit()
    db.refresh(area)

    return area
