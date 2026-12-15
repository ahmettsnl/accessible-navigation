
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

router = APIRouter(prefix="/buildings", tags=["Buildings"])


@router.get("", response_model=list[BuildingResponse])
def list_buildings(
    area_id: int | None = None,
    db: Session = Depends(get_db)
):
    return get_buildings(db, area_id)


@router.post("", response_model=BuildingResponse, status_code=201)
def add_building(
    data: BuildingCreate,
    db: Session = Depends(get_db),
    dependencies=[Depends(require_admin)]
):
    building = create_building(db, data)

    if building is None:
        raise HTTPException(status_code=404, detail="Area not found")

    return building


@router.get("/{building_id}", response_model=BuildingResponse)
def read_building(
    building_id: int,
    db: Session = Depends(get_db)
):
    building = get_building(db, building_id)

    if building is None:
        raise HTTPException(status_code=404, detail="Building not found")

    return building
