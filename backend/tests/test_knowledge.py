import json
from unittest.mock import Mock

from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from app.deps import get_db
from app.main import app
from app.models.learning import Guide
from scripts.knowledge_content import CHUNKS, GUIDE_FOR_TOPIC, TOPIC_ROWS
from scripts.load_knowledge import BUNDLED, embed_missing, insert_missing


def fake_embed(texts):
    return "fake-model@1", {key: [0.5, 0.5] for key in texts}


def test_load_inserts_and_embeds_only_what_is_missing(db):
    assert insert_missing(db) == len(CHUNKS) == 32
    assert embed_missing(db, embed=fake_embed) == 32
    assert insert_missing(db) == 0
    assert embed_missing(db, embed=fake_embed) == 0


def test_knowledge_lists_the_chunks_with_their_vectors(client, db):
    insert_missing(db)
    embed_missing(db, embed=fake_embed)
    chunks = client.get("/knowledge").json()
    assert [c["id"] for c in chunks] == sorted(c["id"] for c in CHUNKS)
    bleeding = next(c for c in chunks if c["id"] == "hemorragia-grave-atender")
    assert bleeding["topic"] == "hemorragia-grave"
    assert bleeding["topic_title"] == "Hemorragia grave"
    assert bleeding["text"].startswith("Hemorragia grave\nQué hacer:\n1. ")
    assert bleeding["embedding"] == [0.5, 0.5] and bleeding["embedding_model"] == "fake-model@1"


def test_topics_link_their_guide_only_when_it_is_loaded(client, db):
    db.delete(db.get(Guide, "burn"))
    db.flush()
    insert_missing(db)
    chunks = {c["topic"]: c for c in client.get("/knowledge").json()}
    assert chunks["hemorragia-grave"]["guide_id"] == "bleeding"
    assert chunks["quemaduras"]["guide_id"] is None
    assert chunks["anafilaxia"]["guide_id"] is None


def test_every_topic_has_chunks_and_every_guide_link_is_a_known_topic():
    topics = {t["id"] for t in TOPIC_ROWS}
    assert {c["topic"] for c in CHUNKS} == topics
    assert set(GUIDE_FOR_TOPIC) <= topics


# If this fails, run load_knowledge again
def test_bundled_app_knowledge_matches_content():
    bundled = json.loads(BUNDLED.read_text(encoding="utf-8"))
    assert [(c["id"], c["topic"], c["text"]) for c in bundled] == sorted((c["id"], c["topic"], c["text"]) for c in CHUNKS)
    topics = {t["id"]: t for t in TOPIC_ROWS}
    assert all((c["topic_title"], c["guide_id"]) == (topics[c["topic"]]["title"], topics[c["topic"]]["guide_id"])
               for c in bundled)
    assert all(len(c["embedding"]) == 768 for c in bundled)


def test_database_unavailable_returns_generic_503():
    database = Mock()
    database.scalars.side_effect = OperationalError("private connection details", {}, Exception("secret"))
    app.dependency_overrides[get_db] = lambda: database
    try:
        with TestClient(app) as client:
            response = client.get("/knowledge")
        assert response.status_code == 503
        assert response.json() == {"detail": "La información de primeros auxilios no está disponible. Intenta de nuevo."}
    finally:
        app.dependency_overrides.clear()
