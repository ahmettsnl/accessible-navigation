
from sqlalchemy import select, or_, and_
from sqlalchemy.orm import Session
from fastapi import HTTPException

from app.models.edge import Edge
from app.models.node import Node
from app.schemas.edge import EdgeCreate
from app.services.navigation_service import validate_connection


def get_edges(db: Session, node_id: int | None = None):
    query = select(Edge)

    if node_id is not None:
        query = query.where(
            or_(
                Edge.start_node_id == node_id,
                Edge.end_node_id == node_id
            )
        )

    return db.scalars(query.order_by(Edge.id)).all()


def get_edge(db: Session, edge_id: int):
    return db.get(Edge, edge_id)


def create_edge(db: Session, data: EdgeCreate):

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

    validate_connection(
    db,
    start_node,
    end_node,
    data.edge_type
)

    existing_edge = db.scalars(
        select(Edge).where(
            Edge.edge_type == data.edge_type,
            or_(
                and_(
                    Edge.start_node_id == data.start_node_id,
                    Edge.end_node_id == data.end_node_id
                ),
                and_(
                    Edge.start_node_id == data.end_node_id,
                    Edge.end_node_id == data.start_node_id,
                    or_(
                        Edge.is_bidirectional.is_(True),
                        data.is_bidirectional
                    )
                )
            )
        )
    ).first()

    if existing_edge is not None:
        raise HTTPException(
            status_code=409,
            detail="Edge already exists"
        )

    edge = Edge(**data.model_dump())

    db.add(edge)
    db.commit()
    db.refresh(edge)

    return edge
