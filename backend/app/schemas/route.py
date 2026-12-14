
from typing import Literal
from pydantic import BaseModel, Field


class RouteRequest(BaseModel):
    start_node_id: int = Field(gt=0)
    end_node_id: int = Field(gt=0)

    profile: Literal[
        "standard",
        "wheelchair"
    ] = "standard"


class RouteStep(BaseModel):
    edge_id: int
    start_node_id: int
    end_node_id: int
    distance: float
    edge_type: str
    wheelchair_accessible: bool | None


class RouteResponse(BaseModel):
    start_node_id: int
    end_node_id: int
    profile: str
    total_distance: float
    node_ids: list[int]
    steps: list[RouteStep]
