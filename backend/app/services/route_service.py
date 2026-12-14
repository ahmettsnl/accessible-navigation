
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.models.node import Node
from app.models.area import Area
from app.schemas.route import RouteRequest, RouteResponse
from app.services.graph_service import build_graph
from app.services.dijkstra import dijkstra


def calculate_route(db: Session, data: RouteRequest):

    start_node = db.get(Node, data.start_node_id)
    end_node = db.get(Node, data.end_node_id)

    if start_node is None:
        raise HTTPException(
            status_code=404,
            detail="Start node not found"
        )

    if end_node is None:
        raise HTTPException(
            status_code=404,
            detail="End node not found"
        )

    if start_node.area_id != end_node.area_id:
        raise HTTPException(
            status_code=400,
            detail="Nodes must belong to the same area"
        )

    if not start_node.is_active or not end_node.is_active:
        raise HTTPException(
            status_code=400,
            detail="Both nodes must be active"
        )

    area = db.get(Area, start_node.area_id)

    if area is None or not area.is_active:
        raise HTTPException(
            status_code=400,
            detail="Area is not available"
        )

    graph = build_graph(
        db,
        area_id=start_node.area_id,
        profile=data.profile
    )

    result = dijkstra(
        graph,
        data.start_node_id,
        data.end_node_id
    )

    if result is None:
        raise HTTPException(
            status_code=404,
            detail="No suitable route found"
        )

    return RouteResponse(
        start_node_id=data.start_node_id,
        end_node_id=data.end_node_id,
        profile=data.profile,
        total_distance=result["total_distance"],
        node_ids=result["node_ids"],
        steps=result["steps"]
    )
