"""Field types shared by every schema."""

import re
from datetime import datetime, timezone
from typing import Annotated

from pydantic import AfterValidator, PlainSerializer


def iso_utc(value: datetime) -> str:
    # ISO 8601 in UTC without microseconds, the format iOS parses as is
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def digits_only(value: str) -> str:
    return re.sub(r"\D", "", value)


def ten_digits(value: str) -> str:
    digits = digits_only(value)
    if len(digits) != 10:
        raise ValueError("el teléfono debe tener 10 dígitos")
    return digits


def non_blank(message: str = "no puede estar vacío") -> AfterValidator:
    """Strips the text and rejects it when nothing is left."""
    def check(value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError(message)
        return value
    return AfterValidator(check)


UtcDatetime = Annotated[datetime, PlainSerializer(iso_utc, return_type=str)]
TenDigitPhone = Annotated[str, AfterValidator(ten_digits)]
