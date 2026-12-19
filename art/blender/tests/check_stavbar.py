"""Kontroly čisté logiky generátoru stavbar_zombie (běží uvnitř Blenderu, build nespouští).

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_stavbar.py
"""
import importlib.util
import sys
import tempfile
import traceback
from pathlib import Path

import numpy as np

GEN = Path(__file__).resolve().parents[1] / "generators" / "stavbar_zombie.py"
_spec = importlib.util.spec_from_file_location("stavbar_zombie_check", GEN)
gen = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gen)  # build je pod __main__, tady se nespustí

KNEE = (sum(gen.KNEE_X) / 2, 0.1, sum(gen.KNEE_Z) / 2)
ELBOW = (gen.ELBOW_X - 0.05, gen.ELBOW_Y - 0.05, sum(gen.ELBOW_Z) / 2)


def check_knee_pads_on_both_legs_front_only():
    x, y, z = KNEE
    assert gen.gear_key(x, y, z, 0.9) == "pads"
    assert gen.gear_key(-x, y, z, 0.9) == "pads"
    assert gen.gear_key(x, -y, z, -0.9) != "pads"     # zadní strana nohy chránič nemá
    assert gen.gear_key(x, y, z, 0.0) != "pads"      # bok nohy taky ne


def check_leg_straps_go_around_leg_but_not_over_knee_pad():
    x, z = KNEE[0], gen.STRAP_Z[1]
    assert gen.strap_key("pants", x, -0.1, z, -0.9) == "dark"
    assert gen.strap_key("pants", -x, -0.1, z, -0.9) == "dark"
    kz = gen.STRAP_Z[0]                                      # spodní pás vede přes chránič
    assert gen.strap_key("pads", x, 0.1, kz, 0.9) == "pads"
    assert gen.strap_key("pants", x, -0.1, z + 0.1, -0.9) == "pants"   # mimo pás
    assert gen.strap_key("blood", x, -0.1, z, -0.9) == "blood"         # krev zůstává
    assert gen.gear_key(x, -0.1, z, -0.9) is None            # jemná síť popruhy nedělá


def check_elbow_pad_only_on_left_arm_back():
    x, y, z = ELBOW
    assert gen.gear_key(x, y, z, -0.9) == "pads"
    assert gen.gear_key(-x, y, z, -0.9) is None      # pravá ruka (+X) chránič nemá
    assert gen.gear_key(x, -y, z, 0.9) is None       # přední strana ruky taky ne


def check_torso_has_no_gear():
    assert gen.gear_key(0.0, 0.15, 1.1, 0.9) is None


def check_apply_paint_overrides_only_painted_faces():
    keys = ["skin", "vest", "pants"]
    assert gen.apply_paint(keys, {1: "blood"}) == ["skin", "blood", "pants"]
    assert gen.apply_paint(keys, {}) == keys


def check_load_paint_roundtrip_and_guards():
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "p.npz"
        assert gen.load_paint(path, 10) == {}                         # bez souboru nic
        np.savez_compressed(path, faces=np.array([2, 5], np.int32),
                            keys=np.array(["pads", "blood"]), n_faces=np.int64(10))
        assert gen.load_paint(path, 10) == {2: "pads", 5: "blood"}
        for n, keys in ((11, ["pads", "blood"]), (10, ["pads", "xyz"])):
            np.savez_compressed(path, faces=np.array([2, 5], np.int32),
                                keys=np.array(keys), n_faces=np.int64(10))
            try:
                gen.load_paint(path, n)
            except ValueError:
                continue
            raise AssertionError(f"load_paint měl odmítnout n={n}, keys={keys}")


def check_eyes_glow_in_sockets_only():
    for ex, ey, ez in gen.EYES:
        assert gen.is_eye(ex, ey, ez, 0.9)
        assert not gen.is_eye(ex, ey, ez, -0.5)              # plocha mířící dozadu ne
        assert not gen.is_eye(ex, ey, ez + 0.05, 0.9)        # čelo nad okem ne
    assert not gen.is_eye(-0.033, 0.22, 1.65, 0.9)           # hřbet nosu mezi očima ne


def check_paint_keys_are_distinct_colors():
    assert "eyes" in gen.PAINT_KEYS
    assert len(set(gen.DEFAULTS[k] for k in gen.PAINT_KEYS)) == len(gen.PAINT_KEYS), \
        "dva klíče se stejnou barvou palety by přemalba nerozlišila"


def check_limp_gait_default_is_the_approved_limp():
    """Varianty (log 2026-12-19): síla 1 na pravé noze = schválené klipy beze změny."""
    duty = {"shamble": 0.70, "walk": 0.70, "run": 0.34}
    for clip, gait in (("shamble", gen.SHAMBLE), ("walk", gen.WALK), ("run", gen.RUN)):
        assert gen.limp_gait(gait, duty[clip], 1.0, "r") == gait, clip


def check_limp_gait_scales_limp_and_mirrors_side():
    g = gen.limp_gait(gen.SHAMBLE, 0.70, 1.5, "l")
    assert g["limp_side"] == "l"
    assert abs(g["hip_hike"] - 1.5 * gen.SHAMBLE["hip_hike"]) < 1e-9
    assert g["duty_r"] < gen.SHAMBLE["duty_r"] < 0.70            # bolavá noha stojí ještě kratší dobu
    assert g["lift_l"] > gen.SHAMBLE["lift_l"]                   # zdravá noha se zvedá víc
    assert g["swing_out_r"] == gen.SHAMBLE["swing_out_r"] and g["swing_out_extra"] > 0
    weak = gen.limp_gait(gen.WALK, 0.70, 0.5, "r")
    assert weak["swing_out_r"] < gen.WALK["swing_out_r"] and "swing_out_extra" not in weak
    assert gen.WALK["duty_r"] < weak["duty_r"] < 0.70                # slabší kulhání = blíž zdravé chůzi


def check_more_limp_is_slower():
    assert gen.speed_mult(1.0) == 1.0
    ks = [0.5, 0.7, 1.0, 1.25, 1.5]                                   # pod 0,5 a nad ~1,8 strop / dno
    mults = [gen.speed_mult(k) for k in ks]
    assert all(a > b for a, b in zip(mults, mults[1:])), mults
    assert 0.75 <= min(mults) and max(mults) <= 1.15


def check_default_body_is_not_deformed():
    assert gen.is_default_body(gen.DEFAULTS)
    wide = {**gen.DEFAULTS, "shoulders": 0.03}
    x, y, z = gen.deform((0.45, 0.0, 0.9), wide)                  # ruka se posune celá
    assert abs(x - 0.48) < 1e-6 and (y, z) == (0.0, 0.9)
    assert gen.deform((0.0, 0.0, 0.4), wide) == (0.0, 0.0, 0.4)   # nohy a osa těla zůstávají
    belly = {**gen.DEFAULTS, "belly": 0.05}
    assert gen.deform((0.0, 0.12, 1.05), belly)[1] > 0.16         # břicho dopředu
    assert gen.deform((0.0, -0.12, 1.05), belly)[1] == -0.12      # záda ne
    head = {**gen.DEFAULTS, "head": 1.1}
    assert gen.deform((0.0, 0.0, 1.30), head) == (0.0, 0.0, 1.30)  # pod krkem nic


def main():
    failed = 0
    checks = [(n, f) for n, f in globals().items() if n.startswith("check_") and callable(f)]
    for name, fn in checks:
        try:
            fn()
            print(f"  ok    {name}")
        except Exception:
            failed += 1
            print(f"  FAIL  {name}")
            traceback.print_exc()
    print(f"[zdz-check] stavbar: {len(checks)} kontrol, {failed} selhalo")
    sys.exit(1 if failed else 0)


main()
