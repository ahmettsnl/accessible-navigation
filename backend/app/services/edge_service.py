
from sqlalchemy import select, or_, and_
from sqlalchemy.orm import Session
from fastapi import HTTPException
from pydantic import ValidationError

from app.models.edge import Edge
from app.models.node import Node
from app.schemas.edge import EdgeCreate, EdgeUpdate
from app.services.navigation_service import validate_connection
from app.services.integrity_service import is_node_available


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

    if not is_node_available(db, start_node) or not is_node_available(db, end_node):
        raise HTTPException(
            status_code=400,
            detail="Connected node is unavailable"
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


def update_edge(
    db: Session,
    edge_id: int,
    data: EdgeUpdate
):

    edge = db.get(Edge, edge_id)

    if edge is None:
        raise HTTPException(
            status_code=404,
            detail="Edge not found"
        )

    update_data = data.model_dump(
        exclude_unset=True
    )

    current_data = {
        "start_node_id": edge.start_node_id,
        "end_node_id": edge.end_node_id,
        "distance": edge.distance,
        "edge_type": edge.edge_type,
        "slope": edge.slope,
        "width": edge.width,
        "surface_type": edge.surface_type,
        "wheelchair_accessible": edge.wheelchair_accessible,
        "is_bidirectional": edge.is_bidirectional,
        "is_active": edge.is_active
    }

    current_data.update(update_data)

    try:
        validated_data = EdgeCreate(**current_data)

    except ValidationError:
        raise HTTPException(
            status_code=422,
            detail="Invalid edge data"
        )

    start_node = db.get(Node, edge.start_node_id)
    end_node = db.get(Node, edge.end_node_id)

    if start_node is None or end_node is None:
        raise HTTPException(
            status_code=404,
            detail="Connected node not found"
        )

    if validated_data.is_active:

        if not is_node_available(db, start_node) or not is_node_available(db, end_node):
            raise HTTPException(
                status_code=400,
                detail="Connected node is unavailable"
            )

    validate_connection(
        db,
        start_node,
        end_node,
        validated_data.edge_type
    )

    duplicate = db.scalar(
        select(Edge).where(
            Edge.id != edge.id,
            Edge.edge_type == validated_data.edge_type,
            (
                (
                    (Edge.start_node_id == edge.start_node_id)
                    & (Edge.end_node_id == edge.end_node_id)
                )
                |
                (
                    (Edge.start_node_id == edge.end_node_id)
                    & (Edge.end_node_id == edge.start_node_id)
                    & (
                        (Edge.is_bidirectional == True)
                        | validated_data.is_bidirectional
                    )
                )
            )
        )
    )

    if duplicate is not None:
        raise HTTPException(
            status_code=409,
            detail="Duplicate edge"
        )

    for field in update_data:
        setattr(
            edge,
            field,
            getattr(validated_data, field)
        )

    db.commit()
    db.refresh(edge)

    return edge


def deactivate_edge(
    db: Session,
    edge_id: int
):

    edge = db.get(Edge, edge_id)

    if edge is None:
        raise HTTPException(
            status_code=404,
            detail="Edge not found"
        )

    edge.is_active = False

    db.commit()
    db.refresh(edge)

    return edge
