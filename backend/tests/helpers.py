import uuid

from app.auth import create_token
from app.models import User


def make_user(db, name=None, email=None, phone=None) -> User:
    """A flushed user; name and email are derived from each other when one is missing."""
    email = email or f"{name.lower()}@example.com"
    user = User(email=email, password_hash="x", name=name or email.split("@")[0], phone=phone)
    db.add(user)
    db.flush()
    return user


def auth(user: User | uuid.UUID) -> dict[str, str]:
    user_id = user if isinstance(user, uuid.UUID) else user.id
    return {"Authorization": f"Bearer {create_token(user_id)}"}
