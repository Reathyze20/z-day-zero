"""Videa a kontaktní snímky klipů z glb postavy (podklad k verdiktu klipů z Tripa).

    blender -b --factory-startup --disable-autoexec -P render_motion_clips.py -- \
        <glb> <výstupní složka> <předpona> <klip,klip,...> [--stills]

Na klip: `<předpona>_<klip>_34.mp4` (pohled ze 3/4 zepředu) a `<předpona>_<klip>_shora.mp4`
(kamera hry: sklon 55°, zezadu, na model). Smyčky jedou aspoň 4 s, jednorázové klipy jednou
a pak 0,5 s drží konec.
Navázání (`--chain`): pohybový klip → výpad → pohybový klip (`<předpona>_navazani_vypad_{34,shora}.mp4`)
a pohybový klip → výpad → příchod do držení → držení (`<předpona>_navazani_chyceni_*`). Každý klip
začíná v průchozí póze pohybového klipu (zdz_pass_phase), přechody jako ve hře: crossfade
`BLEND_S` = 0,06 s z aktuální pózy (`tune_oneshot_blend`). Pak se `<klip,...>` může vynechat
(zadá se `-`). Posun kořene z extras (`zdz_root_delta_<klip>`, u smyček s rychlostí
`zdz_speed_<klip>` posun vpřed) se přidá na kořen modelu a kamera ho sleduje, takže video ukazuje
to, co udělá hra. S `--stills` se místo videí uloží 6 snímků klipu (PNG) pro kontaktní list.
"""
import math
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, out_dir, prefix, clip_arg = argv[:4]
STILLS = "--stills" in argv
CLIPS = [] if clip_arg == "-" else clip_arg.split(",")
CHAIN = "--chain" in argv
BLEND_S = 0.06
def _opt(flag: str, default: str) -> str:
    return argv[argv.index(flag) + 1] if flag in argv else default


# Klipy řetězů: výchozí sada Tripo, pro Mixamo `--move run_mx --lunge lunge_mx --grab-in grab_in_mx --grab grab_mx`.
MOVE_CLIP, MOVE_S = _opt("--move", "run_tripo"), 1.6
LUNGE_CLIP, GRAB_IN_CLIP, GRAB_CLIP = _opt("--lunge", "lunge_tripo"), _opt("--grab-in", "grab_in_tripo"), _opt("--grab", "grab_tripo")
GRAB_HOLD_S = 2.0
LOOP_MIN_S = 4.0
HOLD_S = 0.5
FPS = 60

sc = bpy.context.scene
sc.render.fps = FPS
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=glb)
arm = next(o for o in sc.objects if o.type == "ARMATURE")
extras = {k: arm[k] for k in arm.keys()}
ad = arm.animation_data or arm.animation_data_create()
for t in list(ad.nla_tracks):
    ad.nla_tracks.remove(t)

root = bpy.data.objects.new("root", None)
sc.collection.objects.link(root)
arm.parent = root

eng = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
sc.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in eng else "BLENDER_EEVEE_NEXT"
sc.render.resolution_x, sc.render.resolution_y = 720, 720
sc.view_settings.view_transform = "Standard"
w = sc.world or bpy.data.worlds.new("W")
sc.world = w
w.use_nodes = True
bg = w.node_tree.nodes.get("Background")
bg.inputs[0].default_value = (0.32, 0.34, 0.36, 1)
bg.inputs[1].default_value = 0.6

# Podlaha se šachovnicí (ukáže posun postavy a klouzání chodidel).
bpy.ops.mesh.primitive_plane_add(size=60)
floor = bpy.context.object
m = bpy.data.materials.new("floor")
m.use_nodes = True
nt = m.node_tree
chk = nt.nodes.new("ShaderNodeTexChecker")
chk.inputs["Scale"].default_value = 60
chk.inputs["Color1"].default_value = (0.26, 0.26, 0.25, 1)
chk.inputs["Color2"].default_value = (0.18, 0.18, 0.17, 1)
nt.links.new(chk.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
floor.data.materials.append(m)

bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(30)))
bpy.context.object.data.energy = 3.0


def camera(loc, target, lens, parent):
    bpy.ops.object.camera_add(location=loc)
    c = bpy.context.object
    c.data.lens = lens
    c.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    c.parent = parent
    return c


pitch = math.radians(55)
dist = 7.0
views = {
    "34": camera((2.6, 3.6, 1.7), (0, 0, 0.85), 50, root),
    "shora": camera((0, -math.cos(pitch) * dist, math.sin(pitch) * dist + 0.9), (0, 0, 0.9), 40, root),
}

ff = sc.render.image_settings
if STILLS:
    ff.file_format = "PNG"
else:
    if hasattr(ff, "media_type"):
        ff.media_type = "VIDEO"
    ff.file_format = "FFMPEG"
    sc.render.ffmpeg.format = "MPEG4"
    sc.render.ffmpeg.codec = "H264"
    sc.render.ffmpeg.constant_rate_factor = "HIGH"

acts = {a.name.split("|")[-1].split(".")[0]: a for a in bpy.data.actions}
for clip in CLIPS:
    act = acts[clip]
    tag = clip.removesuffix("_tripo").removesuffix("_mx")      # soubor stavbar_tripo_<klip>_{34,shora}.mp4
    ad.action = act
    if hasattr(ad, "action_slot") and act.slots:
        ad.action_slot = act.slots[0]
    a, b = int(act.frame_range[0]), int(act.frame_range[1])
    length = max(1, b - a)
    oneshot = extras.get(f"zdz_kind_{clip}") == "oneshot"
    speed = float(extras.get(f"zdz_speed_{clip}", 0.0))
    delta = extras.get(f"zdz_root_delta_{clip}", [0.0, 0.0])
    loops = 1 if oneshot else max(1, math.ceil(LOOP_MIN_S * FPS / length))
    total = length * loops + (round(HOLD_S * FPS) if oneshot else 0)
    if not oneshot:
        act.use_cyclic = True
        for fc in getattr(act, "fcurves", []):
            if not fc.modifiers:
                fc.modifiers.new("CYCLES")
    else:
        # po konci drží poslední snímek (bez cyklu)
        for fc in getattr(act, "fcurves", []):
            for md in list(fc.modifiers):
                fc.modifiers.remove(md)
    # kořen: lineární posun (jednorázový: delta za klip a pak stojí, smyčka: speed · t)
    root.animation_data_clear()
    for f in range(0, total + 1):
        sc.frame_set(a + f)
        t = f / FPS
        if oneshot:
            k = min(1.0, f / length)
            root.location = (delta[0] * k, delta[1] * k, 0.0)
        else:
            root.location = (0.0, speed * t, 0.0)
        root.keyframe_insert("location", frame=a + f)
    sc.frame_start, sc.frame_end = a, a + total
    for vname, cam in views.items():
        sc.camera = cam
        if STILLS:
            if vname != "34":
                continue
            for k in range(6):
                sc.frame_set(a + round(k * length / 6))
                sc.render.filepath = f"{out_dir}/{prefix}_{tag}_still{k}.png"
                bpy.ops.render.render(write_still=True)
        else:
            sc.render.filepath = f"{out_dir}/{prefix}_{tag}_{vname}.mp4"
            bpy.ops.render.render(animation=True)
        print("ZDZ-VIDEO", sc.render.filepath, act.name, a, b, loops)


def _use(act):
    ad.action = act
    if hasattr(ad, "action_slot") and act.slots:
        ad.action_slot = act.slots[0]


def _grab_pose() -> dict:
    return {pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in arm.pose.bones}


def _eval_pose(act, frame: float) -> dict:
    _use(act)
    sc.frame_set(int(math.floor(frame)), subframe=frame - math.floor(frame))
    return _grab_pose()


def _mix(p0: dict, p1: dict, w: float) -> dict:
    out = {}
    for k, (l1, q1) in p1.items():
        l0, q0 = p0[k]
        q = q0.slerp(q1, w)
        out[k] = (l0.lerp(l1, w), q)
    return out


def render_chain(tag: str, parts: list[str]) -> None:
    """parts = pořadí klipů; první je pohybový (v průchozí póze), poslední se u držení opakuje."""
    for fc in getattr(acts[MOVE_CLIP], "fcurves", []):
        if not fc.modifiers:
            fc.modifiers.new("CYCLES")
    segs, cur = [], 0
    for clip in parts:
        act = acts[clip]
        a, b = act.frame_range[0], act.frame_range[1]
        length = b - a
        oneshot = extras.get(f"zdz_kind_{clip}") == "oneshot"
        if clip == MOVE_CLIP:
            start = a + extras[f"zdz_pass_phase_{clip}"] / extras[f"zdz_cycles_{clip}"] * length
            n = round(MOVE_S * FPS)
        elif oneshot:
            start, n = a, round(length)
        else:   # držení (smyčka) hraje GRAB_HOLD_S od začátku
            start, n = a, round(GRAB_HOLD_S * FPS)
        segs.append((clip, act, start, n, a, b, oneshot, cur))
        cur += n
    total = cur
    # pózy po snímcích s crossfade z aktuální pózy na začátku každého dalšího klipu
    baked, pos, last_pose = [], [0.0, 0.0], None
    blend_n = max(1, round(BLEND_S * FPS))
    for si, (clip, act, start, n, a, b, oneshot, c0) in enumerate(segs):
        speed = float(extras.get(f"zdz_speed_{clip}", 0.0))
        delta = extras.get(f"zdz_root_delta_{clip}", [0.0, 0.0])
        entry = last_pose
        base = list(pos)
        for f in range(n):
            fr = start + f
            if oneshot:
                fr = min(fr, b)
            elif clip != MOVE_CLIP:
                fr = a + (fr - a) % max(1, (b - a))
            elif fr > b:
                fr = a + (fr - a) % (b - a)
            pose = _eval_pose(act, fr)
            if entry is not None and f < blend_n:
                pose = _mix(entry, pose, (f + 1) / (blend_n + 1))
            if oneshot:
                k = min(1.0, f / max(1, n - 1))
                pos = [base[0] + delta[0] * k, base[1] + delta[1] * k]
            else:
                pos = [base[0], base[1] + speed * f / FPS]
            baked.append((pose, tuple(pos)))
            last_pose = pose
    # zapéct do jedné akce
    ad.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    root.animation_data_clear()
    for i, (pose, p) in enumerate(baked):
        for name, (loc, q) in pose.items():
            pb = arm.pose.bones[name]
            pb.location, pb.rotation_quaternion = loc, q
            pb.keyframe_insert("location", frame=i)
            pb.keyframe_insert("rotation_quaternion", frame=i)
        root.location = (p[0], p[1], 0.0)
        root.keyframe_insert("location", frame=i)
    sc.frame_start, sc.frame_end = 0, len(baked) - 1
    for vname, cam in views.items():
        sc.camera = cam
        sc.render.filepath = f"{out_dir}/{prefix}_navazani_{tag}_{vname}.mp4"
        bpy.ops.render.render(animation=True)
        print("ZDZ-VIDEO", sc.render.filepath, "->".join(parts), len(baked) / FPS, "s")
    # počátky snímků u švů (jen pro prohlídku): poslední před a první po přechodu
    for k, (clip, act, start, n, a, b, oneshot, c0) in enumerate(segs[1:], 1):
        for off, lab in ((-1, "pred"), (0, "po")):
            sc.frame_set(max(0, c0 + off))
            sc.camera = views["34"]
            ff2 = sc.render.image_settings
            if hasattr(ff2, "media_type"):
                ff2.media_type = "IMAGE"
            ff2.file_format = "PNG"
            sc.render.filepath = f"{out_dir}/{prefix}_navazani_{tag}_sev{k}_{lab}.png"
            bpy.ops.render.render(write_still=True)
    if hasattr(ff2, "media_type"):
        ff2.media_type = "VIDEO"
    ff2.file_format = "FFMPEG"


if CHAIN:
    render_chain("vypad", [MOVE_CLIP, LUNGE_CLIP, MOVE_CLIP])
    render_chain("chyceni", [MOVE_CLIP, LUNGE_CLIP, GRAB_IN_CLIP, GRAB_CLIP])
