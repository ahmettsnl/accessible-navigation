
from pydantic import BaseModel, ConfigDict, Field, model_validator


class NodeCreate(BaseModel):
    area_id: int = Field(gt=0)
    floor_id: int | None = Field(default=None, gt=0)

    name: str = Field(min_length=1, max_length=150)
    node_type: str = Field(min_length=1, max_length=50)

    latitude: float | None = Field(
        default=None, ge=-90, le=90
    )

    longitude: float | None = Field(
        default=None, ge=-180, le=180
    )

    x: float | None = None
    y: float | None = None

    is_active: bool = True

    @model_validator(mode="after")
    def validate_coordinates(self):
        if (self.latitude is None) != (self.longitude is None):
            raise ValueError(
                "Latitude and longitude must be provided together"
            )

        if (self.x is None) != (self.y is None):
            raise ValueError(
                "X and Y must be provided together"
            )

        if self.floor_id is None:
            if self.latitude is None:
                raise ValueError(
                    "Outdoor nodes require latitude and longitude"
                )

            if self.x is not None:
                raise ValueError(
                    "Indoor coordinates require a floor"
                )
        else:
            if self.x is None:
                raise ValueError(
                    "Indoor nodes require X and Y coordinates"
                )

        return self

class NodeResponse(BaseModel):
    id: int
    area_id: int
    floor_id: int | None
    name: str
    node_type: str
    latitude: float | None
    longitude: float | None
    x: float | None
    y: float | None
    is_active: bool

    model_config = ConfigDict(from_attributes=True)

class NodeUpdate(BaseModel):

    name: str | None = Field(
        default=None,
        min_length=1,
        max_length=150
    )

    node_type: str | None = Field(
        default=None,
        min_length=1,
        max_length=50
    )

    latitude: float | None = Field(
        default=None,
        ge=-90,
        le=90
    )

    longitude: float | None = Field(
        default=None,
        ge=-180,
        le=180
    )

    x: float | None = None

    y: float | None = None

    is_active: bool | None = None

    model_config = ConfigDict(extra="forbid")
