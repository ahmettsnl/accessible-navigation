
from pydantic import BaseModel, Field

from app.schemas.accessibility import (
    MobilityProfile,
    AccessibilityPreferences
)

from app.schemas.nearest_node import NearestNodeResponse
from app.schemas.route import RouteResponse


class GPSRouteRequest(BaseModel):

    area_id: int = Field(gt=0)

    start_latitude: float = Field(ge=-90, le=90)
    start_longitude: float = Field(ge=-180, le=180)

    end_latitude: float = Field(ge=-90, le=90)
    end_longitude: float = Field(ge=-180, le=180)

    profile: MobilityProfile = "standard"

    preferences: AccessibilityPreferences | None = None

    max_distance: float = Field(
        default=100,
        gt=0,
        le=1000
    )


class GPSRouteResponse(BaseModel):

    start_node: NearestNodeResponse
    end_node: NearestNodeResponse

    route: RouteResponse
