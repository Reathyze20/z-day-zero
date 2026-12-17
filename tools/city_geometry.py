"""Geometrie pro přípravu města (0.0.4b, docs/design/mesto.md): zjednodušení půdorysu na pravé
úhly (ADR 0004), bod v mnohoúhelníku, těžiště, dlaždice. Čistá logika, jen stdlib (bez shapely).

Souřadnice: metry od středu města, +x východ, +y jih. Mnohoúhelník = seznam bodů bez opakovaného
posledního bodu.
"""
from __future__ import annotations

import math

Pt = tuple[float, float]
Ring = list[Pt]

# Zjednodušený půdorys smí mít plochu jen v tomto poměru k původní, jinak se nahradí obdélníkem.
AREA_RATIO_MIN = 0.7
AREA_RATIO_MAX = 1.3


def open_ring(ring: list) -> Ring:
    """Bez opakovaného posledního bodu, jako n-tice."""
    pts = [(float(p[0]), float(p[1])) for p in ring]
    if len(pts) > 1 and math.dist(pts[0], pts[-1]) < 1e-9:
        pts.pop()
    return pts


def signed_area(ring: Ring) -> float:
    n = len(ring)
    return sum(ring[i][0] * ring[(i + 1) % n][1] - ring[(i + 1) % n][0] * ring[i][1] for i in range(n)) / 2


def area(ring: Ring) -> float:
    return abs(signed_area(ring))


def centroid(ring: Ring) -> Pt:
    """Těžiště plochy (u degenerovaného mnohoúhelníku průměr bodů)."""
    a = signed_area(ring)
    n = len(ring)
    if abs(a) < 1e-9:
        return sum(p[0] for p in ring) / n, sum(p[1] for p in ring) / n
    cx = cy = 0.0
    for i in range(n):
        x0, y0 = ring[i]
        x1, y1 = ring[(i + 1) % n]
        f = x0 * y1 - x1 * y0
        cx += (x0 + x1) * f
        cy += (y0 + y1) * f
    return cx / (6 * a), cy / (6 * a)


def point_in_ring(p: Pt, ring: Ring) -> bool:
    x, y = p
    inside = False
    n = len(ring)
    for i in range(n):
        x0, y0 = ring[i]
        x1, y1 = ring[(i + 1) % n]
        if (y0 > y) != (y1 > y) and x < x0 + (y - y0) * (x1 - x0) / (y1 - y0):
            inside = not inside
    return inside


def _rot(p: Pt, ang: float) -> Pt:
    c, s = math.cos(ang), math.sin(ang)
    return p[0] * c - p[1] * s, p[0] * s + p[1] * c


def dominant_angle(ring: Ring) -> float:
    """Směr hlavních stěn (rad, 0 až π/2): délkami vážený histogram směrů hran modulo 90° po 1°."""
    bins = [0.0] * 90
    n = len(ring)
    for i in range(n):
        dx = ring[(i + 1) % n][0] - ring[i][0]
        dy = ring[(i + 1) % n][1] - ring[i][1]
        length = math.hypot(dx, dy)
        if length < 1e-9:
            continue
        deg = math.degrees(math.atan2(dy, dx)) % 90.0
        bins[int(round(deg)) % 90] += length
    # Vyhlazení přes sousední stupně, ať šum měření nerozdělí jednu stěnu do dvou košů.
    smooth = [bins[(i - 1) % 90] + 2 * bins[i] + bins[(i + 1) % 90] for i in range(90)]
    return math.radians(max(range(90), key=lambda i: (smooth[i], -i)))


def _dp(points: list[Pt], tol: float) -> list[Pt]:
    if len(points) < 3:
        return points
    a, b = points[0], points[-1]
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    best, idx = -1.0, 0
    for i in range(1, len(points) - 1):
        p = points[i]
        if length < 1e-9:
            d = math.dist(p, a)
        else:
            d = abs(dy * (p[0] - a[0]) - dx * (p[1] - a[1])) / length
        if d > best:
            best, idx = d, i
    if best <= tol:
        return [a, b]
    return _dp(points[: idx + 1], tol)[:-1] + _dp(points[idx:], tol)


def simplify_closed(ring: Ring, tol: float) -> Ring:
    """Douglas–Peucker pro uzavřený mnohoúhelník (rozdělí se v nejvzdálenějším bodě od prvního)."""
    if len(ring) < 4:
        return list(ring)
    far = max(range(len(ring)), key=lambda i: math.dist(ring[0], ring[i]))
    first = _dp(ring[: far + 1], tol)
    second = _dp(ring[far:] + [ring[0]], tol)
    return first[:-1] + second[:-1]


def bounding_rect(ring: Ring, ang: float) -> Ring:
    """Obdélník kolem mnohoúhelníku v natočení `ang` (rad)."""
    rot = [_rot(p, -ang) for p in ring]
    x0, x1 = min(p[0] for p in rot), max(p[0] for p in rot)
    y0, y1 = min(p[1] for p in rot), max(p[1] for p in rot)
    return [_rot(p, ang) for p in [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]]


def _runs(pts: list[Pt]) -> list[list]:
    """Hrany seskupené do běhů stejného směru: [třída 'H'/'V', souřadnice, promítnutá délka]."""
    runs: list[list] = []
    n = len(pts)
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        dx, dy = b[0] - a[0], b[1] - a[1]
        if abs(dx) >= abs(dy):
            cls, coord, length = "H", (a[1] + b[1]) / 2, abs(dx)
        else:
            cls, coord, length = "V", (a[0] + b[0]) / 2, abs(dy)
        if length < 1e-9:
            continue
        runs.append([cls, coord, length])
    return _merge_same(runs)


def _merge_same(runs: list[list]) -> list[list]:
    """Sloučí sousední běhy stejného směru (i přes konec seznamu) s váženou souřadnicí."""
    changed = True
    while changed and len(runs) > 1:
        changed = False
        for i in range(len(runs)):
            j = (i + 1) % len(runs)
            if i != j and runs[i][0] == runs[j][0]:
                w = runs[i][2] + runs[j][2]
                coord = (runs[i][1] * runs[i][2] + runs[j][1] * runs[j][2]) / w if w > 0 else runs[i][1]
                runs[i] = [runs[i][0], coord, w]
                runs.pop(j)
                changed = True
                break
    return runs


def _edge_len(runs: list[list], i: int) -> float:
    n = len(runs)
    return abs(runs[i - 1][1] - runs[(i + 1) % n][1])


def is_simple(ring: Ring) -> bool:
    """Žádné dvě nesousední hrany se neprotínají."""
    n = len(ring)

    def cross(o: Pt, a: Pt, b: Pt) -> float:
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    for i in range(n):
        a, b = ring[i], ring[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            c, d = ring[j], ring[(j + 1) % n]
            d1, d2 = cross(c, d, a), cross(c, d, b)
            d3, d4 = cross(a, b, c), cross(a, b, d)
            if ((d1 > 0) != (d2 > 0)) and ((d3 > 0) != (d4 > 0)) and d1 * d2 < 0 and d3 * d4 < 0:
                return False
    return True


def rectilinear(ring: Ring, tol: float) -> Ring:
    """Půdorys zjednodušený na pravé úhly (ADR 0004) s tolerancí `tol` m.

    Natočí se do směru hlavních stěn, zjednoduší (Douglas–Peucker), hrany se zařadí na vodorovné
    a svislé, sousední stejného směru se sloučí a běhy kratší než `tol` zmizí. Když výsledek
    nemá aspoň 4 rohy, protíná se nebo se plochou liší o víc než 30 %, vrátí obdélník kolem.
    """
    pts = open_ring(ring)
    if len(pts) < 3:
        return pts
    ang = dominant_angle(pts)
    rot = simplify_closed([_rot(p, -ang) for p in pts], tol)
    runs = _runs(rot)
    while len(runs) > 4:
        short = min(range(len(runs)), key=lambda i: runs[i][2])
        if runs[short][2] >= tol:
            break
        runs.pop(short)
        runs = _merge_same(runs)
    # Skutečná délka hrany běhu je vzdálenost sousedních (kolmých) běhů; po sloučení může být
    # kratší než promítnutá délka, proto se krátké hrany odstraňují ještě podle ní.
    while len(runs) > 4:
        short = min(range(len(runs)), key=lambda i: _edge_len(runs, i))
        if _edge_len(runs, short) >= tol:
            break
        runs.pop(short)
        runs = _merge_same(runs)
    result: Ring | None = None
    if len(runs) >= 4 and len(runs) % 2 == 0:
        verts = []
        for i in range(len(runs)):
            r, s = runs[i], runs[(i + 1) % len(runs)]
            verts.append((s[1], r[1]) if r[0] == "H" else (r[1], s[1]))
        cand = [_rot(p, ang) for p in verts]
        ratio = area(cand) / max(area(pts), 1e-9)
        if AREA_RATIO_MIN <= ratio <= AREA_RATIO_MAX and is_simple(cand):
            result = cand
    if result is None:
        result = bounding_rect(pts, ang)
    return result


def tile_of(p: Pt, tile: float) -> tuple[int, int]:
    return math.floor(p[0] / tile), math.floor(p[1] / tile)


def flat(points: list[Pt], digits: int = 1) -> list[float]:
    """[(x, y), …] → [x, y, x, y, …] zaokrouhlené (menší soubor)."""
    return [round(c, digits) for p in points for c in p]


def dist_point_segment(p: Pt, a: Pt, b: Pt) -> float:
    dx, dy = b[0] - a[0], b[1] - a[1]
    ll = dx * dx + dy * dy
    if ll < 1e-12:
        return math.dist(p, a)
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / ll))
    return math.dist(p, (a[0] + t * dx, a[1] + t * dy))
