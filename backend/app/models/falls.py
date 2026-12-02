import uuid
from datetime import datetime

from sqlalchemy import BigInteger, CheckConstraint, DateTime, ForeignKey, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.db import Base
from app.models.common import timestamp_now, uuid_pk


class FallAlert(Base):
    __tablename__ = "fall_alerts"
    __table_args__ = (
        UniqueConstraint("sender_id", "detected_at_ms"),
        CheckConstraint("resolution IN ('confirmed', 'unresponsive')", name="resolution"),
    )

    id: Mapped[uuid.UUID] = uuid_pk()
    sender_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    detected_at_ms: Mapped[int] = mapped_column(BigInteger)
    resolution: Mapped[str] = mapped_column(String(14))
    created_at: Mapped[datetime] = timestamp_now()


class FallAlertRecipient(Base):
    __tablename__ = "fall_alert_recipients"

    alert_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("fall_alerts.id", ondelete="CASCADE"), primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), primary_key=True, index=True)
