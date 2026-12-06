"""Endpoints de alertas oficiales y reportes de vecinos.

GET    /alerts/official                     Alertas oficiales vigentes (SMN, Proteccion Civil), solo lectura;
                                             cada SYNC_MINUTES importa en segundo plano los avisos nuevos del SMN
GET    /alerts/official/near/{lat}/{lon}    Solo las alertas oficiales cuya zona incluye esa ubicacion
GET    /alerts/reports                      Reportes vigentes que no alcanzan el limite de marcas de falso
GET    /alerts/reports/near/{lat}/{lon}     Los mismos reportes, solo a REPORT_RADIUS_KM de esa ubicacion
POST   /alerts/reports                      Publica un reporte que expira despues de REPORT_HOURS
POST   /alerts/reports/{report_id}/confirm  Confirma el reporte de otro usuario
DELETE /alerts/reports/{report_id}/confirm  Elimina la confirmacion del usuario
POST   /alerts/reports/{report_id}/flag     Marca un reporte como falso
DELETE /alerts/reports/{report_id}/flag     Elimina la marca de falso del usuario

Cada alerta y reporte incluye latitude y longitude para mostrarlos en el mapa de la app:
en los reportes es el punto donde se publico y en las alertas el centro de su zona.

Cada usuario tiene un solo voto por reporte: confirmar elimina su marca de falso y viceversa.
Las alertas oficiales solo las registra el sistema y nunca se expone quien publico un reporte.
"""

import uuid
from datetime import timedelta
from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Path, status
from geoalchemy2 import Geometry
from sqlalchemy import cast, delete, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app import smn_alerts
from app.auth import get_current_user
from app.deps import get_db
from app.models import CommunityReport, CommunityReportVote, OfficialAlert, User
from app.models.alerts import CommunityReportType, ReportVote
from app.schemas.alerts import CommunityReportIn, CommunityReportOut, OfficialAlertOut
from app.utils import point_wkt, utcnow

router = APIRouter(prefix="/alerts", tags=["Alerts"])

# Duracion de un reporte y numero de marcas de falso necesarias para ocultarlo
REPORT_HOURS = 4
FLAG_LIMIT = 3
# Distancia maxima a la que se muestran los reportes de vecinos
REPORT_RADIUS_KM = 5
# Decimales de la ubicacion de un reporte: 3 decimales son ~100 m, suficiente para el mapa
# sin revelar el punto exacto (por ejemplo la casa) de quien lo publico
REPORT_LOCATION_DECIMALS = 3


def count_of(db: Session, report_id: uuid.UUID, vote: ReportVote) -> int:
    query = select(func.count()).where(CommunityReportVote.report_id == report_id, CommunityReportVote.vote == vote)
    return db.scalar(query)


def vote_of(db: Session, report_id: uuid.UUID, user_id: uuid.UUID) -> ReportVote | None:
    row = db.get(CommunityReportVote, (report_id, user_id))
    return row.vote if row else None


# Cada usuario tiene un solo voto por reporte; None lo elimina
def set_vote(db: Session, report_id: uuid.UUID, user_id: uuid.UUID, vote: ReportVote | None) -> None:
    if vote is None:
        db.execute(delete(CommunityReportVote).where(
            CommunityReportVote.report_id == report_id, CommunityReportVote.user_id == user_id))
        return
    db.execute(
        insert(CommunityReportVote)
        .values(report_id=report_id, user_id=user_id, vote=vote)
        .on_conflict_do_update(index_elements=["report_id", "user_id"], set_={"vote": vote, "created_at": func.now()},
                               where=CommunityReportVote.vote != vote)
    )


# Latitud y longitud del centro de una ubicacion (un punto o una zona) para el mapa de la app.
# Se calcula en PostGIS: ST_Centroid saca el centro y ST_Y / ST_X la latitud y la longitud
def center_of(db: Session, location, row_id_column, row_id: uuid.UUID) -> tuple[float | None, float | None]:
    center = func.ST_Centroid(cast(location, Geometry))
    row = db.execute(select(func.ST_Y(center), func.ST_X(center)).where(row_id_column == row_id)).first()
    return (row[0], row[1]) if row else (None, None)


# Convierte un reporte de la base de datos al formato de respuesta, con los votos del usuario actual
def to_out(db: Session, report: CommunityReport, me: User) -> CommunityReportOut:
    mine = vote_of(db, report.id, me.id)
    latitude, longitude = center_of(db, CommunityReport.location, CommunityReport.id, report.id)
    return CommunityReportOut(
        id=report.id,
        type=report.type.value,
        title=report.details or "",
        confirmations=count_of(db, report.id, ReportVote.confirm),
        confirmed_by_me=mine == ReportVote.confirm,
        flags=count_of(db, report.id, ReportVote.flag),
        flagged_by_me=mine == ReportVote.flag,
        is_mine=report.user_id == me.id,
        expires_at=report.expires_at,
        latitude=round(latitude, REPORT_LOCATION_DECIMALS) if latitude is not None else None,
        longitude=round(longitude, REPORT_LOCATION_DECIMALS) if longitude is not None else None,
    )


# Regresa 404 si el reporte no existe, ya expiro o fue ocultado por marcas de falso
def get_active_report(db: Session, report_id: uuid.UUID) -> CommunityReport:
    report = db.get(CommunityReport, report_id)
    if report is None or report.expires_at <= utcnow() or count_of(db, report.id, ReportVote.flag) >= FLAG_LIMIT:
        raise HTTPException(status.HTTP_404_NOT_FOUND, detail="El reporte ya no está vigente")
    return report


# Punto geografico a partir de las coordenadas que manda la app
def nearby(latitude: float, longitude: float):
    return func.ST_GeogFromText(point_wkt(latitude, longitude))


# Alertas que ya iniciaron y no han expirado; con coordenadas, solo las cuya zona contiene ese punto
def official_alerts(db: Session, latitude: float | None = None, longitude: float | None = None) -> list[OfficialAlertOut]:
    query = (
        select(OfficialAlert)
        .where(OfficialAlert.starts_at <= utcnow(), or_(OfficialAlert.expires_at.is_(None), OfficialAlert.expires_at > utcnow()))
        .order_by(OfficialAlert.starts_at.desc())
    )
    if latitude is not None and longitude is not None:
        query = query.where(func.ST_Intersects(OfficialAlert.area, nearby(latitude, longitude)))
    return [to_official_out(db, a) for a in db.scalars(query)]


# Convierte una alerta oficial al formato de respuesta, con el centro de su zona para el mapa
def to_official_out(db: Session, alert: OfficialAlert) -> OfficialAlertOut:
    latitude, longitude = center_of(db, OfficialAlert.area, OfficialAlert.id, alert.id)
    return OfficialAlertOut(
        id=alert.id,
        source=alert.source,
        title=alert.title,
        description=alert.description,
        area_name=alert.area_name,
        severity=alert.severity.value,
        starts_at=alert.starts_at,
        latitude=latitude,
        longitude=longitude,
    )


@router.get("/official", response_model=list[OfficialAlertOut])
def list_official_alerts(background: BackgroundTasks, db: Session = Depends(get_db)) -> list[OfficialAlertOut]:
    # Se responde con lo que ya esta guardado y despues se buscan avisos nuevos del SMN, asi la app no espera
    background.add_task(smn_alerts.sync_if_due)
    return official_alerts(db)


# Las coordenadas van en la ruta porque el APIClient de la app no envia parametros de consulta
@router.get("/official/near/{latitude}/{longitude}", response_model=list[OfficialAlertOut])
def list_official_alerts_near(
    background: BackgroundTasks,
    latitude: Annotated[float, Path(ge=-90, le=90)],
    longitude: Annotated[float, Path(ge=-180, le=180)],
    db: Session = Depends(get_db),
) -> list[OfficialAlertOut]:
    background.add_task(smn_alerts.sync_if_due)
    return official_alerts(db, latitude, longitude)


# Reportes vigentes que no alcanzan el limite de marcas de falso; con coordenadas, solo los de REPORT_RADIUS_KM a la redonda
def active_reports(db: Session, me: User, latitude: float | None = None, longitude: float | None = None) -> list[CommunityReportOut]:
    query = (
        select(CommunityReport)
        .where(CommunityReport.expires_at > utcnow())
        .order_by(CommunityReport.created_at.desc())
    )
    if latitude is not None and longitude is not None:
        query = query.where(func.ST_DWithin(CommunityReport.location, nearby(latitude, longitude), REPORT_RADIUS_KM * 1000))
    reports = [to_out(db, r, me) for r in db.scalars(query)]
    return [r for r in reports if r.flags < FLAG_LIMIT]


@router.get("/reports", response_model=list[CommunityReportOut])
def list_reports(me: User = Depends(get_current_user), db: Session = Depends(get_db)) -> list[CommunityReportOut]:
    return active_reports(db, me)


@router.get("/reports/near/{latitude}/{longitude}", response_model=list[CommunityReportOut])
def list_reports_near(
    latitude: Annotated[float, Path(ge=-90, le=90)],
    longitude: Annotated[float, Path(ge=-180, le=180)],
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[CommunityReportOut]:
    return active_reports(db, me, latitude, longitude)


@router.post("/reports", response_model=CommunityReportOut, status_code=status.HTTP_201_CREATED)
def create_report(
    data: CommunityReportIn, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> CommunityReportOut:
    report = CommunityReport(
        user_id=me.id,
        type=CommunityReportType(data.type),
        details=data.title,
        location=point_wkt(data.latitude, data.longitude),
        expires_at=utcnow() + timedelta(hours=REPORT_HOURS),
    )
    db.add(report)
    db.commit()
    db.refresh(report)
    return to_out(db, report, me)


@router.post("/reports/{report_id}/confirm", response_model=CommunityReportOut)
def confirm_report(
    report_id: uuid.UUID, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> CommunityReportOut:
    report = get_active_report(db, report_id)
    # Un usuario no puede confirmar su propio reporte
    if report.user_id == me.id:
        raise HTTPException(status.HTTP_409_CONFLICT, detail="No puedes confirmar tu propio reporte")
    # Repetirla no duplica el voto y reemplaza una marca de falso
    set_vote(db, report.id, me.id, ReportVote.confirm)
    db.commit()
    return to_out(db, report, me)


@router.delete("/reports/{report_id}/confirm", response_model=CommunityReportOut)
def unconfirm_report(
    report_id: uuid.UUID, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> CommunityReportOut:
    report = get_active_report(db, report_id)
    if vote_of(db, report.id, me.id) == ReportVote.confirm:
        set_vote(db, report.id, me.id, None)
    db.commit()
    return to_out(db, report, me)


@router.post("/reports/{report_id}/flag", response_model=CommunityReportOut)
def flag_report(
    report_id: uuid.UUID, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> CommunityReportOut:
    report = get_active_report(db, report_id)
    set_vote(db, report.id, me.id, ReportVote.flag)
    db.commit()
    return to_out(db, report, me)


@router.delete("/reports/{report_id}/flag", response_model=CommunityReportOut)
def unflag_report(
    report_id: uuid.UUID, me: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> CommunityReportOut:
    report = get_active_report(db, report_id)
    if vote_of(db, report.id, me.id) == ReportVote.flag:
        set_vote(db, report.id, me.id, None)
    db.commit()
    return to_out(db, report, me)
