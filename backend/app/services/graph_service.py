
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.node import Node
from app.models.edge import Edge
from app.models.area import Area
from app.models.floor import Floor
from app.models.building import Building
from sqlalchemy import or_, and_

from app.schemas.accessibility import (
    AccessibilityPreferences,
    MobilityProfile
)

from app.services.accessibility_service import (
    get_accessibility_preferences
)

from app.services.cost_service import calculate_edge_cost
from app.services.dynamic_obstacle_service import (
    get_edge_impacts
)


def build_graph(
    db: Session,
    area_id: int,
    profile: MobilityProfile = "standard",
    custom_preferences: AccessibilityPreferences | None = None,
    active_reports=None
):

    preferences = get_accessibility_preferences(
        profile,
        custom_preferences
    )

    
    nodes = db.scalars(
         select(Node)
         .join(Area, Node.area_id == Area.id)
         .outerjoin(Floor, Node.floor_id == Floor.id)
         .outerjoin(Building, Floor.building_id == Building.id)
         .where(
             Node.area_id == area_id,
             Node.is_active.is_(True),
             Area.is_active.is_(True),
             or_(
                  Node.floor_id.is_(None),
                 and_(
                      Floor.is_active.is_(True),
                     Building.is_active.is_(True),
                     Building.area_id == Node.area_id
                )
            )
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

    edge_impacts = get_edge_impacts(
        db,
        area_id,
        profile,
        active_reports=active_reports
    )

    for edge in edges:
        multiplier = edge_impacts.get(
            edge.id,
            1.0
    )

        if multiplier is None:
            continue

        cost = calculate_edge_cost(
            edge,
            profile,
            preferences
        )

        if cost is None:
            continue

        cost = round(cost * multiplier, 4)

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
