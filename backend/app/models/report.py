
from datetime import datetime

from sqlalchemy import (
    String,
    Integer,
    Float,
    Text,
    DateTime,
    ForeignKey,
    CheckConstraint,
    JSON,
    func
)

from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Report(Base):

    __tablename__ = "reports"

    __table_args__ = (
        CheckConstraint(
            "status IN ('pending', 'approved', "
            "'rejected', 'resolved')",
            name="ck_report_status"
        ),
        CheckConstraint(
            "report_type IN ("
            "'road_construction', "
            "'blocked_road', "
            "'broken_elevator', "
            "'blocked_ramp', "
            "'road_damage', "
            "'temporary_obstacle', "
            "'new_accessible_route', "
            "'incorrect_map_data', "
            "'road_reopened')",
            name="ck_report_type"
        ),
        CheckConstraint(
            "latitude BETWEEN -90 AND 90",
            name="ck_report_latitude"
        ),
        CheckConstraint(
            "longitude BETWEEN -180 AND 180",
            name="ck_report_longitude"
        ),
        CheckConstraint(
            "(latitude IS NULL) = (longitude IS NULL)",
            name="ck_report_coordinate_pair"
        ),
        CheckConstraint(
            "edge_id IS NOT NULL OR latitude IS NOT NULL",
            name="ck_report_location_required"
        ),
    )

    id: Mapped[int] = mapped_column(
        Integer,
        primary_key=True
    )

    user_id: Mapped[int] = mapped_column(
        ForeignKey("users.id"),
        nullable=False,
        index=True
    )

    area_id: Mapped[int] = mapped_column(
        ForeignKey("areas.id"),
        nullable=False,
        index=True
    )

    edge_id: Mapped[int | None] = mapped_column(
        ForeignKey("navigation_edges.id"),
        nullable=True,
        index=True
    )

    report_type: Mapped[str] = mapped_column(
        String(50),
        nullable=False
    )

    description: Mapped[str] = mapped_column(
        Text,
        nullable=False
    )

    latitude: Mapped[float | None] = mapped_column(
        Float,
        nullable=True
    )

    longitude: Mapped[float | None] = mapped_column(
        Float,
        nullable=True
    )

    photo_url: Mapped[str | None] = mapped_column(
        String(500),
        nullable=True
    )

    status: Mapped[str] = mapped_column(
        String(20),
        default="pending",
        server_default="pending",
        nullable=False,
        index=True
    )

    reviewed_by: Mapped[int | None] = mapped_column(
        ForeignKey("users.id"),
        nullable=True
    )

    review_note: Mapped[str | None] = mapped_column(
        Text,
        nullable=True
    )

    reviewed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True
    )

    expires_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True
    )

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=False
    )

    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        server_default=func.now(),
        onupdate=func.now(),
        nullable=False
    )

    routing_impact: Mapped[dict | None] = mapped_column(
        JSON(none_as_null=True),
        nullable=True
    )
