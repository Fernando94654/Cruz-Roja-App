import uuid
from datetime import date
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.schemas.common import TenDigitPhone, UtcDatetime, non_blank

BloodTypeValue = Literal["A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-", "unknown"]

MAX_ITEMS = 20
MAX_CONTACTS = 5
MAX_ITEM_LENGTH = 120


class EmergencyContactSchema(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    name: Annotated[str, Field(min_length=1, max_length=120), non_blank()]
    relationship: Annotated[str, Field(min_length=1, max_length=60), non_blank()]
    phone: TenDigitPhone


class EmergencyContactOut(EmergencyContactSchema):
    # The contact's account when they are in the owner's family
    user_id: uuid.UUID | None = None


class MedicalProfileIn(BaseModel):
    full_name: Annotated[str, Field(min_length=1, max_length=120), non_blank("el nombre es obligatorio")]
    date_of_birth: date | None = None
    blood_type: BloodTypeValue = "unknown"
    allergies: list[str] = Field(default_factory=list, max_length=MAX_ITEMS)
    conditions: list[str] = Field(default_factory=list, max_length=MAX_ITEMS)
    medications: list[str] = Field(default_factory=list, max_length=MAX_ITEMS)
    contacts: list[EmergencyContactSchema] = Field(default_factory=list, max_length=MAX_CONTACTS)

    @field_validator("date_of_birth")
    @classmethod
    def not_in_future(cls, value: date | None) -> date | None:
        if value and value > date.today():
            raise ValueError("la fecha de nacimiento no puede ser futura")
        return value

    @field_validator("allergies", "conditions", "medications")
    @classmethod
    def clean_list(cls, values: list[str]) -> list[str]:
        # Drops blanks and case-insensitive duplicates
        cleaned: list[str] = []
        seen: set[str] = set()
        for value in values:
            value = value.strip()[:MAX_ITEM_LENGTH]
            if value and value.lower() not in seen:
                seen.add(value.lower())
                cleaned.append(value)
        return cleaned


class MedicalProfileOut(MedicalProfileIn):
    user_id: uuid.UUID
    contacts: list[EmergencyContactOut]
    updated_at: UtcDatetime


class DependentProfileIn(MedicalProfileIn):
    """Profile of someone the user looks after: same fields plus how they are related."""

    relationship: Annotated[str, Field(min_length=1, max_length=60), non_blank("el parentesco es obligatorio")]


class DependentProfileOut(DependentProfileIn):
    id: uuid.UUID
    contacts: list[EmergencyContactOut]
    updated_at: UtcDatetime


class TransferIn(BaseModel):
    """Family member who now has an account and takes over the profile."""

    member_id: uuid.UUID
