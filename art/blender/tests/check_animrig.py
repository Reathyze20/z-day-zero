"""Kontroly ovládacího rigu pro ruční animaci a cesty klipu do buildu (běží v Blenderu).

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_animrig.py

Rig se postaví na prázdné scéně (bez modelu), ovladače se nastaví a zaklíčují, akce se zapeče
na herní klip a ten se přehraje na čisté herní kostře: klouby musí sedět na milimetr.
"""
import importlib.util
import json
import math
import sys
import tempfile
import traceback
from pathlib import Path

import bpy
from mathutils import Vector

LIB = Path(__file__).resolve().parents[1] / "lib"
sys.path.insert(0, str(LIB))
import zdz_animrig as ar  # noqa: E402
import zdz_animrig_bl as arb  # noqa: E402
import zdz_rig as rig  # noqa: E402

GEN = Path(__file__).resolve().parents[1] / "generators" / "stavbar_zombie.py"
_spec = importlib.util.spec_from_file_location("stavbar_zombie_animrig_check", GEN)
gen = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gen)  # build je pod __main__, tady se nespustí

FRAMES = 24


def fresh_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = ar.FPS


def make_rig():
    fresh_scene()
    arm = rig.make_armature("rig", positions=gen._joints())
    arb.build_control_rig(arm, gen._joints())
    return arm


def joints_now(arm) -> dict:
    return {b: (arm.pose.bones[b].head.copy(), arm.pose.bones[b].tail.copy()) for b in ar.GAME_BONE_NAMES}


def check_pure_copy_of_bones_matches_zdz_rig():
    assert ar.GAME_BONES == rig.BONES, "zdz_animrig.GAME_BONES se rozešel se zdz_rig.BONES"
    assert ar.FPS == rig.FPS


def check_rest_pose_unchanged_by_controls():
    arm = make_rig()
    bpy.context.view_layer.update()
    for b, (h, t) in gen._joints().items():
        pb = arm.pose.bones[b]
        assert (pb.head - Vector(h)).length < 1e-3, f"{b}: hlava {tuple(pb.head)} != {h}"
        assert (pb.tail - Vector(t)).length < 1e-3, f"{b}: ocas {tuple(pb.tail)} != {t}"


def check_game_bones_keep_names_and_deform():
    arm = make_rig()
    deform = sorted(b.name for b in arm.data.bones if b.use_deform)
    assert deform == sorted(ar.GAME_BONE_NAMES), deform
    ctrl = [b.name for b in arm.data.bones if not b.use_deform]
    assert all(n.startswith(("CTRL_", "MCH_")) for n in ctrl), ctrl


def check_foot_control_moves_leg_and_knee_follows_pole():
    arm = make_rig()
    foot = arm.pose.bones["CTRL_foot_l"]
    foot.location = (0.0, 0.30, 0.12)
    bpy.context.view_layer.update()
    ankle = arm.pose.bones["foot_l"].head
    want = Vector(gen._joints()["foot_l"][0]) + Vector((0, 0.30, 0.12))
    assert (ankle - want).length < 2e-3, f"kotník {tuple(ankle)} != {tuple(want)}"
    knee = arm.pose.bones["shin_l"].head.copy()
    assert knee.y > -0.01, f"koleno nemíří dopředu: {tuple(knee)}"
    arm.pose.bones["CTRL_knee_l"].location = (-0.4, 0.0, 0.0)   # pole doleva = koleno doleva
    bpy.context.view_layer.update()
    assert arm.pose.bones["shin_l"].head.x < knee.x - 0.01


def check_body_moves_pelvis_but_planted_feet_stay():
    arm = make_rig()
    ankle0 = arm.pose.bones["foot_r"].head.copy()
    arm.pose.bones["CTRL_body"].location = (0.02, 0.0, -0.06)
    bpy.context.view_layer.update()
    assert abs(arm.pose.bones["pelvis"].head.z - (rig.HIP_Z - 0.06)) < 1e-4
    assert (arm.pose.bones["foot_r"].head - ankle0).length < 1e-3, "chodidlo se s tělem nesmí hnout"


def check_toe_roll_lifts_heel():
    arm = make_rig()
    arm.pose.bones["CTRL_toe_r"].rotation_euler = (-0.5, 0.0, 0.0)   # R X záporně = pata nahoru
    bpy.context.view_layer.update()
    foot = arm.pose.bones["foot_r"]
    toe0 = Vector(gen._joints()["foot_r"][1])
    assert foot.head.z > rig.ANKLE_Z + 0.03, "odval přes špičku nezvedl patu"
    # pivot je na zemi pod špičkou (kost končí 3 cm nad zemí), špička se tak pohne o pár mm
    assert (foot.tail - toe0).length < 0.02, f"špička ujela o {(foot.tail - toe0).length:.3f} m"


def key_test_motion(arm):
    """Zkušební pohyb: tělo se houpe, nohy střídavě krok, trup a ruka se točí."""
    stride = 0.5
    arb.set_root_motion(arm, FRAMES, stride / (FRAMES / ar.FPS))
    pb = arm.pose.bones
    for f in range(0, FRAMES, 6):
        u = f / FRAMES
        pb["CTRL_body"].location = (0.03 * math.sin(2 * math.pi * u), stride * u, -0.04 * abs(math.cos(2 * math.pi * u)))
        pb["CTRL_body"].rotation_euler = (0.1 * math.sin(2 * math.pi * u), 0.05, 0.1 * math.cos(2 * math.pi * u))
        for side, ph in (("l", 0.0), ("r", 0.5)):
            w = (u - ph) % 1.0
            lift = 0.10 * math.sin(math.pi * (w - 0.6) / 0.4) if w > 0.6 else 0.0
            base = stride * (u - w)   # kde noha naposled dopadla
            y = base if w <= 0.6 else base + stride * (w - 0.6) / 0.4
            pb[f"CTRL_foot_{side}"].location = (0.0, y, lift)
            pb[f"CTRL_foot_{side}"].rotation_euler = (0.2 * lift, 0.0, 0.1)
            pb[f"CTRL_toe_{side}"].rotation_euler = (2.0 * lift, 0.0, 0.0)
            pb[f"CTRL_knee_{side}"].location = (0.05, 0.0, 0.0)
        pb["spine"].rotation_euler = (0.1, 0.2 * math.sin(2 * math.pi * u), 0.0)
        pb["upper_arm_r"].rotation_euler = (0.6 * math.cos(2 * math.pi * u), 0.1, 0.2)
        pb["head"].rotation_euler = (0.0, 0.0, 0.3)
        for name in ("CTRL_body", "CTRL_foot_l", "CTRL_foot_r", "CTRL_knee_l", "CTRL_knee_r"):
            pb[name].keyframe_insert("location", frame=f)
        for name in ("CTRL_body", "CTRL_foot_l", "CTRL_foot_r", "CTRL_toe_l", "CTRL_toe_r", "spine",
                     "upper_arm_r", "head"):
            pb[name].keyframe_insert("rotation_euler", frame=f)
    return stride


def check_close_loop_makes_seamless_cycle():
    arm = make_rig()
    stride = key_test_motion(arm)
    arb.close_loop(arm, FRAMES)
    assert abs(arb.stride(arm, FRAMES) - stride) < 1e-6
    for fc in arb.fcurves(arm.animation_data.action):
        bone = arb.bone_of(fc)
        a, b = fc.evaluate(0), fc.evaluate(FRAMES)
        world_y = bone in ar.WORLD_CONTROLS and fc.data_path.endswith(".location") and fc.array_index == 1
        want = a + stride if world_y else a
        assert abs(b - want) < 1e-5, f"{fc.data_path}[{fc.array_index}]: {a} → {b}"
        assert any(m.type == "CYCLES" for m in fc.modifiers)


def check_bake_and_build_roundtrip():
    """Zapečený klip přehraný na čisté herní kostře = stejné klouby jako rig (bez pohybu kořene)."""
    arm = make_rig()
    key_test_motion(arm)
    arb.close_loop(arm, FRAMES)
    clip = arb.bake_clip(arm, FRAMES, "walk_rucni")
    shift = clip["strike_shift"]
    scene = bpy.context.scene
    root = arm.pose.bones["CTRL_root"]
    scene.frame_set(0)
    r0 = root.head.copy()
    scene.frame_set(FRAMES)
    r1 = root.head.copy()
    want = []
    for k in range(FRAMES):
        f = (k + shift) % FRAMES
        scene.frame_set(f)
        travel = r0 + (r1 - r0) * (f / FRAMES)
        want.append({b: (h - travel, t - travel) for b, (h, t) in joints_now(arm).items()})
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "clip.json"
        ar.write_clip(path, clip)
        rig2 = rig.make_armature("game", positions=gen._joints())
        rig2["zdz_clips"] = []
        arb.add_hand_clips(rig2, [{"name": "walk_rucni", "source": "clip.json"}], Path(tmp))
    assert "walk_rucni" in list(rig2["zdz_clips"])
    assert abs(rig2["zdz_len_walk_rucni"] - FRAMES / ar.FPS) < 1e-9
    assert rig2["zdz_speed_walk_rucni"] > 0
    rig2.animation_data.action = rig2.animation_data.nla_tracks["walk_rucni"].strips[0].action
    worst = 0.0
    for k in range(FRAMES):
        scene.frame_set(k)
        got = joints_now(rig2)
        for b in ar.GAME_BONE_NAMES:
            worst = max(worst, (got[b][0] - want[k][b][0]).length, (got[b][1] - want[k][b][1]).length)
    assert worst < 1e-3, f"klip se liší od rigu o {worst * 1000:.2f} mm"


def check_mirror_half_step_gives_mirrored_joints():
    """Zrcadlení půlkroku: klouby v cílovém snímku = zrcadlo kloubů zdroje + posun kořene."""
    fresh_scene()
    arm = rig.make_armature("rig")   # souměrná kostra, ať jde zrcadlo porovnat přesně
    arb.build_control_rig(arm, rig.joints())
    arb.set_root_motion(arm, FRAMES, 0.5 / (FRAMES / ar.FPS))
    pb = arm.pose.bones
    pb["CTRL_foot_l"].location, pb["CTRL_foot_l"].rotation_euler = (0.05, 0.30, 0.0), (0.1, 0.0, 0.2)
    pb["CTRL_foot_r"].location, pb["CTRL_foot_r"].rotation_euler = (-0.02, -0.20, 0.08), (0.3, 0.1, -0.1)
    pb["CTRL_toe_r"].rotation_euler = (-0.4, 0.0, 0.0)
    pb["CTRL_knee_l"].location = (0.10, 0.0, 0.0)
    pb["CTRL_body"].location, pb["CTRL_body"].rotation_euler = (0.02, 0.10, -0.03), (0.1, 0.05, 0.2)
    pb["spine"].rotation_euler = (0.1, 0.2, 0.1)
    pb["head"].rotation_euler = (0.0, 0.0, 0.3)
    pb["upper_arm_l"].rotation_euler = (0.5, 0.1, 0.3)
    pb["hand_l"].rotation_euler = (0.2, 0.0, 0.0)
    pb["forearm_r"].rotation_euler = (-0.3, 0.2, 0.0)
    arb.key_pose(arm, 0)
    bpy.context.scene.frame_set(0)
    src = joints_now(arm)
    assert arb.mirror_frames(arm, FRAMES, [0]) == [FRAMES // 2]
    bpy.context.scene.frame_set(FRAMES // 2)
    got = joints_now(arm)
    shift = Vector((0.0, 0.25, 0.0))   # kořen za půl dvojkroku
    worst = 0.0
    for b in ar.GAME_BONE_NAMES:
        h, t = src[ar.mirror_name(b)]
        for a, w in ((got[b][0], h), (got[b][1], t)):
            worst = max(worst, (a - (Vector((-w.x, w.y, w.z)) + shift)).length)
    assert worst < 2e-3, f"zrcadlená póza se liší o {worst * 1000:.2f} mm"


def check_missing_hand_clip_is_skipped():
    fresh_scene()
    arm = rig.make_armature("game", positions=gen._joints())
    with tempfile.TemporaryDirectory() as tmp:
        arb.add_hand_clips(arm, [{"name": "walk_rucni", "source": "neni.json"}], Path(tmp))
    assert list(arm["zdz_clips"]) == []


def check_oneshot_bake_and_hand_clip_without_loop():
    """Jednorázový klip: bez uzavření smyčky, klíče 0..frames-1, délka (frames-1)/FPS, příznak loop."""
    arm = make_rig()
    arm.pose.bones["CTRL_root"].lock_location = (True, True, True)
    arb.fit_idle(arm, rig.zombie_idle_kw(arm, gen.HUNCH, gen.IDLE))
    arb.copy_frame(arm, 0, FRAMES - 1)
    idle = arb.sample_pose(arm, 0)
    arm.pose.bones["CTRL_body"].location = (0.0, 0.2, -0.1)
    arm.pose.bones["spine"].rotation_euler = (0.5, 0.0, 0.0)
    arb.key_pose(arm, 10)
    clip = arb.bake_oneshot(arm, FRAMES, "lunge_rucni", idle)
    ar.validate_clip(clip)
    assert clip["frames"] == FRAMES and clip["loop"] is False and clip["speed"] == 0.0
    assert clip["idle_jump_start"] < 0.005 and clip["idle_jump_end"] < 0.005, clip
    assert ar.jump_error(clip["poses"][10], idle) > 0.2
    with tempfile.TemporaryDirectory() as tmp:
        ar.write_clip(Path(tmp) / "lunge.json", clip)
        rig2 = rig.make_armature("game", positions=gen._joints())
        rig2["zdz_clips"] = []
        arb.add_hand_clips(rig2, [{"name": "lunge_rucni", "source": "lunge.json"}], Path(tmp))
    assert "lunge_rucni" in list(rig2["zdz_clips"])
    assert abs(rig2["zdz_len_lunge_rucni"] - (FRAMES - 1) / ar.FPS) < 1e-9
    assert rig2["zdz_loop_lunge_rucni"] == 0 and rig2["zdz_speed_lunge_rucni"] == 0
    act = rig2.animation_data.nla_tracks["lunge_rucni"].strips[0].action
    last = max(k.co.x for fc in arb.fcurves(act) for k in fc.keyframe_points)
    assert last == FRAMES - 1, f"poslední klíč ve snímku {last}, čekal se {FRAMES - 1}"
    # hrana: smyčkový klip má dál klíč ve snímku `frames`
    assert "zdz_loop_walk_rucni" not in rig2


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
    print(f"[zdz-check] animrig: {len(checks)} kontrol, {failed} selhalo")
    sys.exit(1 if failed else 0)


main()
