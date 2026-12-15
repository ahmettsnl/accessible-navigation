
from pydantic import BaseModel, Field

from app.schemas.accessibility import (
    MobilityProfile,
    AccessibilityPreferences
)


class RouteRequest(BaseModel):

    start_node_id: int = Field(gt=0)

    end_node_id: int = Field(gt=0)

    profile: MobilityProfile = "standard"

    preferences: AccessibilityPreferences | None = None


class RouteStep(BaseModel):

    edge_id: int

    start_node_id: int

    end_node_id: int

    distance: float

    cost: float

    edge_type: str

    wheelchair_accessible: bool | None


class RouteResponse(BaseModel):

    start_node_id: int

    end_node_id: int

    profile: MobilityProfile

    preferences: AccessibilityPreferences

    total_distance: float

    total_cost: float

    node_ids: list[int]

    steps: list[RouteStep]
