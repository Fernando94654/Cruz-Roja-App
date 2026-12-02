import uuid
from typing import Literal

from pydantic import BaseModel, Field

FallResolution = Literal["confirmed", "unresponsive"]


class FallAlertIn(BaseModel):
    detected_at_ms: int = Field(gt=0, description="Apple Watch event time in Unix milliseconds.")
    resolution: FallResolution


class FallAlertReceipt(BaseModel):
    recipient_count: int


class FallAlertOut(FallAlertIn):
    id: uuid.UUID
    sender_id: uuid.UUID
    sender_name: str


class PushRegistration(BaseModel):
    token: str = Field(min_length=2, max_length=254, pattern=r"^(?:[0-9a-f]{2})+$")
