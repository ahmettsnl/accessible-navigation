
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.node import Node
from app.models.floor import Floor
from app.models.building import Building
from app.schemas.route import RouteLocation
from app.services.navigation_service import get_location_type


def get_route_locations(
    db: Session,
    node_ids: list[int]
) -> list[RouteLocation]:

    query = (
        select(Node, Floor, Building)
        .outerjoin(Floor, Node.floor_id == Floor.id)
        .outerjoin(Building, Floor.building_id == Building.id)
        .where(Node.id.in_(node_ids))
    )

    rows = db.execute(query).all()

    locations = {}

    for node, floor, building in rows:

        locations[node.id] = RouteLocation(
            node_id=node.id,
            name=node.name,
            node_type=node.node_type,
            location_type=get_location_type(node),
            area_id=node.area_id,
            building_id=building.id if building else None,
            building_name=building.name if building else None,
            floor_id=floor.id if floor else None,
            floor_name=floor.name if floor else None,
            floor_level=floor.level if floor else None,
            latitude=node.latitude,
            longitude=node.longitude,
            x=node.x,
            y=node.y
        )

    return [locations[node_id] for node_id in node_ids]
