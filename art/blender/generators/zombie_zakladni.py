"""Generátor základního infikovaného (docs/design/postavy.md, infikovany.md).

Stejná kostra (16 kostí, stejná jména a klidová pozice kloubů) a stejné tělo jako hráč,
jiná kůže a poškození: zelená kůže `kuze_zombie`, levý rukáv roztržený (odkrytá předloktí),
levá nohavice roztržená pod kolenem (odkrytá holeň), tři skvrny `krev`, oční jamky `cerna`,
bez úst a zubů, zahnuté prsty. Reference `docs/references/infikovany_turnaround_01.png`
je jen podklad (ADR 0002), model je postavený ručně od nuly.

Hrbení vpřed, svěšená hlava a ruce před tělem jsou v pózách všech klipů (kostra je tuhá,
klidová póza modelu je vzpřímená). Ve stoje je zombie ~1,75 m (hlava níž než 1,8 m hráče).

Klipy (smyčky):
    idle     stání: hrbení, houpání, pomalu otáčí hlavou
    shamble  couravá chůze, ref. rychlost 2,2 m/s (levá noha se šourá)
    run      předklon, natažené ruce, ref. rychlost 6,0 m/s
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

import zdz_rig as rig  # noqa: E402
from zdz_common import Builder, run_generator  # noqa: E402
from zdz_humanoid import build_body  # noqa: E402

DEFAULTS = {
    "hoodie": "mikina_zombie",
    "hoodie_dark": "mikina_zombie_tmava",
    "jeans": "dziny_zombie",
    "jeans_cuff": "dziny_obrub",
    "shoes": "tenisky_seda",
    "sole": "bila",
    "hair": "cerna",
    "skin": "kuze_zombie",
    "skin_dark": "kuze_zombie_tmava",
}

def build(p: dict, b: Builder):
    arm = rig.make_armature()
    b.skeleton = arm
    build_body(b, p, zombie=True)
    rig.add_zombie_clips(arm)
    b.before_preview = lambda: rig.preview_pose(arm, "shamble", 6)


if __name__ == "__main__":
    run_generator("zombie_zakladni", build, DEFAULTS)
