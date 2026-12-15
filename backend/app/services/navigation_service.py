
from app.models.node import Node
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.models.floor import Floor


def get_location_type(node: Node) -> str:

    if node.floor_id is None:
        return "outdoor"

    return "indoor"


def get_connection_type(
    start_node: Node,
    end_node: Node
) -> str:

    start_type = get_location_type(start_node)
    end_type = get_location_type(end_node)

    if start_type == "outdoor" and end_type == "outdoor":
        return "outdoor"

    if start_type != end_type:
        return "indoor_outdoor_transition"

    if start_node.floor_id == end_node.floor_id:
        return "same_floor"

    return "floor_transition"


def validate_connection(
    db: Session,
    start_node: Node,
    end_node: Node,
    edge_type: str
):

    edge_type = edge_type.strip().lower()

    connection_type = get_connection_type(
        start_node,
        end_node
    )

    allowed_types = {
        "outdoor": {
            "walkway", "ramp", "stairs"
        },
        "indoor_outdoor_transition": {
            "entrance"
        },
        "same_floor": {
            "corridor", "door", "walkway",
            "ramp", "stairs"
        },
        "floor_transition": {
            "elevator", "stairs", "ramp"
        }
    }

    if edge_type not in allowed_types[connection_type]:
        raise HTTPException(
            status_code=400,
            detail=(
                f"Edge type '{edge_type}' is not allowed "
                f"for '{connection_type}' connections"
            )
        )

    if connection_type == "floor_transition":

        start_floor = db.get(
            Floor, start_node.floor_id
        )

        end_floor = db.get(
            Floor, end_node.floor_id
        )

        if start_floor is None or end_floor is None:
            raise HTTPException(
                status_code=404,
                detail="Floor not found"
            )

        if start_floor.building_id != end_floor.building_id:
            raise HTTPException(
                status_code=400,
                detail="Direct connections between different buildings are not allowed"
            )

    return connection_type

