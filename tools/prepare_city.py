"""Příprava města pro hru (0.0.4b, docs/design/mesto.md): OSM (Overpass) + RÚIAN → zjednodušené
polygony → game/data/cities/<město>.city.json.gz. Hra nic nestahuje, čte jen tento soubor (ADR 0003).

Použití:
  python tools/prepare_city.py [--city dobris] [--simplify_tol 0.5] [--min_area 12] [--tile 100]
  python tools/prepare_city.py --city <název> --center <lat>,<lon> [--radius 1200]
  python tools/prepare_city.py <lat> <lon> [--radius 700]   # jen pracovní výstup RÚIAN (podklad /level)

Stažená data se ukládají do art/previews/city/<město>.{overpass,ruian}.json (cache, mimo git),
druhé spuštění je bez sítě. Data: © přispěvatelé OpenStreetMap (ODbL), RÚIAN © ČÚZK (CC BY 4.0).
Licenční záznam zapíše nástroj do docs/licenses/odbl.md.
Souřadnice: metry od středu města, +x východ, +y jih (= Godot x, z).
"""
from __future__ import annotations

import argparse
import gzip
import json
import math
import sys
import time
import unicodedata
import urllib.parse
import urllib.request
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import city_classify as cc
import city_geometry as cg
from zdz_paths import ART, GAME, ROOT

RUIAN_URL = "https://ags.cuzk.cz/arcgis/rest/services/RUIAN/MapServer/3/query"
FIELDS = "kod,cisladomovni,zpusobvyuzitikod,druhkonstrukcekod,pocetbytu,pocetpodlazi,zastavenaplocha"
PAGE = 1000
# Obecný User-Agent bez osobních údajů.
USER_AGENT = "z-day-zero-tools"
OVERPASS_URLS = (
    "https://overpass-api.de/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
)
CACHE = ART / "previews" / "city"
OUT_DIR = GAME / "data" / "cities"
ODBL = ROOT / "docs" / "licenses" / "odbl.md"
FORMAT = 1

# Známá města (pravidlo 1: město je parametr, Dobříš je jen výchozí hodnota).
# Kód obce z RÚIAN je alias pro --city.
CITIES: dict[str, dict[str, Any]] = {
    "dobris": {"name": "Dobříš", "kod": "540153", "center": (49.7817, 14.1698), "radius": 1200.0},
}

# Konstanty výřezu (sekce 7 specifikace; ve hře `CityMetrics`).
SLICE_SIZE = 400.0
CENTER_STEP = 50.0
MIN_BUILDINGS = 40
# Dveře (pravidlo 16): šířka otvoru a nejkratší stěna, na kterou se vejdou.
DOOR_W = 1.0
DOOR_MIN_EDGE = 1.4
# Vchod z OSM blíž než tolik k obvodu budovy se stane dveřmi.
ENTRANCE_SNAP = 2.0
# Budova s větší plochou dostane druhé dveře na jiné straně.
SECOND_DOOR_AREA = 250.0
# Ulice dál než tolik od stěny se pro „přivrácenou“ stěnu nehledá.
STREET_SEARCH = 60.0
GATE_HALF = 0.6


# --- Stažení a cache ------------------------------------------------------------------------------

def _bbox(lat: float, lon: float, radius_m: float) -> tuple[float, float, float, float]:
    dlat = radius_m / 110540
    dlon = radius_m / (111320 * math.cos(math.radians(lat)))
    return lat - dlat, lon - dlon, lat + dlat, lon + dlon


def overpass_query(lat: float, lon: float, radius_m: float) -> str:
    s, w, n, e = _bbox(lat, lon, radius_m)
    bb = f"({s:.6f},{w:.6f},{n:.6f},{e:.6f})"
    parts = [
        f'way["building"]{bb};', f'relation["building"]{bb};', f'way["highway"]{bb};',
        f'way["barrier"~"^(fence|wall|hedge|gate|retaining_wall|city_wall)$"]{bb};',
        f'node["barrier"="gate"]{bb};', f'node["entrance"]{bb};', f'node["amenity"]{bb};',
        f'way["amenity"~"^(parking|place_of_worship)$"]{bb};', f'way["place"="square"]{bb};',
        f'node["place"="square"]{bb};', f'way["leisure"="park"]{bb};', f'way["landuse"="grass"]{bb};',
    ]
    return "[out:json][timeout:180];(" + "".join(parts) + ");out geom;"


def fetch_overpass(query: str) -> list[dict]:
    """Stáhne dotaz z Overpass; při přetížení zkusí další server a čeká s rostoucí pauzou."""
    data = urllib.parse.urlencode({"data": query}).encode()
    wait = 10.0
    last_error = ""
    for _attempt in range(6):
        for url in OVERPASS_URLS:
            try:
                req = urllib.request.Request(url, data=data, headers={"User-Agent": USER_AGENT})
                with urllib.request.urlopen(req, timeout=300) as resp:
                    body = json.load(resp)
                if "elements" in body:
                    return body["elements"]
                last_error = str(body)[:200]
            except Exception as exc:  # noqa: BLE001 - síť: zkusit další server
                last_error = f"{url}: {exc}"
        print(f"[zdz-city] Overpass nedostupný ({last_error}), čekám {wait:.0f} s", file=sys.stderr)
        time.sleep(wait)
        wait *= 2
    raise SystemExit(f"Overpass nedostupný: {last_error}")


def fetch_ruian(lat: float, lon: float, radius_m: float) -> list[dict]:
    s, w, n, e = _bbox(lat, lon, radius_m)
    env = f"{w},{s},{e},{n}"
    out: list[dict] = []
    while True:
        query = urllib.parse.urlencode({
            "f": "json", "where": "1=1", "geometry": env, "geometryType": "esriGeometryEnvelope",
            "inSR": 4326, "outSR": 4326, "outFields": FIELDS, "returnGeometry": "true",
            "resultOffset": len(out), "resultRecordCount": PAGE,
        })
        req = urllib.request.Request(f"{RUIAN_URL}?{query}", headers={"User-Agent": USER_AGENT})
        data = json.load(urllib.request.urlopen(req, timeout=120))
        page = data.get("features", [])
        out += page
        if not page or not data.get("exceededTransferLimit"):
            return out


def ruian_buildings(features: list[dict], lat0: float, lon0: float) -> list[dict]:
    kx, ky = 111320 * math.cos(math.radians(lat0)), 110540
    result = []
    for f in features:
        a = f["attributes"]
        rings = f.get("geometry", {}).get("rings")
        if not rings:
            continue
        ring = [((x - lon0) * kx, -(y - lat0) * ky) for x, y in rings[0]]
        result.append({
            "kod": a["kod"], "cisla": a.get("cisladomovni") or "", "ring": ring,
            "zpusob": a.get("zpusobvyuzitikod"), "konstrukce": a.get("druhkonstrukcekod"),
            "byty": a.get("pocetbytu"), "podlazi": a.get("pocetpodlazi"),
        })
    return result


def prepare_ruian(lat: float, lon: float, radius_m: float) -> list[dict]:
    buildings = cc.merge_duplicates(ruian_buildings(fetch_ruian(lat, lon, radius_m), lat, lon))
    for b in buildings:
        b.update(cc.classify_building(b))
    return buildings


def _cached(path: Path, key: dict, fetch) -> Any:
    """Data z cache, když sedí klíč (střed, poloměr), jinak stáhne a uloží."""
    if path.exists():
        stored = json.loads(path.read_text(encoding="utf-8"))
        if stored.get("key") == key:
            return stored["data"]
    data = fetch()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({"key": key, "data": data}), encoding="utf-8")
    return data


# --- Zpracování OSM -------------------------------------------------------------------------------

def projector(lat0: float, lon0: float):
    kx, ky = 111320 * math.cos(math.radians(lat0)), 110540

    def proj(lat: float, lon: float) -> cg.Pt:
        return (lon - lon0) * kx, -(lat - lat0) * ky
    return proj


def parse_osm(elements: list[dict], proj) -> dict[str, list]:
    """Prvky Overpass (`out geom`) → budovy, ulice, bariéry, brány, vchody, plochy, body POI."""
    out: dict[str, list] = defaultdict(list)
    for el in elements:
        tags = el.get("tags", {})
        oid = f"{el['type'][0]}{el['id']}"
        if el["type"] == "node":
            p = proj(el["lat"], el["lon"])
            if tags.get("barrier") == "gate":
                out["gates"].append({"osm_id": oid, "id": el["id"], "pos": p})
            if "entrance" in tags:
                out["entrances"].append({"osm_id": oid, "pos": p})
            if tags.get("amenity") == "place_of_worship":
                out["worship"].append({"osm_id": oid, "pos": p, "name": tags.get("name", "")})
            elif tags.get("place") == "square":
                out["square_nodes"].append({"osm_id": oid, "pos": p, "name": tags.get("name", "")})
            elif "amenity" in tags:
                out["amenities"].append({"osm_id": oid, "pos": p, "kind": tags["amenity"]})
            continue
        geom = _geometry(el, proj)
        if geom is None:
            continue
        pts, node_ids = geom
        closed = len(pts) > 3 and math.dist(pts[0], pts[-1]) < 0.01
        if "building" in tags and closed:
            ring = cg.open_ring(pts)
            out["buildings"].append({"osm_id": oid, "tags": tags, "ring": ring})
            if tags.get("amenity") == "place_of_worship" or tags.get("building") in ("church", "chapel"):
                out["worship"].append({"osm_id": oid, "pos": cg.centroid(ring), "name": tags.get("name", "")})
            continue
        kind = cc.area_kind(tags)
        if kind is not None and closed:
            out["areas"].append({"osm_id": oid, "kind": kind, "ring": cg.open_ring(pts), "name": tags.get("name", "")})
            continue
        if tags.get("amenity") == "place_of_worship" and closed:
            out["worship"].append({"osm_id": oid, "pos": cg.centroid(cg.open_ring(pts)), "name": tags.get("name", "")})
            continue
        street = cc.street_class(tags)
        if street is not None:
            out["streets"].append({"osm_id": oid, "cls": street[0], "w": street[1], "pts": pts, "nodes": node_ids,
                                   "name": tags.get("name", ""), "main": tags.get("highway") in cc.MAIN_STREET})
            continue
        barrier = cc.barrier_kind(tags)
        if barrier is not None:
            out["barriers"].append({"osm_id": oid, "kind": barrier, "pts": pts, "nodes": node_ids})
    return out


def _geometry(el: dict, proj) -> tuple[list[cg.Pt], list[int]] | None:
    if el["type"] == "way" and el.get("geometry"):
        return [proj(g["lat"], g["lon"]) for g in el["geometry"]], list(el.get("nodes", []))
    if el["type"] == "relation":
        # Multipolygon budovy: největší vnější obrys (dvory se v greyboxu nestaví).
        best: list[cg.Pt] | None = None
        for m in el.get("members", []):
            if m.get("role") == "outer" and m.get("geometry"):
                pts = [proj(g["lat"], g["lon"]) for g in m["geometry"]]
                if len(pts) > 3 and (best is None or cg.area(cg.open_ring(pts)) > cg.area(cg.open_ring(best))):
                    best = pts
        return (best, []) if best else None
    return None


# --- Párování s RÚIAN -----------------------------------------------------------------------------

def pair_ruian(rings: list[cg.Ring], ruian: list[dict], cell: float = 50.0) -> list[dict | None]:
    """Ke každé budově OSM budova RÚIAN, jejíž těžiště leží uvnitř půdorysu (pravidlo 3).

    Víc kandidátů: největší půdorys RÚIAN (hlavní stavba), byty se sečtou. Bez páru None.
    """
    grid: dict[tuple[int, int], list[tuple[cg.Pt, dict]]] = defaultdict(list)
    for r in ruian:
        c = cg.centroid(cg.open_ring(r["ring"]))
        grid[cg.tile_of(c, cell)].append((c, r))
    result: list[dict | None] = []
    for ring in rings:
        xs, ys = [p[0] for p in ring], [p[1] for p in ring]
        t0, t1 = cg.tile_of((min(xs), min(ys)), cell), cg.tile_of((max(xs), max(ys)), cell)
        found = []
        for tx in range(t0[0], t1[0] + 1):
            for ty in range(t0[1], t1[1] + 1):
                for c, r in grid.get((tx, ty), []):
                    if cg.point_in_ring(c, ring):
                        found.append(r)
        if not found:
            result.append(None)
            continue
        main = max(found, key=lambda r: cg.area(cg.open_ring(r["ring"])))
        pair = dict(main)
        pair["byty"] = sum(r.get("byty") or 0 for r in found) or None
        result.append(pair)
    return result


# --- Dveře, křižovatky, orientační body, středy výřezu --------------------------------------------

class SegmentIndex:
    """Úseky ulic v mřížce (rychlé hledání nejbližší ulice)."""

    def __init__(self, polylines: list[list[cg.Pt]], cell: float = 50.0) -> None:
        self.cell = cell
        self.grid: dict[tuple[int, int], list[tuple[cg.Pt, cg.Pt]]] = defaultdict(list)
        for pts in polylines:
            for a, b in zip(pts, pts[1:]):
                t0 = cg.tile_of((min(a[0], b[0]), min(a[1], b[1])), cell)
                t1 = cg.tile_of((max(a[0], b[0]), max(a[1], b[1])), cell)
                for tx in range(t0[0], t1[0] + 1):
                    for ty in range(t0[1], t1[1] + 1):
                        self.grid[(tx, ty)].append((a, b))

    def nearest(self, p: cg.Pt, radius: float) -> float:
        best = math.inf
        r = int(math.ceil(radius / self.cell))
        tx, ty = cg.tile_of(p, self.cell)
        for dx in range(-r, r + 1):
            for dy in range(-r, r + 1):
                for a, b in self.grid.get((tx + dx, ty + dy), []):
                    best = min(best, cg.dist_point_segment(p, a, b))
        return best


def door_slots(ring: cg.Ring, streets: SegmentIndex, entrances: list[cg.Pt]) -> list[float]:
    """1–2 místa pro dveře (pravidlo 16): [x, y, nx, ny, …] = střed otvoru na stěně a vnější normála.

    Vchod z OSM u obvodu má přednost; jinak stěna přivrácená k nejbližší ulici, u velké budovy
    ještě druhá stěna na jinou stranu.
    """
    n = len(ring)
    ccw = cg.signed_area(ring) > 0
    edges = []
    for i in range(n):
        a, b = ring[i], ring[(i + 1) % n]
        length = math.dist(a, b)
        if length < DOOR_MIN_EDGE:
            continue
        dx, dy = (b[0] - a[0]) / length, (b[1] - a[1]) / length
        nrm = (dy, -dx) if ccw else (-dy, dx)
        edges.append((a, b, length, nrm))
    if not edges:
        return []
    doors: list[tuple[cg.Pt, cg.Pt]] = []
    for e in entrances:
        best = min(edges, key=lambda ed: cg.dist_point_segment(e, ed[0], ed[1]))
        if cg.dist_point_segment(e, best[0], best[1]) > ENTRANCE_SNAP or len(doors) >= 2:
            continue
        a, b, length, nrm = best
        t = ((e[0] - a[0]) * (b[0] - a[0]) + (e[1] - a[1]) * (b[1] - a[1])) / (length * length)
        margin = (DOOR_W / 2 + 0.1) / length
        t = max(margin, min(1 - margin, t))
        doors.append(((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])), nrm))
    if not doors:
        def street_dist(ed: tuple) -> tuple[float, float]:
            mid = ((ed[0][0] + ed[1][0]) / 2 + ed[3][0] * 0.5, (ed[0][1] + ed[1][1]) / 2 + ed[3][1] * 0.5)
            return streets.nearest(mid, STREET_SEARCH), -ed[2]
        ranked = sorted(edges, key=street_dist)
        first = ranked[0]
        doors.append((((first[0][0] + first[1][0]) / 2, (first[0][1] + first[1][1]) / 2), first[3]))
        if cg.area(ring) > SECOND_DOOR_AREA:
            for ed in ranked[1:]:
                if ed[3][0] * first[3][0] + ed[3][1] * first[3][1] < 0.5:
                    doors.append((((ed[0][0] + ed[1][0]) / 2, (ed[0][1] + ed[1][1]) / 2), ed[3]))
                    break
    return [round(v, 2) for (p, nrm) in doors for v in (p[0], p[1], nrm[0], nrm[1])]


def crossings(streets: list[dict]) -> list[cg.Pt]:
    """Křižovatky: uzel OSM sdílený aspoň dvěma ulicemi (ne pěšinami) → POI `corner` (pravidlo 30)."""
    count: Counter = Counter()
    pos: dict[int, cg.Pt] = {}
    for s in streets:
        if s["cls"] == "footway":
            continue
        for nid in set(s["nodes"]):
            count[nid] += 1
        for nid, p in zip(s["nodes"], s["pts"]):
            pos[nid] = p
    return [pos[nid] for nid, c in sorted(count.items()) if c >= 2]


def landmarks(parsed: dict[str, list]) -> list[dict]:
    """Orientační body (pravidlo 11): náměstí, kostel, hlavní ulice (body po ~25 m)."""
    out: list[dict] = []
    for sq in parsed.get("square_nodes", []):
        out.append({"kind": "square", "name": sq["name"], "osm_id": sq["osm_id"], "pts": [sq["pos"]]})
    for a in parsed.get("areas", []):
        if a["kind"] in ("square", "pedestrian"):
            out.append({"kind": "square", "name": a["name"], "osm_id": a["osm_id"], "pts": [cg.centroid(a["ring"])]})
    for s in parsed.get("streets", []):
        if "náměstí" in s["name"].lower():
            out.append({"kind": "square", "name": s["name"], "osm_id": s["osm_id"], "pts": _resample(s["pts"], 25.0)})
    for w in parsed.get("worship", []):
        out.append({"kind": "church", "name": w["name"], "osm_id": w["osm_id"], "pts": [w["pos"]]})
    for s in parsed.get("streets", []):
        if s["main"]:
            out.append({"kind": "main_street", "name": s["name"], "osm_id": s["osm_id"], "pts": _resample(s["pts"], 25.0)})
    return out


def _resample(pts: list[cg.Pt], step: float) -> list[cg.Pt]:
    out = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        d = math.dist(a, b)
        for i in range(1, int(d // step) + 1):
            t = i * step / d
            out.append((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])))
        out.append(b)
    return out


def candidate_centers(bounds: tuple[float, float, float, float], centroids: list[cg.Pt], marks: list[dict],
                      slice_size: float = SLICE_SIZE, step: float = CENTER_STEP,
                      min_buildings: int = MIN_BUILDINGS) -> list[cg.Pt]:
    """Středy výřezu po `step` m (pravidla 10, 11): výřez leží v datech, má aspoň `min_buildings`
    budov (těžiště) a aspoň jeden bod orientačního bodu. Mřížka je zarovnaná na násobky `step`."""
    half = slice_size / 2
    x0, y0, x1, y1 = bounds
    mark_pts = [p for m in marks for p in m["pts"]]
    out = []
    cx = math.ceil((x0 + half) / step) * step
    while cx <= x1 - half:
        cy = math.ceil((y0 + half) / step) * step
        while cy <= y1 - half:
            n = sum(1 for c in centroids if abs(c[0] - cx) <= half and abs(c[1] - cy) <= half)
            if n >= min_buildings and any(abs(p[0] - cx) <= half and abs(p[1] - cy) <= half for p in mark_pts):
                out.append((cx, cy))
            cy += step
        cx += step
    return out


# --- Sestavení souboru města ----------------------------------------------------------------------

def build_city(parsed: dict[str, list], ruian: list[dict], meta: dict[str, Any], simplify_tol: float = 0.5,
               min_area: float = 12.0, tile: float = 100.0) -> dict[str, Any]:
    """Soubor města (formát 1) ze zpracovaných dat OSM a RÚIAN."""
    raw = [b for b in parsed.get("buildings", []) if cg.area(b["ring"]) >= min_area]
    pairs = pair_ruian([b["ring"] for b in raw], ruian)
    street_index = SegmentIndex([s["pts"] for s in parsed.get("streets", [])])
    entrance_index: dict[tuple[int, int], list[cg.Pt]] = defaultdict(list)
    for e in parsed.get("entrances", []):
        entrance_index[cg.tile_of(e["pos"], 50.0)].append(e["pos"])
    buildings: list[dict] = []
    for b, pair in zip(raw, pairs):
        ring = cg.rectilinear(b["ring"], simplify_tol)
        if cg.area(ring) < min_area:
            continue
        if cg.signed_area(ring) < 0:
            ring = ring[::-1]
        tags = b["tags"]
        type_ = pair["type"] if pair is not None else cc.osm_building_type(tags)
        if cc.osm_building_type(tags) == "kostel":
            type_ = "kostel"
        tx, ty = cg.tile_of(cg.centroid(ring), 50.0)
        near = [e for dx in (-1, 0, 1) for dy in (-1, 0, 1) for e in entrance_index.get((tx + dx, ty + dy), [])]
        rec: dict[str, Any] = {
            "osm_id": b["osm_id"], "ruian": pair["kod"] if pair else None, "type": type_,
            "floors": cc.floors_for(type_, pair.get("podlazi") if pair else None, tags.get("building:levels")),
            "flats": cc.flats_for(type_, pair.get("byty") if pair else None),
            "ring": cg.flat(ring, 2), "doors": door_slots(ring, street_index, near),
        }
        if tags.get("name"):
            rec["name"] = tags["name"]
        buildings.append(rec)
    buildings.sort(key=lambda r: r["osm_id"])
    tiles: dict[str, list[int]] = defaultdict(list)
    xs: list[float] = []
    ys: list[float] = []
    centroids = []
    for i, b in enumerate(buildings):
        ring = list(zip(b["ring"][0::2], b["ring"][1::2]))
        c = cg.centroid(ring)
        centroids.append(c)
        tx, ty = cg.tile_of(c, tile)
        tiles[f"{tx},{ty}"].append(i)
        xs += [p[0] for p in ring]
        ys += [p[1] for p in ring]
    bounds = (min(xs), min(ys), max(xs), max(ys)) if xs else (0.0, 0.0, 0.0, 0.0)
    marks = landmarks(parsed)
    squares = [a["ring"] for a in parsed.get("areas", []) if a["kind"] in ("square", "pedestrian")]
    pois = [{"kind": "gate", "osm_id": g["osm_id"], "pos": cg.flat([g["pos"]])} for g in parsed.get("gates", [])]
    pois += [{"kind": "entrance", "osm_id": e["osm_id"], "pos": cg.flat([e["pos"]])} for e in parsed.get("entrances", [])]
    pois += [{"kind": "amenity", "osm_id": a["osm_id"], "pos": cg.flat([a["pos"]])} for a in parsed.get("amenities", [])
             if any(cg.point_in_ring(a["pos"], sq) for sq in squares)]
    return {
        "format": FORMAT, "city": meta["city"], "name": meta["name"], "origin": list(meta["origin"]),
        "tile": tile, "slice": SLICE_SIZE, "center_step": CENTER_STEP, "bounds": [round(v, 1) for v in bounds],
        "attribution": "© přispěvatelé OpenStreetMap (ODbL), RÚIAN © ČÚZK (CC BY 4.0)",
        "params": {"simplify_tol": simplify_tol, "min_area": min_area},
        "stats": dict(sorted(Counter(b["type"] for b in buildings).items())),
        "buildings": buildings,
        "tiles": dict(sorted(tiles.items())),
        "streets": [{"osm_id": s["osm_id"], "cls": s["cls"], "w": s["w"], "name": s["name"], "pts": cg.flat(s["pts"])}
                    for s in sorted(parsed.get("streets", []), key=lambda s: s["osm_id"])],
        "barriers": [{"osm_id": b["osm_id"], "kind": b["kind"], "pts": cg.flat(b["pts"])}
                     for b in sorted(parsed.get("barriers", []), key=lambda b: b["osm_id"]) if b["kind"] != "gate"]
                    + _gate_segments(parsed),
        "areas": [{"osm_id": a["osm_id"], "kind": a["kind"], "ring": cg.flat(a["ring"])}
                  for a in sorted(parsed.get("areas", []), key=lambda a: a["osm_id"])],
        "pois": pois,
        "crossings": cg.flat(crossings(parsed.get("streets", []))),
        "landmarks": [{"kind": m["kind"], "name": m["name"], "osm_id": m["osm_id"], "pts": cg.flat(m["pts"])} for m in marks],
        "centers": cg.flat(candidate_centers(bounds, centroids, marks), 0),
    }


def _gate_segments(parsed: dict[str, list]) -> list[dict]:
    """Branka (pravidlo 18): úsek ±0,6 m podél bariéry, na které uzel brány leží (i branka jako čára)."""
    out = [{"osm_id": b["osm_id"], "kind": "gate", "pts": cg.flat(b["pts"])}
           for b in parsed.get("barriers", []) if b["kind"] == "gate"]
    by_node: dict[int, tuple[cg.Pt, cg.Pt]] = {}
    for b in parsed.get("barriers", []):
        pts, ids = b["pts"], b.get("nodes", [])
        for i, nid in enumerate(ids):
            a = pts[max(0, i - 1)]
            c = pts[min(len(pts) - 1, i + 1)]
            if a != c:
                by_node[nid] = (a, c)
    for g in parsed.get("gates", []):
        if g["id"] not in by_node:
            continue
        a, c = by_node[g["id"]]
        d = math.dist(a, c)
        ux, uy = (c[0] - a[0]) / d, (c[1] - a[1]) / d
        p = g["pos"]
        seg = [(p[0] - ux * GATE_HALF, p[1] - uy * GATE_HALF), (p[0] + ux * GATE_HALF, p[1] + uy * GATE_HALF)]
        out.append({"osm_id": g["osm_id"], "kind": "gate", "pts": cg.flat(seg, 2)})
    return out


def write_city(path: Path, city: dict[str, Any]) -> int:
    """Uloží gz bez času v hlavičce (stejná data = stejné bajty). Vrátí velikost v bajtech."""
    raw = json.dumps(city, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    data = gzip.compress(raw, compresslevel=9, mtime=0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return len(data)


def write_odbl(path: Path, cities: list[dict[str, Any]]) -> None:
    """Licenční záznam (pravidlo 6)."""
    rows = "\n".join(f"| `{c['city']}` | {c['name']} | {c['buildings']} | {c['date']} |" for c in cities)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"""# Licence dat měst (ODbL, CC BY 4.0)

Soubory `game/data/cities/*.city.json.gz` vyrábí `tools/prepare_city.py` z těchto zdrojů:

- **OpenStreetMap**: budovy, ulice, bariéry, plochy, vchody a body zájmu.
  © přispěvatelé OpenStreetMap, licence [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
  Soubor města je odvozená databáze (Derivative Database) a šíří se pod ODbL. Každý prvek nese
  `osm_id` (typ a id prvku OSM, např. `w123456`), takže jde dohledat zdroj.
- **RÚIAN** (ČÚZK): počet podlaží, počet bytů a způsob využití budov.
  © ČÚZK, licence [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Budova nese `ruian` (kód stavebního objektu).

Úpravy: půdorysy zjednodušené na pravé úhly, malé stavby vynechané, souřadnice v metrech od středu
města. Hra ukazuje „© přispěvatelé OpenStreetMap“ v rohu obrazovky po celou hru.

| Město | Název | Budov | Staženo |
|---|---|---|---|
{rows}
""", encoding="utf-8")


def resolve_city(name: str, center: str | None, radius: float | None) -> dict[str, Any]:
    """`--city` jako klíč, název nebo kód obce ze `CITIES`; jiné město potřebuje `--center`."""
    for key, c in CITIES.items():
        if name.lower() in (key, c["name"].lower(), c["kod"]):
            return {"city": key, "name": c["name"], "origin": c["center"], "radius": radius or c["radius"]}
    if center is None:
        raise SystemExit(f"Neznámé město '{name}': zadej --center <lat>,<lon> (a případně --radius).")
    lat, lon = (float(v) for v in center.split(","))
    ascii_name = unicodedata.normalize("NFKD", name.lower()).encode("ascii", "ignore").decode()
    key = "".join(ch for ch in ascii_name if ch.isalnum()) or "mesto"
    return {"city": key, "name": name, "origin": (lat, lon), "radius": radius or 1200.0}


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser()
    ap.add_argument("latlon", nargs="*", type=float, help="lat lon: jen pracovní výstup RÚIAN (podklad /level)")
    ap.add_argument("--city", default="dobris")
    ap.add_argument("--center", help="lat,lon středu města (jen pro město mimo CITIES)")
    ap.add_argument("--radius", type=float)
    ap.add_argument("--simplify_tol", type=float, default=0.5)
    ap.add_argument("--min_area", type=float, default=12.0)
    ap.add_argument("--tile", type=float, default=100.0)
    ap.add_argument("--out", type=Path)
    args = ap.parse_args()
    if len(args.latlon) == 2:
        lat, lon = args.latlon
        buildings = prepare_ruian(lat, lon, args.radius or 700)
        out = args.out or CACHE / "mesto.json"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps({"center": [lat, lon], "radius": args.radius or 700, "buildings": buildings}), encoding="utf-8")
        print(f"[zdz-city] {len(buildings)} budov RÚIAN → {out}")
        return
    t0 = time.time()
    meta = resolve_city(args.city, args.center, args.radius)
    lat, lon = meta["origin"]
    key = {"center": [lat, lon], "radius": meta["radius"]}
    elements = _cached(CACHE / f"{meta['city']}.overpass.json", key,
                       lambda: fetch_overpass(overpass_query(lat, lon, meta["radius"])))
    ruian = _cached(CACHE / f"{meta['city']}.ruian.json", key, lambda: prepare_ruian(lat, lon, meta["radius"]))
    parsed = parse_osm(elements, projector(lat, lon))
    city = build_city(parsed, ruian, meta, args.simplify_tol, args.min_area, args.tile)
    out = args.out or OUT_DIR / f"{meta['city']}.city.json.gz"
    size = write_city(out, city)
    write_odbl(ODBL, [{"city": meta["city"], "name": meta["name"], "buildings": len(city["buildings"]),
                       "date": time.strftime("%Y-%m-%d")}])
    paired = sum(1 for b in city["buildings"] if b["ruian"] is not None)
    print(f"[zdz-city] {meta['name']}: {len(city['buildings'])} budov ({paired} s RÚIAN), {len(city['streets'])} ulic, "
          f"{len(city['barriers'])} bariér, {len(city['areas'])} ploch, {len(city['centers']) // 2} středů výřezu, "
          f"{size / 1024:.0f} kB → {out} ({time.time() - t0:.1f} s)")
    print("[zdz-city] typy budov:")
    for type_, n in city["stats"].items():
        print(f"   {type_:16s} {n:5d} {'#' * max(1, n // 25)}")


if __name__ == "__main__":
    main()
