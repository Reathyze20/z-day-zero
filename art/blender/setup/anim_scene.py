"""Animační scéna pro ruční chůzi stavbaře (běží v Blenderu, spouští ji `tools/anim_scene.py`).

Návod pro animátora je v `docs/animace-rucne.md`. Skript má režimy (argumenty za `--`):

    create <blend> [<tripo.glb>] [--clip <jméno> --frames <N>]
                                  nová scéna: stavbař na ovládacím rigu, mřížka 0,25 m, herní
                                  kamera a kamera z boku, 60 FPS, reference (procedurální `walk`,
                                  Tripo chůze, pokud existuje), uloží <blend>
    session <python>              v otevřeném GUI: panel ZDZ; Ctrl+S uzavře smyčku, zapeče klip
                                  do art/source/anim/stavbar_walk_rucni.json a na pozadí postaví
                                  model pro hru (klip `walk_rucni`)
    bake                          nad otevřeným .blend bez GUI: jen zapéct JSON
    refs [<tripo.glb>]            nad otevřeným .blend: reference znovu z aktuálního modelu, uložit

S `--clip <jméno>` (např. `lunge`) je to jednorázový klip: vlastní stavbar_<jméno>.blend, kořen
stojí, začátek i konec jsou klidová póza (idle), klip `<jméno>_rucni`, bez smyčky a bez referencí.
Bez `--clip` je to chůze jako dosud.

Stavbař je model ze hry (`game/assets/models/stavbar_zombie.glb`) přepojený na rig, reference
jsou další kopie téhož modelu s vlastním klipem, průhledné a vedle (X záporně).
"""
import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ART = Path(__file__).resolve().parents[2]
ROOT = ART.parent
sys.path.insert(0, str(ART / "blender" / "lib"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import zdz_animrig as ar  # noqa: E402
import zdz_animrig_bl as arb  # noqa: E402
import zdz_rig  # noqa: E402

ASSET = "stavbar_zombie"
CLIP = "walk_rucni"
ANIM_DIR = ART / "source" / "anim"
BLEND = ANIM_DIR / "stavbar_walk.blend"
CLIP_JSON = ANIM_DIR / "stavbar_walk_rucni.json"
GLB = ROOT / "game" / "assets" / "models" / f"{ASSET}.glb"
GENERATOR = ART / "blender" / "generators" / f"{ASSET}.py"

RIG = "stavbar_rig"
BODY = "stavbar_telo"
ACTION = "stavbar_walk_rucni"
COLL_MAIN, COLL_REF, COLL_GRID, COLL_CAM = "Stavbar", "Reference", "Mrizka", "Kamery"
CAM_GAME, CAM_GAME_FAR, CAM_SIDE = "Kamera_hra", "Kamera_hra_40m", "Kamera_bok"

# Výchozí smyčka: dvojkrok 52 snímků (0,87 s) a 1 m/s = jako procedurální `walk` (krok 0,87 m).
FRAMES = 52
SPEED = 1.0
# Herní kamera (game/scenes/main/camera_rig.gd): sklon 55°, vzdálenost 18 m (max 40 m),
# svislé zorné pole 40°, cíl = poloha postavy na zemi. Natočení 45° zepředu zprava.
CAM_PITCH, CAM_DIST, CAM_DIST_FAR, CAM_FOV, CAM_YAW = 55.0, 18.0, 40.0, 40.0, 45.0
GRID_STEP = 0.25
GRID_X, GRID_Y = (-3.5, 1.5), (-1.5, 3.0)
# Reference vedle stavbaře (vlevo od něj, X záporně), barvy jen pomocné (nejsou v modelu hry).
REFS = {
    "walk": ("REF_proceduralni", -1.2, (0.30, 0.55, 0.95), "Procedurální walk (LIMP)"),
    "walk_tripo": ("REF_tripo", -2.4, (0.95, 0.55, 0.20), "Tripo chůze (retarget)"),
}
REF_ALPHA = 0.35

NAVOD_ONESHOT = """Ruční jednorázový klip stavbaře (podrobně docs/animace-rucne.md)

Ovladače (klikni na tvar, G posun, R otočení, Alt+G / Alt+R vrátit do klidu):
  žlutý obdélník        CTRL_body  tělo a pánev (výška, předklon, výpad)
  modrá / červená stopa CTRL_foot  levé / pravé chodidlo (stojí na zemi, nohy jsou IK)
  oválek u špičky       CTRL_toe   odval přes špičku: R X (záporně = pata nahoru)
  kosočtverec před kolenem CTRL_knee kam míří koleno
  zelené kroužky        trup, hlava, ruce (FK, jen otáčení)

Klip není smyčka: snímek 0 i poslední snímek jsou klidová póza stavbaře (idle) a na ni
hra naváže. Mezi nimi klíčuj nápřah, výpad, zásah a návrat. Kořen stojí, posun těla
uděláš na CTRL_body a chodidlech. Klip se nesmyčkuje.

Ctrl+S = uložit, zapéct klip a na pozadí postavit model pro hru.
Panel ZDZ (klávesa N): kamery, délka klipu, kontrola skoku proti klidu a klouzání.
"""

NAVOD = """Ruční chůze stavbaře (podrobně docs/animace-rucne.md)

Ovladače (klikni na tvar, G posun, R otočení, Alt+G / Alt+R vrátit do klidu):
  žlutý kruh na zemi   CTRL_root  kořen, jede sám rychlostí z panelu ZDZ, nesahej
  žlutý obdélník        CTRL_body  tělo a pánev (výška, houpání, náklon)
  modrá / červená stopa CTRL_foot  levé / pravé chodidlo (stojí na zemi, nohy jsou IK)
  oválek u špičky       CTRL_toe   odval přes špičku: R X (záporně = pata nahoru)
  kosočtverec před kolenem CTRL_knee kam míří koleno
  zelené kroužky        trup, hlava, ruce (FK, jen otáčení)

Smyčka: snímky 0 až konec-1, poslední snímek = první (Ctrl+S ji uzavře sám).
Postup: kontakt, dole, průchod, nahoře pro levou nohu, pak v panelu ZDZ
„Zrcadlit 1. půlku“ a pravou (kulhavou) nohu předělat. Klíč celé pózy = tlačítko
v panelu (klávesa I klíčuje jen vybrané ovladače).

Ctrl+S = uložit, uzavřít smyčku, zapéct klip a na pozadí postavit model pro hru.
Panel ZDZ (klávesa N): kamery, krok (snímky a rychlost), kontrola klouzání, reference.
"""


def clip_info(scene=None) -> dict:
    """Co se právě animuje: chůze (výchozí, původní jména) nebo jednorázový klip `zdz_clip`."""
    scene = scene or bpy.context.scene
    name = scene.get("zdz_clip", ar.WALK_CLIP)
    if name == ar.WALK_CLIP:
        return dict(name=name, clip=CLIP, action=ACTION, json=CLIP_JSON, blend=BLEND, oneshot=False)
    n = ar.clip_names(name)
    return dict(name=name, clip=n["clip"], action=n["action"], json=ANIM_DIR / n["json"],
                blend=ANIM_DIR / n["blend"], oneshot=True)


def navod(scene=None) -> str:
    return NAVOD_ONESHOT if clip_info(scene)["oneshot"] else NAVOD


def collection(name: str) -> bpy.types.Collection:
    coll = bpy.data.collections.get(name)
    if coll is None:
        coll = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(coll)
    return coll


def move_to(obj, coll) -> None:
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)


def flat_material(name: str, rgb, alpha: float = 1.0) -> bpy.types.Material:
    """Pomocný materiál scény (mřížka, reference): barva v Solid pohledu i v renderu."""
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, alpha)
    tree = getattr(mat, "node_tree", None)
    bsdf = tree.nodes.get("Principled BSDF") if tree else None
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Alpha"].default_value = alpha
    if alpha < 1.0 and hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "BLENDED"
    return mat


def load_generator():
    import importlib.util
    spec = importlib.util.spec_from_file_location(f"gen_{ASSET}_anim", GENERATOR)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)   # build je pod __main__, tady se nespustí
    return mod


def import_glb(path: Path) -> tuple:
    """Importuje glb, vrátí (kostra, [meshe]). Snímky klipů jsou v 60 FPS jen když scéna
    už 60 FPS má (importér přepočítává čas podle scény)."""
    bpy.context.scene.render.fps = ar.FPS
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in new if o.type == "ARMATURE"), None)
    # jen skinnované meshe; tvary kostí z importéru (kolekce glTF_not_exported) ne
    meshes = [o for o in new if o.type == "MESH"
              and any(m.type == "ARMATURE" for m in o.modifiers)]
    helper = bpy.data.collections.get("glTF_not_exported")
    if helper is not None:
        bpy.data.collections.remove(helper)
    return arm, meshes, new


def set_action(obj, action) -> None:
    ad = obj.animation_data or obj.animation_data_create()
    for track in list(ad.nla_tracks):
        ad.nla_tracks.remove(track)
    ad.action = action
    if getattr(ad, "action_slot", None) is None and getattr(action, "slots", None):
        ad.action_slot = action.slots[0]


def key_travel(obj, frames: int, speed: float) -> None:
    """Objekt jede rovnoměrně dopředu (+Y): klíče 0 a `frames`, lineárně, smyčka s posunem."""
    x = obj.location.x
    for f, y in ((0, 0.0), (frames, speed * frames / ar.FPS)):
        obj.location = (x, y, 0.0)
        obj.keyframe_insert("location", index=1, frame=f)
    for fc in arb.fcurves(obj.animation_data.action):
        arb.remove_keys(fc, lambda x: abs(x) > 0.5 and abs(x - frames) > 0.5)
        for k in fc.keyframe_points:
            k.interpolation = "LINEAR"
        if not any(m.type == "CYCLES" for m in fc.modifiers):
            m = fc.modifiers.new("CYCLES")
            m.mode_before = m.mode_after = "REPEAT_OFFSET"


# --- stavba scény -------------------------------------------------------------------------------

BOX_FACES = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def box_verts(x0, x1, y0, y1, z0, z1) -> list:
    return [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
            (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]


def build_grid() -> None:
    """Mřížka po 0,25 m (každý metr silněji) a zem. Je to mesh, takže je vidět i v renderu."""
    coll = collection(COLL_GRID)
    for name in ("Zem", "Mrizka_025", "Mrizka_1m", "Pravitko"):
        old = bpy.data.objects.get(name)
        if old is not None:
            bpy.data.objects.remove(old)
    x0, x1 = GRID_X
    y0, y1 = GRID_Y
    zem = bpy.data.meshes.new("Zem")
    # deska 3 cm: z boku je vidět jako čára země
    zem.from_pydata(box_verts(x0, x1, y0, y1, -0.032, -0.002), [], BOX_FACES)
    zem.materials.append(flat_material("ZDZ_anim_zem", (0.62, 0.62, 0.60)))
    coll.objects.link(bpy.data.objects.new("Zem", zem))

    def strips(name, values_x, values_y, width, rgb):
        verts, faces = [], []
        h = width / 2
        for x in values_x:
            i = len(verts)
            verts += [(x - h, y0, 0.0), (x + h, y0, 0.0), (x + h, y1, 0.0), (x - h, y1, 0.0)]
            faces.append((i, i + 1, i + 2, i + 3))
        for y in values_y:
            i = len(verts)
            verts += [(x0, y - h, 0.0), (x1, y - h, 0.0), (x1, y + h, 0.0), (x0, y + h, 0.0)]
            faces.append((i, i + 1, i + 2, i + 3))
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
        me.materials.append(flat_material(f"ZDZ_anim_{name.lower()}", rgb))
        obj = bpy.data.objects.new(name, me)
        obj.hide_select = True
        coll.objects.link(obj)

    def ticks(a, b, every):
        n0, n1 = math.ceil(a / GRID_STEP - 1e-6), math.floor(b / GRID_STEP + 1e-6)
        vals = [k * GRID_STEP for k in range(n0, n1 + 1)]
        return [v for v in vals if (abs(v - round(v)) < 1e-6) == every]

    strips("Mrizka_025", ticks(x0, x1, False), ticks(y0, y1, False), 0.006, (0.38, 0.38, 0.37))
    strips("Mrizka_1m", ticks(x0, x1, True), ticks(y0, y1, True), 0.016, (0.20, 0.20, 0.20))
    # pravítko na zadním okraji: z boku ukazuje po 0,25 m, jestli chodidlo stojí
    verts, faces = [], []
    for y in ticks(y0, y1, False) + ticks(y0, y1, True):
        tall = 0.12 if abs(y - round(y)) < 1e-6 else 0.06
        faces += [tuple(len(verts) + i for i in f) for f in BOX_FACES]
        verts += box_verts(x0, x0 + 0.02, y - 0.005, y + 0.005, 0.0, tall)
    me = bpy.data.meshes.new("Pravitko")
    me.from_pydata(verts, [], faces)
    me.materials.append(flat_material("ZDZ_anim_mrizka_1m", (0.20, 0.20, 0.20)))
    ruler = bpy.data.objects.new("Pravitko", me)
    ruler.hide_select = True
    coll.objects.link(ruler)
    bpy.data.objects["Zem"].hide_select = True


def build_rig(gen, info: dict | None = None, frames: int = FRAMES) -> bpy.types.Object:
    info = info or dict(action=ACTION, oneshot=False)
    joints = gen._joints()
    arm = zdz_rig.make_armature(RIG, positions=joints)
    move_to(arm, collection(COLL_MAIN))
    arb.build_control_rig(arm, joints)
    arm.animation_data_create()
    arm.animation_data.action = bpy.data.actions.new(info["action"])
    if info["oneshot"]:
        # kořen stojí; začátek a konec = klidová póza, na kterou navazuje hra
        arm.pose.bones["CTRL_root"].lock_location = (True, True, True)
        arb.fit_idle(arm, zdz_rig.zombie_idle_kw(arm, gen.HUNCH, gen.IDLE))
        arb.copy_frame(arm, 0, frames - 1)
        bpy.context.scene["zdz_idle_pose"] = json.dumps(arb.sample_pose(arm, 0))
        return arm
    arb.set_root_motion(arm, FRAMES, SPEED)
    arb.key_pose(arm, 0)
    arb.close_loop(arm, FRAMES)
    return arm


def bind_body(arm, src_mesh) -> None:
    """Kopie herního modelu, deformuje ji rig (herní kosti mají stejná jména i klid)."""
    old = bpy.data.objects.get(BODY)
    if old is not None:
        bpy.data.objects.remove(old)
    body = src_mesh.copy()
    body.data = src_mesh.data.copy()
    body.name = BODY
    body.animation_data_clear()
    collection(COLL_MAIN).objects.link(body)
    body.parent = arm
    body.matrix_parent_inverse.identity()
    body.location = (0.0, 0.0, 0.0)
    for mod in body.modifiers:
        if mod.type == "ARMATURE":
            mod.object = arm
    body.hide_select = True   # klik vybírá ovladače, ne model


def clear_refs() -> None:
    coll = bpy.data.collections.get(COLL_REF)
    for obj in list(coll.all_objects) if coll else []:
        bpy.data.objects.remove(obj)
    purge_actions()   # jinak by nový import dostal jména walk.001


def purge_actions() -> None:
    """Akce, které už nic nepoužívá (klipy importovaného modelu, staré reference)."""
    for act in list(bpy.data.actions):
        if act.users == 0 or (act.use_fake_user and act.users == 1):
            bpy.data.actions.remove(act)


def make_ref(clip: str, arm_src, mesh_src, speed: float, frames: int) -> None:
    name, x, rgb, label = REFS[clip]
    coll = collection(COLL_REF)
    drive = bpy.data.objects.new(f"{name}_jizda", None)
    drive.empty_display_size = 0.1
    drive.location = (x, 0.0, 0.0)
    drive["zdz_ref_speed"] = speed
    coll.objects.link(drive)
    key_travel(drive, frames, speed)
    arm = arm_src.copy()
    arm.data = arm_src.data.copy()
    arm.name = f"{name}_kostra"
    coll.objects.link(arm)
    arm.parent = drive
    arm.location = (0.0, 0.0, 0.0)
    set_action(arm, bpy.data.actions[clip])
    arm.hide_render = True
    mat = flat_material(f"ZDZ_anim_{name}", rgb, REF_ALPHA)
    for src in mesh_src:
        me = src.copy()
        me.data = src.data.copy()
        me.name = name
        coll.objects.link(me)
        me.parent = arm
        me.matrix_parent_inverse.identity()
        for mod in me.modifiers:
            if mod.type == "ARMATURE":
                mod.object = arm
        for i in range(len(me.data.materials)):
            me.data.materials[i] = mat
        me.hide_select = True
    label_obj = text(f"{name}_popisek", label, (x - 0.45, -0.9, 0.003), coll)
    label_obj.hide_select = True
    arm.hide_select = True
    arm.hide_set(True)


def text(name: str, body: str, loc, coll, size: float = 0.09) -> bpy.types.Object:
    cu = bpy.data.curves.new(name, type="FONT")
    cu.body = body
    cu.size = size
    obj = bpy.data.objects.new(name, cu)
    obj.location = loc
    obj.data.materials.append(flat_material("ZDZ_anim_popisek", (0.08, 0.08, 0.08)))
    coll.objects.link(obj)
    return obj


def build_refs(frames: int, tripo_glb: Path | None = None) -> list[str]:
    """Reference z aktuálního modelu hry: procedurální `walk` vždy, Tripo chůze, pokud ji model
    má (klip `walk_tripo` po sloučení retargetu) nebo je dán vlastní glb. Vrací poznámky."""
    clear_refs()
    notes = []
    arm_src, meshes, new = import_glb(GLB)
    if arm_src is None:
        raise SystemExit(f"{GLB.name}: v modelu chybí kostra")
    speed = float(arm_src.get("zdz_speed_walk", SPEED))
    make_ref("walk", arm_src, meshes, speed, frames)
    tripo_src = None
    if "walk_tripo" in bpy.data.actions:
        tripo_src = (arm_src, meshes)
        tripo_speed = float(arm_src.get("zdz_speed_walk_tripo", speed))
    elif tripo_glb is not None and tripo_glb.exists():
        t_arm, t_meshes, t_new = import_glb(tripo_glb)
        act = None
        if t_arm is not None and t_arm.animation_data is not None:
            ad = t_arm.animation_data
            act = ad.action or next((s.action for t in ad.nla_tracks for s in t.strips), None)
        if act is not None:
            act.name = "walk_tripo"
            tripo_src = (t_arm, t_meshes)
            tripo_speed = float(t_arm.get("zdz_speed_walk_tripo", speed))
        new += t_new
    if tripo_src is not None:
        make_ref("walk_tripo", tripo_src[0], tripo_src[1], tripo_speed, frames)
        notes.append("Tripo reference: klip walk_tripo")
    else:
        name, x, _rgb, _label = REFS["walk_tripo"]
        t = text(f"{name}_misto", "Sem přijde Tripo chůze.\nAž bude v modelu klip walk_tripo:\n"
                 "python tools/anim_scene.py --refs", (x - 0.55, 0.0, 0.003), collection(COLL_REF), 0.07)
        t.hide_select = True
        notes.append("Tripo chůze v modelu zatím není (místo je připravené, --refs ji doplní)")
    for obj in new:   # importované předlohy pryč, reference jsou kopie
        bpy.data.objects.remove(obj)
    purge_actions()
    for block in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.images):
        for item in list(block):
            if item.users == 0:
                block.remove(item)
    return notes


def look_rotation(direction: Vector):
    return direction.to_track_quat("-Z", "Y").to_euler()


def build_cameras(arm, frames: int, speed: float) -> None:
    coll = collection(COLL_CAM)
    for name in (CAM_GAME, CAM_GAME_FAR, CAM_SIDE, "Cil_kamery"):
        old = bpy.data.objects.get(name)
        if old is not None:
            bpy.data.objects.remove(old)
    target = bpy.data.objects.new("Cil_kamery", None)
    target.empty_display_size = 0.15
    coll.objects.link(target)
    con = target.constraints.new("COPY_LOCATION")   # herní kamera sleduje postavu (kořen na zemi)
    con.target, con.subtarget = arm, "CTRL_root"
    target.hide_select = True
    pitch, yaw = math.radians(CAM_PITCH), math.radians(CAM_YAW)
    for name, dist in ((CAM_GAME, CAM_DIST), (CAM_GAME_FAR, CAM_DIST_FAR)):
        data = bpy.data.cameras.new(name)
        data.sensor_fit = "VERTICAL"
        data.angle_y = math.radians(CAM_FOV)
        data.clip_end = 200.0
        cam = bpy.data.objects.new(name, data)
        coll.objects.link(cam)
        h, v = math.cos(pitch) * dist, math.sin(pitch) * dist
        offset = Vector((math.sin(yaw) * h, math.cos(yaw) * h, v))
        cam.parent = target
        cam.location = offset
        cam.rotation_euler = look_rotation(-offset)
        cam.hide_select = True
    data = bpy.data.cameras.new(CAM_SIDE)
    data.type = "ORTHO"
    data.ortho_scale = 3.8   # šířka 16:9 → výška ~2,1 m, celá postava i s chodidly
    cam = bpy.data.objects.new(CAM_SIDE, data)
    coll.objects.link(cam)
    # Z boku zprava, pevně (neposouvá se s postavou): chodidlo na zemi musí stát na místě.
    cam.location = (5.0, speed * frames / ar.FPS / 2, 0.9)
    cam.rotation_euler = look_rotation(Vector((-1.0, 0.0, 0.0)))
    cam.hide_select = True
    bpy.context.scene.camera = bpy.data.objects[CAM_GAME]


def set_loop(scene, frames: int, speed: float) -> None:
    scene["zdz_frames"] = frames
    scene["zdz_speed"] = speed
    scene.id_properties_ui("zdz_frames").update(
        min=ar.MIN_ONESHOT_FRAMES if clip_info(scene)["oneshot"] else 8, max=240,
        description="Snímků klipu (60 FPS)" if clip_info(scene)["oneshot"] else "Snímků na dvojkrok (60 FPS)")
    scene.id_properties_ui("zdz_speed").update(min=0.1, max=6.0, step=5, precision=2,
                                               description="Rychlost chůze v m/s (kořen jede sám)")
    scene.frame_start, scene.frame_end = 0, frames - 1   # snímek `frames` = snímek 0


def setup_view(scene) -> None:
    scene.render.fps = ar.FPS
    scene.render.fps_base = 1.0
    scene.sync_mode = "FRAME_DROP"   # přehrávání v reálném čase, ať jde posoudit timing
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.film_transparent = False
    # Render = to samé co viewport (Solid), bez světel; slouží jen na náhled pohybu
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    world = scene.world or bpy.data.worlds.new("ZDZ_anim_pozadi")
    world.color = (0.55, 0.56, 0.58)   # pozadí renderu (Workbench), ať je vidět mřížka i tmavé věci
    scene.world = world
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.shading.type = "SOLID"
            space.shading.color_type = "TEXTURE"
            space.overlay.show_floor = False   # mřížka je mesh po 0,25 m
            space.overlay.show_relationship_lines = False
            r3d = space.region_3d
            r3d.view_location = (0.0, 0.4, 0.9)
            r3d.view_distance = 4.5
            r3d.view_rotation = look_rotation(Vector((-0.8, -0.9, -0.35)).normalized()).to_quaternion()


def create(blend: Path, tripo_glb: Path | None, clip: str = ar.WALK_CLIP, frames: int | None = None) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = ar.FPS
    scene["zdz_clip"] = clip
    info = clip_info(scene)
    oneshot = info["oneshot"]
    frames = ar.check_oneshot_frames(frames or ar.DEFAULT_ONESHOT_FRAMES) if oneshot else FRAMES
    speed = 0.0 if oneshot else SPEED
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    gen = load_generator()
    build_grid()
    arm = build_rig(gen, info, frames)
    # model: import glb, kopie těla na rig; reference z dalších kopií
    src_arm, src_meshes, new = import_glb(GLB)
    if not src_meshes:
        raise SystemExit(f"{GLB.name}: v modelu chybí mesh")
    bind_body(arm, src_meshes[0])
    for obj in new:
        bpy.data.objects.remove(obj)
    notes = [] if oneshot else build_refs(frames, tripo_glb)   # útok nemá s čím srovnávat
    build_cameras(arm, frames, speed)
    set_loop(scene, frames, speed)
    setup_view(scene)
    txt = bpy.data.texts.get("NAVOD") or bpy.data.texts.new("NAVOD")
    txt.from_string(navod(scene))
    for obj in bpy.context.view_layer.objects:
        obj.select_set(False)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm.pose.bones:   # Blender 5: výběr je na pose kosti, dřív na kosti
        target = pb if hasattr(pb, "select") else arm.data.bones[pb.name]
        target.select = False
    scene.frame_set(0)
    blend.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    for n in notes:
        print(f"[anim] {n}")
    print(f"[anim] scéna → {blend}")


# --- krok, kontrola, zapečení -------------------------------------------------------------------

def loop_frames(scene) -> int:
    return int(scene.get("zdz_frames", FRAMES))


def loop_speed(scene) -> float:
    return float(scene.get("zdz_speed", SPEED))


def apply_step(scene) -> str:
    """Nová délka smyčky nebo rychlost: kořen, rozsah snímků, reference, kamera z boku."""
    arm = bpy.data.objects[RIG]
    frames, speed = loop_frames(scene), loop_speed(scene)
    if clip_info(scene)["oneshot"]:
        frames = ar.check_oneshot_frames(frames)
        for fc in arb.fcurves(arm.animation_data.action):
            if arb.bone_of(fc) != "CTRL_root":
                arb.remove_keys(fc, lambda x: x > frames - 0.5)   # poslední snímek je frames-1
        if not any(abs(k.co.x - (frames - 1)) < 0.5 for fc in arb.fcurves(arm.animation_data.action)
                   if arb.bone_of(fc) in arb.ANIM_BONES for k in fc.keyframe_points):
            arb.copy_frame(arm, 0, frames - 1)   # návrat do klidu na novém konci
        set_loop(scene, frames, 0.0)
        return f"Klip {frames} snímků ({(frames - 1) / ar.FPS:.2f} s), poslední snímek {frames - 1}"
    for fc in arb.fcurves(arm.animation_data.action):
        if arb.bone_of(fc) == "CTRL_root":
            arb.remove_keys(fc, lambda x: True)
    arb.set_root_motion(arm, frames, speed)
    arb.close_loop(arm, frames)
    set_loop(scene, frames, speed)
    for obj in bpy.data.objects:
        if "zdz_ref_speed" in obj:
            key_travel(obj, frames, float(obj["zdz_ref_speed"]))
    side = bpy.data.objects.get(CAM_SIDE)
    if side is not None:
        side.location.y = speed * frames / ar.FPS / 2
    return f"Smyčka {frames} snímků ({frames / ar.FPS:.2f} s), {speed:.2f} m/s, dvojkrok {speed * frames / ar.FPS:.2f} m"


def check_text(clip: dict) -> str:
    if not clip.get("loop", True):
        slide = clip.get("slide", 0.0)
        ok = "v pořádku" if slide <= ar.SLIDE_OK else "KLOUŽE"
        parts = []
        for label, key in (("začátku", "idle_jump_start"), ("konci", "idle_jump_end")):
            if key in clip:
                good = "v pořádku" if clip[key] <= ar.JUMP_OK else "SKOK"
                parts.append(f"skok proti klidu na {label} {clip[key]:.3f} ({good})")
        parts.append(f"klouzání {slide * 100:.1f} cm ({ok}" +
                     (f", {clip['slide_where']})" if clip.get("slide_where") else ")"))
        text_ = ", ".join(parts)
        return text_[0].upper() + text_[1:] + "".join(f". {n}" for n in clip.get("notes", []))
    slide = clip.get("slide", 0.0)
    ok = "v pořádku" if slide <= ar.SLIDE_OK else "KLOUŽE"
    phase = clip.get("pass_phase")
    parts = [f"Klouzání {slide * 100:.1f} cm ({ok}" + (f", {clip['slide_where']})" if clip.get("slide_where") else ")"),
             f"šev smyčky {clip.get('seam', 0.0):.3f}",
             "průchod " + (f"{phase:.2f}" if phase is not None else "nenalezen")]
    return ", ".join(parts) + "".join(f". {n}" for n in clip.get("notes", []))


def idle_ref(scene) -> dict | None:
    raw = scene.get("zdz_idle_pose")
    return json.loads(raw) if raw else None


def bake_oneshot_clip(scene, info: dict) -> dict:
    """Jednorázový klip: klíče mimo 0..frames-1 pryč, zapéct bez smyčky."""
    arm = bpy.data.objects[RIG]
    frames = ar.check_oneshot_frames(loop_frames(scene))
    for fc in arb.fcurves(arm.animation_data.action):
        if arb.bone_of(fc) != "CTRL_root":
            arb.remove_keys(fc, lambda x: x < -0.5 or x > frames - 0.5)
    try:
        source = str(info["blend"].relative_to(ART / "source")).replace("\\", "/")
    except ValueError:
        source = info["blend"].name
    return arb.bake_oneshot(arm, frames, info["clip"], idle_ref(scene), source=source)


def bake(scene) -> dict:
    arm = bpy.data.objects[RIG]
    info = clip_info(scene)
    if info["oneshot"]:
        clip = bake_oneshot_clip(scene, info)
        ar.write_clip(info["json"], clip)
        print(f"[anim] {info['json'].name}: {clip['frames']} snímků, jednorázový. {check_text(clip)}")
        return clip
    frames = loop_frames(scene)
    arb.close_loop(arm, frames)
    clip = arb.bake_clip(arm, frames, CLIP, source=str(BLEND.relative_to(ART / "source")).replace("\\", "/"))
    ar.write_clip(CLIP_JSON, clip)
    print(f"[anim] {CLIP_JSON.name}: {clip['frames']} snímků, {clip['speed']:.2f} m/s. {check_text(clip)}")
    return clip


# --- GUI session: panel ZDZ, Ctrl+S = smyčka + klip + build ------------------------------------

STATE: dict = {}


def _status(text_: str) -> None:
    STATE["status"] = text_
    print(f"[anim] {text_}")
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            area.tag_redraw()


def _poll_build():
    proc = STATE.get("proc")
    if proc is None:
        return None
    if proc.poll() is None:
        return 0.5
    STATE["proc"] = None
    out = (proc.stdout.read() or b"").decode("utf-8", "replace") if proc.stdout else ""
    line = [ln.strip() for ln in out.splitlines() if "ruční klip" in ln]
    if proc.returncode == 0:
        _status("Ve hře je nová verze. " + (line[-1] if line else ""))
    else:
        _status("Build selhal, podrobnosti v konzoli (Window > Toggle System Console).")
        print(out[-3000:])
    if STATE.pop("again", False):
        _start_build()
    return None


def _start_build() -> None:
    import subprocess
    if STATE.get("proc") is not None:
        STATE["again"] = True   # po doběhnutí se postaví znovu s nejnovějším klipem
        return
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    STATE["proc"] = subprocess.Popen(
        [STATE["python"], str(ROOT / "tools" / "build_assets.py"), ASSET, "--preview"],
        cwd=str(ROOT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        env={**os.environ, "PYTHONIOENCODING": "utf-8"}, creationflags=flags)
    bpy.app.timers.register(_poll_build, first_interval=0.5)


@bpy.app.handlers.persistent
def _on_save_pre(filepath="", *_args) -> None:
    info = clip_info()
    if Path(str(filepath)).name != info["blend"].name or RIG not in bpy.data.objects or info["oneshot"]:
        return   # jednorázový klip se neuzavírá do smyčky
    try:
        arb.close_loop(bpy.data.objects[RIG], loop_frames(bpy.context.scene))
    except Exception as err:   # uložení .blend nesmí spadnout kvůli smyčce
        _status(f"Smyčku se nepodařilo uzavřít: {err}")


@bpy.app.handlers.persistent   # přežije File > Open / Revert
def _on_save_post(filepath="", *_args) -> None:
    if Path(str(filepath)).name != clip_info()["blend"].name or RIG not in bpy.data.objects:
        return
    try:
        clip = bake(bpy.context.scene)
        _status(f"Klip zapečen, stavím model… {check_text(clip)}")
        _start_build()
    except Exception as err:
        import traceback
        traceback.print_exc()
        _status(f"Zapečení klipu selhalo: {err}")


def _arm():
    return bpy.data.objects.get(RIG)


def _keyed_frames(arm, lo: int, hi: int) -> list[int]:
    out = set()
    for fc in arb.fcurves(arm.animation_data.action):
        if arb.bone_of(fc) in arb.ANIM_BONES:
            out.update(int(round(k.co.x)) for k in fc.keyframe_points if lo <= k.co.x < hi)
    return sorted(out)


class ZDZ_OT_anim_key_pose(bpy.types.Operator):
    """Klíč na všech ovladačích a FK kostech v aktuálním snímku (kořen jede sám)"""
    bl_idname = "zdz.anim_key_pose"
    bl_label = "Klíč celé pózy"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arb.key_pose(_arm(), context.scene.frame_current)
        _status(f"Klíč celé pózy ve snímku {context.scene.frame_current}.")
        return {"FINISHED"}


class ZDZ_OT_anim_mirror(bpy.types.Operator):
    """Póza zrcadlově (levá ↔ pravá) o půl dvojkroku dál"""
    bl_idname = "zdz.anim_mirror"
    bl_label = "Zrcadlit"
    bl_options = {"REGISTER", "UNDO"}
    whole_half: bpy.props.BoolProperty(default=False)

    def execute(self, context):
        arm, scene = _arm(), context.scene
        if clip_info(scene)["oneshot"]:
            self.report({"WARNING"}, "Zrcadlení půlkroku je jen pro chůzi")
            return {"CANCELLED"}
        frames = loop_frames(scene)
        if self.whole_half:
            sources = _keyed_frames(arm, 0, frames // 2)
            # druhá půlka se přepíše: staré klíče v ní pryč
            for fc in arb.fcurves(arm.animation_data.action):
                if arb.bone_of(fc) in arb.ANIM_BONES:
                    arb.remove_keys(fc, lambda x: frames // 2 - 0.5 < x < frames - 0.5)
        else:
            sources = [scene.frame_current % frames]
        if not sources:
            self.report({"WARNING"}, "V první půlce nejsou žádné klíče")
            return {"CANCELLED"}
        done = arb.mirror_frames(arm, frames, sources)
        arb.close_loop(arm, frames)
        scene.frame_set(scene.frame_current)
        _status("Zrcadleno do snímků " + ", ".join(map(str, done)) + ".")
        return {"FINISHED"}


class ZDZ_OT_anim_camera(bpy.types.Operator):
    """Pohled kamerou (herní shora, herní na max zoom 40 m, z boku) nebo volný pohled"""
    bl_idname = "zdz.anim_camera"
    bl_label = "Kamera"
    camera: bpy.props.StringProperty(default="")

    def execute(self, context):
        cam = bpy.data.objects.get(self.camera)
        if cam is not None:
            context.scene.camera = cam
        for area in context.screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.region_3d.view_perspective = "CAMERA" if cam else "PERSP"
                area.tag_redraw()
        return {"FINISHED"}


class ZDZ_OT_anim_step(bpy.types.Operator):
    """Použít délku smyčky a rychlost: kořen, rozsah snímků, reference"""
    bl_idname = "zdz.anim_step"
    bl_label = "Nastavit krok"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        _status(apply_step(context.scene))
        return {"FINISHED"}


class ZDZ_OT_anim_check(bpy.types.Operator):
    """Zapeče smyčku jen na zkoušku a ukáže klouzání chodidel, šev smyčky a průchozí pózu"""
    bl_idname = "zdz.anim_check"
    bl_label = "Zkontrolovat klouzání"

    def execute(self, context):
        arm, scene = _arm(), context.scene
        info = clip_info(scene)
        if info["oneshot"]:
            clip = arb.bake_oneshot(arm, ar.check_oneshot_frames(loop_frames(scene)), info["clip"], idle_ref(scene))
        else:
            clip = arb.bake_clip(arm, loop_frames(scene), CLIP)
        _status(check_text(clip))
        return {"FINISHED"}


class ZDZ_OT_anim_refs(bpy.types.Operator):
    """Reference znovu z aktuálního modelu hry (po buildu nebo po sloučení Tripo chůze)"""
    bl_idname = "zdz.anim_refs"
    bl_label = "Obnovit reference"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        if clip_info(context.scene)["oneshot"]:
            self.report({"WARNING"}, "Jednorázový klip nemá reference")
            return {"CANCELLED"}
        mode = context.mode
        if mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        notes = build_refs(loop_frames(context.scene))
        arm = _arm()
        context.view_layer.objects.active = arm
        if mode == "POSE":
            bpy.ops.object.mode_set(mode="POSE")
        _status("Reference obnoveny. " + " ".join(notes))
        return {"FINISHED"}


class ZDZ_OT_anim_save(bpy.types.Operator):
    """Uloží scénu, uzavře smyčku, zapeče klip walk_rucni a postaví model pro hru"""
    bl_idname = "zdz.anim_save"
    bl_label = "Uložit do hry"

    def execute(self, context):
        bpy.ops.wm.save_mainfile()   # handlery save_pre / save_post udělají zbytek
        return {"FINISHED"}


class ZDZ_PT_anim(bpy.types.Panel):
    bl_label = "Ruční chůze stavbaře"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "ZDZ"

    def draw(self, context):
        lay = self.layout
        scene = context.scene
        info = clip_info(scene)
        lay.label(text=f"Klip: {info['clip']}" + (" (jednorázový)" if info["oneshot"] else ""))
        col = lay.column(align=True)
        col.operator("zdz.anim_key_pose", icon="KEY_HLT")
        if not info["oneshot"]:
            row = col.row(align=True)
            row.operator("zdz.anim_mirror", text="Zrcadlit snímek").whole_half = False
            row.operator("zdz.anim_mirror", text="Zrcadlit 1. půlku").whole_half = True
        box = lay.box()
        box.label(text="Kamera")
        row = box.row(align=True)
        for label, cam in (("Hra", CAM_GAME), ("Hra 40 m", CAM_GAME_FAR), ("Bok", CAM_SIDE), ("Volně", "")):
            row.operator("zdz.anim_camera", text=label).camera = cam
        box = lay.box()
        if info["oneshot"]:
            box.label(text="Délka klipu")
            box.prop(scene, '["zdz_frames"]', text="Snímků")
            box.label(text=f"{(loop_frames(scene) - 1) / ar.FPS:.2f} s, poslední snímek {loop_frames(scene) - 1}")
            box.operator("zdz.anim_step", text="Nastavit délku", icon="FILE_REFRESH")
            lay.operator("zdz.anim_check", text="Zkontrolovat skok a klouzání", icon="VIEWZOOM")
        else:
            box.label(text="Krok")
            if "zdz_frames" in scene:
                box.prop(scene, '["zdz_frames"]', text="Snímků na dvojkrok")
                box.prop(scene, '["zdz_speed"]', text="Rychlost m/s")
            box.label(text=f"dvojkrok {loop_speed(scene) * loop_frames(scene) / ar.FPS:.2f} m")
            box.operator("zdz.anim_step", icon="FILE_REFRESH")
            lay.operator("zdz.anim_check", icon="VIEWZOOM")
        refs = bpy.data.collections.get(COLL_REF)
        if refs is not None:
            row = lay.row(align=True)
            row.prop(refs, "hide_viewport", text="Schovat reference", toggle=True)
            row.operator("zdz.anim_refs", text="", icon="FILE_REFRESH")
        lay.separator()
        lay.operator("zdz.anim_save", icon="FILE_TICK")
        for line in _wrap(STATE.get("status", "Animuj, pak Ctrl+S."), 42):
            lay.label(text=line)


def _wrap(s: str, width: int) -> list[str]:
    out, cur = [], ""
    for word in s.split():
        if cur and len(cur) + 1 + len(word) > width:
            out.append(cur)
            cur = word
        else:
            cur = f"{cur} {word}".strip()
    return out + ([cur] if cur else [])


CLASSES = (ZDZ_OT_anim_key_pose, ZDZ_OT_anim_mirror, ZDZ_OT_anim_camera, ZDZ_OT_anim_step,
           ZDZ_OT_anim_check, ZDZ_OT_anim_refs, ZDZ_OT_anim_save, ZDZ_PT_anim)


def session(python: str) -> None:
    STATE.update(python=python, status="Animuj, pak Ctrl+S (uloží a pošle do hry).")
    for cls in CLASSES:
        bpy.utils.register_class(cls)
    if _on_save_pre not in bpy.app.handlers.save_pre:
        bpy.app.handlers.save_pre.append(_on_save_pre)
    if _on_save_post not in bpy.app.handlers.save_post:
        bpy.app.handlers.save_post.append(_on_save_post)
    txt = bpy.data.texts.get("NAVOD")
    if txt is not None and txt.as_string() != navod():
        txt.from_string(navod())   # návod podle aktuální verze nástroje
    # Navigace jako v ZBrushi ukládá globální předvolby Blenderu: jen v okně u animátora,
    # nikdy na pozadí (kontroly a skripty běží s --factory-startup a přepsaly by mu předvolby).
    if not bpy.app.background:
        try:
            from paint_tripo import zbrush_navigation
            zbrush_navigation()
        except Exception as err:   # navigace je pohodlí, ne podmínka
            print(f"[anim] navigace jako v ZBrushi se nenastavila: {err}")

    def _layout():
        win = bpy.context.window_manager.windows[0]
        for area in win.screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.show_region_ui = True   # panel N se ZDZ hned vidět
        with bpy.context.temp_override(window=win):
            try:
                bpy.ops.ed.undo_push(message="ZDZ animace")
            except RuntimeError as err:
                print(f"[anim] undo krok po startu nejde: {err}")
        return None
    bpy.app.timers.register(_layout, first_interval=0.3)
    print(f"[anim] session běží: Ctrl+S zapeče {clip_info()['clip']} a postaví model")


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) >= 2 and argv[0] == "create":
        opts = {}
        rest = argv[2:]
        for key in ("--clip", "--frames"):
            if key in rest:
                i = rest.index(key)
                opts[key] = rest[i + 1]
                del rest[i:i + 2]
        create(Path(argv[1]), Path(rest[0]) if rest else None, opts.get("--clip", ar.WALK_CLIP),
               int(opts["--frames"]) if "--frames" in opts else None)
    elif argv and argv[0] == "session" and len(argv) >= 2:
        session(argv[1])
    elif argv and argv[0] == "bake":
        bake(bpy.context.scene)
    elif argv and argv[0] == "refs":
        notes = build_refs(loop_frames(bpy.context.scene), Path(argv[1]) if len(argv) > 1 else None)
        bpy.ops.wm.save_mainfile()
        for n in notes:
            print(f"[anim] {n}")
    else:
        raise SystemExit("použití: -- create <blend> [<tripo.glb>] | -- session <python> | -- bake | "
                         "-- refs [<tripo.glb>]")


if __name__ == "__main__":   # Blender spouští --python skript jako __main__; testy jen importují
    main()
