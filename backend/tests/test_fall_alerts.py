import time

from sqlalchemy import func, select

from app.models import Device, FallAlert, FallAlertRecipient
from app.routers import falls

from .test_family import auth, make_user, people


def test_fall_alert_is_idempotent_and_private(client, db, people, monkeypatch):
    maria, ana, jorge = people
    outsider = make_user(db, "Otra persona", "other@example.com")
    pushed = []
    monkeypatch.setattr(falls, "notify_fall", pushed.append)
    body = {"detected_at_ms": int(time.time() * 1000), "resolution": "unresponsive"}
    path = "/family/fall-alerts"

    for _ in range(2):
        response = client.post(path, json=body, headers=auth(maria))
        assert response.status_code == 200
        assert response.json() == {"recipient_count": 2}

    assert len(pushed) == 1
    assert db.scalar(select(func.count()).select_from(FallAlert)) == 1
    assert db.scalar(select(func.count()).select_from(FallAlertRecipient)) == 2
    for recipient in [ana, jorge]:
        alerts = client.get(path, headers=auth(recipient)).json()
        assert len(alerts) == 1
        assert alerts[0]["sender_name"] == maria.name
        assert alerts[0]["detected_at_ms"] == body["detected_at_ms"]
        assert alerts[0]["resolution"] == "unresponsive"
    for nonrecipient in [outsider, maria]:
        assert client.get(path, headers=auth(nonrecipient)).json() == []

    assert client.delete(f"/family/members/{ana.id}", headers=auth(maria)).status_code == 200
    assert client.get(path, headers=auth(ana)).json() == []


def test_push_registration_moves_a_token_between_accounts(client, db, people):
    maria, ana, _ = people
    path = "/family/fall-push-device"
    body = {"token": "ab" * 32}
    assert client.put(path, json=body).status_code == 401
    assert client.put(path, json=body, headers=auth(maria)).status_code == 204
    assert client.put(path, json=body, headers=auth(ana)).status_code == 204
    assert db.scalar(select(func.count()).select_from(Device)) == 1
    assert db.scalar(select(Device.user_id)) == ana.id
