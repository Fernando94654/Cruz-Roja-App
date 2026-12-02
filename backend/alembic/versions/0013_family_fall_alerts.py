"""family fall alerts

Revision ID: 0013
Revises: 0012
"""
from alembic import op
import sqlalchemy as sa


revision = "0013"
down_revision = "0012"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "fall_alerts",
        sa.Column("id", sa.Uuid(), server_default=sa.text("gen_random_uuid()"), primary_key=True),
        sa.Column("sender_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("detected_at_ms", sa.BigInteger(), nullable=False),
        sa.Column("resolution", sa.String(14), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.UniqueConstraint("sender_id", "detected_at_ms"),
        sa.CheckConstraint("resolution IN ('confirmed', 'unresponsive')", name="resolution"),
    )
    op.create_table(
        "fall_alert_recipients",
        sa.Column("alert_id", sa.Uuid(), sa.ForeignKey("fall_alerts.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
    )
    op.create_index(op.f("ix_fall_alert_recipients_user_id"), "fall_alert_recipients", ["user_id"])
    op.execute("ALTER TABLE public.fall_alerts ENABLE ROW LEVEL SECURITY")
    op.execute("ALTER TABLE public.fall_alert_recipients ENABLE ROW LEVEL SECURITY")


def downgrade():
    op.drop_table("fall_alert_recipients")
    op.drop_table("fall_alerts")
