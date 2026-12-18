"""Generátor hráče: mladý muž v šedé mikině, džínách a teniskách (docs/design/postavy.md).

Ručně modelováno z kvádrů a komolých jehlanů, reference `docs/references/
postava_zdrava_turnaround_01.png` je jen podklad (ADR 0002). 1,8 m, počátek na zemi
uprostřed, v Blenderu hledí do +Y (v Godotu do -Z). Kostra `zdz_rig` (16 kostí), tuhý skinning.

Klipy (smyčky, jméno = jméno animace v .glb):
    idle   stání (dýchání, přenášení váhy)
    sneak  plížení, ref. rychlost 1,6 m/s (pánev níž o ~0,25 m, trup skloněný)
    walk   chůze, ref. rychlost 3,5 m/s
    run    sprint, ref. rychlost 6,5 m/s
Rozmach nohou se z referenční rychlosti dopočítá (viz GaitSpec), takže nohy neklouzou.

Parametry (art/assets.toml → params): jen barvy (názvy z palette.json).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

import zdz_rig as rig  # noqa: E402
from zdz_common import Builder, run_generator  # noqa: E402
from zdz_humanoid import build_body  # noqa: E402

DEFAULTS = {
    "hoodie": "mikina_seda_tmava",
    "hoodie_dark": "mikina_hluboka",
    "jeans": "dziny_modre",
    "jeans_cuff": "dziny_obrub",
    "shoes": "tenisky_seda",
    "sole": "bila",
    "hair": "cerna",
    "skin": "kuze",
    "hand": "kuze_svetla",
}

# Referenční rychlosti musí souhlasit s game/scripts/anim/locomotion_anim.gd.
REF_SNEAK, REF_WALK, REF_RUN = 1.6, 3.5, 6.5


def gait_clips(arm) -> None:
    specs = {
        "sneak": rig.GaitSpec(REF_SNEAK, 0.62, 0.66, drop=0.25, bob=0.012, lift=0.07, lean=0.42,
                              twist=0.10, arm_swing=0.22, elbow=0.55, elbow_swing=0.12,
                              head_down=0.0, sway=0.02),
        "walk": rig.GaitSpec(REF_WALK, 0.50, 0.56, drop=0.05, bob=0.03, lift=0.10, lean=0.10,
                             twist=0.20, arm_swing=0.60, elbow=0.35, elbow_swing=0.35),
        "run": rig.GaitSpec(REF_RUN, 0.46, 0.34, drop=0.10, bob=-0.035, lift=0.20, lean=0.32,
                            twist=0.32, arm_swing=0.95, elbow=1.25, elbow_swing=0.30, sway=0.01),
    }
    for name, spec in specs.items():
        hips = rig.gait_hip_heights(spec)
        rig.add_clip(arm, name, spec.frames, lambda u, s=spec, h=hips: rig.gait_pose(u, s, h))
        rig.gait_meta(arm, name, spec)     # průchozí póza a ref. rychlost pro navazování (pravidlo 52)


def build(p: dict, b: Builder):
    arm = rig.make_armature()
    b.skeleton = arm
    build_body(b, p, zombie=False)
    rig.add_clip(arm, "idle", rig.clip_frames(3.0), lambda u: rig.idle_pose(u, lean=0.02, arm_in=0.05))
    gait_clips(arm)
    b.before_preview = lambda: rig.preview_pose(arm, "walk", round(rig.FPS * 0.5 * 0.55 * 0.45))


if __name__ == "__main__":
    run_generator("postava_hrac", build, DEFAULTS)
