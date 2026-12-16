
from datetime import datetime
from pydantic import BaseModel, ConfigDict, Field


class AreaCreate(BaseModel):
    name: str = Field(min_length=1, max_length=150)
    area_type: str = Field(min_length=1, max_length=50)
    description: str | None = Field(
        default=None, max_length=500
    )


class AreaUpdate(BaseModel):
    name: str | None = Field(
        default=None, min_length=1, max_length=150
    )
    area_type: str | None = Field(
        default=None, min_length=1, max_length=50
    )
    description: str | None = Field(
        default=None, max_length=500
    )
    is_active: bool | None = None


class AreaResponse(BaseModel):
    id: int
    name: str
    area_type: str
    description: str | None
    is_active: bool
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AreaUpdate(BaseModel):

    name: str | None = Field(
        default=None,
        min_length=1,
        max_length=150
    )

    area_type: str | None = Field(
        default=None,
        min_length=1,
        max_length=50
    )

    description: str | None = Field(
        default=None,
        max_length=500
    )

    is_active: bool | None = None

    model_config = ConfigDict(extra="forbid")
