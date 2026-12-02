from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.deps import get_db
from app.models.learning import Guide
from app.schemas.guide import GuideOut
from app.utils import read_all

router = APIRouter(prefix="/guides", tags=["Guides"])


@router.get("", response_model=list[GuideOut])
def read_guides(db: Session = Depends(get_db)) -> list[GuideOut]:
    return read_all(db, select(Guide).order_by(Guide.position, Guide.id), GuideOut,
                    "Las guías no están disponibles. Intenta de nuevo.")
