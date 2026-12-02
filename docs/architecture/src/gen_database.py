# Generates 01-database.dot from the SQLAlchemy models: backend/.venv/bin/python gen_database.py > 01-database.dot
# Also imported by gen_database_simple.py for its tables (M) and foreign keys (FKS)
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

def pk_col(t):
    for _, (_, tables) in M.items():
        for name, cols in tables:
            if name == t:
                return next(c for c, _, f in cols if "PK" in f)

def table(name, cols):
    rows = [f'<tr><td colspan="3" bgcolor="#C8102E"><font color="white"><b>{name}</b></font></td></tr>']
    for c, ty, f in cols:
        tags = []
        if "PK" in f: tags.append("PK")
        if "FK" in f: tags.append("FK")
        if "UQ" in f: tags.append("UQ")
        if "ENC" in f: tags.append("ENC")
        if "GEO" in f: tags.append("PostGIS")
        col = f"<b>{c}</b>" if "PK" in f else c
        rows.append(f'<tr><td port="{c}" align="left">{col}</td><td align="left"><font color="#555555">{ty}</font></td><td port="{c}_r" align="left"><font color="#C8102E" point-size="9">{" ".join(tags) or " "}</font></td></tr>')
    return f'  {name} [label=<<table border="0" cellborder="1" cellspacing="0" cellpadding="4" bgcolor="white">{"".join(rows)}</table>>];'

if __name__ == "__main__":
    out = ['// Generated from backend/app/models; render with: dot -Tpng -Gdpi=200 01-database.dot -o ../png/01-database.png',
           'digraph database {',
           '  graph [rankdir=LR, splines=spline, nodesep=0.5, ranksep=1.6, fontname="Helvetica", label=<<b>Enlace Vital - Database (PostgreSQL + PostGIS on Supabase, RLS on every table)</b>>, labelloc=t, fontsize=22, pad=0.4];',
           '  node [shape=plain, fontname="Helvetica", fontsize=11];',
           '  edge [color="#555555", dir=both, arrowsize=0.9];']
    for i, (mod, (color, tables)) in enumerate(M.items()):
        out.append(f'  subgraph cluster_{i} {{ label=<<b>{mod}</b>>; fontsize=16; style="rounded,filled"; fillcolor="{color}"; color="#BBBBBB";')
        for name, cols in tables:
            out.append("  " + table(name, cols))
        out.append('  }')
    for child, fk, parent, one in FKS:
        head = "teeodot" if one else "crowodot"
        out.append(f'  {parent}:{pk_col(parent)}_r:e -> {child}:{fk}:w [arrowhead={head}, arrowtail=teetee];')
    out.append('  legend [label=<<table border="0" cellborder="0" cellspacing="2" cellpadding="3" bgcolor="white"><tr><td align="left"><b>Legend</b></td></tr><tr><td align="left">PK primary key · FK foreign key · UQ unique</td></tr><tr><td align="left">ENC: encrypted with MEDICAL_DATA_KEY (Fernet)</td></tr><tr><td align="left">PostGIS: geography, SRID 4326, GiST index</td></tr><tr><td align="left">Crow\'s foot: many · bar: one · circle: optional</td></tr></table>>, shape=box, style="rounded", color="#BBBBBB"];')
    out.append('}')
    sys.stdout.write("\n".join(out) + "\n")
