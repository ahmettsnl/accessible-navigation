"""Add optional personal navigation details without changing existing users."""
from alembic import op
import sqlalchemy as sa

revision = "36ef102bd67c"
down_revision = "b5e70e8ac811"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "navigation_profiles",
        sa.Column("user_id", sa.Integer, sa.ForeignKey("users.id", ondelete="CASCADE"),
                  primary_key=True, autoincrement=False),
        sa.Column("phone", sa.String(28), nullable=False),
        sa.Column("address", sa.String(200), nullable=False),
        sa.Column("disability_type", sa.String(80), nullable=False),
        sa.Column("emergency_name", sa.String(100), nullable=False),
        sa.Column("emergency_phone", sa.String(28), nullable=False),
        sa.Column("favorite_node_id", sa.Integer,
                  sa.ForeignKey("navigation_nodes.id", ondelete="SET NULL")),
        sa.Column("favorite_area_id", sa.Integer),
    )


def downgrade():
    op.drop_table("navigation_profiles")
