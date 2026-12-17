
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

    connection_type: str

class RouteLocation(BaseModel):
    node_id: int
    name: str
    node_type: str
    location_type: str
    area_id: int
    building_id: int | None = None
    building_name: str | None = None
    floor_id: int | None = None
    floor_name: str | None = None
    floor_level: int | None = None
    latitude: float | None = None
    longitude: float | None = None
    x: float | None = None
    y: float | None = None  

class RouteWarning(BaseModel):

    report_id: int
    edge_id: int
    report_type: str
    message: str
    cost_multiplier: float

class RouteResponse(BaseModel):

    start_node_id: int

    end_node_id: int

    profile: MobilityProfile

    preferences: AccessibilityPreferences

    total_distance: float

    total_cost: float

    node_ids: list[int]

    steps: list[RouteStep]

    locations: list[RouteLocation]

    warnings: list[RouteWarning] = Field(
    default_factory=list
)
