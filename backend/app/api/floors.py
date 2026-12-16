
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.floor import FloorCreate, FloorResponse
from app.services.floor_service import (
    get_floors,
    get_floor,
    create_floor,
)

from app.schemas.floor import FloorUpdate

from app.services.floor_service import (
    update_floor,
    deactivate_floor
)

from app.core.dependencies import require_admin

router = APIRouter(prefix="/floors", tags=["Floors"])


@router.get("", response_model=list[FloorResponse])
def list_floors(
    building_id: int | None = None,
    db: Session = Depends(get_db)
):
    return get_floors(db, building_id)

@router.post(
    "",
    response_model=FloorResponse,
    status_code=201,
    dependencies=[Depends(require_admin)]
)
def add_floor(
    data: FloorCreate,
    db: Session = Depends(get_db)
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


@router.patch(
    "/{floor_id}",
    response_model=FloorResponse,
    dependencies=[Depends(require_admin)]
)
def update_floor_endpoint(
    floor_id: int,
    data: FloorUpdate,
    db: Session = Depends(get_db)
):

    return update_floor(db, floor_id, data)


@router.delete(
    "/{floor_id}",
    response_model=FloorResponse,
    dependencies=[Depends(require_admin)]
)
def deactivate_floor_endpoint(
    floor_id: int,
    db: Session = Depends(get_db)
):

    return deactivate_floor(db, floor_id)
