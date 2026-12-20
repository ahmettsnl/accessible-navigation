from typing import Literal

from pydantic import BaseModel
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.services.alternative_route_service import route_options
from app.services.location_service import get_route_locations
from app.services.navigation_service import get_connection_type
from app.services.integrity_service import is_node_available
from app.models.node import Node
from app.models.area import Area
from app.schemas.route import RouteRequest, RouteResponse
from app.services.graph_service import build_graph
from app.services.dijkstra import dijkstra
from app.services.report_service import get_active_obstacle_reports
from app.services.route_warning_service import get_route_warnings
from app.services.accessibility_service import get_accessibility_preferences


class RouteOption(BaseModel):
    kind: Literal["recommended", "shortest", "alternative"]
    route: RouteResponse


def _prepare_route(db: Session, data: RouteRequest):
    start_node = db.get(Node, data.start_node_id)
    end_node = db.get(Node, data.end_node_id)

    if start_node is None:
        raise HTTPException(status_code=404, detail="Start node not found")
    if end_node is None:
        raise HTTPException(status_code=404, detail="End node not found")
    if start_node.area_id != end_node.area_id:
        raise HTTPException(status_code=400, detail="Nodes must belong to the same area")
    if not is_node_available(db, start_node):
        raise HTTPException(status_code=400, detail="Start node is unavailable")
    if not is_node_available(db, end_node):
        raise HTTPException(status_code=400, detail="End node is unavailable")

    area = db.get(Area, start_node.area_id)
    if area is None or not area.is_active:
        raise HTTPException(status_code=400, detail="Area is not available")

    preferences = get_accessibility_preferences(data.profile, data.preferences)
    active_reports = get_active_obstacle_reports(db, start_node.area_id)
    graph = build_graph(
        db,
        area_id=start_node.area_id,
        profile=data.profile,
        custom_preferences=preferences,
        active_reports=active_reports
    )

    return graph, preferences, active_reports


def calculate_route(db: Session, data: RouteRequest):
    graph, preferences, reports = _prepare_route(db, data)
    result = dijkstra(graph, data.start_node_id, data.end_node_id)
    if result is None:
        raise HTTPException(status_code=404, detail="No suitable route found")

    return _route_response(db, data, result, preferences, reports)


def calculate_alternatives(db: Session, data: RouteRequest) -> list[RouteOption]:
    graph, preferences, reports = _prepare_route(db, data)
    choices = route_options(graph, data.start_node_id, data.end_node_id, dijkstra)
    if not choices:
        raise HTTPException(status_code=404, detail="No suitable route found")

    return [
        RouteOption(
            kind=kind,
            route=_route_response(db, data, result, preferences, reports),
        )
        for kind, result in choices
    ]


def _route_response(db, data, result, preferences, active_reports):
    locations = get_route_locations(db, result["node_ids"])
    location_map = {location.node_id: location for location in locations}
    for step in result["steps"]:
        start_location = location_map[step["start_node_id"]]
        end_location = location_map[step["end_node_id"]]
        step["connection_type"] = get_connection_type(start_location, end_location)

    response = RouteResponse(
        start_node_id=data.start_node_id,
        end_node_id=data.end_node_id,
        profile=data.profile,
        preferences=preferences,
        total_distance=result["total_distance"],
        total_cost=result["total_cost"],
        node_ids=result["node_ids"],
        steps=result["steps"],
        locations=locations
    )
    response.warnings = get_route_warnings(
        active_reports, data.profile, {step.edge_id for step in response.steps}
    )
    return response
