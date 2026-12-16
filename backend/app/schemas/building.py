
from pydantic import BaseModel, ConfigDict, Field

class BuildingCreate(BaseModel):
    area_id: int = Field(gt=0)
    name: str = Field(min_length=1, max_length=150)
    description: str | None = Field(default=None, max_length=500)
    is_active: bool = True


class BuildingResponse(BaseModel):
    id: int
    area_id: int
    name: str
    description: str | None
    is_active: bool

    model_config = ConfigDict(from_attributes=True)

class BuildingUpdate(BaseModel):

    name: str | None = Field(
        default=None,
        min_length=1,
        max_length=150
    )

    description: str | None = Field(
        default=None,
        max_length=500
    )

    is_active: bool | None = None

    model_config = ConfigDict(extra="forbid")

