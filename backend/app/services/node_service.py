
from sqlalchemy import select
from sqlalchemy.orm import Session
from fastapi import HTTPException

from app.models.node import Node
from app.models.area import Area
from app.models.floor import Floor
from app.models.building import Building
from app.schemas.node import NodeCreate
from pydantic import ValidationError
from app.schemas.node import NodeUpdate, NodeCreate
from app.services.integrity_service import is_floor_available


def get_nodes(
    db: Session,
    area_id: int | None = None,
    floor_id: int | None = None
):
    query = select(Node)

    if area_id is not None:
        query = query.where(Node.area_id == area_id)

    if floor_id is not None:
        query = query.where(Node.floor_id == floor_id)

    return db.scalars(query.order_by(Node.id)).all()


def get_node(db: Session, node_id: int):
    return db.get(Node, node_id)


def create_node(db: Session, data: NodeCreate):

    area = db.get(Area, data.area_id)

    if area is None:
        raise HTTPException(
            status_code=404,
            detail="Area not found"
        )

    if not area.is_active:
        raise HTTPException(
            status_code=400,
            detail="Parent area is inactive"
        )

    if data.floor_id is not None:

        floor = db.get(Floor, data.floor_id)

        if floor is None:
            raise HTTPException(
                status_code=404,
                detail="Floor not found"
            )

        if not is_floor_available(db, floor):
            raise HTTPException(
                status_code=400,
                detail="Parent floor is unavailable"
            )

        building = db.get(Building, floor.building_id)

        if building is None or building.area_id != data.area_id:
            raise HTTPException(
                status_code=400,
                detail="Floor does not belong to this area"
            )

    node = Node(**data.model_dump())

    db.add(node)
    db.commit()
    db.refresh(node)

    return node


def update_node(
    db: Session,
    node_id: int,
    data: NodeUpdate
):

    node = db.get(Node, node_id)

    if node is None:
        raise HTTPException(
            status_code=404,
            detail="Node not found"
        )

    update_data = data.model_dump(
        exclude_unset=True
    )

    current_data = {
        "area_id": node.area_id,
        "floor_id": node.floor_id,
        "name": node.name,
        "node_type": node.node_type,
        "latitude": node.latitude,
        "longitude": node.longitude,
        "x": node.x,
        "y": node.y,
        "is_active": node.is_active
    }

    current_data.update(update_data)

    try:
        validated_data = NodeCreate(**current_data)

    except ValidationError:
        raise HTTPException(
            status_code=422,
            detail="Invalid node data or coordinates"
        )

    if validated_data.is_active:

        area = db.get(Area, node.area_id)

        if area is None or not area.is_active:
            raise HTTPException(
                status_code=400,
                detail="Parent area is inactive"
            )

        if node.floor_id is not None:

            floor = db.get(Floor, node.floor_id)

            if floor is None or not floor.is_active:
                raise HTTPException(
                    status_code=400,
                    detail="Parent floor is inactive"
                )

            building = db.get(
                Building,
                floor.building_id
            )

            if building is None or not building.is_active:
                raise HTTPException(
                    status_code=400,
                    detail="Parent building is inactive"
                )

    for field in update_data:
        setattr(
            node,
            field,
            getattr(validated_data, field)
        )

    db.commit()
    db.refresh(node)

    return node


def deactivate_node(
    db: Session,
    node_id: int
):

    node = db.get(Node, node_id)

    if node is None:
        raise HTTPException(
            status_code=404,
            detail="Node not found"
        )

    node.is_active = False

    db.commit()
    db.refresh(node)

    return node
