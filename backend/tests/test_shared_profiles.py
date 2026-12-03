from app.models import Circle, CircleMember
from app.models.circles import CircleRole
from tests.helpers import auth, make_user

PROFILE = {
    "full_name": "Rosa Martínez",
    "blood_type": "A+",
    "allergies": ["Sulfas"],
    "contacts": [{"name": "Mi nieto", "relationship": "Nieto", "phone": "81 2345 6789"}],
}


def family(db, *users):
    circle = Circle()
    db.add(circle)
    db.flush()
    for i, user in enumerate(users):
        db.add(CircleMember(circle_id=circle.id, user_id=user.id, role=CircleRole.admin if i == 0 else CircleRole.member))
    db.flush()


def test_family_sees_profile_only_when_shared(client, db):
    me, grandma, stranger = make_user(db, "Fer"), make_user(db, "Rosa"), make_user(db, "Otro")
    family(db, me, grandma)
    client.put("/me/medical-profile", json=PROFILE, headers=auth(grandma))
    url = f"/family/members/{grandma.id}/medical-profile"

    assert client.get(url, headers=auth(me)).status_code == 403
    r = client.put("/family/sharing", json={"shares_medical_profile": True}, headers=auth(grandma))
    assert r.json()["shares_medical_profile"] is True
    assert r.json()["shares_location"] is True

    r = client.get(url, headers=auth(me))
    assert r.status_code == 200
    assert r.json()["allergies"] == ["Sulfas"]
    assert client.get("/family", headers=auth(me)).json()["members"][0]["shares_medical_profile"] is True
    assert client.get(url, headers=auth(stranger)).status_code == 404


def test_contact_in_family_links_to_their_account(client, db):
    grandma, me = make_user(db, "Rosa"), make_user(db, "Fer", phone="8123456789")
    family(db, grandma, me)

    contact = client.put("/me/medical-profile", json=PROFILE, headers=auth(grandma)).json()["contacts"][0]
    assert contact["user_id"] == str(me.id)

    # The phone comes from their account, so a new number shows without editing the profile
    me.phone = "8111111111"
    db.flush()
    assert client.get("/me/medical-profile", headers=auth(grandma)).json()["contacts"][0]["phone"] == "8111111111"


def test_transfer_hands_the_same_profile_to_the_relative(client, db):
    me, grandma = make_user(db, "Fer"), make_user(db, "Rosa")
    family(db, me, grandma)
    dependent = client.post("/me/dependents", json={**PROFILE, "relationship": "Abuela"}, headers=auth(me)).json()

    r = client.post(f"/me/dependents/{dependent['id']}/transfer", json={"member_id": str(grandma.id)}, headers=auth(me))
    assert r.status_code == 204

    assert client.get("/me/dependents", headers=auth(me)).json() == []
    own = client.get("/me/medical-profile", headers=auth(grandma)).json()
    assert own["full_name"] == "Rosa Martínez"
    # Whoever filled it can still read it through the family
    shared = client.get(f"/family/members/{grandma.id}/medical-profile", headers=auth(me)).json()
    assert shared["allergies"] == ["Sulfas"]


def test_transfer_rejects_strangers_and_people_with_a_profile(client, db):
    me, grandma, stranger = make_user(db, "Fer"), make_user(db, "Rosa"), make_user(db, "Otro")
    family(db, me, grandma)
    dependent = client.post("/me/dependents", json={**PROFILE, "relationship": "Abuela"}, headers=auth(me)).json()
    url = f"/me/dependents/{dependent['id']}/transfer"

    assert client.post(url, json={"member_id": str(stranger.id)}, headers=auth(me)).status_code == 404
    client.put("/me/medical-profile", json=PROFILE, headers=auth(grandma))
    assert client.post(url, json={"member_id": str(grandma.id)}, headers=auth(me)).status_code == 409
    assert client.post(url, json={"member_id": str(grandma.id)}, headers=auth(stranger)).status_code == 404
