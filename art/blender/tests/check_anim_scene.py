"""Kontroly animační scény stavbaře (art/blender/setup/anim_scene.py, běží v Blenderu).

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_anim_scene.py

Scéna se jednou vytvoří do dočasné složky (jako `python tools/anim_scene.py` poprvé) a kontroluje
se, že má, co návod slibuje: 60 FPS, smyčku, rig s tělem, reference, kamery a mřížku. Klip se jen
zapeče do paměti, do art/source/anim/ se nic nezapisuje.
"""
import importlib.util
import shutil
import sys
import tempfile
import traceback
from pathlib import Path

import bpy

SETUP = Path(__file__).resolve().parents[1] / "setup" / "anim_scene.py"
_spec = importlib.util.spec_from_file_location("anim_scene_check", SETUP)
S = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(S)  # main je pod __main__, tady se nespustí
ar, arb = S.ar, S.arb

TMP = Path(tempfile.mkdtemp(prefix="zdz_anim_scene_"))
BLEND = TMP / "stavbar_walk.blend"


def scene():
    return bpy.context.scene


def check_create_saves_scene_with_loop():
    S.create(BLEND, None)
    assert BLEND.exists()
    sc = scene()
    assert sc.render.fps == 60 and sc.render.fps_base == 1.0
    assert (sc.frame_start, sc.frame_end) == (0, S.FRAMES - 1)
    assert sc.camera.name == S.CAM_GAME


def check_rig_drives_body():
    arm = bpy.data.objects[S.RIG]
    body = bpy.data.objects[S.BODY]
    mods = [m for m in body.modifiers if m.type == "ARMATURE"]
    assert mods and mods[0].object == arm
    names = {b.name for b in arm.data.bones}
    assert set(ar.CONTROLS) <= names and set(ar.FK_BONES) <= names
    assert arm.animation_data.action.name == S.ACTION
    # herní kosti zůstávají deformační, ovladače ne
    assert all(arm.data.bones[n].use_deform for n in ar.IK_BONES + ar.FK_BONES)
    assert not any(arm.data.bones[n].use_deform for n in ar.CONTROLS)


def check_root_travels_and_camera_follows():
    sc = scene()
    arm = bpy.data.objects[S.RIG]
    cam = bpy.data.objects[S.CAM_GAME]
    sc.frame_set(0)
    y0, c0 = arm.pose.bones["CTRL_root"].head.y, cam.matrix_world.translation.y
    sc.frame_set(S.FRAMES)
    y1, c1 = arm.pose.bones["CTRL_root"].head.y, cam.matrix_world.translation.y
    want = S.SPEED * S.FRAMES / ar.FPS
    assert abs((y1 - y0) - want) < 1e-4, y1 - y0
    assert abs((c1 - c0) - want) < 1e-3, c1 - c0


def check_procedural_reference_walks_alongside():
    sc = scene()
    ref = bpy.data.objects["REF_proceduralni_kostra"]
    assert ref.animation_data.action.name == "walk"
    assert not any("." in a.name for a in bpy.data.actions), [a.name for a in bpy.data.actions]
    meshes = [o for o in bpy.data.objects if o.parent == ref and o.type == "MESH"]
    assert len(meshes) == 1 and meshes[0].data.materials[0].diffuse_color[3] < 1.0
    sc.frame_set(S.FRAMES)
    drive = bpy.data.objects["REF_proceduralni_jizda"]
    assert drive.matrix_world.translation.y > 0.5
    assert "REF_tripo_misto" in bpy.data.objects or "REF_tripo_kostra" in bpy.data.objects


def check_grid_and_side_camera():
    for name in ("Zem", "Mrizka_025", "Mrizka_1m", "Pravitko", S.CAM_SIDE, S.CAM_GAME_FAR):
        assert name in bpy.data.objects, name
    assert bpy.data.objects[S.CAM_SIDE].data.type == "ORTHO"
    assert "glTF_not_exported" not in bpy.data.collections


def check_step_change_updates_loop():
    sc = scene()
    sc["zdz_frames"], sc["zdz_speed"] = 48, 0.8
    S.apply_step(sc)
    assert (sc.frame_start, sc.frame_end) == (0, 47)
    arm = bpy.data.objects[S.RIG]
    assert abs(arb.stride(arm, 48) - 0.8 * 48 / ar.FPS) < 1e-5
    sc["zdz_frames"], sc["zdz_speed"] = S.FRAMES, S.SPEED
    S.apply_step(sc)


def check_bake_from_scene_is_valid_clip():
    sc = scene()
    arm = bpy.data.objects[S.RIG]
    arb.key_pose(arm, 0)
    arb.close_loop(arm, S.FRAMES)
    clip = arb.bake_clip(arm, S.FRAMES, S.CLIP)
    ar.validate_clip(clip)
    assert clip["frames"] == S.FRAMES and abs(clip["speed"] - S.SPEED) < 1e-4
    assert "Klouzání" in S.check_text(clip)
    sc.frame_set(0)


def _userpref_stamp():
    path = Path(bpy.utils.user_resource("CONFIG")) / "userpref.blend"
    return path.stat().st_mtime_ns if path.exists() else None


def check_panel_operators_key_and_mirror():
    before = _userpref_stamp()
    S.session(sys.executable)   # jako po otevření přes tools/anim_scene.py (bez okna)
    # Na pozadí s --factory-startup se předvolby animátora nesmí přepsat (nehoda 2026-12-19).
    assert _userpref_stamp() == before, "session() na pozadí uložila předvolby Blenderu"
    sc = scene()
    arm = bpy.data.objects[S.RIG]
    bpy.context.view_layer.objects.active = arm
    sc.frame_set(3)
    arm.pose.bones["CTRL_foot_l"].location = (0.0, 0.1, 0.05)
    assert bpy.ops.zdz.anim_key_pose() == {"FINISHED"}
    assert bpy.ops.zdz.anim_mirror(whole_half=True) == {"FINISHED"}
    keyed = S._keyed_frames(arm, 0, S.FRAMES)
    assert 3 in keyed and 3 + S.FRAMES // 2 in keyed, keyed
    assert bpy.ops.zdz.anim_check() == {"FINISHED"}
    assert "Klouzání" in S.STATE["status"]


def check_ctrl_s_bakes_clip_and_starts_build():
    started = []
    S._start_build = lambda: started.append(True)   # build se v kontrole nespouští
    S.CLIP_JSON = TMP / "stavbar_walk_rucni.json"   # do art/source/anim/ nic nezapisovat
    bpy.ops.wm.save_mainfile(filepath=str(BLEND))
    assert S.CLIP_JSON.exists() and started == [True], S.STATE.get("status")
    clip = ar.read_clip(S.CLIP_JSON)
    assert clip["clip"] == S.CLIP and clip["frames"] == S.FRAMES


def main():
    failed = 0
    checks = [(n, f) for n, f in globals().items() if n.startswith("check_") and callable(f)]
    for name, fn in checks:   # pořadí je důležité: první kontrola scénu vytvoří
        try:
            fn()
            print(f"  ok    {name}")
        except Exception:
            failed += 1
            print(f"  FAIL  {name}")
            traceback.print_exc()
    shutil.rmtree(TMP, ignore_errors=True)
    print(f"[zdz-check] anim_scene: {len(checks)} kontrol, {failed} selhalo")
    sys.exit(1 if failed else 0)


main()
