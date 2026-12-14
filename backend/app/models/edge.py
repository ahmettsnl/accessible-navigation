
from sqlalchemy import (
    String, Float, ForeignKey, Boolean, CheckConstraint
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Edge(Base):
    __tablename__ = "navigation_edges"

    __table_args__ = (
        CheckConstraint("distance > 0"),
        CheckConstraint("start_node_id != end_node_id"),
        CheckConstraint("width > 0"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)

    start_node_id: Mapped[int] = mapped_column(
        ForeignKey("navigation_nodes.id"), nullable=False
    )

    end_node_id: Mapped[int] = mapped_column(
        ForeignKey("navigation_nodes.id"), nullable=False
    )

    distance: Mapped[float] = mapped_column(
        Float, nullable=False
    )

    edge_type: Mapped[str] = mapped_column(
        String(50), nullable=False
    )

    slope: Mapped[float | None] = mapped_column(
        Float, nullable=True
    )

    width: Mapped[float | None] = mapped_column(
        Float, nullable=True
    )

    surface_type: Mapped[str | None] = mapped_column(
        String(50), nullable=True
    )

    wheelchair_accessible: Mapped[bool | None] = mapped_column(
        Boolean, nullable=True
    )

    is_bidirectional: Mapped[bool] = mapped_column(
        Boolean, default=True
    )

    is_active: Mapped[bool] = mapped_column(
        Boolean, default=True
    )
