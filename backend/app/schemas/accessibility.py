
from typing import Literal
from pydantic import BaseModel, Field


MobilityProfile = Literal[
    "standard",
    "wheelchair",
    "crutches",
    "limited_mobility"
]


class AccessibilityPreferences(BaseModel):

    avoid_stairs: bool | None = None

    max_slope: float | None = Field(
        default=None,
        ge=0,
        le=100
    )

    min_width: float | None = Field(
        default=None,
        gt=0
    )

    avoid_rough_surfaces: bool | None = None

    avoid_steep_slopes: bool | None = None
