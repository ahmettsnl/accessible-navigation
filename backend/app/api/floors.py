
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.floor import FloorCreate, FloorResponse
from app.services.floor_service import (
    get_floors,
    get_floor,
    create_floor,
)

from app.core.dependencies import require_admin

router = APIRouter(prefix="/floors", tags=["Floors"])


@router.get("", response_model=list[FloorResponse])
def list_floors(
    building_id: int | None = None,
    db: Session = Depends(get_db)
):
    return get_floors(db, building_id)


@router.post("", response_model=FloorResponse, status_code=201)
def add_floor(
    data: FloorCreate,
    db: Session = Depends(get_db),
    dependencies=[Depends(require_admin)]
):
    return create_floor(db, data)


@router.get("/{floor_id}", response_model=FloorResponse)
def read_floor(
    floor_id: int,
    db: Session = Depends(get_db)
):
    floor = get_floor(db, floor_id)

    if floor is None:
        raise HTTPException(
            status_code=404,
            detail="Floor not found"
        )

    return floor
