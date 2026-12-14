
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.node import Node
from app.models.edge import Edge


def build_graph(
    db: Session,
    area_id: int,
    profile: str = "standard"
):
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

        if profile == "wheelchair":
            if edge.edge_type == "stairs":
                continue

            if edge.wheelchair_accessible is not True:
                continue

        graph[edge.start_node_id].append({
            "neighbor": edge.end_node_id,
            "distance": edge.distance,
            "edge": edge
        })

        if edge.is_bidirectional:
            graph[edge.end_node_id].append({
                "neighbor": edge.start_node_id,
                "distance": edge.distance,
                "edge": edge
            })

    return graph
