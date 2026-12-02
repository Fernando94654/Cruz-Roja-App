# Generates 09-database-simple.dot, a plain Lucidchart-style ER diagram: backend/.venv/bin/python gen_database_simple.py > 09-database-simple.dot
import re
import subprocess
import sys

from gen_database import FKS, M

HEADER = "#DCE6F2"
BORDER = "#8A9BB0"


def table(name, cols):
    rows = [f'<tr><td colspan="3" bgcolor="{HEADER}" align="left"><b>{name}</b></td></tr>']
    for c, ty, f in cols:
        key = " ".join(k for k in ("PK", "FK") if k in f.split())
        rows.append(f'<tr><td align="left" width="28"><font point-size="9" color="#4A5A70"><b>{key or " "}</b></font></td>'
                    f'<td align="left">{c}</td><td align="left"><font color="#7A7A7A">{ty}</font></td></tr>')
    return (f'  {name} [label=<<table border="1" cellborder="0" cellspacing="0" cellpadding="5" color="{BORDER}" '
            f'bgcolor="white">{"".join(rows)}</table>>];')


out = ['// Generated from backend/app/models; render with: dot -Tpng -Gdpi=200 09-database-simple.dot -o ../png/09-database-simple.png',
       'digraph database_simple {',
       '  graph [rankdir=TB, splines=ortho, nodesep=0.5, ranksep=0.9, fontname="Helvetica", bgcolor="white", pad=0.5,',
       '         label=<<b>Enlace Vital - Database</b>>, labelloc=t, fontsize=20];',
       '  node [shape=plain, fontname="Helvetica", fontsize=11];',
       f'  edge [color="{BORDER}", penwidth=1.2, dir=both, arrowsize=0.8];']
# No clusters: orthogonal routing doesn't support them
for _, (_, tables) in M.items():
    out.extend(table(name, cols) for name, cols in tables)
EDGES = [(parent, child, "teetee", "teetee" if one else "crowodot") for child, _, parent, one in FKS]


def straight_edges(graph: str) -> set[tuple[str, str]]:
    # Graphviz 2.x draws both ends of a straight ortho edge swapped, so find them in a first layout
    laid_out = subprocess.run(["dot", "-Tdot"], input=graph, capture_output=True, text=True, check=True).stdout
    found = set()
    for tail, head, pos in re.findall(r'(\w+) -> (\w+)\s*\[[^\]]*?pos="([^"]+)"', laid_out.replace("\\\n", "")):
        points = [tuple(map(float, p.split(",")[-2:])) for p in pos.split()]
        if len({x for x, _ in points}) == 1 or len({y for _, y in points}) == 1:
            found.add((tail, head))
    return found


def render(swapped: set[tuple[str, str]]) -> str:
    edges = []
    for parent, child, tail, head in EDGES:
        if (parent, child) in swapped:
            tail, head = head, tail
        edges.append(f'  {parent} -> {child} [arrowtail={tail}, arrowhead={head}];')
    return "\n".join(out + edges + ["}"]) + "\n"


sys.stdout.write(render(straight_edges(render(set()))))
