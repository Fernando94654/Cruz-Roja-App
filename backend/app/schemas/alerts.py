import uuid
from typing import Annotated, Literal

from pydantic import BaseModel, Field

from app.schemas.common import UtcDatetime, non_blank

Severity = Literal["info", "moderate", "high", "extreme"]
ReportType = Literal["flood", "traffic_light", "accident", "fallen_tree", "blocked_street", "power_outage", "fire", "other"]


class OfficialAlertOut(BaseModel):
    id: uuid.UUID
    source: str
    title: str
    description: str | None
    area_name: str | None
    severity: Severity
    starts_at: UtcDatetime
    # Centro de la zona de la alerta, para ponerla como pin en el mapa de la app
    latitude: float | None = None
    longitude: float | None = None


# Datos que envia la app al publicar un reporte, con validacion del titulo y las coordenadas
class CommunityReportIn(BaseModel):
    type: ReportType
    title: Annotated[str, Field(min_length=1, max_length=160), non_blank("describe qué pasó")]
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)


class CommunityReportOut(BaseModel):
    """No se expone quien publico el reporte; is_mine solo indica si pertenece al usuario actual."""

    id: uuid.UUID
    type: ReportType
    title: str
    confirmations: int
    confirmed_by_me: bool
    flags: int
    flagged_by_me: bool
    is_mine: bool
    expires_at: UtcDatetime
    # Donde se publico el reporte, para ponerlo como pin en el mapa de la app
    latitude: float | None = None
    longitude: float | None = None
