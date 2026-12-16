
from sqlalchemy.orm import Session

from app.models.area import Area
from app.models.building import Building
from app.models.floor import Floor
from app.models.node import Node


def is_building_available(
    db: Session,
    building: Building
) -> bool:

    if not building.is_active:
        return False

    area = db.get(Area, building.area_id)

    return area is not None and area.is_active


def is_floor_available(
    db: Session,
    floor: Floor
) -> bool:

    if not floor.is_active:
        return False

    building = db.get(
        Building,
        floor.building_id
    )

    if building is None:
        return False

    return is_building_available(db, building)


def is_node_available(
    db: Session,
    node: Node
) -> bool:

    if not node.is_active:
        return False

    area = db.get(Area, node.area_id)

    if area is None or not area.is_active:
        return False

    if node.floor_id is None:
        return True

    floor = db.get(Floor, node.floor_id)

    if floor is None:
        return False

    building = db.get(
        Building,
        floor.building_id
    )

    if building is None:
        return False

    if building.area_id != node.area_id:
        return False

    return is_floor_available(db, floor)
