from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.deps import get_db
from app.models.knowledge import KbChunk
from app.schemas.knowledge import KbChunkOut
from app.utils import read_all

router = APIRouter(prefix="/knowledge", tags=["Knowledge"])


@router.get("", response_model=list[KbChunkOut])
def read_knowledge(db: Session = Depends(get_db)) -> list[KbChunkOut]:
    # The app does the search on the phone, so this just returns everything
    return read_all(db, select(KbChunk).order_by(KbChunk.id), KbChunkOut,
                    "La información de primeros auxilios no está disponible. Intenta de nuevo.")
