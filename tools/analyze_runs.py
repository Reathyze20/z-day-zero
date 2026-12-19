"""Souhrn záznamů pokusů (RunRecorder ve hře) pro režiséra a producenta: co se v pokusech dělo
a automatické nálezy (kroužení, ztráta zblízka, konec hledání u hráče, zaseklá zombie, víc zombie).

Použití:
    python tools/analyze_runs.py                    # nejnovější záznam v docs/playtests/runs/
    python tools/analyze_runs.py soubor.jsonl       # zadaný záznam
    python tools/analyze_runs.py --since 2026-12-16 # všechny od data
    python tools/analyze_runs.py --latest --html    # navíc mapa shora .html (cesty, události, nálezy)
    python tools/analyze_runs.py --by-scenario --dir docs/playtests/runs/bots/<běh>  # tabulka po scénářích bota
    python tools/analyze_runs.py --since 2026-12-17 --heatmap CZ-7K3QX  # heatmapa města do docs/levels/seed_<SEED>.json

Výstup: docs/playtests/runs/<záznam>.md (max MAX_LINES řádků). Záznamy tam kopíruje
tools/export_runs.py. Formát řádku .jsonl: {"t": herní s, "a": pokus, "k": druh, ...};
vzorky "k":"s" mají pole hráčů "p" a zombie "z" podle player_fields/zombie_fields v hlavičce "run".
"""
from __future__ import annotations

import math
import argparse
import html
import json
import sys
from dataclasses import dataclass, field
from pathlib import Path

from zdz_paths import GAME, ROOT

RUNS = ROOT / "docs" / "playtests" / "runs"
# Scénáře bota (tools/bot_runs.py); odtud se berou cíle do tabulky --by-scenario.
BOT_SCENARIOS = GAME / "tests" / "bot_scenarios.json"

# --- Prahy automatických nálezů (ladit tady) ---
# Kroužení kolem překážky v CHASE: hráč se aspoň CIRCLE_TIME s drží v kruhu o poloměru
# CIRCLE_RADIUS m, urazí v něm aspoň CIRCLE_MIN_PATH m a zombie se k němu nedostane blíž než
# CIRCLE_CATCH_DIST m (na chycení).
CIRCLE_TIME = 5.0
CIRCLE_RADIUS = 3.5
CIRCLE_MIN_PATH = 8.0
CIRCLE_CATCH_DIST = 1.5
# Délka souhrnu .md (řádky na jeden soubor záznamu); nálezy, pokusy a poznámky se nad limit zkrátí.
MAX_LINES = 80
MAX_FINDINGS = 20
MAX_ATTEMPT_ROWS = 30
MAX_NOTES = 10
# Ztráta hráče zblízka: zombie v CHASE přestane vidět hráče blíž než tolik metrů.
CLOSE_LOSS_DIST = 4.0
# Hledání skončilo (SEARCH → WANDER), i když hráč byl blíž než tolik metrů.
SEARCH_END_NEAR_DIST = 6.0
# Zaseklá zombie: má cíl dál než STUCK_TARGET_DIST m, nerozhlíží se, a za STUCK_TIME s se posune
# méně než STUCK_MOVE m (zapotácení po zásahu trvá do ~2 s, proto 3 s).
STUCK_STATES = ("CHASE", "INVESTIGATE", "SEARCH")
STUCK_TIME = 3.0
STUCK_MOVE = 0.3
STUCK_TARGET_DIST = 1.5
# Boj s víc zombie: aspoň MULTI_MIN zombie v CHASE/ATTACK blíž než MULTI_DIST m, déle než MULTI_MIN_TIME s.
MULTI_MIN = 2
MULTI_DIST = 6.0
MULTI_MIN_TIME = 1.0
# Kmitání (pravidlo 88): víc než FLICKER_MAX přechodů CHASE <-> SEARCH jedné zombie za FLICKER_WINDOW s.
FLICKER_MAX = 2
FLICKER_WINDOW = 1.0


@dataclass
class Sample:
    t: float
    players: list[dict]
    zombies: list[dict]
    neighbours: list[str]


@dataclass
class Attempt:
    index: int
    quick: bool
    start: float
    end: float = 0.0
    outcome: str | None = None
    interval: float = 0.1
    samples: list[Sample] = field(default_factory=list)
    events: list[dict] = field(default_factory=list)
    # Bot (game/tests/bot_runner.gd): jméno a ID scénáře z katalogu docs/playtests/scenare.md, semínko.
    scenario: str | None = None
    sid: str | None = None
    seed: int | None = None
    # Celý řádek `attempt` (město: `city`, `city_seed`).
    tags: dict = field(default_factory=dict)


@dataclass
class Run:
    header: dict
    attempts: list[Attempt]

    @property
    def version(self) -> str:
        return str(self.header.get("version", "?"))


def parse(rows: list[dict]) -> Run:
    """Řádky záznamu na pokusy. Každý řádek `attempt` (start, F4, Shift+F4) začíná nový úsek."""
    header: dict = {}
    attempts: list[Attempt] = []
    pfields: list[str] = []
    zfields: list[str] = []
    last_t = 0.0
    for row in rows:
        kind = row.get("k")
        t = float(row.get("t", 0.0))
        last_t = max(last_t, t)
        if kind == "run":
            header = row
            pfields, zfields = row.get("player_fields", []), row.get("zombie_fields", [])
            continue
        if kind == "attempt":
            if attempts:
                attempts[-1].end = t
            attempts.append(Attempt(int(row.get("a", 0)), bool(row.get("quick", False)), t,
                                    interval=float(header.get("interval", 0.1)), scenario=row.get("scenario"),
                                    sid=row.get("sid"), seed=row.get("seed"), tags=row))
            continue
        if not attempts:
            continue
        cur = attempts[-1]
        if kind == "s":
            cur.samples.append(Sample(t, [dict(zip(pfields, p)) for p in row.get("p", [])],
                                      [dict(zip(zfields, z)) for z in row.get("z", [])], row.get("nb", [])))
        elif kind == "outcome":
            cur.outcome = cur.outcome or row.get("outcome")
            cur.events.append(row)
        elif kind != "end":
            cur.events.append(row)
    if attempts:
        attempts[-1].end = last_t
    return Run(header, attempts)


def combat(a: Attempt) -> dict:
    """Údery, zásahy, přerušené údery, zabití, sebrané a rozbité předměty, největší hluk podle zdroje."""
    count = {k: sum(1 for e in a.events if e["k"] == k) for k in ("swing", "hit", "swing_int", "kill", "break")}
    max_noise: dict[str, float] = {}
    for e in a.events:
        if e["k"] == "noise":
            src = str(e.get("src", "other"))
            max_noise[src] = max(max_noise.get(src, 0.0), e.get("r", 0.0))
    return {"swings": count["swing"], "hits": count["hit"], "interrupted": count["swing_int"],
            "kills": count["kill"], "broken": count["break"],
            "items": [e.get("item") for e in a.events if e["k"] == "pick"], "max_noise": max_noise}


def zombie_stats(a: Attempt) -> dict[int, dict]:
    """Pro každou zombie: čas ve stavech (s, vzorek = interval záznamu) a nejmenší vzdálenost od hráče."""
    out: dict[int, dict] = {}
    for s in a.samples:
        for z in s.zombies:
            st = out.setdefault(z["id"], {"states": {}, "min_dist": math.inf})
            st["states"][z["state"]] = st["states"].get(z["state"], 0.0) + a.interval
            if z.get("dist") is not None:
                st["min_dist"] = min(st["min_dist"], z["dist"])
    return out


def sight_losses(a: Attempt) -> list[dict]:
    """Ztráty zraku v CHASE: začátek (vidí → nevidí), délka, vzdálenost při ztrátě a co následovalo
    (`CHASE` = znovu uviděla, jiný stav = honička skončila, `-` = konec pokusu)."""
    open_: dict[int, dict] = {}
    prev: dict[int, dict] = {}
    out: list[dict] = []
    for s in a.samples:
        for z in s.zombies:
            zid, p = z["id"], prev.get(z["id"])
            loss = open_.get(zid)
            if loss is not None and (z["state"] != "CHASE" or z["sees"]):
                loss.update(dur=round(s.t - loss["t"], 2), then=z["state"])
                out.append(open_.pop(zid))
            elif loss is None and z["state"] == "CHASE" and not z["sees"] and p is not None \
                    and p["state"] == "CHASE" and p["sees"]:
                open_[zid] = {"zid": zid, "t": s.t, "dist": z.get("dist"), "then": "-"}
            prev[zid] = z
    for loss in open_.values():
        loss["dur"] = round(a.end - loss["t"], 2)
        out.append(loss)
    return sorted(out, key=lambda x: x["t"])


def _player_xz(s: Sample) -> tuple[float, float] | None:
    return (s.players[0]["x"], s.players[0]["z"]) if s.players else None


def searches(a: Attempt) -> list[dict]:
    """Úseky SEARCH: počet bodů hledání (změny cíle), jejich vzdálenost od hráče v okamžiku volby
    (`near`/`far`), vzdálenost zombie od hráče na konci a stav, do kterého přešla."""
    open_: dict[int, dict] = {}
    out: list[dict] = []
    for s in a.samples:
        player = _player_xz(s)
        for z in s.zombies:
            zid, cur = z["id"], open_.get(z["id"])
            if cur is not None and z["state"] != "SEARCH":
                cur.update(dur=round(s.t - cur["t"], 2), then=z["state"], end_dist=z.get("dist"))
                out.append(open_.pop(zid))
                continue
            if z["state"] != "SEARCH":
                continue
            if cur is None:
                cur = open_[zid] = {"zid": zid, "t": s.t, "points": 0, "near": None, "far": None,
                                    "then": "-", "end_dist": None, "_last": None}
            tgt = (z.get("tgt_x"), z.get("tgt_z"))
            if tgt[0] is not None and tgt != cur["_last"]:
                cur["_last"] = tgt
                cur["points"] += 1
                if player is not None:
                    d = round(math.hypot(tgt[0] - player[0], tgt[1] - player[1]), 2)
                    cur["near"] = d if cur["near"] is None else min(cur["near"], d)
                    cur["far"] = d if cur["far"] is None else max(cur["far"], d)
            cur["end_dist"] = z.get("dist")
    for cur in open_.values():
        cur["dur"] = round(a.end - cur["t"], 2)
        out.append(cur)
    for cur in out:
        cur.pop("_last", None)
    return sorted(out, key=lambda x: x["t"])


def finding(kind: str, t: float, text: str) -> dict:
    return {"kind": kind, "t": round(t, 2), "text": text}


def find_close_loss(a: Attempt) -> list[dict]:
    """Zombie v CHASE ztratí hráče zblízka (< CLOSE_LOSS_DIST m)."""
    return [finding("close_loss", x["t"], f"zombie {x['zid']} v CHASE ztratila hráče na {x['dist']:.1f} m "
                    f"(nevidí {x['dur']:.1f} s, pak {x['then']})")
            for x in sight_losses(a) if x["dist"] is not None and x["dist"] < CLOSE_LOSS_DIST]


def find_search_end_near(a: Attempt) -> list[dict]:
    """Zombie vzdá hledání (SEARCH → WANDER), přestože je hráč blíž než SEARCH_END_NEAR_DIST m."""
    return [finding("search_end_near", e["t"], f"zombie {e['zid']} vzdala hledání a hráč byl {e['dist']:.1f} m od ní")
            for e in a.events if e["k"] == "zstate" and e.get("from") == "SEARCH" and e.get("to") == "WANDER"
            and e.get("dist") is not None and e["dist"] < SEARCH_END_NEAR_DIST]


def find_stuck(a: Attempt) -> list[dict]:
    """Zombie se stavem s cílem stojí na místě (viz prahy STUCK_*)."""
    anchor: dict[int, tuple[float, float, float, str]] = {}  # zid -> (t, x, z, stav) začátku stání
    out: list[dict] = []

    def close(zid: int, t: float) -> None:
        start = anchor.pop(zid, None)
        if start is not None and t - start[0] >= STUCK_TIME:
            out.append(finding("stuck", start[0], f"zombie {zid} stojí {t - start[0]:.1f} s v {start[3]} "
                               f"u [{start[1]:.1f}; {start[2]:.1f}], cíl daleko"))

    for s in a.samples:
        for z in s.zombies:
            zid = z["id"]
            has_target = z["state"] in STUCK_STATES and z.get("tgt_x") is not None and not z.get("search_left")
            if has_target and math.hypot(z["tgt_x"] - z["x"], z["tgt_z"] - z["z"]) <= STUCK_TARGET_DIST:
                has_target = False
            start = anchor.get(zid)
            if not has_target:
                close(zid, s.t)
            elif start is None:
                anchor[zid] = (s.t, z["x"], z["z"], z["state"])
            elif math.hypot(z["x"] - start[1], z["z"] - start[2]) > STUCK_MOVE:
                close(zid, s.t)
                anchor[zid] = (s.t, z["x"], z["z"], z["state"])
    for zid in list(anchor):
        close(zid, a.end)
    return sorted(out, key=lambda f: f["t"])


def find_multi(a: Attempt) -> list[dict]:
    """Úseky, kdy hráče honí nebo drží víc zombie najednou (prahy MULTI_*)."""
    out: list[dict] = []
    start: float | None = None
    peak = 0

    def close(t: float) -> None:
        if start is not None and t - start >= MULTI_MIN_TIME:
            out.append(finding("multi", start, f"boj s {peak} zombie najednou, {t - start:.1f} s"))

    for s in a.samples:
        n = sum(1 for z in s.zombies if z["state"] in ("CHASE", "ATTACK")
                and z.get("dist") is not None and z["dist"] < MULTI_DIST)
        if n >= MULTI_MIN:
            if start is None:
                start, peak = s.t, n
            peak = max(peak, n)
        elif start is not None:
            close(s.t)
            start = None
    if start is not None:
        close(a.end)
    return out


def _circling_window(track: list[tuple]) -> bool:
    """`track` = [(t, px, pz, dist, sees)] jedné zombie v CHASE za okno CIRCLE_TIME."""
    cx = sum(p[1] for p in track) / len(track)
    cz = sum(p[2] for p in track) / len(track)
    if any(math.hypot(p[1] - cx, p[2] - cz) > CIRCLE_RADIUS for p in track):
        return False
    path = sum(math.hypot(b[1] - a[1], b[2] - a[2]) for a, b in zip(track, track[1:]))
    dists = [p[3] for p in track if p[3] is not None]
    return path >= CIRCLE_MIN_PATH and bool(dists) and min(dists) > CIRCLE_CATCH_DIST


def find_circling(a: Attempt) -> list[dict]:
    """Hráč krouží kolem překážky a zombie v CHASE ho nechytí (prahy CIRCLE_*)."""
    tracks: dict[int, list[list[tuple]]] = {}  # zid -> souvislé úseky CHASE
    last_chase: dict[int, bool] = {}
    for s in a.samples:
        player = _player_xz(s)
        for z in s.zombies:
            chasing = z["state"] == "CHASE" and player is not None
            if chasing:
                if not last_chase.get(z["id"]):
                    tracks.setdefault(z["id"], []).append([])
                tracks[z["id"]][-1].append((s.t, player[0], player[1], z.get("dist"), z["sees"]))
            last_chase[z["id"]] = chasing
    out: list[dict] = []
    for zid, segments in tracks.items():
        for seg in segments:
            episode: tuple[int, int] | None = None  # (index začátku, index konce)
            j = 0
            for i in range(len(seg)):
                j = max(j, i)
                while j < len(seg) and seg[j][0] - seg[i][0] < CIRCLE_TIME:
                    j += 1
                if j >= len(seg):
                    break
                if _circling_window(seg[i:j + 1]):
                    if episode is not None and i <= episode[1]:
                        episode = (episode[0], j)
                    else:
                        if episode is not None:
                            out.append(_circling_finding(zid, seg, episode))
                        episode = (i, j)
            if episode is not None:
                out.append(_circling_finding(zid, seg, episode))
    return sorted(out, key=lambda f: f["t"])


def _circling_finding(zid: int, seg: list[tuple], episode: tuple[int, int]) -> dict:
    part = seg[episode[0]:episode[1] + 1]
    cx = sum(p[1] for p in part) / len(part)
    cz = sum(p[2] for p in part) / len(part)
    blind = sum(1 for p in part if not p[4]) / len(part)
    dists = [p[3] for p in part if p[3] is not None]
    return finding("circling", part[0][0], f"hráč krouží kolem [{cx:.1f}; {cz:.1f}] {part[-1][0] - part[0][0]:.1f} s, "
                   f"zombie {zid} v CHASE nejblíž {min(dists):.1f} m, nevidí {blind:.0%} času")


def find_flicker(a: Attempt) -> list[dict]:
    """Zombie kmitá mezi CHASE a SEARCH (pravidlo 88): víc než FLICKER_MAX přechodů za FLICKER_WINDOW s.
    Jedna série těsně po sobě jdoucích přechodů = jeden nález."""
    times: dict[int, list[float]] = {}
    for e in a.events:
        if e["k"] == "zstate" and {e.get("from"), e.get("to")} == {"CHASE", "SEARCH"}:
            times.setdefault(e.get("zid"), []).append(e["t"])
    out: list[dict] = []
    for zid, ts in times.items():
        i = 0
        while i < len(ts):
            j = i
            while j + 1 < len(ts) and ts[j + 1] - ts[j] <= FLICKER_WINDOW:
                j += 1
            run = ts[i:j + 1]
            if any(sum(1 for u in run if t <= u <= t + FLICKER_WINDOW) > FLICKER_MAX for t in run):
                out.append(finding("flicker", run[0], f"zombie {zid} kmitá CHASE ↔ SEARCH: {len(run)} přechodů "
                                   f"za {run[-1] - run[0]:.1f} s"))
            i = j + 1
    return out


FINDERS = (find_circling, find_close_loss, find_search_end_near, find_stuck, find_multi, find_flicker)
KIND_LABEL = {"circling": "kroužení", "close_loss": "ztráta zblízka", "search_end_near": "konec hledání u hráče",
              "stuck": "zaseklá", "multi": "víc zombie", "flicker": "kmitání"}
NOISE_LABEL = {"hit": "zásah", "break": "rozbití", "drop": "pád", "step": "krok", "other": "jiný"}


def all_findings(a: Attempt) -> list[dict]:
    return sorted((f for finder in FINDERS for f in finder(a)), key=lambda f: f["t"])


def _trigger(a: Attempt, first: bool) -> str:
    if a.quick:
        return "Shift+F4"
    return "start" if first else "F4"


def _attempt_row(a: Attempt, first: bool, last: bool) -> str:
    c = combat(a)
    outcome = a.outcome or ("-" if last else "přerušen")
    items = ", ".join(str(i) for i in c["items"]) or "-"
    if c["broken"]:
        items += f" (rozb. {c['broken']})"
    noise = ", ".join(f"{NOISE_LABEL.get(k, k)} {v:g}" for k, v in
                      sorted(c["max_noise"].items(), key=lambda kv: list(NOISE_LABEL).index(kv[0])
                             if kv[0] in NOISE_LABEL else 99)) or "-"
    zs = zombie_stats(a)
    states: dict[str, float] = {}
    for st in zs.values():
        for k, v in st["states"].items():
            states[k] = states.get(k, 0.0) + v
    state_cell = ", ".join(f"{k} {v:.1f}" for k, v in sorted(states.items(), key=lambda kv: -kv[1])) or "-"
    if len(zs) > 1:
        state_cell = f"{len(zs)} zombie: " + state_cell
    dists = [st["min_dist"] for st in zs.values() if math.isfinite(st["min_dist"])]
    min_dist = f"{min(dists):.1f}" if dists else "-"
    losses = sight_losses(a)
    durations = ", ".join(f"{x['dur']:.1f}" for x in losses[:4]) + (", …" if len(losses) > 4 else "")
    loss_cell = f"{len(losses)}× ({durations} s)" if losses else "0"
    found = searches(a)
    if found:
        near = [x["near"] for x in found if x["near"] is not None]
        far = [x["far"] for x in found if x["far"] is not None]
        span = f", {min(near):.1f}–{max(far):.1f} m od hráče" if near else ""
        search_cell = f"{len(found)}×, bodů {sum(x['points'] for x in found)}{span}"
    else:
        search_cell = "-"
    return (f"| {a.index} | {_trigger(a, first)} | {outcome} | {a.end - a.start:.1f} | {a.start:.1f} | "
            f"{c['swings']}/{c['hits']}/{c['interrupted']}/{c['kills']} | {items} | {noise} | {state_cell} | "
            f"{min_dist} | {loss_cell} | {search_cell} |")


def night_stats(a: Attempt) -> dict:
    """Závěsy (zatažení/odhrnutí) a nárazy ve tmě v pokusu (0.0.9b, události `curtain` a `dark_bump`)."""
    drawn = sum(1 for e in a.events if e["k"] == "curtain" and e.get("covered"))
    opened = sum(1 for e in a.events if e["k"] == "curtain" and not e.get("covered"))
    bumps = sum(1 for e in a.events if e["k"] == "dark_bump")
    return {"drawn": drawn, "opened": opened, "bumps": bumps}


def hearing_stats(a: Attempt) -> dict:
    """Sluch po průchodech (0.0.11): slyšení přes průchod (`noise_via_passage`) a opakovaná hledání
    nedosažitelného cíle (`unreach_repeat`, cíl 0)."""
    via = sum(1 for e in a.events if e["k"] == "noise_via_passage")
    unreach = sum(1 for e in a.events if e["k"] == "unreach_repeat")
    return {"via": via, "unreach": unreach}


# Podráždění až do honu (zivy_svet F): CHASE do tolika s od dosažení úrovně 2.
IRRITATION_CHASE_WINDOW = 15.0


def irritation_stats(a: Attempt) -> dict:
    """Podráždění na úroveň 2, z nich až do honu, strhnutí a nejdelší řetěz strhnutí (zivy_svet F, musí být 1).
    Řetěz: strhnutá, která strhne další dřív, než se vrátí do WANDER, prodlužuje řetěz své strhávající."""
    irritated = [e for e in a.events if e["k"] == "irritated" and e.get("level") == 2]
    chases = [e for e in a.events if e["k"] == "zstate" and e.get("to") == "CHASE"]
    to_chase = sum(1 for e in irritated if any(c.get("zid") == e.get("zid")
                                               and e["t"] < c["t"] <= e["t"] + IRRITATION_CHASE_WINDOW for c in chases))
    depth: dict = {}
    pulls = 0
    chain_max = 0
    for e in a.events:
        if e["k"] == "zstate" and e.get("to") == "WANDER":
            depth.pop(e.get("zid"), None)
        elif e["k"] == "pulled":
            pulls += 1
            depth[e.get("zid")] = depth.get(e.get("by"), 0) + 1
            chain_max = max(chain_max, depth[e.get("zid")])
    return {"irritated": len(irritated), "to_chase": to_chase, "pulls": pulls, "chain_max": chain_max}
def body_stats(a: Attempt) -> dict:
    """Živý svět, tělo (0.0.11, F34): pády zombií celkem, podle příčiny a ve výhledu, zakopnutí, odstrčení.

    Pád z plotu je událost `climb` s `fell`; ta výhled hráče nenese, `in_view` počítá jen `zombie_fell`.
    """
    fell = [e for e in a.events if e["k"] == "zombie_fell"]
    fence = sum(1 for e in a.events if e["k"] == "climb" and e.get("fell"))
    return {"falls": len(fell) + fence, "wall": sum(1 for e in fell if e.get("cause") == "wall"),
            "trip_falls": sum(1 for e in fell if e.get("cause") == "trip"), "fence": fence,
            "in_view": sum(1 for e in fell if e.get("in_view")),
            "trips": sum(1 for e in a.events if e["k"] == "zombie_tripped"),
            "shoves": sum(1 for e in a.events if e["k"] == "zombie_shoved")}


def surroundings_stats(a: Attempt) -> dict:
    """Živý svět, levné okolí (0.0.11, D): spuštěné alarmy aut a série štěkání psa."""
    return {"alarms": sum(1 for e in a.events if e["k"] == "alarm_started"),
            "dog_series": sum(1 for e in a.events if e["k"] == "dog_barked")}


def render(run: Run, name: str) -> str:
    """Krátký souhrn záznamu pro AI i člověka (max MAX_LINES řádků)."""
    scene = Path(str(run.header.get("scene", ""))).stem or "?"
    total = (run.attempts[-1].end - run.attempts[0].start) if run.attempts else 0.0
    lines = [f"# Záznam {name} · v{run.version} · {scene}", "",
             f"Pokusů {len(run.attempts)}, {total:.0f} s herního času. `t` = herní s od startu záznamu "
             f"(stejné jako v .jsonl), `p` = číslo pokusu. Prahy nálezů: konstanty v tools/analyze_runs.py.", ""]
    found = [(a, f) for a in run.attempts for f in all_findings(a)]
    counts: dict[str, int] = {}
    for _, f in found:
        counts[f["kind"]] = counts.get(f["kind"], 0) + 1
    summary = ", ".join(f"{KIND_LABEL[k]} {v}" for k, v in counts.items()) or "žádné"
    lines += [f"## Nálezy: {summary}"] + ([""] if found else [])
    for a, f in found[:MAX_FINDINGS]:
        lines.append(f"- p{a.index} t {f['t']:.1f} **{KIND_LABEL[f['kind']]}**: {f['text']}")
    if len(found) > MAX_FINDINGS:
        lines.append(f"- … a dalších {len(found) - MAX_FINDINGS} (viz počty v nadpisu)")
    lines += ["", "## Pokusy", "",
              "| p | spuštění | výsledek | délka s | od t | údery/zás./přer./zab. | předměty | max hluk m "
              "| stavy zombie s | min vzd. m | ztráty zraku v CHASE | SEARCH |",
              "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    shown = run.attempts[-MAX_ATTEMPT_ROWS:]
    if len(run.attempts) > MAX_ATTEMPT_ROWS:
        lines.append(f"| … | prvních {len(run.attempts) - MAX_ATTEMPT_ROWS} vynecháno |||||||||||")
    for a in shown:
        lines.append(_attempt_row(a, a is run.attempts[0], a is run.attempts[-1]))
    nights = [night_stats(a) for a in run.attempts]
    if any(n["drawn"] or n["opened"] or n["bumps"] for n in nights):
        lines += ["", f"Závěsy: zataženo {sum(n['drawn'] for n in nights)}×, odhrnuto "
                      f"{sum(n['opened'] for n in nights)}×; nárazů ve tmě {sum(n['bumps'] for n in nights)}×."]
    hearing = [hearing_stats(a) for a in run.attempts]
    if any(h["via"] or h["unreach"] for h in hearing):
        lines += ["", f"Sluch po průchodech: slyšeno přes průchod {sum(h['via'] for h in hearing)}×, opakované "
                      f"hledání nedosažitelného cíle {sum(h['unreach'] for h in hearing)}× (cíl 0)."]
    irr = [irritation_stats(a) for a in run.attempts]
    if any(i["irritated"] or i["pulls"] for i in irr):
        lines += ["", f"Podráždění na úroveň 2: {sum(i['irritated'] for i in irr)}×, až do honu "
                      f"{sum(i['to_chase'] for i in irr)}×; strhnutí {sum(i['pulls'] for i in irr)}×, nejdelší řetěz "
                      f"{max(i['chain_max'] for i in irr)}."]
    body = [body_stats(a) for a in run.attempts]
    if any(any(b.values()) for b in body):
        tot = {k: sum(b[k] for b in body) for k in body[0]}
        lines += ["", f"Pády zombií: {tot['falls']} (o zeď {tot['wall']}, zakopnutím {tot['trip_falls']}, "
                      f"z plotu {tot['fence']}), ve výhledu {tot['in_view']} (u plotu se výhled nezapisuje); "
                      f"zakopnutí {tot['trips']}×, odstrčení {tot['shoves']}×."]
    around = [surroundings_stats(a) for a in run.attempts]
    if any(r["alarms"] or r["dog_series"] for r in around):
        lines += ["", f"Levné okolí: spuštěné alarmy aut {sum(r['alarms'] for r in around)}×, "
                      f"série štěkání psa {sum(r['dog_series'] for r in around)}×."]
    notes = [(a, e) for a in run.attempts for e in a.events if e["k"] == "note"]
    if notes:
        lines += ["", "## Poznámky F2", ""]
        lines += [f"- p{a.index} t {e['t']:.1f}: {e.get('text', '')}" for a, e in notes[-MAX_NOTES:]]
        if len(notes) > MAX_NOTES:
            lines.append(f"- … a dalších {len(notes) - MAX_NOTES} dřív (celé v .jsonl, `\"k\":\"note\"`)")
    return "\n".join(lines[:MAX_LINES]) + "\n"


# --- Souhrn po scénářích bota (tools/bot_runs.py) ---
# Bot přesouvá zombie v čase startu pokusu; změny stavu do té doby nejsou „všimla si hráče“.
NOTICE_SETUP_WINDOW = 0.05
OUTCOMES = ("CAUGHT", "ESCAPED", "KILLED", "UNNOTICED", "TIMEOUT")
# Rvačka při chycení (0.0.3e+): výsledky rvačky a pokusu v režimu rvačky; mají vlastní tabulku, ne TIMEOUT.
GRAPPLE_OUTCOMES = ("ESCAPED_GRAB", "WOUNDED", "DEAD")


def by_scenario(runs: list[Run]) -> dict[str, list[Attempt]]:
    """Pokusy se jménem scénáře (řádek `attempt` od bota) seskupené podle scénáře, v pořadí výskytu.
    Pokusy bez jména (start scény, hraní člověka) se vynechají."""
    out: dict[str, list[Attempt]] = {}
    for run in runs:
        for a in run.attempts:
            if a.scenario:
                out.setdefault(a.scenario, []).append(a)
    return out


def _median(values: list[float]) -> float | None:
    if not values:
        return None
    v = sorted(values)
    mid = len(v) // 2
    return v[mid] if len(v) % 2 else (v[mid - 1] + v[mid]) / 2


def _until_end(a: Attempt) -> list[dict]:
    """Události pokusu do jeho konce (`outcome` nebo `bot_end`, ten řádek včetně). Co následuje, už je reset
    pro další pokus (přesun zombie, nová honička) a zapíše se před řádek `attempt` dalšího pokusu."""
    out: list[dict] = []
    for e in a.events:
        out.append(e)
        if e["k"] in ("outcome", "bot_end"):
            break
    return out


def _hit_reaction(e: dict) -> tuple[str, float | None]:
    """Reakce zombie na zásah a odhoz. Záznamy před sekcí 12 obrany pole `reaction` nemají: zapotácení
    (`stagger` > 0) se bere jako reakce s odhozem `kb`, jinak žádná reakce."""
    if "reaction" in e:
        kb = e.get("knockback_applied")
        return str(e["reaction"]), float(kb) if kb is not None else None
    if float(e.get("stagger") or 0.0) > 0.0:
        return "stagger", float(e["kb"]) if e.get("kb") is not None else None
    return "none", None


def _until_bot_end(a: Attempt) -> list[dict]:
    """Události do `bot_end` (včetně); bez něj do konce pokusu. Pro scénáře s `end_on_outcome` false, kde pokus
    po výsledku pokračuje (O4h: počítají se chycení i po prvním)."""
    out: list[dict] = []
    for e in a.events:
        out.append(e)
        if e["k"] == "bot_end":
            return out
    return _until_end(a)


def held_drift(a: Attempt) -> float | None:
    """Obrana 12.5: nejdál, kam se chycený hráč posunul (m) od prvního vzorku po prvním `grab` do `bot_end`
    (bez něj do konce pokusu). Bez chycení None. Držený hráč by měl stát (≤ 0,1 m)."""
    grab = next((e for e in a.events if e["k"] == "grab"), None)
    if grab is None:
        return None
    end = next((e["t"] for e in a.events if e["k"] == "bot_end"), a.end)
    pid = grab.get("pid")
    ref: tuple[float, float] | None = None
    drift = 0.0
    for smp in a.samples:
        if smp.t < grab["t"] or smp.t > end:
            continue
        p = next((pl for pl in smp.players if pl.get("id") == pid), None)
        if p is None:
            continue
        if ref is None:
            ref = (float(p["x"]), float(p["z"]))
        drift = max(drift, math.hypot(float(p["x"]) - ref[0], float(p["z"]) - ref[1]))
    return round(drift, 3) if ref is not None else None


def scenario_stats(attempts: list[Attempt]) -> dict:
    """Souhrn opakování jednoho scénáře: výsledky (bez výsledku = TIMEOUT, bot pokus ukončil limitem),
    medián času do chycení od startu pokusu, údery (zahájené, jako F3) a zásahy, ztráty zraku zblízka,
    v kolika pokusech zombie hledala (SEARCH) a v kolika hráče při hledání našla (SEARCH → CHASE),
    v kolika pokusech byl hráč chycen kteroukoli zombií (`grab`, i druhou z F5), v kolika si ho zombie
    všimla (WANDER → INVESTIGATE/CHASE po startu pokusu; přesun zombie botem při startu se nepočítá)
    a medián vzdálenosti v tu chvíli, a počty nálezů.
    Boj (sekce 12.8 obrany): kolik nezabíjejících zásahů mělo reakci (`stagger` / `flinch`), medián odhozu
    zapotácejících zásahů (`knockback_applied`), v kolika pokusech KILLED zombie před zabitím začala výpad
    a nejvíc chycení v jednom pokusu (do `bot_end`, i po výsledku). Obrana 12.5: největší posun drženého hráče.
    Cesta (pravidlo 93): návraty k odškrtnutému rohu (`wp_return`) a v kolika pokusech byly."""
    outcomes = {k: 0 for k in OUTCOMES}
    caught_t: list[float] = []
    notice_d: list[float] = []
    findings: dict[str, int] = {}
    s = {"sid": next((a.sid for a in attempts if a.sid), None), "n": len(attempts), "swings": 0, "hits": 0,
         "close_loss": 0, "searched": 0, "found_in_search": 0, "grabbed": 0, "noticed": 0,
         "nonkill_hits": 0, "reacted": 0, "killed_with_lunge": 0, "grabs_max": 0,
         "held_drift_max": None, "glimpsed": 0, "glimpse_t": [], "chase_t": [], "wall_glimpses": 0,
         "inv_total": 0, "inv_alerted": 0, "first_alert": {}, "alert_chase_t": [],
         "zones": [0, 0, 0], "trips": 0, "knockdowns": 0, "finishers": 0, "escaped_limping": 0,
         "kicks": 0, "escaped_tripped": 0, "wp_returns": 0, "wp_return_runs": 0}
    knockbacks: list[float] = []
    glimpse_angle: list[float] = []
    glimpse_dist: list[float] = []
    for a in attempts:
        outcome = a.outcome if a.outcome in outcomes or a.outcome in GRAPPLE_OUTCOMES else _worst_grapple(a)
        events = _until_end(a)
        if outcome in outcomes:
            outcomes[outcome] += 1
        if outcome == "CAUGHT":
            t = next((e["t"] for e in events if e["k"] == "outcome"), a.end)
            caught_t.append(round(t - a.start, 2))
        s["swings"] += sum(1 for e in events if e["k"] == "swing_start")
        s["hits"] += sum(1 for e in events if e["k"] == "hit")
        zstates = [e for e in events if e["k"] == "zstate"]
        s["searched"] += any(e.get("to") == "SEARCH" for e in zstates)
        s["found_in_search"] += any(e.get("from") == "SEARCH" and e.get("to") == "CHASE" for e in zstates)
        s["grabbed"] += any(e["k"] == "grab" for e in events)
        returns = sum(1 for e in events if e["k"] == "wp_return")
        s["wp_returns"] += returns
        s["wp_return_runs"] += returns > 0
        for e in events:
            if e["k"] != "hit" or e.get("killed"):
                continue
            s["nonkill_hits"] += 1
            reaction, kb = _hit_reaction(e)
            s["reacted"] += reaction in ("stagger", "flinch", "down")
            if reaction == "stagger" and kb is not None:
                knockbacks.append(kb)
        _zones(events, outcome, s)
        if outcome == "KILLED":
            kill_t = next((e["t"] for e in events if e["k"] == "outcome"), a.end)
            s["killed_with_lunge"] += any(e["k"] == "lunge" and e["t"] <= kill_t for e in events)
        s["grabs_max"] = max(s["grabs_max"], sum(1 for e in _until_bot_end(a) if e["k"] == "grab"))
        drift = held_drift(a)
        if drift is not None:
            s["held_drift_max"] = max(s["held_drift_max"] or 0.0, drift)
        notice = next((e for e in zstates if e["t"] > a.start + NOTICE_SETUP_WINDOW and e.get("from") == "WANDER"
                       and e.get("to") in ("INVESTIGATE", "CHASE")), None)
        if notice is not None:
            s["noticed"] += 1
            if notice.get("dist") is not None:
                notice_d.append(float(notice["dist"]))
        _peripheral(a, events, zstates, s, glimpse_angle, glimpse_dist)
        for f in all_findings(a):
            findings[f["kind"]] = findings.get(f["kind"], 0) + 1
    s["glimpse_angle_median"] = _median(glimpse_angle)
    s["glimpse_dist_median"] = _median(glimpse_dist)
    s["close_loss"] = findings.get("close_loss", 0)
    s.update(outcomes=outcomes, caught_median=_median(caught_t), notice_median=_median(notice_d), findings=findings,
             knockback_median=_median(knockbacks))
    return s


def _worst_grapple(a: Attempt) -> str:
    """Pokus bez výsledku, který bot ukončil po rvačce: nejhorší výsledek rvačky (pravidlo 27), jinak TIMEOUT."""
    seen = [e.get("outcome") for e in _until_bot_end(a) if e["k"] == "grapple"]
    return next((o for o in reversed(GRAPPLE_OUTCOMES) if o in seen), "TIMEOUT")


def grapple_stats(attempts: list[Attempt]) -> dict:
    """Rvačka při chycení (0.0.3e+, pravidlo 28): rvačky (`grapple`, do `bot_end`) a jejich výsledky
    ESCAPED_GRAB / WOUNDED / DEAD, metody (rmb / lmb / combo / none), medián reakce (od začátku po první
    LMB/RMB, bez rvaček bez stisku) a délky (s), medián vzdálenosti další zombie na začátku (m), kolik rvaček
    ukončila druhá zombie a v kolika pokusech hráč zemřel (`outcome` DEAD) s časy od startu pokusu (s)."""
    g = {"n": len(attempts), "grapples": 0, "results": {k: 0 for k in GRAPPLE_OUTCOMES}, "methods": {},
         "second": 0, "dead_attempts": 0, "dead_t": []}
    durs: list[float] = []
    reacts: list[float] = []
    near0: list[float] = []
    for a in attempts:
        for e in _until_bot_end(a):
            if e["k"] != "grapple":
                continue
            g["grapples"] += 1
            if e.get("outcome") in g["results"]:
                g["results"][e["outcome"]] += 1
            method = str(e.get("method", "none"))
            g["methods"][method] = g["methods"].get(method, 0) + 1
            durs.append(float(e.get("dur") or 0.0))
            if e.get("react") is not None:
                reacts.append(float(e["react"]))
            if e.get("near0") is not None:
                near0.append(float(e["near0"]))
            g["second"] += bool(e.get("second"))
        if a.outcome == "DEAD":
            g["dead_attempts"] += 1
            t = next((e["t"] for e in a.events if e["k"] == "outcome"), a.end)
            g["dead_t"].append(round(t - a.start, 2))
    g.update(dur_median=_median(durs), react_median=_median(reacts), near0_median=_median(near0))
    return g


def stamina_stats(attempts: list[Attempt]) -> dict:
    """Výdrž (telo_a_utek.md, pravidlo 58): v kolika pokusech byl hráč vyčerpaný (aspoň jeden vzorek
    `tired_run`) a jaký podíl vzorků hráčů byl unavený běh a sprint."""
    modes = [p.get("mode") for a in attempts for smp in a.samples for p in smp.players]
    exhausted = sum(1 for a in attempts if any(p.get("mode") == "tired_run" for smp in a.samples for p in smp.players))
    n = len(modes)
    return {"exhausted": exhausted, "n": len(attempts),
            "tired_share": modes.count("tired_run") / n if n else 0.0,
            "sprint_share": modes.count("sprint") / n if n else 0.0}


def _zones(events: list[dict], outcome: str, s: dict) -> None:
    """Obrana kolo 2B (pravidlo 73) do souhrnu `s`: zásahy podle zóny (0 nohy, 1 trup, 2 hlava; záznamy bez
    `zone` se nepočítají), podražení (nohy, `down`) a sražení (hlava), dorazení = zásah hlavy ležící zombie
    (`was_down`) a útěk po kulhání = ESCAPED po zásahu s kulháním < 1. Sekce 14 (pravidlo 111): kopnutí
    (`kick`) a útěk po podražení = ESCAPED po zásahu, který zombii podrazil."""
    limp = 1.0
    tripped = False
    for e in events:
        if e["k"] != "hit" or "zone" not in e:
            continue
        zone = int(e["zone"])
        if 0 <= zone <= 2:
            s["zones"][zone] += 1
        s["kicks"] += bool(e.get("kick"))
        if e.get("down"):
            s["trips" if zone == 0 else "knockdowns"] += 1
            tripped = tripped or zone == 0
        if e.get("was_down") and zone == 2:
            s["finishers"] += 1
        limp = min(limp, float(e.get("limp", 1.0)))
    s["escaped_limping"] += outcome == "ESCAPED" and limp < 1.0
    s["escaped_tripped"] += outcome == "ESCAPED" and tripped


# Signál pozornosti patří k přechodu do INVESTIGATE, když se od něj liší nejvýš o tolik s (stejný snímek).
ALERT_SAME_FRAME = 0.02


def _peripheral(a: Attempt, events: list[dict], zstates: list[dict], s: dict, angles: list[float],
                dists: list[float]) -> None:
    """Periferie (periferni_videni.md, sekce 9 a 3F) do souhrnu `s`: čas prvního `glimpse` a vstupu do CHASE
    od startu pokusu, úhel a vzdálenost prvního zahlédnutí, `glimpse` s paprskem přes zeď (má být 0),
    kolik přechodů WANDER → INVESTIGATE mělo `alert` ve stejném snímku, zdroj prvního `alert` a čas od něj
    do CHASE téže zombie (BUG-28: signál nesmí CHASE zrychlit)."""
    after = a.start + NOTICE_SETUP_WINDOW
    glimpses = [e for e in events if e["k"] == "glimpse"]
    s["wall_glimpses"] += sum(1 for e in glimpses if e.get("wall"))
    first = next((e for e in glimpses if e["t"] > after), None)
    if first is not None:
        s["glimpsed"] += 1
        s["glimpse_t"].append(round(first["t"] - a.start, 2))
        if first.get("angle") is not None:
            angles.append(float(first["angle"]))
        if first.get("dist") is not None:
            dists.append(float(first["dist"]))
    chase = next((e for e in zstates if e["t"] > after and e.get("to") == "CHASE"), None)
    if chase is not None:
        s["chase_t"].append(round(chase["t"] - a.start, 2))
    alerts = [e for e in events if e["k"] == "alert"]
    for inv in (e for e in zstates if e["t"] > after and e.get("from") == "WANDER" and e.get("to") == "INVESTIGATE"):
        s["inv_total"] += 1
        s["inv_alerted"] += any(e.get("zid") == inv.get("zid") and abs(e["t"] - inv["t"]) <= ALERT_SAME_FRAME
                                for e in alerts)
    first_alert = next((e for e in alerts if e["t"] > after), None)
    if first_alert is not None:
        src = str(first_alert.get("src", "?"))
        s["first_alert"][src] = s["first_alert"].get(src, 0) + 1
        to_chase = next((e for e in zstates if e["t"] >= first_alert["t"] and e.get("zid") == first_alert.get("zid")
                         and e.get("to") == "CHASE"), None)
        if to_chase is not None:
            s["alert_chase_t"].append(round(to_chase["t"] - first_alert["t"], 2))


def _spread(values: list[float], digits: int = 1) -> str:
    """Medián (min–max) na `digits` desetinných míst, bez hodnot „-“."""
    med = _median(values)
    if med is None:
        return "-"
    return f"{med:.{digits}f}" + (f" ({min(values):.{digits}f}–{max(values):.{digits}f})" if len(values) > 1 else "")


def render_scenarios(groups: dict[str, list[Attempt]], title: str, goals: dict[str, str] | None = None,
                     note: str = "") -> str:
    """Tabulka po scénářích (Markdown). `goals` = cíl ze scénáře (docs/playtests/scenare.md)."""
    goals = goals or {}
    lines = [f"# Boti: {title}", ""]
    if note:
        lines += [note, ""]
    lines += ["Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). "
              "Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; "
              "nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE "
              "po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.", "",
              "| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | "
              "nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |",
              "|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for name, attempts in groups.items():
        s = scenario_stats(attempts)
        o = s["outcomes"]
        med = f"{s['caught_median']:.1f}" if s["caught_median"] is not None else "-"
        hits = f"{s['hits']}/{s['swings']} ({round(100 * s['hits'] / s['swings'])} %)" if s["swings"] else "-"
        noticed = f"{s['noticed']}/{s['n']}" + (f" ({s['notice_median']:.1f} m)" if s["notice_median"] is not None else "")
        found = ", ".join(f"{KIND_LABEL[k]} {v}" for k, v in s["findings"].items()) or "-"
        lines.append(f"| {s['sid'] or '-'} | {name} | {s['n']} | {'/'.join(str(o[k]) for k in OUTCOMES)} | {med} | "
                     f"{hits} | {s['close_loss']} | {s['searched']} | {s['found_in_search']} | {s['grabbed']} | "
                     f"{noticed} | {found} | {goals.get(name, '-')} |")
    fight = [(name, scenario_stats(attempts)) for name, attempts in groups.items()]
    fight = [(name, s) for name, s in fight if s["hits"] or s["grabbed"]]
    if fight:
        lines += ["", "## Boj (sekce 12.8 obrany)", "",
                  "Reakce = nezabíjející zásahy se zapotácením, cukem nebo pádem (kolo 2B). Odhoz = medián `knockback_applied` "
                  "zapotácejících zásahů (m). KILLED s výpadem = pokusy KILLED, kde zombie před zabitím začala výpad. "
                  "Chycení max = nejvíc chycení v jednom pokusu (i po výsledku, do konce pokusu botem). "
                  "Posun drženého = nejdál, kam se hráč po prvním chycení posunul (m, 12.5: ≤ 0,1).", "",
                  "| ID | scénář | reakce | odhoz m | KILLED s výpadem | chycení max | posun drženého m |",
                  "|---|---|---|---|---|---|---|"]
        for name, s in fight:
            reacted = (f"{s['reacted']}/{s['nonkill_hits']} ({round(100 * s['reacted'] / s['nonkill_hits'])} %)"
                       if s["nonkill_hits"] else "-")
            kb = f"{s['knockback_median']:.2f}" if s["knockback_median"] is not None else "-"
            drift = f"{s['held_drift_max']:.2f}" if s["held_drift_max"] is not None else "-"
            lines.append(f"| {s['sid'] or '-'} | {name} | {reacted} | {kb} | "
                         f"{s['killed_with_lunge']}/{s['outcomes']['KILLED']} | {s['grabs_max']} | {drift} |")
    zoned = [(name, scenario_stats(attempts)) for name, attempts in groups.items()]
    zoned = [(name, s) for name, s in zoned if any(s["zones"])]
    if zoned:
        lines += ["", "## Zóny (obrana kolo 2B, pravidlo 73)", "",
                  "Zásahy podle zóny H / T / N (hlava, trup, nohy). Podraž. / sraž. = zásahy, které zombii podrazily "
                  "(nohy) nebo srazily (hlava). Dorazení = zásahy hlavy ležící zombie. Útěk po kulhání = ESCAPED "
                  "po zásahu, který zombii rozkulhal (z ESCAPED). Kopnutí = zásahy kopnutím (sekce 14). Útěk po "
                  "podražení = ESCAPED po podražení (z ESCAPED, pravidlo 111).", "",
                  "| ID | scénář | zóny | kopnutí | podraž. / sraž. | dorazení | útěk po kulhání | útěk po podražení |",
                  "|---|---|---|---|---|---|---|---|"]
        for name, s in zoned:
            z = s["zones"]
            esc = s["outcomes"]["ESCAPED"]
            lines.append(f"| {s['sid'] or '-'} | {name} | H{z[2]} T{z[1]} N{z[0]} | {s['kicks']} | "
                         f"{s['trips']} / {s['knockdowns']} | {s['finishers']} | {s['escaped_limping']}/{esc} | "
                         f"{s['escaped_tripped']}/{esc} |")
    grapples = [(name, scenario_stats(attempts)["sid"], grapple_stats(attempts)) for name, attempts in groups.items()]
    grapples = [row for row in grapples if row[2]["grapples"]]
    if grapples:
        lines += ["", "## Rvačka (rvacka_pri_chyceni.md, pravidlo 28)", "",
                  "Rvačky = události `grapple` (do konce pokusu botem). V/Z/M = výsledky rvaček ESCAPED_GRAB / WOUNDED / "
                  "DEAD. Mrtev = pokusy s výsledkem DEAD (medián času od startu pokusu). Reakce = od chycení po první "
                  "LMB/RMB, délka = délka rvačky (mediány, s). Další zombie = medián vzdálenosti nejbližší další zombie "
                  "na začátku rvačky (m). Druhá zombie = rvačky ukončené chycením druhou zombií (pravidlo 17).", "",
                  "| ID | scénář | rvačky | V/Z/M | mrtev | metoda | reakce s | délka s | další zombie m | druhá zombie |",
                  "|---|---|---|---|---|---|---|---|---|---|"]
        for name, sid, g in grapples:
            r = g["results"]
            dead = f"{g['dead_attempts']}/{g['n']}" + (f" ({_median(g['dead_t']):.1f} s)" if g["dead_t"] else "")
            methods = ", ".join(f"{k} {v}" for k, v in sorted(g["methods"].items()))
            react = f"{g['react_median']:.2f}" if g["react_median"] is not None else "-"
            dur = f"{g['dur_median']:.2f}" if g["dur_median"] is not None else "-"
            near = f"{g['near0_median']:.1f}" if g["near0_median"] is not None else "-"
            lines.append(f"| {sid or '-'} | {name} | {g['grapples']} | {r['ESCAPED_GRAB']}/{r['WOUNDED']}/{r['DEAD']} | "
                         f"{dead} | {methods} | {react} | {dur} | {near} | {g['second']} |")
    tired = [(name, scenario_stats(attempts)["sid"], stamina_stats(attempts)) for name, attempts in groups.items()]
    tired = [row for row in tired if row[2]["exhausted"] or row[2]["sprint_share"]]
    if tired:
        lines += ["", "## Výdrž (telo_a_utek.md, pravidlo 58)", "",
                  "Vyčerpán = pokusy s aspoň jedním vzorkem unaveného běhu (`tired_run`). Podíly = část vzorků hráčů "
                  "v unaveném běhu a ve sprintu.", "",
                  "| ID | scénář | vyčerpán | unavený běh | sprint |",
                  "|---|---|---|---|---|"]
        for name, sid, st in tired:
            lines.append(f"| {sid or '-'} | {name} | {st['exhausted']}/{st['n']} | {round(100 * st['tired_share'])} % | "
                         f"{round(100 * st['sprint_share'])} % |")
    paths = [(name, scenario_stats(attempts)) for name, attempts in groups.items()]
    paths = [(name, s) for name, s in paths if (s["sid"] or "").startswith("H") or s["wp_returns"]]
    if paths:
        lines += ["", "## Cesta (pravidlo 93)", "",
                  "Návraty = kolikrát zombie znovu zamířila na roh cesty, který do 1 s předtím odškrtla (`wp_return`, "
                  "cíl 0). Pokusy = v kolika pokusech aspoň jeden. Kmitání = nález CHASE ↔ SEARCH (musí zůstat 0).", "",
                  "| ID | scénář | návraty | pokusy s návratem | kmitání |",
                  "|---|---|---|---|---|"]
        for name, s in paths:
            lines.append(f"| {s['sid'] or '-'} | {name} | {s['wp_returns']} | {s['wp_return_runs']}/{s['n']} | "
                         f"{s['findings'].get('flicker', 0)} |")
    peri = [(name, scenario_stats(attempts)) for name, attempts in groups.items()]
    peri = [(name, s) for name, s in peri if (s["sid"] or "").startswith("P6") or s["glimpsed"] or s["first_alert"]]
    if peri:
        lines += ["", "## Periferie (periferni_videni.md, sekce 6 a 9)", "",
                  "Časy od startu pokusu: první `glimpse` a vstup do CHASE (medián, min–max). Úhel a vzdálenost "
                  "prvního zahlédnutí (medián). Přes zeď = `glimpse` s paprskem zdi (musí být 0). Signál u "
                  "INVESTIGATE = přechody WANDER → INVESTIGATE s událostí `alert` ve stejném snímku. První signál = "
                  "zdroj prvního `alert` v pokusu (noise / glimpse / glance). Signál → CHASE = od prvního `alert` "
                  "do CHASE téže zombie (s, medián, min–max).", "",
                  "| ID | scénář | zahlédnutí | 1. zahlédnutí s | CHASE | signál → CHASE s | úhel ° | vzdál. m | "
                  "přes zeď | signál u INVESTIGATE | první signál |",
                  "|---|---|---|---|---|---|---|---|---|---|---|"]
        for name, s in peri:
            angle = f"{s['glimpse_angle_median']:.0f}" if s["glimpse_angle_median"] is not None else "-"
            dist = f"{s['glimpse_dist_median']:.1f}" if s["glimpse_dist_median"] is not None else "-"
            chase = f"{len(s['chase_t'])}/{s['n']}" + (f", {_spread(s['chase_t'])}" if s["chase_t"] else "")
            alerted = f"{s['inv_alerted']}/{s['inv_total']}" if s["inv_total"] else "-"
            first = ", ".join(f"{k} {v}" for k, v in s["first_alert"].items()) or "-"
            alert_chase = _spread(s["alert_chase_t"], 2)
            lines.append(f"| {s['sid'] or '-'} | {name} | {s['glimpsed']}/{s['n']} | {_spread(s['glimpse_t'])} | "
                         f"{chase} | {alert_chase} | {angle} | {dist} | {s['wall_glimpses']} | {alerted} | {first} |")
    return "\n".join(lines) + "\n"


def scenario_goals(path: Path) -> dict[str, str]:
    """Cíle scénářů (`{"scenarios": [{"name", "goal"}]}` z game/tests/bot_scenarios.json); bez souboru {}."""
    if not path.exists():
        return {}
    data = json.loads(path.read_text(encoding="utf-8"))
    return {str(s["name"]): str(s.get("goal", "-")) for s in data.get("scenarios", [])}


def write_scenarios(files: list[Path], out: Path, title: str, goals: dict[str, str] | None = None,
                    note: str = "") -> Path:
    """Tabulka po scénářích ze všech `files` do `out` (.md); vrátí `out`."""
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(render_scenarios(by_scenario([load(f) for f in files]), title, goals, note), encoding="utf-8",
                   newline="\n")
    return out


def load(path: Path) -> Run:
    """Načte .jsonl; nedopsaný poslední řádek (hra ještě běží) přeskočí."""
    rows = []
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            rows.append(json.loads(line))
        except json.JSONDecodeError:
            continue
    return parse(rows)


def select(folder: Path, latest: bool = False, since: str | None = None) -> list[Path]:
    """Záznamy ve složce podle jména `YYYY-MM-DD_HH-MM-SS.jsonl`: nejnovější, nebo od data (včetně)."""
    files = sorted(folder.glob("*.jsonl"))
    if since:
        files = [f for f in files if f.stem[:len(since)] >= since]
    return files[-1:] if latest else files


# --- HTML mapa shora (jako tools/level_plan.py: samostatné SVG, x vpravo, z dolů) ---
SCALE = 20  # px na metr
STATE_COLOR = {"WANDER": "#9e9e9e", "INVESTIGATE": "#e0a030", "CHASE": "#d93636", "SEARCH": "#8e44ad",
               "ATTACK": "#111111"}
PLAYER_COLOR = "#2b6cb0"


def _player_at(a: Attempt, t: float) -> tuple[float, float] | None:
    best = min(a.samples, key=lambda s: abs(s.t - t), default=None)
    return _player_xz(best) if best is not None else None


def _svg(run: Run, a: Attempt) -> str:
    walls = run.header.get("walls", [])
    xs = [w[0] - w[2] / 2 for w in walls] + [w[0] + w[2] / 2 for w in walls]
    zs = [w[1] - w[3] / 2 for w in walls] + [w[1] + w[3] / 2 for w in walls]
    for s in a.samples:
        for o in s.players + s.zombies:
            xs.append(o["x"])
            zs.append(o["z"])
    if not xs:
        xs, zs = [0.0], [0.0]
    x0, z0 = min(xs) - 1, min(zs) - 1
    w_px, h_px = (max(xs) + 1 - x0) * SCALE, (max(zs) + 1 - z0) * SCALE

    def px(x: float, z: float) -> str:
        return f"{(x - x0) * SCALE:.1f},{(z - z0) * SCALE:.1f}"

    def title(text: str) -> str:
        return f"<title>{html.escape(text)}</title>"

    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w_px:.0f}" height="{h_px:.0f}" '
           f'style="background:#f4f1ea;font:11px sans-serif">']
    for w in walls:
        out.append(f'<rect x="{(w[0] - w[2] / 2 - x0) * SCALE:.1f}" y="{(w[1] - w[3] / 2 - z0) * SCALE:.1f}" '
                   f'width="{w[2] * SCALE:.1f}" height="{w[3] * SCALE:.1f}" fill="#8a8a8a"/>')
    # Cesty zombie po úsecích stejného stavu (úsek začíná posledním bodem předchozího, ať čára navazuje).
    paths: dict[int, list[tuple[str, list[str]]]] = {}
    for s in a.samples:
        for z in s.zombies:
            segs = paths.setdefault(z["id"], [])
            point = px(z["x"], z["z"])
            if not segs or segs[-1][0] != z["state"]:
                segs.append((z["state"], [segs[-1][1][-1]] if segs else []))
            segs[-1][1].append(point)
    for zid, segs in paths.items():
        for state, pts in segs:
            out.append(f'<polyline points="{" ".join(pts)}" fill="none" stroke="{STATE_COLOR.get(state, "#555")}" '
                       f'stroke-width="2.5" opacity="0.85">{title(f"zombie {zid}: {state}")}</polyline>')
    trail = [px(*_player_xz(s)) for s in a.samples if s.players]
    if trail:
        out.append(f'<polyline points="{" ".join(trail)}" fill="none" stroke="{PLAYER_COLOR}" stroke-width="2"/>')
        out.append(f'<circle cx="{trail[0].split(",")[0]}" cy="{trail[0].split(",")[1]}" r="5" fill="{PLAYER_COLOR}">'
                   f'{title("hráč: začátek")}</circle>')
    for e in a.events:
        k, t = e["k"], e["t"]
        pos = (e["x"], e["z"]) if "x" in e else _player_at(a, t)
        if pos is None:
            continue
        cx, cy = px(*pos).split(",")
        if k == "noise" and e.get("src") != "step":
            tip = title(f"t {t}: hluk {e.get('src')} {e.get('r')} m")
            out.append(f'<circle cx="{cx}" cy="{cy}" r="{e["r"] * SCALE:.0f}" fill="none" stroke="#e0a030" '
                       f'stroke-dasharray="4 4">{tip}</circle>')
        elif k == "hit":
            tip = title(f"t {t}: zásah zombie {e.get('zid')}, dmg {e.get('dmg')}")
            out.append(f'<circle cx="{cx}" cy="{cy}" r="4" fill="#f08020">{tip}</circle>')
        elif k in ("grab", "kill", "break", "note", "pick", "drop"):
            mark = {"grab": ("×", "#d93636"), "kill": ("K", "#111"), "break": ("#", "#8a5a2b"), "note": ("!", "#2b6cb0"),
                    "pick": ("+", "#2e7d32"), "drop": ("-", "#2e7d32")}[k]
            label = e.get("text") or e.get("item") or ""
            out.append(f'<text x="{cx}" y="{cy}" fill="{mark[1]}" font-size="16" font-weight="bold" '
                       f'text-anchor="middle">{mark[0]}{title(f"t {t}: {k} {label}")}</text>')
    for i, f in enumerate(all_findings(a), 1):
        pos = _player_at(a, f["t"])
        if pos is not None:
            cx, cy = px(*pos).split(",")
            tip = title(f"N{i} t {f['t']}: {f['text']}")
            out.append(f'<circle cx="{cx}" cy="{cy}" r="9" fill="none" stroke="#c0158a" stroke-width="2">{tip}</circle>'
                       f'<text x="{cx}" y="{float(cy) - 11:.1f}" fill="#c0158a" text-anchor="middle">N{i}</text>')
    out.append("</svg>")
    return "".join(out)


def render_html(run: Run, name: str) -> str:
    """Mapa shora pro každý pokus: zdi, cesta hráče, cesty zombie barvou podle stavu, události, nálezy N1…"""
    legend = " ".join(f'<span style="color:{c}">■ {k}</span>' for k, c in STATE_COLOR.items())
    parts = [f"<!doctype html><meta charset='utf-8'><title>Záznam {html.escape(name)}</title>",
             "<body style='font:14px sans-serif;margin:16px'>",
             f"<h1>Záznam {html.escape(name)} · v{html.escape(run.version)}</h1>",
             f"<p><span style='color:{PLAYER_COLOR}'>■ hráč</span> {legend} · ● zásah · ◌ hluk (ne kroky) · "
             "× chycení · K zabití · # rozbití · + / - předmět · ! poznámka F2 · N nález. Najetím myší detail.</p>"]
    for a in run.attempts[-MAX_ATTEMPT_ROWS:]:
        found = all_findings(a)
        parts.append(f"<h2>Pokus {a.index} · {_trigger(a, a is run.attempts[0])} · {a.outcome or '-'} · "
                     f"t {a.start:.1f}–{a.end:.1f}</h2>")
        if found:
            parts.append("<ol>" + "".join(f"<li>t {f['t']:.1f} {html.escape(KIND_LABEL[f['kind']])}: "
                                          f"{html.escape(f['text'])}</li>" for f in found) + "</ol>")
        parts.append(_svg(run, a))
    return "\n".join(parts) + "\n</body>\n"


def write_summary(path: Path, out_dir: Path = RUNS, html_map: bool = False) -> Path:
    """Zapíše `<out_dir>/<jméno>.md` (a s `html_map` i `.html` s mapou); vrátí cestu k .md."""
    run = load(path)
    out_dir.mkdir(parents=True, exist_ok=True)
    out = out_dir / f"{path.stem}.md"
    out.write_text(render(run, path.stem), encoding="utf-8")
    if html_map:
        (out_dir / f"{path.stem}.html").write_text(render_html(run, path.stem), encoding="utf-8")
    return out


# --- Heatmapa města (docs/design/mesto.md pravidlo 42) ---------------------------------
HEAT_CELL = 2.0
HEAT_GRADIENT = ["#fff5d6", "#c0392b"]


def heatmap(runs: list[Run], seed: str, center: list[float], size: list[float], cell: float = HEAT_CELL) -> dict:
    """Vzorky všech hráčů z pokusů se seedem `seed` sečtené do buněk `cell` m nad výřezem (souřadnice
    od středu výřezu jako v `docs/levels/seed_<SEED>.json`) a body chycení."""
    cols, rows = math.ceil(size[0] / cell), math.ceil(size[1] / cell)
    origin = [-size[0] / 2, -size[1] / 2]
    values = [[0] * cols for _ in range(rows)]
    catches: list[list[float]] = []
    samples = 0

    def rel(x: float, z: float) -> tuple[float, float]:
        return x - center[0], z - center[1]
    for run in runs:
        for a in run.attempts:
            if (a.tags.get("city_seed") or run.header.get("city_seed")) != seed:
                continue
            for s in a.samples:
                for p in s.players:
                    x, z = rel(p["x"], p["z"])
                    cx, cz = math.floor((x - origin[0]) / cell), math.floor((z - origin[1]) / cell)
                    if 0 <= cx < cols and 0 <= cz < rows:
                        values[cz][cx] += 1
                        samples += 1
            for e in a.events:
                if e.get("k") == "grab":
                    at = _player_at(a, float(e["t"]))
                    if at is not None:
                        catches.append([round(v, 2) for v in rel(*at)])
    return {"cell": cell, "origin": origin, "values": values, "catches": catches, "samples": samples}


def apply_heatmap(level: dict, heat: dict) -> dict:
    """Do plánu seedu zapíše vrstvu `heatmapa` a značky chycení (`heat_*`); staré nahradí."""
    overlay = {"name": "heatmapa", "cell": heat["cell"], "origin": heat["origin"], "values": heat["values"],
               "gradient": HEAT_GRADIENT}
    level["overlays"] = [o for o in level.get("overlays", []) if o.get("name") != "heatmapa"] + [overlay]
    markers = [m for m in level.get("markers", []) if not str(m.get("id", "")).startswith("heat_")]
    markers += [{"id": f"heat_catch{i + 1}", "at": at, "note": "chycení"} for i, at in enumerate(heat["catches"])]
    level["markers"] = markers
    return level


def write_heatmap(files: list[Path], level_path: Path) -> int:
    """Heatmapa ze záznamů do `level_path` (seed, střed a velikost z něj). Vrací počet vzorků."""
    level = json.loads(level_path.read_text(encoding="utf-8"))
    heat = heatmap([load(f) for f in files], level["seed"], level["center"], level["size"])
    level_path.write_text(json.dumps(apply_heatmap(level, heat), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return heat["samples"]


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("files", nargs="*", type=Path, help="záznamy .jsonl (bez nich --latest)")
    parser.add_argument("--latest", action="store_true", help="nejnovější záznam ve složce --dir")
    parser.add_argument("--since", metavar="DATUM", help="všechny záznamy od data YYYY-MM-DD (včetně)")
    parser.add_argument("--dir", type=Path, default=RUNS, help="kde hledat pro --latest/--since")
    parser.add_argument("--out", type=Path, default=RUNS, help="kam zapsat .md (a .html)")
    parser.add_argument("--html", action="store_true", help="navíc mapa shora .html")
    parser.add_argument("--print", action="store_true", help="vypsat souhrn i na výstup")
    parser.add_argument("--by-scenario", action="store_true",
                        help="jedna tabulka po scénářích bota ze všech záznamů (soubory, nebo celá --dir) do --out/vysledky.md")
    parser.add_argument("--heatmap", metavar="SEED",
                        help="heatmapa hráče ve městě do docs/levels/seed_<SEED>.json (vytvoří tests/city_scan.gd)")
    args = parser.parse_args()
    if args.heatmap:
        files = args.files or select(args.dir, latest=not args.since, since=args.since)
        level_path = ROOT / "docs" / "levels" / f"seed_{args.heatmap.upper()}.json"
        if not level_path.exists():
            raise SystemExit(f"Chybí {level_path.relative_to(ROOT)} (godot --headless --path game -s "
                             f"res://tests/city_scan.gd -- --seed={args.heatmap})")
        n = write_heatmap(files, level_path)
        print(f"✔ {level_path.relative_to(ROOT)}: {n} vzorků z {len(files)} záznamů, "
              f"náhled: python tools/level_plan.py {level_path.stem}")
        return
    if args.by_scenario:
        files = args.files or select(args.dir, since=args.since)
        if not files:
            raise SystemExit(f"Žádné záznamy v {args.dir}")
        # Bez --out vedle záznamů (běh bota má vlastní složku).
        out_dir = args.out if args.out != RUNS else files[0].parent
        out = write_scenarios(files, out_dir / "vysledky.md", out_dir.name, scenario_goals(BOT_SCENARIOS))
        print(out.read_text(encoding="utf-8") if args.print else f"✔ {out}")
        return
    files = args.files or select(args.dir, latest=not args.since, since=args.since)
    if not files:
        raise SystemExit(f"Žádné záznamy v {args.dir} (nejdřív python tools/export_runs.py)")
    for f in files:
        out = write_summary(f, args.out, args.html)
        try:
            print(f"✔ {out.relative_to(ROOT)}")
        except ValueError:
            print(f"✔ {out}")
        if args.print:
            print(out.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
