"""Reading and saving a medical profile, shared by the user's own profile and their dependents'."""

import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.crypto import decrypt_list, encrypt_list
from app.models import EmergencyContact, MedicalProfile
from app.models.medical import BloodType
from app.schemas.medical_profile import EmergencyContactSchema, MedicalProfileIn


def contacts_of(db: Session, profile_id: uuid.UUID) -> list[EmergencyContact]:
    query = select(EmergencyContact).where(EmergencyContact.profile_id == profile_id).order_by(EmergencyContact.position)
    return list(db.scalars(query))


def profile_fields(db: Session, profile: MedicalProfile) -> dict:
    """Decrypted fields every profile response shares."""
    return dict(
        full_name=profile.full_name,
        date_of_birth=profile.date_of_birth,
        blood_type=profile.blood_type.value if profile.blood_type else "unknown",
        allergies=decrypt_list(profile.allergies),
        conditions=decrypt_list(profile.conditions),
        medications=decrypt_list(profile.medications),
        contacts=[EmergencyContactSchema.model_validate(c) for c in contacts_of(db, profile.id)],
        updated_at=profile.updated_at,
    )


def apply_profile(db: Session, profile: MedicalProfile, data: MedicalProfileIn) -> None:
    """Writes the profile and replaces its contacts, keeping their order."""
    profile.full_name = data.full_name
    profile.date_of_birth = data.date_of_birth
    profile.blood_type = None if data.blood_type == "unknown" else BloodType(data.blood_type)
    profile.allergies = encrypt_list(data.allergies)
    profile.conditions = encrypt_list(data.conditions)
    profile.medications = encrypt_list(data.medications)
    profile.updated_at = func.now()
    db.flush()  # a new profile needs its id before its contacts point to it

    for contact in contacts_of(db, profile.id):
        db.delete(contact)
    db.add_all(
        EmergencyContact(profile_id=profile.id, position=i, **c.model_dump())
        for i, c in enumerate(data.contacts)
    )
