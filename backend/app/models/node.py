
from sqlalchemy import String, Integer, Float, ForeignKey, Boolean
from sqlalchemy.orm import Mapped, mapped_column
from sqlalchemy import BigInteger, UniqueConstraint

from app.db.base import Base


class Node(Base):
    __tablename__ = "navigation_nodes"
    __table_args__ = (
        UniqueConstraint(
            "area_id",
            "osm_node_id",
            name="uq_area_osm_node"
        ),
    )

    id: Mapped[int] = mapped_column(primary_key=True)

    area_id: Mapped[int] = mapped_column(
        ForeignKey("areas.id"), nullable=False
    )

    floor_id: Mapped[int | None] = mapped_column(
        ForeignKey("floors.id"), nullable=True
    )

    name: Mapped[str] = mapped_column(
        String(150), nullable=False
    )

    node_type: Mapped[str] = mapped_column(
        String(50), nullable=False
    )

    latitude: Mapped[float | None] = mapped_column(
        Float, nullable=True
    )

    longitude: Mapped[float | None] = mapped_column(
        Float, nullable=True
    )

    x: Mapped[float | None] = mapped_column(
        Float, nullable=True
    )

    y: Mapped[float | None] = mapped_column(
        Float, nullable=True
    )

    is_active: Mapped[bool] = mapped_column(
        Boolean, default=True, nullable=False
    )

    osm_node_id: Mapped[int | None] = mapped_column(
        BigInteger,
        nullable=True
    )

    source: Mapped[str] = mapped_column(
        String(30),
        default="manual",
        server_default="manual",
        nullable=False
    )
