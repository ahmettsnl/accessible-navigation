
from pydantic import BaseModel, Field

from app.schemas.accessibility import MobilityProfile


class NearestNodeRequest(BaseModel):

    area_id: int = Field(gt=0)

    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)

    profile: MobilityProfile = "standard"

    max_distance: float = Field(
        default=100,
        gt=0,
        le=1000
    )


class NearestNodeResponse(BaseModel):

    node_id: int
    area_id: int
    name: str

    latitude: float
    longitude: float

    distance: float
    profile: MobilityProfile
