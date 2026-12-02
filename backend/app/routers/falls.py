import time

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.auth import get_current_user
from app.deps import get_db
from app.models import Device, FallAlert, FallAlertRecipient, User
from app.models.users import Platform
from app.routers.family import family_people
from app.schemas.falls import FallAlertIn, FallAlertOut, FallAlertReceipt, PushRegistration
from app.services.fall_push import notify_fall

router = APIRouter(prefix="/family", tags=["Family"])
MAX_ALERT_AGE_MS = 15 * 60 * 1000
MAX_CLOCK_SKEW_MS = 60 * 1000


@router.post("/fall-alerts", response_model=FallAlertReceipt)
def create_fall_alert(
    data: FallAlertIn, tasks: BackgroundTasks, me: User = Depends(get_current_user), db: Session = Depends(get_db),
) -> FallAlertReceipt:
    """Record a recent fall once for the sender's current family circle."""
    age_ms = int(time.time() * 1000) - data.detected_at_ms
    if not -MAX_CLOCK_SKEW_MS <= age_ms <= MAX_ALERT_AGE_MS:
        raise HTTPException(422, "La hora de la caída está fuera del plazo de aviso.")

    alert_id = db.scalar(
        insert(FallAlert)
        .values(sender_id=me.id, **data.model_dump())
        .on_conflict_do_nothing(index_elements=[FallAlert.sender_id, FallAlert.detected_at_ms])
        .returning(FallAlert.id)
    )
    if alert_id is None:
        recipient_count = db.scalar(
            select(func.count()).select_from(FallAlertRecipient)
            .join(FallAlert, FallAlert.id == FallAlertRecipient.alert_id)
            .where(FallAlert.sender_id == me.id, FallAlert.detected_at_ms == data.detected_at_ms)
        )
        return FallAlertReceipt(recipient_count=recipient_count)

    recipients = family_people(db, me)
    db.add_all(FallAlertRecipient(alert_id=alert_id, user_id=user_id) for user_id in recipients)
    db.commit()
    if recipients:
        tasks.add_task(notify_fall, alert_id)
    return FallAlertReceipt(recipient_count=len(recipients))


@router.get("/fall-alerts", response_model=list[FallAlertOut])
def read_fall_alerts(me: User = Depends(get_current_user), db: Session = Depends(get_db)) -> list[FallAlertOut]:
    """Return up to 20 recent alerts from people who still share a circle with the recipient."""
    cutoff_ms = int(time.time() * 1000) - 7 * 24 * 60 * 60 * 1000
    rows = db.execute(
        select(FallAlert, User.name)
        .join(FallAlertRecipient, FallAlertRecipient.alert_id == FallAlert.id)
        .join(User, User.id == FallAlert.sender_id)
        .where(
            FallAlertRecipient.user_id == me.id,
            FallAlert.sender_id.in_(family_people(db, me)),
            FallAlert.detected_at_ms >= cutoff_ms,
        )
        .order_by(FallAlert.detected_at_ms.desc()).limit(20)
    )
    return [
        FallAlertOut(
            id=alert.id, sender_id=alert.sender_id, sender_name=name, detected_at_ms=alert.detected_at_ms,
            resolution=alert.resolution,
        )
        for alert, name in rows
    ]


@router.put("/fall-push-device", status_code=204)
def register_push_device(
    data: PushRegistration, me: User = Depends(get_current_user), db: Session = Depends(get_db),
) -> None:
    """Bind this iPhone's push token to the signed-in account, moving it if another account had it."""
    db.execute(
        insert(Device).values(user_id=me.id, apns_token=data.token, platform=Platform.ios)
        .on_conflict_do_update(index_elements=[Device.apns_token], set_={"user_id": me.id, "platform": Platform.ios})
    )
    db.commit()
