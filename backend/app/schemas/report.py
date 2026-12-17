
from datetime import datetime
from typing import Literal
from app.schemas.accessibility import MobilityProfile

from pydantic import (
    BaseModel,
    Field,
    ConfigDict,
    model_validator
)


ReportType = Literal[
    "road_construction",
    "blocked_road",
    "broken_elevator",
    "blocked_ramp",
    "road_damage",
    "temporary_obstacle",
    "new_accessible_route",
    "incorrect_map_data",
    "road_reopened"
]


ReportStatus = Literal[
    "pending",
    "approved",
    "rejected",
    "resolved"
]


class ReportCreate(BaseModel):

    model_config = ConfigDict(
        extra="forbid",
        str_strip_whitespace=True
    )

    area_id: int = Field(gt=0)

    edge_id: int | None = Field(
        default=None,
        gt=0
    )

    report_type: ReportType

    description: str = Field(
        min_length=10,
        max_length=1000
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

    photo_url: str | None = Field(
        default=None,
        max_length=500
    )

    @model_validator(mode="after")
    def validate_location(self):

        if (
            (self.latitude is None)
            != (self.longitude is None)
        ):
            raise ValueError(
                "Latitude and longitude must be provided together"
            )

        if (
            self.edge_id is None
            and self.latitude is None
        ):
            raise ValueError(
                "Edge ID or coordinates are required"
            )

        return self


class RoutingImpact(BaseModel):

    model_config = ConfigDict(extra="forbid")

    impact_type: Literal[
        "full_block",
        "profile_block",
        "cost_penalty"
    ] = "full_block"

    affected_profiles: list[MobilityProfile] = Field(
        default_factory=list,
        max_length=4
    )

    cost_multiplier: float | None = Field(
        default=None,
        gt=1,
        le=10,
        allow_inf_nan=False
    )

    @model_validator(mode="after")
    def validate_impact(self):

        if len(set(self.affected_profiles)) != len(
            self.affected_profiles
        ):
            raise ValueError("Duplicate mobility profiles")

        if self.impact_type == "full_block":

            if self.affected_profiles or self.cost_multiplier is not None:
                raise ValueError(
                    "Full block cannot have profiles or multiplier"
                )

        elif self.impact_type == "profile_block":

            if not self.affected_profiles:
                raise ValueError(
                    "Affected profiles are required"
                )

            if self.cost_multiplier is not None:
                raise ValueError(
                    "Profile block cannot have a multiplier"
                )

        elif self.impact_type == "cost_penalty":

            if not self.affected_profiles:
                raise ValueError(
                    "Affected profiles are required"
                )

            if self.cost_multiplier is None:
                raise ValueError(
                    "Cost multiplier is required"
                )

        return self

class ReportReview(BaseModel):
    routing_impact: RoutingImpact | None = None
    model_config = ConfigDict(
        extra="forbid",
        str_strip_whitespace=True
    )

    status: Literal[
        "approved",
        "rejected",
        "resolved"
    ]

    review_note: str | None = Field(
        default=None,
        max_length=1000
    )

    edge_id: int | None = Field(
        default=None,
        gt=0
    )

    expires_at: datetime | None = None


class ReportResponse(BaseModel):
    routing_impact: RoutingImpact | None = None
    model_config = ConfigDict(
        from_attributes=True
    )

    id: int
    user_id: int
    area_id: int
    edge_id: int | None

    report_type: ReportType
    description: str

    latitude: float | None
    longitude: float | None
    photo_url: str | None

    status: ReportStatus

    reviewed_by: int | None
    review_note: str | None
    reviewed_at: datetime | None
    expires_at: datetime | None

    created_at: datetime
    updated_at: datetime


class EdgeSuggestion(BaseModel):

    edge_id: int

    start_node_id: int
    end_node_id: int

    start_node_name: str
    end_node_name: str

    edge_type: str

    distance_to_report: float

    wheelchair_accessible: bool | None


class PublicReportResponse(BaseModel):
    routing_impact: RoutingImpact | None = None
    model_config = ConfigDict(
        from_attributes=True
    )

    id: int
    area_id: int
    edge_id: int

    report_type: ReportType
    status: ReportStatus

    reviewed_at: datetime
    expires_at: datetime | None
