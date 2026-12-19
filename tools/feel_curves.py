"""Křivky odezvy pohybu hráče (obálka ADSR podle Swinka, Game Feel kap. 7, obr. 7.15 „pevný“ a 7.16 „volný“)
ze záznamu pokusů (RunRecorder). Ukáže, jak rychle se postava po stisku rozjede, zastaví a otočí,
vůči hranicím 100 ms (okamžitá odezva) a 240 ms (korekční cyklus, Swink kap. 2).

Použití:
    python tools/feel_curves.py                         # nejnovější záznam hráče (ne bota) z user://runs
    python tools/feel_curves.py zaznam.jsonl            # zadaný záznam
    python tools/feel_curves.py --compare a.jsonl b.jsonl   # dva záznamy (např. preset P1 a P2) v jednom grafu

Výstup: docs/playtests/feel/<záznam>.html (u --compare <a>__vs__<b>.html), samostatné HTML s inline SVG.

Jak se křivka počítá: záznam nemá stisky kláves, jen vzorky hráče (pozice, režim pohybu) každých
`interval` s. Stisk / puštění se pozná podle změny režimu mezi dvěma vzorky (stand → walk ap.) a klade
se doprostřed mezi ně (nejistota ± interval / 2). Rychlost = posun mezi vzorky / čas, patří doprostřed
intervalu. Obrat o 180° se pozná z rychlosti (směr pohybu se do TURN_LOOKAHEAD vzorků otočí).
Presety: když záznam nese `preset` (v hlavičce `run`, v `attempt` nebo v události `k: "preset"`)
nebo slovník `tune`, křivky se seskupí podle něj.
"""
from __future__ import annotations

import argparse
import html
import json
import math
import os
import statistics
import sys
from dataclasses import dataclass, field
from pathlib import Path

from zdz_paths import ROOT

OUT = ROOT / "docs" / "playtests" / "feel"
DEFAULT_SOURCE = Path(os.environ.get("APPDATA", "")) / "Godot" / "app_userdata" / "Z Day Zero" / "runs"

# --- Prahy (ladit tady) ---
# Hranice odezvy podle Swinka (kap. 2): okamžitá odezva a korekční cyklus, s.
INSTANT = 0.100
CORRECTION = 0.240
# Podíl cílové rychlosti, který se počítá jako „rozjetý“ (stejně jako MoveMetrics.REACH ve hře).
REACH = 0.9
# Pod touto rychlostí (m/s) hráč stojí (MoveMetrics.REST).
REST_SPEED = 0.1
# Zastavení a obrat se počítají jen z pohybu aspoň touto rychlostí (m/s, MoveMetrics.TURN_MIN_SPEED).
MIN_MOVING_SPEED = 1.0
# Obrat: nový směr pohybu svírá se starým aspoň 150° (kosinus, MoveMetrics.REVERSE_COS) ...
REVERSE_COS = -0.866
# ... a otočí se nejvýš za tolik vzorků.
TURN_LOOKAHEAD = 4
# Rychlejší posun mezi vzorky je teleport (reset pokusu), m/s.
MAX_SPEED = 12.0
# Po přeskoku (událost `vault`) se tolik s nepočítá, postava letí po oblouku.
VAULT_BLOCK = 0.9
# Okno křivky kolem stisku: před a po, s.
PRE = 0.3
POST = {"start_walk": 1.0, "start_run": 1.0, "start_sprint": 1.2, "sprint": 1.2,
        "stop_walk": 0.8, "stop_run": 0.8, "stop_sprint": 0.8, "turn": 1.0}
# Výchozí rychlosti režimů (player.gd), když je ze záznamu nejde odhadnout, m/s.
DEFAULT_SPEEDS = {"sneak": 1.6, "walk": 3.5, "run": 4.5, "sprint": 6.5, "tired_run": 4.0}
# Cestovní rychlost režimu = tento percentil rychlostí, kdy režim trvá aspoň CRUISE_HOLD vzorků
# (percentil kvůli klouzání podél zdí a chůzi pozpátku).
CRUISE_PERCENTILE = 0.9
CRUISE_HOLD = 5
CRUISE_MIN_POINTS = 10

REST_MODES = ("stand", "stand_sneak")
MOVE_MODES = ("sneak", "walk", "run", "sprint", "tired_run")

KIND_TITLES = {
    "start_walk": "Rozjezd do chůze (z klidu)",
    "start_run": "Rozjezd do běhu (z klidu)",
    "start_sprint": "Rozjezd do sprintu (z klidu)",
    "sprint": "Přechod do sprintu (z chůze nebo běhu)",
    "stop_walk": "Zastavení z plné chůze (puštění směru)",
    "stop_run": "Zastavení z plného běhu (puštění směru)",
    "stop_sprint": "Zastavení z plného sprintu (puštění směru)",
    "turn": "Obrat o 180°",
}
KIND_ORDER = list(KIND_TITLES)
COLORS = ["#d9480f", "#1971c2", "#2f9e44", "#ae3ec9", "#f08c00", "#0c8599"]


@dataclass
class Point:
    """Rychlost hráče v intervalu mezi dvěma vzorky; `t` = střed intervalu, `mode` = režim na jeho konci."""
    t: float
    dt: float
    vx: float
    vz: float
    mode: str
    prev_mode: str
    attempt: int
    ok: bool = True

    @property
    def speed(self) -> float:
        return math.hypot(self.vx, self.vz)


@dataclass
class Event:
    kind: str
    t: float
    target: float
    group: str
    # Křivka (čas od stisku s, hodnota m/s) a body intervalů pro výpočet dráhy.
    curve: list[tuple[float, float]] = field(default_factory=list)
    spans: list[tuple[float, float, float]] = field(default_factory=list)


# --- Načtení ------------------------------------------------------------------------------------------

def read_rows(path: Path) -> list[dict]:
    rows = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line:
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError:
                continue  # Rozepsaný poslední řádek (hra ještě běží).
    return rows


def preset_label(row: dict) -> str | None:
    """Jméno presetu z řádku: `preset` (text), jinak otisk slovníku `tune` (seřazené klíče a hodnoty)."""
    name = row.get("preset")
    if isinstance(name, str) and name:
        return name.removesuffix(".json")
    tune = row.get("tune")
    if isinstance(tune, dict) and tune:
        parts = []
        for key in sorted(tune):
            short = key.split(".")[-1].removeprefix("tune_")
            parts.append(f"{short}={tune[key]:g}" if isinstance(tune[key], (int, float)) else f"{short}={tune[key]}")
        return ", ".join(parts)
    return None


def player_points(rows: list[dict], pid: int = 1) -> list[Point]:
    """Rychlosti hráče `pid` mezi po sobě jdoucími vzorky. Nepočítá přes hranici pokusu, chycení,
    přeskok a teleport (bod má `ok=False`)."""
    fields = ["id", "x", "z", "yaw", "mode"]
    blocks: list[tuple[float, float]] = []
    for r in rows:
        if r.get("k") == "run" and isinstance(r.get("player_fields"), list):
            fields = r["player_fields"]
        elif r.get("k") == "vault" and r.get("pid", pid) == pid:
            blocks.append((float(r["t"]), float(r["t"]) + VAULT_BLOCK))
    ix, iz, im = fields.index("x"), fields.index("z"), fields.index("mode")
    ig = fields.index("grabbed") if "grabbed" in fields else None
    samples = []
    for r in rows:
        if r.get("k") != "s":
            continue
        for p in r.get("p", []):
            if p[0] == pid:
                grabbed = bool(p[ig]) if ig is not None and ig < len(p) else False
                samples.append((float(r["t"]), int(r.get("a", 0)), float(p[ix]), float(p[iz]), str(p[im]), grabbed))
    points = []
    for (t0, a0, x0, z0, m0, g0), (t1, a1, x1, z1, m1, g1) in zip(samples, samples[1:]):
        dt = t1 - t0
        if dt <= 0.0:
            continue
        vx, vz = (x1 - x0) / dt, (z1 - z0) / dt
        ok = a0 == a1 and not g0 and not g1 and math.hypot(vx, vz) <= MAX_SPEED \
            and not any(b0 - 1e-6 <= t1 and t0 <= b1 + 1e-6 for b0, b1 in blocks)
        points.append(Point((t0 + t1) / 2.0, dt, vx, vz, m1, m0, a1, ok))
    return points


def group_at(rows: list[dict], fallback: str) -> list[tuple[float, str]]:
    """Časová osa presetů: [(od kdy, jméno)]. Bez presetu v záznamu jedna položka `fallback`."""
    timeline = [(-math.inf, fallback)]
    for r in rows:
        if r.get("k") in ("run", "attempt", "preset"):
            label = preset_label(r)
            if label is not None:
                timeline.append((float(r.get("t", 0.0)), label))
    return timeline


def _group_for(timeline: list[tuple[float, str]], t: float) -> str:
    name = timeline[0][1]
    for since, label in timeline:
        if since <= t:
            name = label
    return name


def has_preset(rows: list[dict]) -> bool:
    return any(r.get("k") in ("run", "attempt", "preset") and preset_label(r) is not None for r in rows)


# --- Výpočet ------------------------------------------------------------------------------------------

def percentile(values: list[float], q: float) -> float:
    s = sorted(values)
    if not s:
        return math.nan
    pos = q * (len(s) - 1)
    lo = math.floor(pos)
    hi = min(lo + 1, len(s) - 1)
    return s[lo] + (s[hi] - s[lo]) * (pos - lo)


def cruise_speeds(points: list[Point]) -> dict[str, float]:
    """Cestovní rychlost každého režimu ze záznamu (percentil, když režim trvá), jinak DEFAULT_SPEEDS."""
    by_mode: dict[str, list[float]] = {}
    run_len = 0
    for i, p in enumerate(points):
        run_len = run_len + 1 if i > 0 and p.mode == points[i - 1].mode and p.ok else (1 if p.ok else 0)
        if p.ok and run_len >= CRUISE_HOLD:
            by_mode.setdefault(p.mode, []).append(p.speed)
    out = dict(DEFAULT_SPEEDS)
    for mode, speeds in by_mode.items():
        if mode in MOVE_MODES and len(speeds) >= CRUISE_MIN_POINTS:
            out[mode] = percentile(speeds, CRUISE_PERCENTILE)
    return out


def classify(prev_mode: str, mode: str) -> str | None:
    """Druh události podle změny režimu mezi dvěma vzorky (obrat se pozná jinak, `find_turns`)."""
    if prev_mode in REST_MODES and mode in ("walk", "run", "sprint"):
        return "start_" + mode
    if prev_mode in ("walk", "run", "sneak") and mode == "sprint":
        return "sprint"
    if prev_mode in ("walk", "run", "sprint") and mode in REST_MODES:
        return "stop_" + prev_mode
    return None


def _cut(points: list[Point], center: int, te: float, post: float, keep, value) -> tuple[list, list]:
    """Body kolem `center` v okně [te - PRE, te + post]. Před stiskem se bere vše platné ve stejném
    pokusu, po stisku jen dokud platí `keep(p)`. Vrací (křivka, intervaly (od, do, rychlost))."""
    attempt = points[center].attempt
    curve, spans = [], []
    i = center - 1
    while i >= 0 and points[i].ok and points[i].attempt == attempt and points[i].t >= te - PRE - 1e-9:
        curve.insert(0, (points[i].t - te, value(points[i])))
        i -= 1
    i = center
    while i < len(points) and points[i].ok and points[i].attempt == attempt and points[i].t <= te + post + 1e-9:
        p = points[i]
        if i > center and not keep(p):
            break
        curve.append((p.t - te, value(p)))
        spans.append((p.t - p.dt / 2.0 - te, p.t + p.dt / 2.0 - te, p.speed))
        i += 1
    return curve, spans


def find_mode_events(points: list[Point], cruise: dict[str, float], timeline: list[tuple[float, str]]) -> list[Event]:
    """Rozjezdy, přechody do sprintu a zastavení podle změny režimu. Stisk = střed intervalu se změnou.
    Rozjezd jen z klidu (< REST_SPEED), zastavení a přechod do sprintu jen z plné rychlosti předchozího
    režimu (>= REACH × cestovní), jinak by křivky míchaly klouzání podél zdí a ťuknutí."""
    events = []
    for i, p in enumerate(points):
        kind = classify(p.prev_mode, p.mode)
        if kind is None or not p.ok or i == 0 or not points[i - 1].ok:
            continue
        before = points[i - 1]
        if kind.startswith("start_") and before.speed >= REST_SPEED:
            continue
        if (kind.startswith("stop_") or kind == "sprint") \
                and before.speed < max(MIN_MOVING_SPEED, REACH * cruise.get(p.prev_mode, 0.0)):
            continue
        te = p.t
        if kind.startswith("stop_"):
            target = cruise.get(p.prev_mode, before.speed)
            keep = lambda q: q.mode in REST_MODES  # noqa: E731
        else:
            target = cruise.get(p.mode, DEFAULT_SPEEDS.get(p.mode, 1.0))
            mode = p.mode
            keep = lambda q, m=mode: q.mode == m  # noqa: E731
        curve, spans = _cut(points, i, te, POST[kind], keep, lambda q: q.speed)
        events.append(Event(kind, te, target, _group_for(timeline, te), curve, spans))
    return events


def find_turns(points: list[Point], cruise: dict[str, float], timeline: list[tuple[float, str]]) -> list[Event]:
    """Obrat o 180° z rychlosti: bod `j` jede směrem d aspoň MIN_MOVING_SPEED, další bod už zpomaluje
    a do TURN_LOOKAHEAD bodů se jede opačně (kosinus <= REVERSE_COS), celou dobu v pohybu.
    Okamžik obratu = konec intervalu `j`. Hodnota křivky = rychlost ve směru nového pohybu (záporná = ještě couvá)."""
    events = []
    j = 0
    while j < len(points) - 1:
        p = points[j]
        if not (p.ok and p.mode in MOVE_MODES and p.speed >= MIN_MOVING_SPEED):
            j += 1
            continue
        dx, dz = p.vx / p.speed, p.vz / p.speed
        nxt = points[j + 1]
        if not nxt.ok or nxt.vx * dx + nxt.vz * dz >= REACH * p.speed:
            j += 1
            continue
        found = None
        for k in range(j + 1, min(j + 1 + TURN_LOOKAHEAD, len(points))):
            q = points[k]
            if not q.ok or q.attempt != p.attempt or q.mode not in MOVE_MODES:
                break
            if q.speed >= MIN_MOVING_SPEED and (q.vx * dx + q.vz * dz) / q.speed <= REVERSE_COS:
                found = k
                break
        if found is None:
            j += 1
            continue
        q = points[found]
        nx, nz = q.vx / q.speed, q.vz / q.speed
        te = p.t + p.dt / 2.0
        target = cruise.get(q.mode, DEFAULT_SPEEDS.get(q.mode, 1.0))
        curve, spans = _cut(points, j + 1, te, POST["turn"], lambda r: r.mode in MOVE_MODES,
                            lambda r: r.vx * nx + r.vz * nz)
        events.append(Event("turn", te, target, _group_for(timeline, te), curve, spans))
        j = found + 1
    return events


def detect(rows: list[dict], group: str) -> tuple[list[Event], dict[str, float]]:
    """Všechny události záznamu a odhad cestovních rychlostí. `group` = jméno skupiny bez presetu."""
    points = player_points(rows)
    cruise = cruise_speeds(points)
    timeline = group_at(rows, group)
    events = find_mode_events(points, cruise, timeline) + find_turns(points, cruise, timeline)
    events.sort(key=lambda e: e.t)
    return events, cruise


def interpolate(curve: list[tuple[float, float]], t: float) -> float | None:
    """Hodnota křivky v čase `t` lineárně mezi body; mimo rozsah None."""
    if not curve or t < curve[0][0] - 1e-9 or t > curve[-1][0] + 1e-9:
        return None
    for (t0, v0), (t1, v1) in zip(curve, curve[1:]):
        if t0 - 1e-9 <= t <= t1 + 1e-9:
            return v0 if t1 == t0 else v0 + (v1 - v0) * (t - t0) / (t1 - t0)
    return curve[0][1]


def aggregate(curves: list[list[tuple[float, float]]], grid: list[float]) -> list[dict]:
    """Průměr a medián křivek na společné mřížce času (jen kde křivka sahá, `n` = kolik jich tam je)."""
    out = []
    for t in grid:
        vals = [v for c in curves if (v := interpolate(c, t)) is not None]
        out.append({"t": t, "n": len(vals), "mean": statistics.fmean(vals) if vals else None,
                    "median": statistics.median(vals) if vals else None})
    return out


def grid_for(kind: str, step: float) -> list[float]:
    n_pre = round(PRE / step)
    n_post = round(POST[kind] / step)
    return [round(i * step, 4) for i in range(-n_pre, n_post + 1)]


def time_to_reach(curve: list[tuple[float, float]], level: float) -> float | None:
    """První čas >= 0, kdy křivka dosáhne `level` (lineárně mezi body). Je-li nad už v čase 0, vrací 0."""
    at0 = interpolate(curve, 0.0)
    pts = [(0.0, at0)] if at0 is not None else []
    pts += [(t, v) for t, v in curve if t > 0.0]
    if not pts:
        return None
    if pts[0][1] >= level:
        return pts[0][0]
    for (ta, va), (tb, vb) in zip(pts, pts[1:]):
        if vb >= level:
            return ta + (level - va) * (tb - ta) / (vb - va)
    return None


def time_to_drop(curve: list[tuple[float, float]], level: float) -> float | None:
    """První čas >= 0, kdy křivka klesne na `level` nebo pod (lineárně mezi body)."""
    return time_to_reach([(t, -v) for t, v in curve], -level)


def distance_after(spans: list[tuple[float, float, float]], stop_speed: float = REST_SPEED) -> float | None:
    """Dráha od okamžiku 0 do prvního intervalu pod `stop_speed` (rychlost v intervalu je konstantní,
    interval přes 0 se počítá jen z části po 0). None, když se v okně nezastavil."""
    dist = 0.0
    for t0, t1, speed in spans:
        if t1 <= 0.0:
            continue
        if speed < stop_speed:
            return dist
        dist += speed * (t1 - max(t0, 0.0))
    return None


def _median(values: list[float]) -> float | None:
    return statistics.median(values) if values else None


def summarize(events: list[Event], step: float) -> dict[tuple[str, str], dict]:
    """Pro každou dvojici (druh, skupina): počet, cílová rychlost, mediánová a průměrná křivka a čísla
    (medián přes události): `t90` čas na 90 % cíle (obrat ve směru nového pohybu), `t_stop` a `brake`
    u zastavení."""
    out: dict[tuple[str, str], dict] = {}
    keys = sorted({(e.kind, e.group) for e in events}, key=lambda k: (KIND_ORDER.index(k[0]), k[1]))
    for kind, group in keys:
        evs = [e for e in events if e.kind == kind and e.group == group]
        target = statistics.median(e.target for e in evs)
        s: dict = {"n": len(evs), "target": target,
                   "agg": aggregate([e.curve for e in evs], grid_for(kind, step)),
                   "curves": [e.curve for e in evs]}
        if kind.startswith("stop_"):
            s["t_stop"] = _median([x for e in evs if (x := time_to_drop(e.curve, REST_SPEED)) is not None])
            s["t10"] = _median([x for e in evs if (x := time_to_drop(e.curve, (1 - REACH) * e.target)) is not None])
            s["brake"] = _median([x for e in evs if (x := distance_after(e.spans)) is not None])
        else:
            s["t90"] = _median([x for e in evs if (x := time_to_reach(e.curve, REACH * e.target)) is not None])
        out[(kind, group)] = s
    return out


def game_metrics(rows: list[dict]) -> dict[str, float | None]:
    """Průměr přesných měření hry za pokusy (události `move`, pravidlo 89; -1 = nezměřeno)."""
    keys = ("t_run90", "t_sprint90", "brake_sprint", "t_turn180")
    vals: dict[str, list[float]] = {k: [] for k in keys}
    for r in rows:
        if r.get("k") == "move":
            for k in keys:
                v = r.get(k)
                if isinstance(v, (int, float)) and v >= 0:
                    vals[k].append(float(v))
    return {k: (statistics.fmean(v) if v else None) for k, v in vals.items()}


def verdict(seconds: float | None) -> str:
    """Slovní zařazení času vůči hranicím Swinka."""
    if seconds is None:
        return "nezměřeno"
    if seconds <= INSTANT:
        return "okamžitá (do 100 ms)"
    if seconds <= CORRECTION:
        return "do korekčního cyklu (100–240 ms)"
    return "pomalejší než korekční cyklus (nad 240 ms)"


# --- HTML ---------------------------------------------------------------------------------------------

def _ms(x: float | None) -> str:
    return "–" if x is None else f"{x * 1000:.0f} ms"


def _m(x: float | None) -> str:
    return "–" if x is None else f"{x:.2f} m"


def svg_chart(kind: str, groups: list[tuple[str, dict]], colors: dict[str, str], step: float) -> str:
    """Graf jednoho druhu události: tenké křivky jednotlivých událostí, plný medián, čárkovaný průměr,
    svislice 0 / 100 / 240 ms a vodorovná 90 % cíle pro každou skupinu."""
    w, h, ml, mr, mt, mb = 760, 300, 50, 16, 16, 34
    x0, x1 = -PRE, POST[kind]
    vals = [v for _, s in groups for c in s["curves"] for _, v in c] + [s["target"] for _, s in groups]
    y0 = min(0.0, min(vals)) if vals else 0.0
    y1 = max(vals) * 1.08 if vals else 1.0
    y0 = math.floor(y0)
    y1 = max(math.ceil(y1), y0 + 1)

    def px(t: float) -> float:
        return ml + (t - x0) / (x1 - x0) * (w - ml - mr)

    def py(v: float) -> float:
        return mt + (y1 - v) / (y1 - y0) * (h - mt - mb)

    out = [f'<svg viewBox="0 0 {w} {h}" width="{w}" height="{h}" xmlns="http://www.w3.org/2000/svg" '
           f'font-family="sans-serif" font-size="11">']
    # Mřížka a osy.
    t = math.ceil(x0 * 10) / 10
    while t <= x1 + 1e-9:
        out.append(f'<line x1="{px(t):.1f}" y1="{mt}" x2="{px(t):.1f}" y2="{h - mb}" stroke="#eee"/>')
        out.append(f'<text x="{px(t):.1f}" y="{h - mb + 14}" text-anchor="middle" fill="#666">{t:.1f}</text>')
        t = round(t + 0.1, 4)
    for v in range(int(y0), int(y1) + 1):
        out.append(f'<line x1="{ml}" y1="{py(v):.1f}" x2="{w - mr}" y2="{py(v):.1f}" stroke="#eee"/>')
        out.append(f'<text x="{ml - 6}" y="{py(v) + 4:.1f}" text-anchor="end" fill="#666">{v}</text>')
    out.append(f'<line x1="{ml}" y1="{py(0):.1f}" x2="{w - mr}" y2="{py(0):.1f}" stroke="#999"/>')
    out.append(f'<text x="{w - mr}" y="{h - 4}" text-anchor="end" fill="#666">čas od '
               f'{"puštění" if kind.startswith("stop_") else "stisku"} (s)</text>')
    out.append(f'<text x="4" y="{mt + 4}" fill="#666">m/s</text>')
    # Hranice odezvy.
    label0 = "puštění" if kind.startswith("stop_") else ("obrat" if kind == "turn" else "stisk")
    for tx, label, dash in ((0.0, label0, ""), (INSTANT, "100 ms", "5,4"), (CORRECTION, "240 ms", "5,4")):
        out.append(f'<line x1="{px(tx):.1f}" y1="{mt}" x2="{px(tx):.1f}" y2="{h - mb}" stroke="#333" '
                   f'stroke-dasharray="{dash}"/>')
        out.append(f'<text x="{px(tx) + 3:.1f}" y="{mt + 10}" fill="#333">{label}</text>')
    for group, s in groups:
        c = colors[group]
        level = REACH * s["target"]
        out.append(f'<line x1="{ml}" y1="{py(level):.1f}" x2="{w - mr}" y2="{py(level):.1f}" stroke="{c}" '
                   f'stroke-dasharray="2,3"/>')
        out.append(f'<text x="{w - mr - 2}" y="{py(level) - 3:.1f}" text-anchor="end" fill="{c}">90 % '
                   f'{"výchozí " if kind.startswith("stop_") else ""}rychlosti ({level:.2f} m/s)</text>')
        for curve in s["curves"]:
            pts = " ".join(f"{px(t):.1f},{py(v):.1f}" for t, v in curve if x0 - 1e-9 <= t <= x1 + 1e-9)
            out.append(f'<polyline points="{pts}" fill="none" stroke="{c}" stroke-opacity="0.13"/>')
        med = [(a["t"], a["median"]) for a in s["agg"] if a["median"] is not None]
        mean = [(a["t"], a["mean"]) for a in s["agg"] if a["mean"] is not None]
        if med:
            # Výplň pod mediánem jako na obr. 7.15 a 7.16.
            area = f"{px(med[0][0]):.1f},{py(0):.1f} " + " ".join(f"{px(t):.1f},{py(v):.1f}" for t, v in med) \
                + f" {px(med[-1][0]):.1f},{py(0):.1f}"
            out.append(f'<polygon points="{area}" fill="{c}" fill-opacity="0.08"/>')
            out.append('<polyline points="' + " ".join(f"{px(t):.1f},{py(v):.1f}" for t, v in med)
                       + f'" fill="none" stroke="{c}" stroke-width="2.5"/>')
            for t, v in med:
                out.append(f'<circle cx="{px(t):.1f}" cy="{py(v):.1f}" r="2.5" fill="{c}"/>')
        if mean:
            out.append('<polyline points="' + " ".join(f"{px(t):.1f},{py(v):.1f}" for t, v in mean)
                       + f'" fill="none" stroke="{c}" stroke-width="1.5" stroke-dasharray="6,3"/>')
    out.append("</svg>")
    return "\n".join(out)


def _numbers(kind: str, group: str, s: dict, color: str) -> str:
    cells = [f'<td><span class="sw" style="background:{color}"></span>{html.escape(group)}</td>',
             f"<td>{s['n']}</td>", f"<td>{s['target']:.2f} m/s</td>"]
    if kind.startswith("stop_"):
        cells += [f"<td>pod 10 %: {_ms(s['t10'])}, klid: {_ms(s['t_stop'])}</td>",
                  f"<td>brzdná dráha {_m(s['brake'])}</td>", f"<td>{verdict(s['t10'])}</td>"]
    else:
        what = "obrat (90 % v novém směru)" if kind == "turn" else "čas na 90 %"
        cells += [f"<td>{what}: {_ms(s['t90'])}</td>", "<td></td>", f"<td>{verdict(s['t90'])}</td>"]
    return "<tr>" + "".join(cells) + "</tr>"


def render_html(title: str, sources: list[dict], summary: dict[tuple[str, str], dict], step: float) -> str:
    """Celá stránka: graf a čísla pro každý druh události, přesná čísla hry a poznámka o přesnosti."""
    groups_all = sorted({g for _, g in summary}, key=lambda g: [x for _, x in summary].index(g))
    colors = {g: COLORS[i % len(COLORS)] for i, g in enumerate(groups_all)}
    parts = [f"<!doctype html><html lang='cs'><head><meta charset='utf-8'><title>{html.escape(title)}</title>",
             "<style>body{font-family:sans-serif;max-width:820px;margin:24px auto;color:#222}"
             "h2{margin-top:32px;font-size:17px}table{border-collapse:collapse;font-size:13px;margin:6px 0}"
             "td,th{border-bottom:1px solid #ddd;padding:3px 8px;text-align:left}"
             ".sw{display:inline-block;width:10px;height:10px;margin-right:6px;border-radius:2px}"
             ".note{background:#fff8e1;border-left:3px solid #f0b400;padding:6px 10px;font-size:13px}"
             ".legend{font-size:12px;color:#555}</style></head><body>",
             f"<h1>Křivky odezvy pohybu</h1><p>{html.escape(title)}</p>"]
    parts.append("<p class='legend'>Obálka ADSR podle Swinka (<i>Game Feel</i>, kap. 7, obr. 7.15 pevný, "
                 "7.16 volný). Plná čára = medián, čárkovaná = průměr, slabé čáry = jednotlivé události. "
                 "Svislice 100 ms (okamžitá odezva) a 240 ms (korekční cyklus, kap. 2).</p>")
    parts.append("<table><tr><th>Záznam</th><th>Skupina</th><th>Interval vzorků</th><th>Preset v záznamu</th>"
                 "<th>Cestovní rychlost chůze / běhu / sprintu</th></tr>")
    for src in sources:
        c = src["cruise"]
        parts.append(f"<tr><td>{html.escape(src['name'])}</td><td>{html.escape(src['group'])}</td>"
                     f"<td>{src['interval'] * 1000:.0f} ms</td><td>{'ano' if src['preset'] else 'ne'}</td>"
                     f"<td>{c['walk']:.2f} / {c['run']:.2f} / {c['sprint']:.2f} m/s</td></tr>")
    parts.append("</table>")
    step_ms = step * 1000
    parts.append(f"<p class='note'>Přesnost: záznam má vzorek jen každých {step_ms:.0f} ms a nemá stisky kláves. "
                 f"Stisk se pozná podle změny režimu a klade se doprostřed mezi vzorky (± {step_ms / 2:.0f} ms), "
                 "rychlost je průměr za interval. Všechno pod jedním intervalem je proto odhad, přesná čísla "
                 "jsou v tabulce „Měření hry“ dole.</p>")
    for kind in KIND_ORDER:
        groups = [(g, summary[(kind, g)]) for g in groups_all if (kind, g) in summary]
        if not groups:
            continue
        parts.append(f"<h2>{KIND_TITLES[kind]}</h2>")
        parts.append(svg_chart(kind, groups, colors, step))
        parts.append("<table><tr><th>Skupina</th><th>Počet</th><th>Cíl</th><th>Čas</th><th>Dráha</th>"
                     "<th>Vůči hranicím</th></tr>")
        parts += [_numbers(kind, g, s, colors[g]) for g, s in groups]
        parts.append("</table>")
    parts.append("<h2>Měření hry (přesné, za každý snímek fyziky, pravidlo 89)</h2>")
    parts.append("<table><tr><th>Záznam</th><th>Z klidu na 90 % běhu</th><th>Z klidu na 90 % sprintu</th>"
                 "<th>Brzdná dráha ze sprintu</th><th>Obrat o 180°</th></tr>")
    for src in sources:
        g = src["game"]
        parts.append(f"<tr><td>{html.escape(src['name'])}</td><td>{_ms(g['t_run90'])}</td>"
                     f"<td>{_ms(g['t_sprint90'])}</td><td>{_m(g['brake_sprint'])}</td><td>{_ms(g['t_turn180'])}</td></tr>")
    parts.append("</table><p class='legend'>„Z klidu na 90 % běhu“ hra počítá jen z čistého rozjezdu do běhu "
                 "(Shift už při prvním kroku z klidu). Kdo z klidu jde a Shift zmáčkne později, má tu „–“.</p>")
    parts.append("</body></html>")
    return "\n".join(parts)


# --- Vstup a výstup -----------------------------------------------------------------------------------

def is_bot_run(path: Path) -> bool:
    """Záznam bota (`tests/bot_runner.gd`) má v řádku `attempt` pole `scenario`."""
    with path.open(encoding="utf-8") as f:
        for _, line in zip(range(40), f):
            if '"k":"attempt"' in line:
                return '"scenario"' in line
    return False


def latest_player_run(folder: Path) -> Path:
    for f in sorted(folder.glob("*.jsonl"), reverse=True):
        if not is_bot_run(f):
            return f
    raise SystemExit(f"V {folder} není žádný záznam hráče.")


def build(paths: list[Path], out: Path) -> tuple[Path, dict, list[dict]]:
    """Načte záznamy, spočítá křivky a zapíše HTML. U víc souborů je skupina = jméno souboru
    (nebo `soubor: preset`, když záznam preset nese)."""
    events: list[Event] = []
    sources = []
    step = 0.1
    for path in paths:
        rows = read_rows(path)
        header = next((r for r in rows if r.get("k") == "run"), {})
        step = float(header.get("interval", step))
        base = path.stem
        evs, cruise = detect(rows, base if len(paths) > 1 else "záznam")
        if len(paths) > 1 and has_preset(rows):
            for e in evs:
                e.group = f"{base}: {e.group}" if e.group != base else base
        events += evs
        sources.append({"name": path.name, "group": base if len(paths) > 1 else "záznam", "interval": step,
                        "preset": has_preset(rows), "cruise": cruise, "game": game_metrics(rows)})
    summary = summarize(events, step)
    title = " vs ".join(p.name for p in paths)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(render_html(title, sources, summary, step), encoding="utf-8")
    return out, summary, sources


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("record", nargs="?", type=Path, help="záznam .jsonl (výchozí nejnovější záznam hráče)")
    parser.add_argument("--compare", nargs=2, type=Path, metavar=("A", "B"), help="porovnat dva záznamy")
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE, help="složka se záznamy pro výchozí volbu")
    args = parser.parse_args()
    if args.compare:
        paths = list(args.compare)
        out = OUT / f"{paths[0].stem}__vs__{paths[1].stem}.html"
    else:
        paths = [args.record or latest_player_run(args.source)]
        out = OUT / f"{paths[0].stem}.html"
    for p in paths:
        if not p.is_file():
            raise SystemExit(f"Záznam {p} neexistuje.")
    out, summary, _ = build(paths, out)
    for (kind, group), s in summary.items():
        if kind.startswith("stop_"):
            line = f"pod 10 % {_ms(s['t10'])}, brzdná dráha {_m(s['brake'])}"
        else:
            line = f"90 % {_ms(s['t90'])}"
        print(f"{KIND_TITLES[kind]} [{group}] n={s['n']}: {line}")
    try:
        print(f"✔ {out.relative_to(ROOT)}")
    except ValueError:
        print(f"✔ {out}")


if __name__ == "__main__":
    main()
