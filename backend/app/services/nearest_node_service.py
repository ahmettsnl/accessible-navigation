
from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.area import Area
from app.models.node import Node

from app.schemas.accessibility import AccessibilityPreferences
from app.schemas.nearest_node import (
    NearestNodeRequest,
    NearestNodeResponse
)

from app.services.geo_service import calculate_distance
from app.services.graph_service import build_graph


def find_nearest_node(
    db: Session,
    data: NearestNodeRequest,
    destination: bool = False,
    preferences: AccessibilityPreferences | None = None
):

    area = db.get(Area, data.area_id)

    if not area or not area.is_active:
        raise HTTPException(
            status_code=404,
            detail="Area is unavailable"
        )

    graph = build_graph(
        db,
        data.area_id,
        data.profile,
        preferences
    )

    incoming_nodes = {
        connection["neighbor"]
        for connections in graph.values()
        for connection in connections
    }

    nodes = db.scalars(
        select(Node).where(
            Node.area_id == data.area_id,
            Node.is_active.is_(True),
            Node.floor_id.is_(None),
            Node.latitude.is_not(None),
            Node.longitude.is_not(None)
        )
    ).all()

    nearest_node = None
    nearest_distance = float("inf")

    for node in nodes:

        if destination:

            if node.id not in incoming_nodes:
                continue

        else:

            if not graph.get(node.id):
                continue

        distance = calculate_distance(
            data.latitude,
            data.longitude,
            node.latitude,
            node.longitude
        )

        if distance < nearest_distance:

            nearest_node = node
            nearest_distance = distance

    if (
        nearest_node is None
        or nearest_distance > data.max_distance
    ):
        raise HTTPException(
            status_code=404,
            detail="No suitable nearby navigation node"
        )

    return NearestNodeResponse(
        node_id=nearest_node.id,
        area_id=nearest_node.area_id,
        name=nearest_node.name,
        latitude=nearest_node.latitude,
        longitude=nearest_node.longitude,
        distance=nearest_distance,
        profile=data.profile
    )
