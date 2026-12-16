
from pydantic import BaseModel, ConfigDict, Field, model_validator


class EdgeCreate(BaseModel):
    start_node_id: int = Field(gt=0)
    end_node_id: int = Field(gt=0)

    distance: float = Field(gt=0)

    edge_type: str = Field(
        min_length=1, max_length=50
    )

    slope: float | None = Field(
        default=None, ge=0
    )

    width: float | None = Field(
        default=None, gt=0
    )

    surface_type: str | None = Field(
        default=None, max_length=50
    )

    wheelchair_accessible: bool | None = None

    is_bidirectional: bool = True
    is_active: bool = True

    @model_validator(mode="after")
    def validate_edge(self):
        if self.start_node_id == self.end_node_id:
            raise ValueError(
                "Start and end nodes must be different"
            )

        self.edge_type = self.edge_type.strip().lower()

        if not self.edge_type:
            raise ValueError("Edge type cannot be empty")

        if (
            self.edge_type == "stairs"
            and self.wheelchair_accessible is True
        ):
            raise ValueError(
                "Stairs cannot be wheelchair accessible"
            )

        return self


class EdgeResponse(BaseModel):
    id: int
    start_node_id: int
    end_node_id: int
    distance: float
    edge_type: str
    slope: float | None
    width: float | None
    surface_type: str | None
    wheelchair_accessible: bool | None
    is_bidirectional: bool
    is_active: bool

    model_config = ConfigDict(from_attributes=True)


class EdgeUpdate(BaseModel):

    distance: float | None = Field(
        default=None,
        gt=0
    )

    edge_type: str | None = Field(
        default=None,
        min_length=1,
        max_length=50
    )

    slope: float | None = Field(
        default=None,
        ge=0
    )

    width: float | None = Field(
        default=None,
        gt=0
    )

    surface_type: str | None = Field(
        default=None,
        max_length=50
    )

    wheelchair_accessible: bool | None = None

    is_bidirectional: bool | None = None

    is_active: bool | None = None

    model_config = ConfigDict(extra="forbid")
