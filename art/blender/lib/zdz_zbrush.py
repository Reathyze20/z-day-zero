"""Čistá logika předávky postav přes ZBrush (bez bpy, testy v tools/tests/test_zbrush.py).

Tok (rozhodnutí 2026-12-19): Tripo .glb → `tools/zbrush_prep.py` → `<postava>_vstup.obj`
(skupiny `g` = díly oblečení) → Tomáš v ZBrushi (polygroupy, ZRemesher s Keep Groups) →
`<postava>_clovek.obj` + `<postava>_zombie.obj` se STEJNOU topologií → generátor
`zbrush_postava.py` (barvy podle skupin, kostra, oči).

Osy: OBJ je Y nahoru a postava hledí do +Z (konvence ZBrushe a výchozího OBJ exportu Blenderu),
hra (generátory) je Z nahoru a postava hledí do +Y. Levá ruka postavy je v obou na −X hry,
v OBJ na +X (převod je zrcadlově správný, determinant +1).
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field

DEFAULT_GROUP = "default"   # plochy před prvním `g` (OBJ bez skupin)


class TopologyError(ValueError):
    """Člověk a zombie nemají stejnou síť (jiný počet nebo pořadí vrcholů, jiné plochy)."""


@dataclass
class ObjMesh:
    verts: list[tuple[float, float, float]] = field(default_factory=list)
    faces: list[tuple[int, ...]] = field(default_factory=list)   # indexy od 0
    groups: list[str] = field(default_factory=list)              # skupina každé plochy


# --- osy --------------------------------------------------------------------------------

def game_to_obj(v) -> tuple[float, float, float]:
    """Hra (Z nahoru, hledí +Y) → OBJ (Y nahoru, hledí +Z)."""
    x, y, z = v
    return (-x, z, y)


def obj_to_game(v) -> tuple[float, float, float]:
    """OBJ (Y nahoru, hledí +Z) → hra (Z nahoru, hledí +Y). Inverze `game_to_obj`."""
    x, y, z = v
    return (-x, z, y)


def bounds(verts) -> tuple[tuple, tuple]:
    xs, ys, zs = zip(*verts)
    return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))


def normalize(verts, height: float) -> tuple[float, tuple[float, float, float]]:
    """Měřítko a posun, které postaví síť (v osách hry) na zem: chodidla z = 0, střed půdorysu
    v x = y = 0, výška `height`. Vrátí (scale, offset); bod = (v + offset) * scale."""
    lo, hi = bounds(verts)
    if hi[2] - lo[2] <= 0:
        raise ValueError("síť nemá výšku")
    scale = height / (hi[2] - lo[2])
    return scale, (-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])


def apply_transform(verts, scale: float, offset) -> list[tuple[float, float, float]]:
    ox, oy, oz = offset
    return [((x + ox) * scale, (y + oy) * scale, (z + oz) * scale) for x, y, z in verts]


def check_upright(verts) -> None:
    """Postava v osách hry musí být nejvyšší ve svislé ose; jinak jsou osy OBJ prohozené."""
    lo, hi = bounds(verts)
    dx, dy, dz = (h - l for h, l in zip(hi, lo))
    if dz < max(dx, dy):
        raise ValueError(f"postava neleží svisle (rozměry v osách hry {dx:.2f} × {dy:.2f} × {dz:.2f}): "
                         "OBJ musí mít Y nahoru (ZBrush: Tool > Export, viz art/source/zbrush/README.md)")


# --- čtení a zápis OBJ --------------------------------------------------------------------

def parse_obj(text: str) -> ObjMesh:
    """Vrcholy, plochy a skupiny `g` z OBJ. UV, normály, materiály a polypaint (`#MRGB`)
    ignoruje. Indexy ploch převede na 0-based (záporné = relativní od konce)."""
    mesh = ObjMesh()
    group = DEFAULT_GROUP
    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        tag, _, rest = line.partition(" ")
        if tag == "v":
            parts = rest.split()
            if len(parts) < 3:
                raise ValueError(f"řádek {lineno}: vrchol potřebuje 3 souřadnice")
            mesh.verts.append((float(parts[0]), float(parts[1]), float(parts[2])))
        elif tag == "g":
            group = rest.strip() or DEFAULT_GROUP
        elif tag == "f":
            idx = []
            for token in rest.split():
                i = int(token.split("/")[0])
                idx.append(i - 1 if i > 0 else len(mesh.verts) + i)
            if len(idx) < 3:
                raise ValueError(f"řádek {lineno}: plocha má méně než 3 vrcholy")
            if any(not 0 <= i < len(mesh.verts) for i in idx):
                raise ValueError(f"řádek {lineno}: plocha ukazuje na neexistující vrchol")
            mesh.faces.append(tuple(idx))
            mesh.groups.append(group)
    if not mesh.faces:
        raise ValueError("OBJ nemá žádné plochy")
    return mesh


def mrgb_lines(colors: list[tuple[int, int, int]], per_line: int = 64) -> list[str]:
    """Polypaint ZBrushe v OBJ: řádky `#MRGB` po 64 vrcholech, každý 8 hex číslic
    (maska ff, R, G, B). Pořadí = pořadí vrcholů."""
    lines = []
    for start in range(0, len(colors), per_line):
        chunk = colors[start:start + per_line]
        lines.append("#MRGB " + "".join(f"ff{r:02x}{g:02x}{b:02x}" for r, g, b in chunk))
    return lines


def format_obj(mesh: ObjMesh, header: list[str] = (), vertex_colors=None) -> str:
    """OBJ text: komentáře `header`, vrcholy, volitelně polypaint, plochy se skupinami `g`
    (nový `g` při každé změně skupiny, pořadí ploch zůstává)."""
    out = [f"# {h}" for h in header]
    out += [f"v {x:.6f} {y:.6f} {z:.6f}" for x, y, z in mesh.verts]
    if vertex_colors is not None:
        out += mrgb_lines(vertex_colors)
    current = None
    for face, group in zip(mesh.faces, mesh.groups):
        if group != current:
            out.append(f"g {group}")
            current = group
        out.append("f " + " ".join(str(i + 1) for i in face))
    return "\n".join(out) + "\n"


# --- topologie ------------------------------------------------------------------------

def face_key(face) -> tuple[int, ...]:
    """Plocha nezávisle na tom, kterým vrcholem začíná (orientace zůstává)."""
    k = face.index(min(face))
    return tuple(face[k:]) + tuple(face[:k])


def match_topology(human: ObjMesh, zombie: ObjMesh) -> list[int]:
    """Ověří, že zombie je tatáž síť jako člověk (stejné vrcholy v tom samém pořadí, stejné
    plochy), a vrátí pro každou plochu člověka index stejné plochy zombie (ZBrush může
    plochy v souboru seřadit jinak podle skupin). Jinak TopologyError s návodem."""
    hint = ("Po ZRemesheru se topologie nesmí měnit (žádný Dynamesh, ZRemesher, Divide ani "
            "Delete Hidden na zombie); zombie dělej jako Layer/Morph na téže síti. Viz "
            "art/source/zbrush/README.md.")
    if len(human.verts) != len(zombie.verts):
        raise TopologyError(f"jiný počet vrcholů: člověk {len(human.verts)}, zombie "
                            f"{len(zombie.verts)}. {hint}")
    if len(human.faces) != len(zombie.faces):
        raise TopologyError(f"jiný počet ploch: člověk {len(human.faces)}, zombie "
                            f"{len(zombie.faces)}. {hint}")
    where = {face_key(f): i for i, f in enumerate(zombie.faces)}
    order, missing = [], 0
    for f in human.faces:
        i = where.get(face_key(f))
        if i is None:
            missing += 1
        order.append(i)
    if missing:
        raise TopologyError(f"{missing} z {len(human.faces)} ploch člověka zombie nemá "
                            f"(stejný počet vrcholů, ale jiné pořadí nebo propojení). {hint}")
    return order


def max_shift(a, b) -> tuple[float, int]:
    """Největší posun vrcholu mezi dvěma sítěmi stejné topologie: (vzdálenost, index)."""
    best, at = 0.0, -1
    for i, (p, q) in enumerate(zip(a, b)):
        d = math.dist(p, q)
        if d > best:
            best, at = d, i
    return best, at


# --- triangulace ----------------------------------------------------------------------

def triangulate(faces, verts) -> tuple[list[tuple[int, int, int]], list[int]]:
    """Trojúhelníky a ke každému index zdrojové plochy. Čtyřúhelník se dělí kratší úhlopříčkou
    (podle `verts`, u postav vždy tvar člověka, ať je zombie rozdělená stejně), n-úhelník
    vějířem z prvního vrcholu. Když by kratší úhlopříčka dala trojúhelník, který v síti už je
    (záhyb sítě, dvě plochy na stejných vrcholech), použije se druhá úhlopříčka."""
    taken = {frozenset(f) for f in faces if len(f) == 3}
    tris, src = [], []
    for fi, f in enumerate(faces):
        if len(f) == 4:
            a, b, c, d = f
            ac = ((a, b, c), (a, c, d))
            bd = ((a, b, d), (b, c, d))
            new = ac if math.dist(verts[a], verts[c]) <= math.dist(verts[b], verts[d]) else bd
            if any(frozenset(t) in taken for t in new):
                new = bd if new is ac else ac
        else:
            new = tuple((f[0], f[k], f[k + 1]) for k in range(1, len(f) - 1))
        taken.update(frozenset(t) for t in new)
        tris.extend(new)
        src.extend([fi] * len(new))
    return tris, src


def used_vertices(faces) -> list[int]:
    """Indexy vrcholů, které nějaká plocha používá, vzestupně (osamocené vrcholy vypadnou)."""
    return sorted({i for f in faces for i in f})


# --- skupiny a barvy ------------------------------------------------------------------

def group_summary(mesh: ObjMesh, verts=None) -> dict[str, dict]:
    """Skupina → počet ploch a těžiště (v souřadnicích `verts`, výchozí jsou vrcholy OBJ)."""
    verts = verts or mesh.verts
    acc: dict[str, list] = {}
    for f, g in zip(mesh.faces, mesh.groups):
        c = [sum(verts[i][k] for i in f) / len(f) for k in range(3)]
        a = acc.setdefault(g, [0, 0.0, 0.0, 0.0])
        a[0] += 1
        for k in range(3):
            a[k + 1] += c[k]
    return {g: {"faces": n, "center": (sx / n, sy / n, sz / n)}
            for g, (n, sx, sy, sz) in sorted(acc.items())}


def group_colors(groups: list[str], colors: dict[str, str], label: str,
                 summary: dict | None = None) -> list[str]:
    """Barva z palety pro každou plochu podle jejího polygroupu. Chybí-li skupina v mapování,
    ValueError se seznamem chybějících skupin (počet ploch a výška těžiště, ať jde poznat,
    co to je)."""
    missing = sorted(set(groups) - set(colors))
    if missing:
        rows = []
        for g in missing:
            info = (summary or {}).get(g)
            rows.append(f"'{g}'" + (f" ({info['faces']} ploch, těžiště z = {info['center'][2]:.2f} m)"
                                    if info else ""))
        raise ValueError(f"{label}: skupiny bez barvy v params.colors: {', '.join(rows)}. "
                         f"Známé: {sorted(colors)}")
    return [colors[g] for g in groups]


# --- sousedství a rozlití hlasů (příprava vstupu i úklid skupin) ------------------------

def face_adjacency(faces) -> list[list[int]]:
    """Sousedé každé plochy přes společnou hranu."""
    by_edge: dict[tuple[int, int], list[int]] = {}
    for fi, f in enumerate(faces):
        for k in range(len(f)):
            a, b = f[k], f[(k + 1) % len(f)]
            by_edge.setdefault((min(a, b), max(a, b)), []).append(fi)
    adj: list[list[int]] = [[] for _ in faces]
    for fs in by_edge.values():
        for a in fs:
            adj[a].extend(n for n in fs if n != a)
    return adj


def diffuse(votes: list[list[float]], adj: list[list[int]], passes: int) -> list[list[float]]:
    """Rozlije hlasy do okolí: plocha = průměr sebe a sousedů přes hranu (`passes` kol).
    Bodový šum textury zmizí, velké oblasti oblečení zůstanou."""
    for _ in range(passes):
        new = []
        for fi, row in enumerate(votes):
            acc = list(row)
            for n in adj[fi]:
                for k, v in enumerate(votes[n]):
                    acc[k] += v
            d = len(adj[fi]) + 1
            new.append([v / d for v in acc])
        votes = new
    return votes


def clean_islands(keys: list[str], adj: list[list[int]], min_size: int,
                  keep: frozenset | set = frozenset()) -> list[str]:
    """Souvislé ostrůvky jedné skupiny menší než `min_size` ploch převezmou nejčastější
    skupinu okolí. Skupiny v `keep` (malé záměrné detaily, např. oči) zůstávají."""
    keys = list(keys)
    for _ in range(3):
        seen = [False] * len(keys)
        changed = False
        for start in range(len(keys)):
            if seen[start]:
                continue
            island, stack = [], [start]
            seen[start] = True
            while stack:
                fi = stack.pop()
                island.append(fi)
                for n in adj[fi]:
                    if not seen[n] and keys[n] == keys[start]:
                        seen[n] = True
                        stack.append(n)
            if len(island) >= min_size or keys[start] in keep:
                continue
            members = set(island)
            around = [keys[n] for fi in island for n in adj[fi] if n not in members]
            if around:
                best = max(sorted(set(around)), key=around.count)
                for fi in island:
                    keys[fi] = best
                changed = True
        if not changed:
            break
    return keys


def vertex_majority(faces, keys: list[str], n_verts: int) -> list[str | None]:
    """Skupina každého vrcholu = nejčastější skupina jeho ploch (shoda podle abecedy)."""
    seen: list[list[str]] = [[] for _ in range(n_verts)]
    for f, k in zip(faces, keys):
        for i in f:
            seen[i].append(k)
    return [max(sorted(set(s)), key=s.count) if s else None for s in seen]


# --- návrh mapování po exportu z ZBrushe ---------------------------------------------

def suggest_groups(ref: ObjMesh, mesh: ObjMesh, cell: float = 0.05) -> dict[str, tuple[str, float]]:
    """Ke každé skupině `mesh` (export ze ZBrushe) navrhne skupinu vstupu `ref` podle polohy:
    každá plocha hlasuje skupinou nejbližší plochy vstupu (těžiště, mřížka `cell`).
    Obě sítě se nejdřív postaví na zem a srovnají na stejnou výšku, takže nevadí jiné měřítko
    nebo posun exportu. Vrátí skupina → (skupina vstupu, podíl hlasů). Pomůže, když ZBrush jména
    skupin nezachová."""
    def centers(m):
        game = [obj_to_game(v) for v in m.verts]
        verts = apply_transform(game, *normalize(game, 1.8))
        return [tuple(sum(verts[i][k] for i in f) / len(f) for k in range(3)) for f in m.faces]

    rc = centers(ref)
    grid: dict[tuple, list[int]] = {}
    for i, c in enumerate(rc):
        grid.setdefault(tuple(int(math.floor(v / cell)) for v in c), []).append(i)
    votes: dict[str, dict[str, int]] = {}
    for c, g in zip(centers(mesh), mesh.groups):
        cx, cy, cz = (int(math.floor(v / cell)) for v in c)
        best, best_d = None, float("inf")
        for r in range(0, 6):   # rozšiřuj okolí, dokud se nenajde soused
            for dx in range(-r, r + 1):
                for dy in range(-r, r + 1):
                    for dz in range(-r, r + 1):
                        if max(abs(dx), abs(dy), abs(dz)) != r:
                            continue
                        for i in grid.get((cx + dx, cy + dy, cz + dz), ()):
                            d = math.dist(c, rc[i])
                            if d < best_d:
                                best, best_d = i, d
            if best is not None and best_d <= r * cell:
                break
        if best is not None:
            v = votes.setdefault(g, {})
            v[ref.groups[best]] = v.get(ref.groups[best], 0) + 1
    out = {}
    for g, v in sorted(votes.items()):
        name = max(sorted(v), key=v.get)
        out[g] = (name, v[name] / sum(v.values()))
    return out
