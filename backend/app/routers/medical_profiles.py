import uuid

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import get_current_user
from app.deps import get_db
from app.models import MedicalProfile, User
from app.schemas.medical_profile import MedicalProfileIn, MedicalProfileOut
from app.services.medical import apply_profile, profile_fields

# Solo el usuario que inició sesión ve y cambia su propio perfil
router = APIRouter(prefix="/me", tags=["Medical profile"])


def own_profile(db: Session, user_id: uuid.UUID) -> MedicalProfile | None:
    query = select(MedicalProfile).where(MedicalProfile.owner_id == user_id, MedicalProfile.relationship.is_(None))
    return db.scalar(query)


# GET: regresa el perfil médico del usuario que inició sesión
@router.get("/medical-profile", response_model=MedicalProfileOut)
def read_profile(me: User = Depends(get_current_user), db: Session = Depends(get_db)) -> MedicalProfileOut:
    profile = own_profile(db, me.id)
    if profile is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, detail="El usuario aún no tiene perfil médico")
    return MedicalProfileOut(user_id=me.id, **profile_fields(db, profile))


# PUT: guarda el perfil médico del usuario que inició sesión
@router.put("/medical-profile", response_model=MedicalProfileOut)
def save_profile(
    data: MedicalProfileIn, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> MedicalProfileOut:
    profile = own_profile(db, me.id)
    if profile is None:
        profile = MedicalProfile(owner_id=me.id)
        db.add(profile)
    apply_profile(db, profile, data)
    db.commit()
    db.refresh(profile)
    return MedicalProfileOut(user_id=me.id, **profile_fields(db, profile))
