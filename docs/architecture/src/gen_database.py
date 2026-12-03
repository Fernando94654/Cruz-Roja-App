# Generates 01-database.d2 from the SQLAlchemy models: ../../../backend/.venv/bin/python gen_database.py > 01-database.d2
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "backend"))
os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://unused@localhost/unused")  # the engine never connects

from geoalchemy2 import Geography  # noqa: E402
from sqlalchemy import Boolean, DateTime, Enum, Integer, LargeBinary, Uuid  # noqa: E402
from sqlalchemy.dialects import postgresql  # noqa: E402

import app.models  # noqa: E402,F401
from app.db import Base  # noqa: E402

# Model module -> (cluster title, color), in drawing order
MODULES = {
    "users": ("Users", "#FDECEE"),
    "medical": ("Medical profile", "#EAF3FB"),
    "reports": ("Emergency", "#FFF4E5"),
    "circles": ("Family circle", "#EEF7EE"),
    "alerts": ("Alerts", "#F3EEFA"),
    "learning": ("Learning and RAG", "#F2F2F2"),
    "knowledge": ("Learning and RAG", "#F2F2F2"),
}


def type_name(col) -> str:
    t = col.type
    if isinstance(t, Geography):
        return f"geography({t.geometry_type.title().replace('Multipolygon', 'MultiPolygon')})"
    if isinstance(t, Enum):
        return t.name
    for kind, name in ((Uuid, "uuid"), (Boolean, "bool"), (Integer, "int"), (LargeBinary, "bytea")):
        if isinstance(t, kind):
            return name
    if isinstance(t, DateTime):
        return "timestamptz" if t.timezone else "timestamp"
    return str(t.compile(dialect=postgresql.dialect())).lower().replace("character varying", "varchar")


def flags(col) -> str:
    out = []
    if col.primary_key:
        out.append("PK")
    if col.foreign_keys:
        out.append("FK")
    if col.unique or any(len(c.columns) == 1 and col.name in c.columns for c in col.table.constraints
                         if type(c).__name__ == "UniqueConstraint"):
        out.append("UQ")
    if isinstance(col.type, LargeBinary):
        out.append("ENC")
    if isinstance(col.type, Geography):
        out.append("GEO")
    return " ".join(out)


M: dict[str, tuple[str, list]] = {}
FKS = []  # (child, fk_col, parent, one_to_one)
module_of = {m.local_table.name: m.class_.__module__.rsplit(".", 1)[1] for m in Base.registry.mappers}
# Stable sort keeps the order the models define their tables in
for table in sorted(Base.metadata.tables.values(), key=lambda t: list(MODULES).index(module_of[t.name])):
    title, color = MODULES[module_of[table.name]]
    M.setdefault(title, (color, []))[1].append((table.name, [(c.name, type_name(c), flags(c)) for c in table.columns]))
    for col in table.columns:
        for fk in col.foreign_keys:
            FKS.append((table.name, col.name, fk.column.table.name, int(list(table.primary_key.columns) == [col])))

# Columns worth showing besides the keys; the rest is summarized as "+ n more"
KEY_COLUMNS = {
    "users": ["email", "name", "phone", "shares_location", "shares_medical_profile"],
    "medical_profiles": ["relationship", "full_name", "blood_type", "allergies"],
    "emergency_contacts": ["name", "phone"],
    "emergency_reports": ["reason", "location", "share_token", "status"],
    "circles": [],
    "circle_members": ["role"],
    "circle_invitations": ["contact", "status", "expires_at"],
    "user_locations": ["location"],
    "wellbeing_checks": ["status"],
    "official_alerts": ["title", "severity", "area"],
    "community_reports": ["type", "location", "expires_at"],
    "community_report_votes": ["vote"],
    "guides": ["title", "steps"],
    "lessons": ["title", "video_url"],
    "lesson_completions": ["completed_at"],
    "kb_topics": ["title"],
    "kb_chunks": ["text", "embedding"],
}


# Column of each table, left to right; users sits at 0 so every other table hangs off it
RANK = {
    "guides": -3, "lessons": -2, "kb_topics": -2, "lesson_completions": -1, "kb_chunks": -1,
    "emergency_contacts": -2, "medical_profiles": -1, "emergency_reports": -1, "user_locations": -1,
    "users": 0,
    "circle_members": 1, "circle_invitations": 1, "wellbeing_checks": 1, "community_reports": 1,
    "circles": 2, "official_alerts": 2, "community_report_votes": 2,
}


def short_type(ty: str) -> str:
    return ty.replace("geography(", "geo(").replace("timestamptz", "timestamp")


def table(name: str, cols: list) -> list[str]:
    lines = [f"{name}: {{", "  class: table"]
    shown = 0
    for col, ty, f in cols:
        tags = f.split()
        keys = [k for k, tag in (("primary-key", "PK"), ("foreign-key", "FK")) if tag in tags]
        if not keys and col not in KEY_COLUMNS.get(name, []):
            continue
        shown += 1
        label = short_type(ty) + (" (encrypted)" if "ENC" in tags else "")
        constraint = "" if not keys else f" {{constraint: {keys[0]}}}" if len(keys) == 1 else " {constraint: [primary-key; foreign-key]}"
        lines.append(f'  {col}: "{label}"{constraint}')
    if len(cols) > shown:
        lines.append(f'  "…": "+ {len(cols) - shown} more"')
    lines.append("}")
    return lines


if __name__ == "__main__":
    out = ["# Generated by gen_database.py from backend/app/models; do not edit by hand",
           "...@style", "direction: right", "",
           'title: "Enlace Vital - Database: PostgreSQL + PostGIS, key columns only" {class: title}',
           ""]
    for mod, (_, tables) in M.items():
        out.append(f"# {mod}")
        for name, cols in tables:
            out.extend(table(name, cols))
        out.append("")
    pks = {name: next(c for c, _, f in cols if "PK" in f.split()) for _, (_, tables) in M.items() for name, cols in tables}
    for child, fk, parent, one in FKS:
        many = "cf-one" if one else "cf-many"
        # Each line is written left to right, so the layout keeps users in the middle
        if RANK[parent] < RANK[child]:
            out.append(f"{parent}.{pks[parent]} <-> {child}.{fk}: {{class: fk; source-arrowhead.shape: cf-one-required; target-arrowhead.shape: {many}}}")
        else:
            out.append(f"{child}.{fk} <-> {parent}.{pks[parent]}: {{class: fk; source-arrowhead.shape: {many}; target-arrowhead.shape: cf-one-required}}")
    sys.stdout.write("\n".join(out) + "\n")
