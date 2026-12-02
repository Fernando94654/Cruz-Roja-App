import asyncio
import logging
import os
import time
import uuid

import httpx
import jwt
from sqlalchemy import select

from app.db import SessionLocal
from app.models import Device, FallAlert, FallAlertRecipient
from app.models.users import Platform

logger = logging.getLogger(__name__)


def notify_fall(alert_id: uuid.UUID) -> None:
    """Send a privacy-preserving prompt. The authenticated app displays the alert."""
    if not (private_key := os.getenv("APNS_PRIVATE_KEY")):
        return
    team_id, key_id = os.getenv("APNS_TEAM_ID"), os.getenv("APNS_KEY_ID")
    if not team_id or not key_id:
        logger.error("Fall notification APNs credentials are incomplete")
        return

    with SessionLocal() as db:
        alert = db.get(FallAlert, alert_id)
        if alert is None:
            return
        expires = alert.detected_at_ms // 1000 + 15 * 60
        if expires <= time.time():
            return
        tokens = list(db.scalars(
            select(Device.apns_token)
            .join(FallAlertRecipient, FallAlertRecipient.user_id == Device.user_id)
            .where(FallAlertRecipient.alert_id == alert_id, Device.platform == Platform.ios)
        ))
    if not tokens:
        return

    try:
        bearer = jwt.encode(
            {"iss": team_id, "iat": int(time.time())}, private_key.replace("\\n", "\n"),
            algorithm="ES256", headers={"kid": key_id},
        )
        asyncio.run(send_pushes(tokens, alert_id, expires, bearer))
    except (ValueError, jwt.PyJWTError):
        logger.exception("Could not sign fall notifications")


async def send_pushes(tokens: list[str], alert_id: uuid.UUID, expires: int, bearer: str) -> None:
    host = "api.sandbox.push.apple.com" if os.getenv("APNS_SANDBOX") == "1" else "api.push.apple.com"
    headers = {
        "authorization": f"bearer {bearer}",
        "apns-topic": os.getenv("APNS_BUNDLE_ID", "mx.tec.losastros.CruzRoja"),
        "apns-push-type": "alert",
        "apns-priority": "10",
        "apns-expiration": str(expires),
        "apns-collapse-id": str(alert_id),
    }
    payload = {
        "aps": {
            "alert": {"title": "Enlace Vital", "body": "Abre Familia para revisar un aviso de tu círculo."},
            "sound": "default",
        }
    }
    async with httpx.AsyncClient(http2=True, timeout=5, base_url=f"https://{host}") as client:
        async def send(token: str) -> None:
            try:
                response = await client.post(f"/3/device/{token}", headers=headers, json=payload)
            except httpx.RequestError:
                logger.warning("Fall notification could not reach APNs")
                return
            if response.status_code != 200:
                logger.warning("APNs rejected a fall notification with status %d", response.status_code)

        await asyncio.gather(*(send(token) for token in tokens))
