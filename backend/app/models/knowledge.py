from datetime import datetime

from sqlalchemy import REAL, DateTime, ForeignKey, String, Text, func
from sqlalchemy.dialects.postgresql import ARRAY
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db import Base

# Short enough for the embedding model's 512 token limit
MAX_CHUNK_CHARS = 1800


# An emergency the assistant knows about, with the step-by-step guide that goes with it
class KbTopic(Base):
    __tablename__ = "kb_topics"

    id: Mapped[str] = mapped_column(String(120), primary_key=True)
    title: Mapped[str] = mapped_column(Text)
    guide_id: Mapped[str | None] = mapped_column(ForeignKey("guides.id", ondelete="SET NULL"))


# A first-aid text with its vector
class KbChunk(Base):
    __tablename__ = "kb_chunks"

    id: Mapped[str] = mapped_column(String(120), primary_key=True)
    # The emergency this text belongs to, the app groups texts by it
    topic: Mapped[str] = mapped_column(ForeignKey("kb_topics.id", ondelete="CASCADE"), index=True)
    text: Mapped[str] = mapped_column(Text)
    # Empty until load_knowledge runs, and again when the text changes
    embedding: Mapped[list[float] | None] = mapped_column(ARRAY(REAL))
    embedding_model: Mapped[str | None] = mapped_column(Text)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    topic_ref: Mapped[KbTopic] = relationship(lazy="joined")

    @property
    def topic_title(self) -> str:
        return self.topic_ref.title

    @property
    def guide_id(self) -> str | None:
        return self.topic_ref.guide_id
