"""Ovládací rig pro ruční animaci a ruční klipy v buildu (běží uvnitř Blenderu).

Čistá matematika je v `zdz_animrig.py` (testy bez Blenderu), tady je jen to, co potřebuje bpy:

    build_control_rig(arm, joints)   přidá k herní kostře `zdz_rig` ovládací kosti, IK nohou,
                                     tvary ovladačů, barvy a kolekce kostí
    close_loop(arm, frames)          snímek `frames` = snímek 0 (+ krok u ovladačů ve světě),
                                     Cycles na všech křivkách (smyčka bez švu)
    bake_clip(arm, frames, ...)      akce → herní klip (JSON, 16 herních kostí, na místě)
    add_hand_clips(arm, specs, src)  build: klipy z JSON jako NLA stopy (jako `zdz_rig.add_clip`)
"""
from __future__ import annotations

import math
from pathlib import Path

import bpy
from mathutils import Matrix, Quaternion, Vector

import zdz_animrig as ar

FPS = ar.FPS

# Barvy ovladačů (témata Blenderu): levá modrá, pravá červená, střed žlutá, FK zelená.
COLOR_L, COLOR_R, COLOR_MID, COLOR_FK = "THEME04", "THEME01", "THEME09", "THEME03"
COLL_CTRL, COLL_FK, COLL_HIDDEN = "Ovladace", "Ruce_trup_FK", "Skryte"
WGT_COLLECTION = "WGT_tvary_ovladacu"


# --- kompatibilita s akcemi Blenderu 4.4+ (vrstvy a sloty) ------------------------------------

def fcurves(action) -> list:
    """Všechny křivky akce (Blender 5 má křivky v channelbagu slotu, starší přímo v akci)."""
    out = []
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            for bag in getattr(strip, "channelbags", []):
                out.extend(bag.fcurves)
    if not out and hasattr(action, "fcurves"):
        out = list(action.fcurves)
    return out


def remove_keys(fc, frame_test) -> int:
    """Smaže klíče, jejichž snímek splní `frame_test`. Po každém smazání se hledá znovu:
    odkazy na ostatní klíče po smazání neplatí (pole klíčů se přeskládá)."""
    removed = 0
    while True:
        hit = next((k for k in fc.keyframe_points if frame_test(k.co.x)), None)
        if hit is None:
            return removed
        fc.keyframe_points.remove(hit)
        removed += 1


def bone_of(fc) -> str | None:
    path = fc.data_path
    if path.startswith('pose.bones["'):
        return path[len('pose.bones["'):path.index('"]')]
    return None


# --- tvary ovladačů ---------------------------------------------------------------------------

def _wgt(name: str, verts: list, edges: list) -> bpy.types.Object:
    coll = bpy.data.collections.get(WGT_COLLECTION)
    if coll is None:
        coll = bpy.data.collections.new(WGT_COLLECTION)
        bpy.context.scene.collection.children.link(coll)
        coll.hide_viewport = True
        coll.hide_render = True
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, edges, [])
    obj = bpy.data.objects.new(name, mesh)
    coll.objects.link(obj)
    return obj


def _ring(n: int, rx: float, ry: float, cx=0.0, cy=0.0, z=0.0, plane="XY") -> tuple[list, list]:
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        u, v = cx + rx * math.cos(a), cy + ry * math.sin(a)
        pts.append((u, v, z) if plane == "XY" else (u, z, v))
    return pts, [(i, (i + 1) % n) for i in range(n)]


def _poly(pts: list) -> tuple[list, list]:
    return pts, [(i, (i + 1) % len(pts)) for i in range(len(pts))]


def widget_shapes(joints: dict) -> dict[str, bpy.types.Object]:
    """Tvary v metrech v osách ovladače (= osy modelu, kost míří do +Y)."""
    out = {}
    v, e = _ring(32, 0.55, 0.55)
    arrow = [(0, 0.55, 0), (0, 0.80, 0), (-0.08, 0.70, 0), (0.08, 0.70, 0)]
    n = len(v)
    out["root"] = _wgt("WGT_root", v + arrow, e + [(n, n + 1), (n + 1, n + 2), (n + 1, n + 3)])
    out["body"] = _wgt("WGT_body", *_poly([(-0.26, -0.18, 0), (0.26, -0.18, 0), (0.30, 0.16, 0),
                                            (-0.30, 0.16, 0)]))
    ankle, toe = joints["foot_l"]
    length = toe[1] - (ankle[1] - ar.HEEL_BACK) + 0.04
    out["foot"] = _wgt("WGT_foot", *_poly([(-0.07, -0.03, 0), (0.07, -0.03, 0), (0.08, length * 0.6, 0),
                                            (0.06, length, 0), (-0.06, length, 0),
                                            (-0.08, length * 0.6, 0)]))
    out["toe"] = _wgt("WGT_toe", *_ring(12, 0.07, 0.025, z=0.0, plane="XZ"))
    d = 0.04
    out["knee"] = _wgt("WGT_knee", [(0, 0, d), (d, 0, 0), (0, 0, -d), (-d, 0, 0), (0, d, 0), (0, -d, 0)],
                       [(0, 1), (1, 2), (2, 3), (3, 0), (4, 0), (4, 1), (4, 2), (4, 3), (5, 0), (5, 1), (5, 2),
                        (5, 3)])
    # FK: kroužek kolem kosti v polovině délky (v osách kosti, velikost podle délky kosti)
    out["fk"] = _wgt("WGT_fk", *_ring(16, 0.22, 0.22, z=0.5, plane="XZ"))
    return out


# --- stavba rigu ------------------------------------------------------------------------------

def _pole_angle(arm, side: str, knee_rest: Vector) -> float:
    """Úhel pole targetu, se kterým IK v klidu nechá koleno tam, kde je (hledá se numericky)."""
    con = arm.pose.bones[f"shin_{side}"].constraints["IK"]

    def err(a: float) -> float:
        con.pole_angle = a
        bpy.context.view_layer.update()
        return (arm.pose.bones[f"shin_{side}"].head - knee_rest).length

    best = min((math.radians(d) for d in range(-180, 180, 5)), key=err)
    step = math.radians(2.5)
    while step > 1e-5:
        best = min((best - step, best, best + step), key=err)
        step /= 2
    err(best)
    return best


def build_control_rig(arm, joints: dict) -> None:
    """Přidá ovládací kosti k herní kostře (16 kostí ze `zdz_rig.make_armature`).
    Herní kosti zůstanou deformační, se stejnými jmény a klidovou pózou."""
    layout = ar.control_layout(joints)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for name, (head, tail, parent) in layout.items():
        b = eb.new(name)
        b.head, b.tail, b.roll = Vector(head), Vector(tail), 0.0
        b.use_deform = False
    for name, (_h, _t, parent) in layout.items():
        if parent:
            eb[name].parent = eb[parent]
    eb["pelvis"].parent = eb["CTRL_body"]   # tělo nese pánev, pánev drží trup a stehna
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.select_set(False)

    data = arm.data
    colls = {n: data.collections.new(n) for n in (COLL_CTRL, COLL_FK, COLL_HIDDEN)}
    colls[COLL_HIDDEN].is_visible = False
    shapes = widget_shapes(joints)
    for pb in arm.pose.bones:
        name = pb.name
        bone = data.bones[name]
        if name.startswith("CTRL_"):
            colls[COLL_CTRL].assign(bone)
            pb.rotation_mode = "XYZ"
            kind = name.split("_")[1]
            pb.custom_shape = shapes[kind]
            pb.use_custom_shape_bone_size = False
            side = name[-1] if name[-2] == "_" else ""
            bone.color.palette = {"l": COLOR_L, "r": COLOR_R}.get(side, COLOR_MID)
        elif name in ar.FK_BONES and name != "pelvis":
            colls[COLL_FK].assign(bone)
            pb.rotation_mode = "XYZ"
            pb.custom_shape = shapes["fk"]
            side = name[-1] if name[-2] == "_" else ""
            bone.color.palette = {"l": COLOR_L, "r": COLOR_R}.get(side, COLOR_FK)
            pb.lock_location = (True, True, True)
        else:   # pánev, nohy pod IK, pomocné kosti: animátor na ně nesahá
            colls[COLL_HIDDEN].assign(bone)
            pb.lock_location = (True, True, True)
    # Zámky: kořen jen dopředu, špička jen odval (X), koleno jen posun.
    root = arm.pose.bones["CTRL_root"]
    root.lock_location = (True, False, True)
    root.lock_rotation = (True, True, True)
    root.lock_rotation_w = True
    for side in ("l", "r"):
        toe = arm.pose.bones[f"CTRL_toe_{side}"]
        toe.lock_location = (True, True, True)
        toe.lock_rotation = (False, True, True)
        arm.pose.bones[f"CTRL_knee_{side}"].lock_rotation = (True, True, True)
    for pb in arm.pose.bones:
        pb.lock_scale = (True, True, True)

    for side in ("l", "r"):
        shin = arm.pose.bones[f"shin_{side}"]
        ik = shin.constraints.new("IK")
        ik.name = "IK"
        ik.target, ik.subtarget = arm, f"MCH_foot_{side}"
        ik.pole_target, ik.pole_subtarget = arm, f"CTRL_knee_{side}"
        ik.chain_count = 2
        ik.use_stretch = False
        foot = arm.pose.bones[f"foot_{side}"]
        cr = foot.constraints.new("COPY_ROTATION")
        cr.name = "Chodidlo"
        cr.target, cr.subtarget = arm, f"MCH_foot_{side}"
        _pole_angle(arm, side, Vector(joints[f"shin_{side}"][0]))

    data.display_type = "OCTAHEDRAL"
    arm.show_in_front = True
    arm["zdz_anim_rig"] = 1


# --- smyčka -----------------------------------------------------------------------------------

def stride(arm, frames: int) -> float:
    """Délka dvojkroku = posun kořene mezi snímky 0 a `frames` (m)."""
    act = arm.animation_data.action if arm.animation_data else None
    for fc in fcurves(act) if act else []:
        if bone_of(fc) == "CTRL_root" and fc.data_path.endswith(".location") and fc.array_index == 1:
            return fc.evaluate(frames) - fc.evaluate(0)
    return 0.0


def set_root_motion(arm, frames: int, speed: float) -> None:
    """Kořen jede rovnoměrně: klíče 0 a `frames`, lineárně, Cycles s posunem."""
    pb = arm.pose.bones["CTRL_root"]
    for f, y in ((0, 0.0), (frames, speed * frames / FPS)):
        pb.location = (0.0, y, 0.0)
        pb.keyframe_insert("location", index=1, frame=f, group="CTRL_root")
    for fc in fcurves(arm.animation_data.action):
        if bone_of(fc) == "CTRL_root":
            for k in fc.keyframe_points:
                k.interpolation = "LINEAR"
    _cycles(arm)


def _cycles(arm) -> None:
    for fc in fcurves(arm.animation_data.action):
        if not any(m.type == "CYCLES" for m in fc.modifiers):
            m = fc.modifiers.new("CYCLES")
            m.mode_before = m.mode_after = "REPEAT_OFFSET"


def close_loop(arm, frames: int) -> list[str]:
    """Snímek `frames` = snímek 0 na všech křivkách (u ovladačů ve světě o krok dál), klíče za
    koncem a před začátkem smaže, všem křivkám dá Cycles. Vrací upozornění pro animátora."""
    notes = []
    act = arm.animation_data.action if arm.animation_data else None
    if act is None:
        return ["Akce chybí, není co uzavřít."]
    step = stride(arm, frames)
    removed = 0
    for fc in fcurves(act):
        bone = bone_of(fc)
        if bone == "CTRL_root":
            continue
        # Cycles teď nesmí ovlivnit hodnotu ve snímku 0 (dřív uzavřená smyčka)
        mods = [m for m in fc.modifiers if m.type == "CYCLES"]
        for m in mods:
            m.mute = True
        removed += remove_keys(fc, lambda x: x < -0.5 or x > frames + 0.5)
        v0 = fc.evaluate(0)
        if bone in ar.WORLD_CONTROLS and fc.data_path.endswith(".location") and fc.array_index == 1:
            v0 += step
        end = [k for k in fc.keyframe_points if abs(k.co.x - frames) < 0.5]
        if end:
            end[0].co.y = v0
            end[0].handle_left.y = end[0].handle_right.y = v0
        else:
            fc.keyframe_points.insert(frames, v0)
        for m in mods:
            m.mute = False
        fc.update()
    _cycles(arm)
    if removed:
        notes.append(f"Smazáno {removed} klíčů mimo smyčku 0–{frames}.")
    return notes


# --- klíčování a zrcadlení -------------------------------------------------------------------

# Kosti, které animátor klíčuje: ovladače bez kořene (ten jede rychlostí) a FK trup, hlava, ruce.
ANIM_BONES = tuple(c for c in ar.CONTROLS if c != "CTRL_root") + tuple(b for b in ar.FK_BONES
                                                                      if b != "pelvis")


def _key_bone(pb, frame: int) -> None:
    if not all(pb.lock_location):
        pb.keyframe_insert("location", frame=frame, group=pb.name)
    if not all(pb.lock_rotation):
        pb.keyframe_insert("rotation_euler", frame=frame, group=pb.name)


def key_pose(arm, frame: int) -> None:
    """Klíč celé pózy (všechny ovladače a FK kosti kromě kořene) ve snímku `frame`."""
    if arm.animation_data is None or arm.animation_data.action is None:
        arm.animation_data_create()
    for name in ANIM_BONES:
        _key_bone(arm.pose.bones[name], frame)


def _root_y(arm, frame: float) -> float:
    act = arm.animation_data.action if arm.animation_data else None
    for fc in fcurves(act) if act else []:
        if bone_of(fc) == "CTRL_root" and fc.data_path.endswith(".location") and fc.array_index == 1:
            return fc.evaluate(frame)   # Cycles s posunem: platí i za koncem smyčky
    return 0.0


def mirror_frames(arm, frames: int, sources: list[int]) -> list[int]:
    """Póza ze snímku `f` zrcadlově (levá ↔ pravá) do snímku o půl dvojkroku dál, posunutá
    o to, kam mezitím dojel kořen. Počítá se v prostoru kostry (W = M·Mklid⁻¹ zrcadlí rovina
    X = 0), takže nezáleží na natočení (roll) kostí. Vrací cílové snímky."""
    scene = bpy.context.scene
    keep = scene.frame_current
    flip = Matrix.Diagonal((-1.0, 1.0, 1.0, 1.0))
    rest = {n: arm.data.bones[n].matrix_local for n in ANIM_BONES}
    sampled = []
    stride_len = stride(arm, frames)
    for f in sources:
        scene.frame_set(f)
        mats = {n: arm.pose.bones[n].matrix.copy() for n in ANIM_BONES}
        dst, _ = ar.half_target(f, frames, stride_len)
        shift = _root_y(arm, f + frames // 2) - _root_y(arm, f) - (stride_len if dst < f else 0.0)
        sampled.append((f, dst, shift, mats))
    done = []
    for _f, dst, shift, mats in sampled:
        scene.frame_set(dst)
        move = Matrix.Translation((0.0, shift, 0.0))
        for name in ANIM_BONES:   # pořadí ANIM_BONES = rodiče před dětmi
            src = ar.mirror_name(name)
            world = flip @ (mats[src] @ rest[src].inverted()) @ flip
            pb = arm.pose.bones[name]
            pb.matrix = move @ world @ rest[name]
            bpy.context.view_layer.update()
            _key_bone(pb, dst)
        done.append(dst)
    scene.frame_set(keep)
    return done


# --- zapečení akce na herní klip --------------------------------------------------------------

def _rest(arm) -> dict:
    return {b: (tuple(map(tuple, arm.data.bones[b].matrix_local.to_3x3())), tuple(arm.data.bones[b].head_local))
            for b in ar.GAME_BONE_NAMES}


def game_joints(arm) -> dict:
    return {b: (tuple(arm.data.bones[b].head_local), tuple(arm.data.bones[b].tail_local))
            for b in ar.GAME_BONE_NAMES}


def _sample(arm) -> dict:
    out = {}
    for b in ar.GAME_BONE_NAMES:
        pb = arm.pose.bones[b]
        m = pb.matrix.to_3x3().normalized()
        out[b] = (tuple(map(tuple, m)), tuple(pb.head))
    return out


def bake_clip(arm, frames: int, clip: str, cycles: int = 1, source: str = "") -> dict:
    """Projde snímky 0..frames-1 a vrátí klip (dict pro `zdz_animrig.write_clip`).
    Klip je na místě (odečte se rovnoměrný pohyb kořene), začíná dopadem levé (pravidlo 47)."""
    scene = bpy.context.scene
    keep = scene.frame_current
    rest = _rest(arm)
    root = arm.pose.bones["CTRL_root"]
    scene.frame_set(0)
    root0 = tuple(root.head)
    scene.frame_set(frames)
    root1 = tuple(root.head)
    end_pose = None
    poses, feet = [], {k: [] for k in ("kotnik_l", "kotnik_r", "spicka_l", "spicka_r")}
    inplace = {"l": [], "r": []}
    for f in list(range(frames)) + [frames]:
        scene.frame_set(f)
        travel = ar.travel_at(root0, root1, f, 0, frames)
        pose = ar.pose_from_matrices(rest, _sample(arm), travel)
        if f == frames:
            end_pose = pose
            break
        poses.append(pose)
        for s in ("l", "r"):
            pb = arm.pose.bones[f"foot_{s}"]
            feet[f"kotnik_{s}"].append(tuple(pb.head))
            feet[f"spicka_{s}"].append(tuple(pb.tail))
            inplace[s].append(ar.v_sub(tuple(pb.head), travel))
    scene.frame_set(keep)

    joints = game_joints(arm)
    rest_z = {f"kotnik_{s}": joints[f"foot_{s}"][0][2] for s in ("l", "r")}
    rest_z.update({f"spicka_{s}": joints[f"foot_{s}"][1][2] for s in ("l", "r")})
    worst, where = ar.worst_slide(feet, rest_z)
    z_on = rest_z["kotnik_l"] + ar.CONTACT_TOL
    shift = ar.strike_frame([p[2] for p in inplace["l"]], z_on)
    notes = []
    if shift is None:
        notes.append("levá noha v cyklu nedopadá (kotník nikdy na zemi), klip začíná snímkem 0")
        shift = 0
    poses = ar.rotate(poses, shift)
    ankle_l, ankle_r = ar.rotate(inplace["l"], shift), ar.rotate(inplace["r"], shift)
    phase = ar.pass_phase(ankle_l, ankle_r, z_on)
    dist = ar.v_sub(root1, root0)
    speed = math.hypot(dist[0], dist[1]) / (frames / FPS)
    seam = ar.seam_error(poses[(frames - shift) % frames], end_pose)
    return ar.make_clip(clip, poses, speed, joints, cycles=cycles,
                        pass_phase=None if phase is None else round(phase, 4),
                        strike_shift=shift, slide=round(worst, 4), slide_where=where,
                        seam=round(seam, 5), source=source, notes=notes)


# --- jednorázové klipy: klidová póza, zapečení bez smyčky -------------------------------------

def idle_matrices(arm, idle_kw: dict) -> dict:
    """Klidová póza stavbaře (`idle_pose(0)`, na ni navazuje hra) jako matice herních kostí
    v prostoru kostry. Spočítá se na pomocné herní kostře se stejným klidem, ta se hned smaže."""
    import zdz_rig as zr
    keep = bpy.context.view_layer.objects.active
    tmp = zr.make_armature("tmp_idle", positions=game_joints(arm))
    zr.apply_pose(tmp, zr.idle_pose(0.0, **idle_kw))
    bpy.context.view_layer.update()
    out = {b: tmp.pose.bones[b].matrix.copy() for b in ar.GAME_BONE_NAMES}
    data = tmp.data
    bpy.data.objects.remove(tmp)
    bpy.data.armatures.remove(data)
    if keep is not None:
        bpy.context.view_layer.objects.active = keep
    return out


def fit_idle(arm, idle_kw: dict) -> None:
    """Nastaví ovladače tak, aby herní kosti seděly na klidové póze (idle), a zaklíčuje ji
    ve snímku 0 (viz `key_pose`). Ovladač = změna kosti vůči klidu (D = P·Rklid⁻¹) na jeho klidu."""
    target = idle_matrices(arm, idle_kw)
    pb = arm.pose.bones
    rest = {n: b.matrix_local.copy() for n, b in arm.data.bones.items()}
    delta = {b: target[b] @ rest[b].inverted() for b in ar.GAME_BONE_NAMES}

    def put(name: str, matrix) -> None:
        pb[name].matrix = matrix
        bpy.context.view_layer.update()

    for name in ar.CONTROLS:
        if name != "CTRL_root":
            pb[name].location = (0.0, 0.0, 0.0)
            pb[name].rotation_euler = (0.0, 0.0, 0.0)
    for name in ar.FK_BONES:
        pb[name].rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    put("CTRL_body", delta["pelvis"] @ rest["CTRL_body"])
    for s in ("l", "r"):
        put(f"CTRL_foot_{s}", delta[f"foot_{s}"] @ rest[f"CTRL_foot_{s}"])
        knee = Matrix.Translation(target[f"shin_{s}"].translation - rest[f"shin_{s}"].translation)
        put(f"CTRL_knee_{s}", knee @ rest[f"CTRL_knee_{s}"])
    for name in ar.FK_BONES:   # rodiče před dětmi
        if name != "pelvis":
            put(name, target[name])
    key_pose(arm, 0)


def sample_pose(arm, frame: int) -> dict:
    """Herní póza (formát klipu) rigu ve snímku `frame`, bez posunu kořene."""
    scene = bpy.context.scene
    keep = scene.frame_current
    scene.frame_set(frame)
    root = tuple(arm.pose.bones["CTRL_root"].head)
    pose = ar.pose_from_matrices(_rest(arm), _sample(arm), root)
    scene.frame_set(keep)
    return pose


def copy_frame(arm, src: int, dst: int) -> None:
    """Klíče všech animovaných kanálů ze snímku `src` do `dst` (hodnota křivky ve `src`)."""
    act = arm.animation_data.action if arm.animation_data else None
    for fc in fcurves(act) if act else []:
        if bone_of(fc) == "CTRL_root":
            continue
        v = fc.evaluate(src)
        hit = next((k for k in fc.keyframe_points if abs(k.co.x - dst) < 0.5), None)
        if hit is not None:
            hit.co.y = v
            hit.handle_left.y = hit.handle_right.y = v
        else:
            fc.keyframe_points.insert(dst, v)
        fc.update()


def bake_oneshot(arm, frames: int, clip: str, idle_ref: dict | None = None, source: str = "") -> dict:
    """Jednorázový klip ze snímků 0..frames-1 (kořen stojí, rychlost 0, bez smyčky).
    `idle_ref` = klidová póza (formát klipu), proti které se měří skok na začátku a na konci."""
    scene = bpy.context.scene
    keep = scene.frame_current
    rest = _rest(arm)
    scene.frame_set(0)
    root0 = tuple(arm.pose.bones["CTRL_root"].head)
    poses, feet = [], {k: [] for k in ("kotnik_l", "kotnik_r", "spicka_l", "spicka_r")}
    for f in range(frames):
        scene.frame_set(f)
        poses.append(ar.pose_from_matrices(rest, _sample(arm), root0))
        for s in ("l", "r"):
            pb = arm.pose.bones[f"foot_{s}"]
            feet[f"kotnik_{s}"].append(tuple(pb.head))
            feet[f"spicka_{s}"].append(tuple(pb.tail))
    scene.frame_set(keep)
    joints = game_joints(arm)
    rest_z = {f"kotnik_{s}": joints[f"foot_{s}"][0][2] for s in ("l", "r")}
    rest_z.update({f"spicka_{s}": joints[f"foot_{s}"][1][2] for s in ("l", "r")})
    worst, where = ar.worst_slide(feet, rest_z)
    meta = {}
    if idle_ref is not None:
        meta["idle_jump_start"] = round(ar.jump_error(poses[0], idle_ref), 5)
        meta["idle_jump_end"] = round(ar.jump_error(poses[-1], idle_ref), 5)
    return ar.make_clip(clip, poses, 0.0, joints, cycles=0, loop=False, slide=round(worst, 4),
                        slide_where=where, source=source, notes=[], **meta)


# --- build: ruční klipy z JSON ----------------------------------------------------------------

def add_clip_from_json(arm, name: str, clip: dict) -> None:
    """Klip jako NLA stopa (jako `zdz_rig.add_clip`): klíče 0..frames, poslední = první."""
    if arm.animation_data is None:
        arm.animation_data_create()
    ad = arm.animation_data
    ad.action = bpy.data.actions.new(name)
    frames = clip["frames"]
    loop = clip.get("loop", True)
    prev: dict = {}
    rest_rot = {b: arm.data.bones[b].matrix_local.to_3x3() for b in ar.GAME_BONE_NAMES}
    # smyčka: klíče 0..frames, poslední = první; jednorázový klip: klíče 0..frames-1 a konec zůstane
    for f in range(frames + 1 if loop else frames):
        p = clip["poses"][f % frames]
        for b in ar.GAME_BONE_NAMES:
            pb = arm.pose.bones[b]
            r = Quaternion(p["rot"][b]).to_matrix()
            q = (rest_rot[b].inverted() @ r @ rest_rot[b]).to_quaternion()
            if b in prev:
                q.make_compatible(prev[b])
            prev[b] = q
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=f)
        pelvis = arm.pose.bones["pelvis"]
        pelvis.location = rest_rot["pelvis"].inverted() @ Vector(p["pelvis_loc"])
        pelvis.keyframe_insert("location", frame=f)
    action = ad.action
    ad.action = None
    track = ad.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, action)
    strip.name = name
    arm["zdz_clips"] = list(arm["zdz_clips"]) + [name]
    arm[f"zdz_len_{name}"] = (frames if loop else frames - 1) / FPS
    if not loop:
        # příznak pro hru: tenhle klip se nesmyčkuje (hra ho zatím nastavuje jako smyčku)
        arm[f"zdz_loop_{name}"] = 0
    arm[f"zdz_cycles_{name}"] = int(clip.get("cycles", 1))
    arm[f"zdz_speed_{name}"] = float(clip["speed"])
    if clip.get("pass_phase") is not None:
        arm[f"zdz_pass_phase_{name}"] = float(clip["pass_phase"])


def add_hand_clips(arm, specs: list, source_dir: Path) -> None:
    """Ruční klipy z `assets.toml` (`hand_clips = [{ name, source }]`, cesta od `art/source/`).
    Chybějící soubor se přeskočí s hláškou (animace ještě nevznikla), vadný build zastaví.
    Jednorázový klip má v JSON `"loop": false` (klíče 0..frames-1, bez uzavření smyčky)."""
    if not specs:
        return
    if arm is None:
        raise SystemExit("hand_clips: model nemá kostru")
    for spec in specs:
        path = source_dir / spec["source"]
        name = spec.get("name") or Path(spec["source"]).stem
        if not path.exists():
            print(f"[zdz] ruční klip {name}: {spec['source']} zatím neexistuje, přeskakuji")
            continue
        clip = ar.read_clip(path)
        off = ar.rest_mismatch(clip, game_joints(arm))
        add_clip_from_json(arm, name, clip)
        warn = f", POZOR klid kostry se liší o {off * 100:.1f} cm" if off > 0.01 else ""
        kind = "jednorázový" if not clip.get("loop", True) else f"{clip['speed']:.2f} m/s"
        print(f"[zdz] ruční klip {name}: {clip['frames']} snímků, {kind}, "
              f"klouzání {clip.get('slide', 0) * 100:.1f} cm{warn}")
