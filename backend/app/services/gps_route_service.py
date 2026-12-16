
from sqlalchemy.orm import Session

from app.schemas.gps_route import (
    GPSRouteRequest,
    GPSRouteResponse
)

from app.schemas.nearest_node import NearestNodeRequest
from app.schemas.route import RouteRequest

from app.services.nearest_node_service import find_nearest_node
from app.services.route_service import calculate_route


def calculate_gps_route(
    db: Session,
    data: GPSRouteRequest
):

    start_node = find_nearest_node(
        db,
        NearestNodeRequest(
            area_id=data.area_id,
            latitude=data.start_latitude,
            longitude=data.start_longitude,
            profile=data.profile,
            max_distance=data.max_distance
        ),
        destination=False,
        preferences=data.preferences
    )

    end_node = find_nearest_node(
        db,
        NearestNodeRequest(
            area_id=data.area_id,
            latitude=data.end_latitude,
            longitude=data.end_longitude,
            profile=data.profile,
            max_distance=data.max_distance
        ),
        destination=True,
        preferences=data.preferences
    )

    route = calculate_route(
        db,
        RouteRequest(
            start_node_id=start_node.node_id,
            end_node_id=end_node.node_id,
            profile=data.profile,
            preferences=data.preferences
        )
    )

    return GPSRouteResponse(
        start_node=start_node,
        end_node=end_node,
        route=route
    )
