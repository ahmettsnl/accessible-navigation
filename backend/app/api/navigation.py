
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.db.session import get_db

from app.schemas.nearest_node import (
    NearestNodeRequest,
    NearestNodeResponse
)
from app.schemas.gps_route import (
    GPSRouteRequest,
    GPSRouteResponse
)

from app.services.gps_route_service import calculate_gps_route
from app.core.rate_limit import (
    limit_route,
    limit_nearest_node
)

from app.services.nearest_node_service import (
    find_nearest_node
)


router = APIRouter(
    prefix="/navigation",
    tags=["Navigation"]
)


@router.post(
    "/nearest-node",
    response_model=NearestNodeResponse,
    dependencies=[Depends(limit_nearest_node)]
)
def get_nearest_node(
    data: NearestNodeRequest,
    db: Session = Depends(get_db)
):

    return find_nearest_node(db, data)


@router.post(
    "/calculate-route",
    response_model=GPSRouteResponse,
    dependencies=[Depends(limit_route)]
)
def get_gps_route(
    data: GPSRouteRequest,
    db: Session = Depends(get_db)
):

    return calculate_gps_route(db, data)
