"""Reading and saving a medical profile, shared by the user's own profile, their dependents' and their family's."""

import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session, aliased

from app.crypto import decrypt_list, encrypt_list
from app.models import CircleMember, EmergencyContact, MedicalProfile, User
from app.models.medical import BloodType
from app.schemas.common import digits_only
from app.schemas.medical_profile import EmergencyContactOut, MedicalProfileIn


def own_profile(db: Session, user_id: uuid.UUID) -> MedicalProfile | None:
    query = select(MedicalProfile).where(MedicalProfile.owner_id == user_id, MedicalProfile.relationship.is_(None))
    return db.scalar(query)


def family_of(db: Session, user_id: uuid.UUID) -> list[User]:
    """Everyone who shares a circle with the user."""
    mine, theirs = aliased(CircleMember), aliased(CircleMember)
    query = (
        select(User).distinct()
        .join(theirs, theirs.user_id == User.id)
        .join(mine, mine.circle_id == theirs.circle_id)
        .where(mine.user_id == user_id, User.id != user_id)
    )
    return list(db.scalars(query))


def in_family(db: Session, user_id: uuid.UUID, other_id: uuid.UUID) -> bool:
    return any(user.id == other_id for user in family_of(db, user_id))


def contacts_of(db: Session, profile_id: uuid.UUID) -> list[tuple[EmergencyContact, User | None]]:
    query = (
        select(EmergencyContact, User)
        .outerjoin(User, User.id == EmergencyContact.user_id)
        .where(EmergencyContact.profile_id == profile_id)
        .order_by(EmergencyContact.position)
    )
    return [(contact, account) for contact, account in db.execute(query)]


def contact_out(contact: EmergencyContact, account: User | None) -> EmergencyContactOut:
    # A linked contact shows the phone the person keeps up to date in their account
    phone = digits_only(account.phone or "") if account else ""
    return EmergencyContactOut(
        name=contact.name,
        relationship=contact.relationship or "",
        phone=phone if len(phone) == 10 else contact.phone,
        user_id=contact.user_id,
    )


def profile_fields(db: Session, profile: MedicalProfile) -> dict:
    """Decrypted fields every profile response shares."""
    return dict(
        full_name=profile.full_name,
        date_of_birth=profile.date_of_birth,
        blood_type=profile.blood_type.value if profile.blood_type else "unknown",
        allergies=decrypt_list(profile.allergies),
        conditions=decrypt_list(profile.conditions),
        medications=decrypt_list(profile.medications),
        contacts=[contact_out(c, account) for c, account in contacts_of(db, profile.id)],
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

    relink_contacts(db, profile, data)


def relink_contacts(db: Session, profile: MedicalProfile, data: MedicalProfileIn | None = None) -> None:
    """Replaces the contacts (or keeps them when data is None) and links the ones in the owner's family."""
    accounts = {digits_only(u.phone): u.id for u in family_of(db, profile.owner_id) if u.phone}
    if data is None:
        for contact, _ in contacts_of(db, profile.id):
            contact.user_id = accounts.get(contact.phone)
        return

    for contact, _ in contacts_of(db, profile.id):
        db.delete(contact)
    db.add_all(
        EmergencyContact(profile_id=profile.id, position=i, user_id=accounts.get(c.phone), **c.model_dump())
        for i, c in enumerate(data.contacts)
    )
