
from sqlalchemy import String, Integer, ForeignKey, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column
from app.db.base import Base
from sqlalchemy import Boolean


class Floor(Base):
    __tablename__ = "floors"

    __table_args__ = (
        UniqueConstraint("building_id", "level"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)

    building_id: Mapped[int] = mapped_column(
        ForeignKey("buildings.id"), nullable=False
    )

    name: Mapped[str] = mapped_column(
        String(100), nullable=False
    )

    level: Mapped[int] = mapped_column(
        Integer, nullable=False
    )

    map_url: Mapped[str | None] = mapped_column(
        String(500), nullable=True
    )

    is_active: Mapped[bool] = mapped_column(
    Boolean,
    default=True,
    server_default="true",
    nullable=False
)
