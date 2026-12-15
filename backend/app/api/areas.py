
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.area import AreaCreate, AreaResponse
from app.services.area_service import create_area, get_areas, get_area

from app.core.dependencies import require_admin

router = APIRouter(
    prefix="/areas",
    tags=["Areas"]
)


@router.post(
    "",
    response_model=AreaResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(require_admin)]
)
def add_area(data: AreaCreate, db: Session = Depends(get_db)):
    return create_area(db, data)


@router.get("", response_model=list[AreaResponse])
def list_areas(db: Session = Depends(get_db)):
    return get_areas(db)


@router.get("/{area_id}", response_model=AreaResponse)
def read_area(area_id: int, db: Session = Depends(get_db)):
    area = get_area(db, area_id)

    if area is None:
        raise HTTPException(
            status_code=404,
            detail="Area not found"
        )

    return area
