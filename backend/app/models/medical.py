import enum
import uuid
from datetime import date, datetime

from sqlalchemy import Date, DateTime, Enum, ForeignKey, Index, LargeBinary, String, func, text
from sqlalchemy.orm import Mapped, mapped_column

from app.db import Base
from app.models.common import timestamp_now, uuid_pk


class BloodType(enum.Enum):
    a_pos = "A+"
    a_neg = "A-"
    b_pos = "B+"
    b_neg = "B-"
    ab_pos = "AB+"
    ab_neg = "AB-"
    o_pos = "O+"
    o_neg = "O-"


class MedicalProfile(Base):
    """A user's own medical profile (relationship is null) or one of someone they look after.

    Dependents are people who don't use the app (a parent, a child); only the owner sees and edits them.
    Someone with an account keeps a single own profile and shares it with their family instead.
    """

    __tablename__ = "medical_profiles"
    __table_args__ = (
        # One own profile per user; dependents are capped in the router
        Index("uq_medical_profiles_own", "owner_id", unique=True, postgresql_where=text("relationship IS NULL")),
    )

    id: Mapped[uuid.UUID] = uuid_pk()
    owner_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    # How the owner relates to this person ("Mamá", "Hijo"); null for the owner's own profile
    relationship: Mapped[str | None] = mapped_column(String(60))
    full_name: Mapped[str] = mapped_column(String(120), server_default="")
    date_of_birth: Mapped[date | None] = mapped_column(Date)
    # Null means unknown
    blood_type: Mapped[BloodType | None] = mapped_column(
        Enum(BloodType, name="blood_type", values_callable=lambda e: [m.value for m in e])
    )
    # Encrypted JSON lists (app.crypto.encrypt_list)
    allergies: Mapped[bytes | None] = mapped_column(LargeBinary)
    conditions: Mapped[bytes | None] = mapped_column(LargeBinary)
    medications: Mapped[bytes | None] = mapped_column(LargeBinary)
    created_at: Mapped[datetime] = timestamp_now()
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now())


class EmergencyContact(Base):
    __tablename__ = "emergency_contacts"

    id: Mapped[uuid.UUID] = uuid_pk()
    profile_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("medical_profiles.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(120))
    relationship: Mapped[str | None] = mapped_column(String(60))
    phone: Mapped[str] = mapped_column(String(20))
    # Set when the phone belongs to someone in the owner's family; their account phone wins
    user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    position: Mapped[int] = mapped_column(default=0, server_default="0")
