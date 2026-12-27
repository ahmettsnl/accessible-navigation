"""Metadata for the private navigation profile. No public user relationship."""
import sqlalchemy as sa
from app.models.user import User
from app.models.node import Node

navigation_profiles = sa.Table(
    "navigation_profiles",
    User.__table__.metadata,
    sa.Column("user_id", sa.Integer, sa.ForeignKey(User.__table__.c.id, ondelete="CASCADE"),
              primary_key=True, autoincrement=False),
    sa.Column("phone", sa.String(28), nullable=False),
    sa.Column("address", sa.String(200), nullable=False),
    sa.Column("disability_type", sa.String(80), nullable=False),
    sa.Column("emergency_name", sa.String(100), nullable=False),
    sa.Column("emergency_phone", sa.String(28), nullable=False),
    sa.Column("favorite_node_id", sa.Integer, sa.ForeignKey(Node.__table__.c.id, ondelete="SET NULL")),
    sa.Column("favorite_area_id", sa.Integer),
)
