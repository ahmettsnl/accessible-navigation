
from fastapi import HTTPException

from sqlalchemy import select
from sqlalchemy.orm import Session, aliased

from app.models.area import Area
from app.models.node import Node
from app.models.edge import Edge

from app.schemas.report import EdgeSuggestion

from app.services.report_service import get_report_by_id

from app.services.geo_service import (
    calculate_point_to_edge_distance
)


def suggest_report_edges(
    db: Session,
    report_id: int,
    max_distance: float = 50,
    limit: int = 5
):

    report = get_report_by_id(db, report_id)

    area = db.get(Area, report.area_id)

    if not area or not area.is_active:
        raise HTTPException(
            status_code=400,
            detail="Report area is unavailable"
        )

    if (
        report.latitude is None
        or report.longitude is None
    ):
        raise HTTPException(
            status_code=400,
            detail="Report has no GPS coordinates"
        )

    start = aliased(Node)
    end = aliased(Node)

    query = (
        select(Edge, start, end)
        .join(start, Edge.start_node_id == start.id)
        .join(end, Edge.end_node_id == end.id)
        .where(
            start.area_id == report.area_id,
            end.area_id == report.area_id,
            start.is_active.is_(True),
            end.is_active.is_(True),
            Edge.is_active.is_(True),
            start.floor_id.is_(None),
            end.floor_id.is_(None),
            start.latitude.is_not(None),
            start.longitude.is_not(None),
            end.latitude.is_not(None),
            end.longitude.is_not(None)
        )
    )

    results = db.execute(query).all()

    suggestions = []

    for edge, start_node, end_node in results:

        distance = calculate_point_to_edge_distance(
            report.latitude,
            report.longitude,
            start_node.latitude,
            start_node.longitude,
            end_node.latitude,
            end_node.longitude
        )

        if distance > max_distance:
            continue

        suggestions.append(
            EdgeSuggestion(
                edge_id=edge.id,
                start_node_id=start_node.id,
                end_node_id=end_node.id,
                start_node_name=start_node.name,
                end_node_name=end_node.name,
                edge_type=edge.edge_type,
                distance_to_report=distance,
                wheelchair_accessible=(
                    edge.wheelchair_accessible
                )
            )
        )

    suggestions.sort(
        key=lambda item: (
            item.distance_to_report,
            item.edge_id
        )
    )

    return suggestions[:limit]
