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

# Referenční rychlosti musí souhlasit s game/scripts/anim/locomotion_anim.gd.
REF_SHAMBLE, REF_RUN = 2.2, 6.0

HUNCH = dict(lean=0.50, head_down=0.18)


def build(p: dict, b: Builder):
    arm = rig.make_armature()
    b.skeleton = arm
    build_body(b, p, zombie=True)
    rig.add_clip(arm, "idle", rig.clip_frames(3.4),
                 lambda u: rig.idle_pose(u, arm_fwd=0.6, arm_in=0.1, elbow=0.8, knee=0.08,
                                         head_yaw=0.38, arm_wave=0.08, arm_asym=0.06, **HUNCH))
    specs = {
        "shamble": rig.GaitSpec(REF_SHAMBLE, 0.62, 0.70, drop=0.07, bob=0.015, lift=0.07, lift_l=0.02,
                                twist=0.12, arm_swing=0.18, arm_swing_l=0.10, arm_fwd=0.6, arm_in=0.1,
                                elbow=0.8, elbow_swing=0.15, sway=0.03, head_roll=0.10, **HUNCH),
        "run": rig.GaitSpec(REF_RUN, 0.50, 0.34, drop=0.12, bob=-0.03, lift=0.20, lean=0.62,
                            head_down=0.10, twist=0.30, arm_swing=0.35, arm_fwd=1.0, arm_in=0.08,
                            elbow=0.35, elbow_swing=0.20, sway=0.015, head_roll=0.10),
    }
    for name, spec in specs.items():
        hips = rig.gait_hip_heights(spec)
        rig.add_clip(arm, name, spec.frames, lambda u, s=spec, h=hips: rig.gait_pose(u, s, h))
    b.before_preview = lambda: rig.preview_pose(arm, "shamble", 6)


if __name__ == "__main__":
    run_generator("zombie_zakladni", build, DEFAULTS)
