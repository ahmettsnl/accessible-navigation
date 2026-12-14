
from pydantic import BaseModel, ConfigDict, Field


class FloorCreate(BaseModel):
    building_id: int = Field(gt=0)
    name: str = Field(min_length=1, max_length=100)
    level: int
    map_url: str | None = Field(default=None, max_length=500)


class FloorResponse(BaseModel):
    id: int
    building_id: int
    name: str
    level: int
    map_url: str | None

    model_config = ConfigDict(from_attributes=True)
