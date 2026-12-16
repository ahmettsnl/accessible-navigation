
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.schemas.building import BuildingCreate, BuildingResponse
from app.services.building_service import (
    get_buildings,
    get_building,
    create_building,
)

from app.core.dependencies import require_admin

from app.schemas.building import BuildingUpdate

from app.services.building_service import (
    update_building,
    deactivate_building
)

router = APIRouter(prefix="/buildings", tags=["Buildings"])


@router.get("", response_model=list[BuildingResponse])
def list_buildings(
    area_id: int | None = None,
    db: Session = Depends(get_db)
):
    return get_buildings(db, area_id)


@router.post(
    "",
    response_model=BuildingResponse,
    status_code=201,
    dependencies=[Depends(require_admin)]
)
def add_building(
    data: BuildingCreate,
    db: Session = Depends(get_db)
):
    return create_building(db, data)


@router.get("/{building_id}", response_model=BuildingResponse)
def read_building(
    building_id: int,
    db: Session = Depends(get_db)
):
    building = get_building(db, building_id)

    if building is None:
        raise HTTPException(status_code=404, detail="Building not found")

    return building

@router.patch(
    "/{building_id}",
    response_model=BuildingResponse,
    dependencies=[Depends(require_admin)]
)
def update_building_endpoint(
    building_id: int,
    data: BuildingUpdate,
    db: Session = Depends(get_db)
):

    return update_building(
        db,
        building_id,
        data
    )


@router.delete(
    "/{building_id}",
    response_model=BuildingResponse,
    dependencies=[Depends(require_admin)]
)
def deactivate_building_endpoint(
    building_id: int,
    db: Session = Depends(get_db)
):

    return deactivate_building(
        db,
        building_id
    )
