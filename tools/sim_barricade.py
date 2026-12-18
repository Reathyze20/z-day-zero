"""Krok 0 milníku 0.0.7 Domov (docs/design/domov.md kap. 7): simulace výdrže barikád dřív než Godot.

Použití: python tools/sim_barricade.py [--runs 200] [--seed 1]
Domov má otvory s výdrží (součet dílů, pravidlo 2) a sloty (pravidlo 25). Přilákané zombie dorazí
v náhodném čase, obsadí volný slot a bouchají `damage × násobič` každých `interval` s, dokud trvá
odpočet od posledního podnětu (pravidlo 24). Vypíše čas do prvního povolení pro boty D1 (tichý)
a D2 (hlučný) a kontrolu cílů z kap. 6.
"""
from __future__ import annotations

import argparse
import math
import random

TUNE = {
    "door_hp": 20.0, "pried_factor": 0.4, "glass_hp": 4.0, "board_hp": 12.0, "hp_per_kg": 1.0,
    "bang_interval": 0.8, "bang_damage": 0.5, "bang_spread": 0.2, "door_bang_time": 6.0,
    "slots_door": 3, "slots_window": 2,
}
MATERIALS = {"wood": (0.45, 0.3), "steel": (1.0, 0.0), "plastic": (0.15, 0.2)}


def floor10(x: float) -> float:
    return math.floor(x * 10.0 + 1e-6) / 10.0


def barricade_value(mass: float, material: str, t: dict, min_mass: float = 5.0) -> float:
    if mass < min_mass:
        return 0.0
    h, b = MATERIALS[material]
    return floor10(mass * t["hp_per_kg"] * h * (1.0 - 0.5 * b))


def home(t: dict) -> list[dict]:
    """Domov botů D1/D2: dveře + skříň 60 kg, okno zatlučené 2 prkny."""
    return [
        {"name": "dveře+skříň", "hp": t["door_hp"] + barricade_value(60, "wood", t), "slots": t["slots_door"]},
        {"name": "okno+2 prkna", "hp": t["glass_hp"] + 2 * t["board_hp"], "slots": t["slots_window"]},
    ]


def run(t: dict, zombies: int, noise_every: float | None, stimuli: int, rng: random.Random,
        limit: float = 300.0, dt: float = 0.05) -> float | None:
    """Čas prvního povolení (s), None = nepovolilo do `limit`.
    `noise_every` = perioda hluku hráče (D2), `stimuli` = počet jednorázových podnětů na začátku (D1)."""
    ops = [dict(o, dmg=0.0, users=[]) for o in home(t)]
    zs = []
    for _ in range(zombies):
        zs.append({"arrive": rng.uniform(5.0, 25.0), "mult": 1.0 + rng.uniform(-1.0, 1.0) * t["bang_spread"],
                   "op": None, "tick": rng.uniform(0.0, t["bang_interval"]), "left": 0.0})
    time = 0.0
    next_noise = 0.0 if noise_every else None
    while time < limit:
        stim = False
        if next_noise is not None and time >= next_noise:
            stim = True
            next_noise += noise_every
        for z in zs:
            if time < z["arrive"]:
                continue
            if z["op"] is None:
                # Dorazila: podnět, který ji přilákal, platí `door_bang_time` od příchodu
                # (u tichého jen prvních `stimuli` zombií, ostatní projdou kolem).
                lured = noise_every is not None or stimuli > 0
                if not lured:
                    continue
                if noise_every is None:
                    stimuli -= 1
                free = [o for o in ops if len(o["users"]) < o["slots"]]
                if not free:
                    continue
                o = rng.choice(free)
                o["users"].append(z)
                z["op"] = o
                z["left"] = t["door_bang_time"]
            if stim:
                z["left"] = t["door_bang_time"]
            if z["left"] <= 0.0:
                continue
            z["left"] -= dt
            z["tick"] -= dt
            if z["tick"] <= 0.0:
                z["tick"] += t["bang_interval"]
                z["op"]["dmg"] += t["bang_damage"] * z["mult"]
                if z["op"]["dmg"] >= z["op"]["hp"]:
                    return time
        time += dt
    return None


def summary(t: dict, runs: int, seed: int) -> None:
    rng = random.Random(seed)
    print("Výdrž: " + ", ".join("%s %.1f" % (o["name"], o["hp"]) for o in home(t)))
    print("| bang_damage | bot | zombií | povolí (z %d) | min s | medián s | max s |" % runs)
    print("|---|---|---|---|---|---|---|")
    for zombies in (1, 3, 6, 10):
        for bot, noise, stim in (("D1 tichý (1 podnět)", None, 1), ("D1 tichý (3 podněty)", None, 3),
                                 ("D2 hlučný (2 s)", 2.0, 0)):
            res = [run(t, zombies, noise, stim, rng) for _ in range(runs)]
            hit = sorted(r for r in res if r is not None)
            if hit:
                print("| %.2f | %s | %d | %d | %.0f | %.0f | %.0f |" % (
                    t["bang_damage"], bot, zombies, len(hit), hit[0], hit[len(hit) // 2], hit[-1]))
            else:
                print("| %.2f | %s | %d | 0 | – | – | – |" % (t["bang_damage"], bot, zombies))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=200)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--damage", type=float, nargs="*", default=[0.5, 0.35])
    a = ap.parse_args()
    for d in a.damage:
        t = dict(TUNE, bang_damage=d)
        summary(t, a.runs, a.seed)
        print()


if __name__ == "__main__":
    main()
