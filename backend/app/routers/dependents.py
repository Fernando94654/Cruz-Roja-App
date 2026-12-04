"""Perfiles médicos de los familiares del usuario que inició sesión (máximo 10)."""

import uuid

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.auth import get_current_user
from app.deps import get_db
from app.models import MedicalProfile, User
from app.schemas.medical_profile import DependentProfileIn, DependentProfileOut, TransferIn
from app.services.medical import apply_profile, in_family, own_profile, profile_fields, relink_contacts

router = APIRouter(prefix="/me", tags=["Dependent profiles"])

MAX_DEPENDENTS = 10


def to_out(db: Session, dependent: MedicalProfile) -> DependentProfileOut:
    return DependentProfileOut(id=dependent.id, relationship=dependent.relationship, **profile_fields(db, dependent))


def dependents_of(user_id: uuid.UUID):
    return select(MedicalProfile).where(MedicalProfile.owner_id == user_id, MedicalProfile.relationship.is_not(None))


def get_dependent(db: Session, user_id: uuid.UUID, dependent_id: uuid.UUID) -> MedicalProfile:
    dependent = db.scalar(dependents_of(user_id).where(MedicalProfile.id == dependent_id))
    if dependent is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, detail="Familiar no encontrado")
    return dependent


# GET: regresa la lista de familiares del usuario
@router.get("/dependents", response_model=list[DependentProfileOut])
def list_dependents(me: User = Depends(get_current_user), db: Session = Depends(get_db)) -> list[DependentProfileOut]:
    user_id = me.id
    query = dependents_of(user_id).order_by(MedicalProfile.created_at, MedicalProfile.id)
    return [to_out(db, d) for d in db.scalars(query)]


@router.post("/dependents", response_model=DependentProfileOut, status_code=status.HTTP_201_CREATED)
def create_dependent(
    data: DependentProfileIn, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> DependentProfileOut:
    user_id = me.id
    count = db.scalar(select(func.count()).select_from(dependents_of(user_id).subquery()))
    if count >= MAX_DEPENDENTS:
        raise HTTPException(status.HTTP_409_CONFLICT, detail=f"Puedes registrar hasta {MAX_DEPENDENTS} familiares")

    dependent = MedicalProfile(owner_id=user_id, relationship=data.relationship)
    db.add(dependent)
    apply_profile(db, dependent, data)
    db.commit()
    db.refresh(dependent)
    return to_out(db, dependent)


@router.get("/dependents/{dependent_id}", response_model=DependentProfileOut)
def read_dependent(
    dependent_id: uuid.UUID, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> DependentProfileOut:
    return to_out(db, get_dependent(db, me.id, dependent_id))


@router.put("/dependents/{dependent_id}", response_model=DependentProfileOut)
def update_dependent(
    dependent_id: uuid.UUID,
    data: DependentProfileIn,
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DependentProfileOut:
    dependent = get_dependent(db, me.id, dependent_id)
    dependent.relationship = data.relationship
    apply_profile(db, dependent, data)
    db.commit()
    db.refresh(dependent)
    return to_out(db, dependent)


@router.delete("/dependents/{dependent_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_dependent(
    dependent_id: uuid.UUID, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> Response:
    db.delete(get_dependent(db, me.id, dependent_id))
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# The relative now uses the app: the same profile becomes theirs, no copy is made
@router.post("/dependents/{dependent_id}/transfer", status_code=status.HTTP_204_NO_CONTENT)
def transfer_dependent(
    dependent_id: uuid.UUID, data: TransferIn, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> Response:
    dependent = get_dependent(db, me.id, dependent_id)
    if not in_family(db, me.id, data.member_id):
        raise HTTPException(status.HTTP_404_NOT_FOUND, detail="Esa persona no está en tu familia")
    if own_profile(db, data.member_id) is not None:
        raise HTTPException(status.HTTP_409_CONFLICT, detail="Esa persona ya tiene su propio perfil médico")

    member = db.get(User, data.member_id)
    dependent.owner_id = member.id
    dependent.relationship = None
    # Shared so whoever filled it keeps seeing it; the new owner can turn it off
    member.shares_medical_profile = True
    db.flush()
    relink_contacts(db, dependent)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
