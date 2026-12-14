
from sqlalchemy import select
from sqlalchemy.orm import Session
from fastapi import HTTPException

from app.models.node import Node
from app.models.area import Area
from app.models.floor import Floor
from app.models.building import Building
from app.schemas.node import NodeCreate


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

    if data.floor_id is not None:

        floor = db.get(Floor, data.floor_id)

        if floor is None:
            raise HTTPException(
                status_code=404,
                detail="Floor not found"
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
