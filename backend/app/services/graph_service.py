
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.node import Node
from app.models.edge import Edge

from app.schemas.accessibility import (
    AccessibilityPreferences,
    MobilityProfile
)

from app.services.accessibility_service import (
    get_accessibility_preferences
)

from app.services.cost_service import calculate_edge_cost


def build_graph(
    db: Session,
    area_id: int,
    profile: MobilityProfile = "standard",
    custom_preferences: AccessibilityPreferences | None = None
):

    preferences = get_accessibility_preferences(
        profile,
        custom_preferences
    )

    nodes = db.scalars(
        select(Node).where(
            Node.area_id == area_id,
            Node.is_active.is_(True)
        )
    ).all()

    node_ids = {node.id for node in nodes}

    graph = {
        node.id: [] for node in nodes
    }

    edges = db.scalars(
        select(Edge).where(
            Edge.is_active.is_(True),
            Edge.start_node_id.in_(node_ids),
            Edge.end_node_id.in_(node_ids)
        )
    ).all()

    for edge in edges:

        cost = calculate_edge_cost(
            edge,
            profile,
            preferences
        )

        if cost is None:
            continue

        graph[edge.start_node_id].append({
            "neighbor": edge.end_node_id,
            "distance": edge.distance,
            "cost": cost,
            "edge": edge
        })

        if edge.is_bidirectional:
            graph[edge.end_node_id].append({
                "neighbor": edge.start_node_id,
                "distance": edge.distance,
                "cost": cost,
                "edge": edge
            })

    return graph
