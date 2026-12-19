"""Převod pohybových klipů z kostry Mixamo (např. Tripo text-to-motion) na `zdz_rig`.

Použití z generátoru přes `art/assets.toml`:

    params = { motion_clips = [
        { name = "walk_tripo", source = "tripo/motion/stavbar_tripo_motion.glb", action = "Zombie walk" },
    ] }

Postup na klip (čistá logika v `zdz_motion`):
1. glb se naimportuje do scény generátoru, akce se navzorkuje po snímcích 60 fps (= přesampluje)
   a import se zase smaže.
2. Ustálený úsek pohybu (bez rozběhu a zastavení) a v něm nejčistší smyčka podle podobnosti póz.
3. Rotace přes rozdíl klidových póz: světová změna zdrojové kosti proti jejímu klidu
   (D = M · M_klid⁻¹) se přenese na cílovou kost. Zdroj hledí do −Y, cíl do +Y (otočení C
   o 180° kolem Z), směr chůze se srovná do +Y. Klidový směr cílové kosti se nejdřív natočí
   na klidový směr zdrojové (A), takže A-póza zdroje vs. paže podél těla cíle nevadí.
4. Kořen: klip na místě (lineární posun pánve za smyčku se odečte, z něj rychlost m/s), výška
   a výkyvy pánve přeškálované poměrem délky nohou. Nohy jdou přes IK na přeškálované polohy
   kotníků zdroje (chodidlo v opoře stojí, i když se proporce stehna a holeně liší).
5. Šev smyčky se rozloží po celé smyčce, smyčka začne dopadem levé nohy (pravidlo 47).
"""
from __future__ import annotations

import json
import math
import struct
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

import zdz_motion as zm
import zdz_rig as rig

FBX_FPS = 30          # Mixamo exportuje 30 snímků/s; vzorkuje se po 1/60 s (klíče mezi snímky dopočítá Blender)
SOURCE_ROOT = Path(__file__).resolve().parents[2] / "source"
C_TURN = Quaternion((0.0, 0.0, 1.0), math.pi)   # zdroj hledí −Y, cíl +Y (levá zdroje = +X)
MIN_LOOP_S = 0.5      # kratší smyčka by byla jen krok jedné nohy
MAX_LOOP_S = 4.0
TOE_CLEAR = 0.005     # konec chodidla nejníž takhle nad zemí (m)
PLANT_Z = 0.012       # kotník do výšky klidu + PLANT_Z = opora pro zámek chodidla (m)
STANCE_Z = 0.005      # kotník do výšky klidu + STANCE_Z = opora (jako ANKLE_STANCE v check_characters)
GROUND_QUANTILE = 0.25  # výška kotníku v opoře = tento kvantil výšky kotníku ve smyčce (každá noha zvlášť)
STATIC_SPEED = 0.15     # klip s čistou rychlostí kořene pod touto hranicí (m/s) je smyčka na místě (rychlost 0)
STATIC_MIN_FRAC = 0.8   # smyčka na místě: nejméně tento díl klipu (kratší by byl jen kus pohybu)
STATIC_MAX_S = 8.0
FLOOR_TOL = 1e-4
_ID_TYPES = ("objects", "meshes", "armatures", "materials", "images", "textures", "actions",
             "collections", "node_groups", "cameras", "lights")


def _q(q: Quaternion) -> tuple:
    return (q.w, q.x, q.y, q.z)


def _Q(t) -> Quaternion:
    return Quaternion(t)


# --- vzorkování zdroje ------------------------------------------------------------------------

def _find_action(arm, wanted: str):
    """Akce zdroje podle jména (stačí začátek, bez ohledu na velikost písmen)."""
    ad = arm.animation_data
    cands = [s.action for t in (ad.nla_tracks if ad else []) for s in t.strips if s.action]
    if ad and ad.action:
        cands.append(ad.action)
    cands += [a for a in bpy.data.actions if a not in cands]
    for act in cands:
        if act.name.lower().startswith(wanted.lower()):
            return act
    raise ValueError(f"akce '{wanted}' ve zdroji není, jsou: {[a.name for a in cands]}")


def _glb_rest(path: Path) -> dict:
    """Klidová póza uzlů glb bez skinu (kostra Tripa): jméno → {"head", "rot"} ve světě Blenderu.
    Čte jen JSON chunk glb (struct + json), nic se nespouští."""
    data = path.read_bytes()
    magic, _version, _length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise ValueError(f"{path.name}: není glb")
    size, kind = struct.unpack_from("<I4s", data, 12)
    if kind != b"JSON":
        raise ValueError(f"{path.name}: první chunk není JSON")
    gltf = json.loads(data[20:20 + size].decode("utf-8"))
    nodes = gltf["nodes"]
    parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    basis = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))           # glTF Y-up → Blender Z-up
    cache: dict[int, Matrix] = {}

    def world(i: int) -> Matrix:
        if i not in cache:
            n = nodes[i]
            q = n.get("rotation", [0, 0, 0, 1])
            local = Matrix.LocRotScale(Vector(n.get("translation", [0, 0, 0])),
                                       Quaternion((q[3], q[0], q[1], q[2])), Vector(n.get("scale", [1, 1, 1])))
            cache[i] = (world(parent[i]) @ local) if i in parent else local
        return cache[i]

    out = {}
    for i, n in enumerate(nodes):
        m = world(i)
        out[n["name"]] = {"head": tuple(basis @ m.to_translation()),
                          "rot": _q((basis @ m.to_3x3().normalized() @ basis.inverted()).to_quaternion())}
    return out


def _tripo_rest(path: Path) -> dict:
    """Klid zdroje s kostrou Tripa v konvenci Mixamo (viz `zm.canonical_name`): head, tail, rot."""
    raw = _glb_rest(path)
    rest = {}
    for bone, tail_bone in zm.TRIPO_TAIL.items():
        r = raw[bone]
        if tail_bone is None:        # Head: pokračuje ve směru rodiče (Chest → Head)
            par = raw["Chest"]["head"]
            tail = tuple(Vector(r["head"]) + (Vector(r["head"]) - Vector(par)))
        else:
            tail = raw[tail_bone]["head"]
        rest[zm.canonical_name(bone, "tripo")] = {"head": r["head"], "tail": tail, "rot": r["rot"]}
    return rest


def _pick_action(acts: list, wanted: str):
    """Akce zdroje bez kostry (jediná v souboru Tripa): podle jména, jinak jediná."""
    for a in acts:
        if wanted and a.name.lower().startswith(wanted.lower()):
            return a
    if len(acts) == 1 or (acts and not wanted):
        return acts[0]
    raise ValueError(f"akce '{wanted}' ve zdroji není, jsou: {[a.name for a in acts]}")


def sample_source(path: Path, wanted: list[str]) -> dict:
    """Naimportuje glb, navzorkuje akce `wanted` po snímcích 60 fps a import smaže.
    Vrací {"rest": {...}, "clips": {akce: {"frames": [snímek → {"rot": {kost: q}, "pos": {kost: v}}],
    "action"}}, "family"} (vše ve světových osách zdroje, kvaterniony a vektory jako n-tice,
    jména kostí v konvenci Mixamo bez prefixu).
    Zdroj s armaturou (Mixamo) se čte z pózy kostí, zdroj bez ní (Tripo: jen uzly = empties,
    animace přímo na nich) z `matrix_world` uzlů a klid z JSON chunku glb."""
    scene = bpy.context.scene
    keep = (scene.render.fps, scene.render.fps_base, scene.frame_current)
    before = {t: set(getattr(bpy.data, t)) for t in _ID_TYPES}
    scene.render.fps, scene.render.fps_base = zm.FPS, 1.0
    try:
        if path.suffix.lower() == ".fbx":
            bpy.ops.import_scene.fbx(filepath=str(path))
        else:
            bpy.ops.import_scene.gltf(filepath=str(path))
        new_objs = [o for o in bpy.data.objects if o not in before["objects"]]
        src = next((o for o in new_objs if o.type == "ARMATURE"), None)
        names = set(zm.MIXAMO_TO_ZDZ) | set(zm.CYCLE_JOINTS) | {"Hips", "LeftUpLeg", "RightUpLeg"}
        clips = {}
        if src is not None:
            family = "mixamo"
            mw = src.matrix_world.copy()
            mw3 = mw.to_3x3().normalized()
            bones = {zm.mixamo_name(b.name): b for b in src.data.bones}
            rest = {n: {"head": tuple(mw @ b.head_local), "tail": tuple(mw @ b.tail_local),
                        "rot": _q((mw3 @ b.matrix_local.to_3x3()).to_quaternion())}
                    for n, b in bones.items()}
            ad = src.animation_data or src.animation_data_create()
            fresh = [a for a in bpy.data.actions if a not in before["actions"]]
            for want in wanted:
                # FBX Mixama: jediná akce v souboru (jméno `Armature|mixamo.com|Layer0`), `action` se smí vynechat
                act = _pick_action(fresh, want) if path.suffix.lower() == ".fbx" else _find_action(src, want)
                for t in ad.nla_tracks:
                    t.mute = True
                ad.action = act
                if act.slots:
                    ad.action_slot = act.slots[0]
                f0, f1 = act.frame_range
                step = FBX_FPS / zm.FPS if path.suffix.lower() == ".fbx" else 1.0
                frames = []
                for k in range(int(math.floor((f1 - f0) / step + 1e-6)) + 1):
                    t = f0 + k * step
                    scene.frame_set(int(math.floor(t)), subframe=t - math.floor(t))
                    fr = {"rot": {}, "pos": {}}
                    for n in names:
                        if n not in bones:
                            continue
                        pb = src.pose.bones[bones[n].name]
                        fr["rot"][n] = _q((mw3 @ pb.matrix.to_3x3().normalized()).to_quaternion())
                        fr["pos"][n] = tuple(mw @ pb.head)
                    frames.append(fr)
                clips[want] = {"frames": frames, "action": act.name}
        else:
            family = zm.skeleton_family([o.name for o in new_objs])
            if family != "tripo":
                raise ValueError(f"{path.name}: zdroj bez armatury a ne z Tripa")
            rest = _tripo_rest(path)
            objs = {o.name: o for o in new_objs}
            canon = {zm.canonical_name(n, family): n for n in objs}
            acts = [a for a in bpy.data.actions if a not in before["actions"]]
            for want in wanted:
                act = _pick_action(acts, want)
                f0, f1 = act.frame_range
                frames = []
                for f in range(math.ceil(f0), math.floor(f1) + 1):
                    scene.frame_set(f)
                    fr = {"rot": {}, "pos": {}}
                    for n in names:
                        if n not in canon:
                            continue
                        m = objs[canon[n]].matrix_world
                        fr["rot"][n] = _q(m.to_3x3().normalized().to_quaternion())
                        fr["pos"][n] = tuple(m.to_translation())
                    frames.append(fr)
                clips[want] = {"frames": frames, "action": act.name}
    finally:
        for t in _ID_TYPES:
            coll = getattr(bpy.data, t)
            new = [i for i in coll if i not in before[t]]
            if new:
                bpy.data.batch_remove(new)
        scene.render.fps, scene.render.fps_base = keep[0], keep[1]
        scene.frame_set(keep[2])
    missing = set(zm.MIXAMO_TO_ZDZ) - set(rest)
    if missing:
        raise ValueError(f"{path.name}: zdroji chybí kosti {sorted(missing)}")
    ankle_z = None
    if family == "mixamo":
        # výška kotníku ve stoji = klidová póza zdroje (zem pro klipy bez nohy v opoře)
        ankle_z = sum(rest[f"{s}Foot"]["head"][2] for s in ("Left", "Right")) / 2
    return {"rest": rest, "clips": clips, "family": family, "ankle_z": ankle_z}


# --- převod -----------------------------------------------------------------------------------

def _leg_len(head_tail) -> float:
    return sum((Vector(b) - Vector(a)).length for a, b in head_tail)


def _source_dir(rest: dict, bone: str) -> Vector:
    r = rest[bone]
    return (Vector(r["tail"]) - Vector(r["head"])).normalized()


def _scale(rest_t: dict, srest: dict) -> float:
    """Měřítko podle délky nohou (kyčel → koleno → kotník), průměr obou stran."""
    leg_t = sum(_leg_len([(rest_t[f"thigh_{s}"][0], rest_t[f"thigh_{s}"][1]),
                          (rest_t[f"shin_{s}"][0], rest_t[f"shin_{s}"][1])]) for s in "lr") / 2
    leg_s = sum(_leg_len([(srest[f"{s}UpLeg"]["head"], srest[f"{s}Leg"]["head"]),
                          (srest[f"{s}Leg"]["head"], srest[f"{s}Foot"]["head"])]) for s in ("Left", "Right")) / 2
    return leg_t / leg_s


def _align(rest_t: dict, srest: dict) -> tuple[dict, dict]:
    """Natočení klidových směrů: cílová kost → směr zdrojové kosti (po otočení C)."""
    align = {}
    for sname, tname in zm.MIXAMO_TO_ZDZ.items():
        d_t = (rest_t[tname][1] - rest_t[tname][0]).normalized()
        d_s = C_TURN @ _source_dir(srest, sname)
        align[tname] = d_t.rotation_difference(d_s)
    return align, {s: _Q(srest[s]["rot"]).inverted() for s in zm.MIXAMO_TO_ZDZ}


def retarget(arm, src: dict, clip: str, whole: bool = False) -> dict:
    """Klip `clip` ze `sample_source` → smyčka pro `arm`: {"poses": [Pose], "speed", "cycles",
    "pass_phase", "seam", "loop", "slide"}. Nic nezapisuje do kostry.
    `whole` = zdroj je přesně jeden cyklus (mocap smyčka: první snímek = poslední, Mixamo walk/run):
    smyčka je celý klip, nehledá se v něm ustálený úsek (ten by cyklus rozsekal na půlkroky)."""
    rest_t = rig.rest_joints(arm)
    srest = src["rest"]
    frames = src["clips"][clip]["frames"]
    pos = [fr["pos"] for fr in frames]
    hips = [p["Hips"] for p in pos]

    feats = zm.pose_features(pos)
    if whole:
        lo, hi = 0, len(frames) - 1
        start, period = 0, hi
        seam = sum((a - b) ** 2 for a, b in zip(feats[0], feats[hi]))
    else:
        lo, hi = zm.moving_range(hips)
        start, period, seam = zm.find_cycle(feats, lo, hi, round(MIN_LOOP_S * zm.FPS),
                                            min(round(MAX_LOOP_S * zm.FPS), hi - lo - 8))

    scale = _scale(rest_t, srest)

    # Kořen cíle (hlava pánve) leží ve výšce kyčlí: odpovídá mu střed kyčelních kloubů zdroje
    # (Hips zdroje je výš). Z jeho posunu za smyčku je směr a rychlost chůze.
    root = [tuple((Vector(p["LeftUpLeg"]) + Vector(p["RightUpLeg"])) / 2) for p in pos]
    drift = Vector(zm.loop_drift(root, start, period))
    turn_c = C_TURN.to_matrix()
    heading = zm.heading_angle(tuple(turn_c @ drift))
    turn = Quaternion((0.0, 0.0, 1.0), heading) @ C_TURN        # zdroj → cíl (osy i směr chůze)
    turn_m = turn.to_matrix()
    speed = math.hypot(drift.x, drift.y) * scale / (period / zm.FPS)

    align, rest_inv = _align(rest_t, srest)

    hip0 = Vector(root[start])
    world, pelvis, ankles = {t: [] for t in zm.ZDZ_TO_MIXAMO}, [], {"l": [], "r": []}
    for f in range(period + 1):
        i = start + f
        shift = hip0 + drift * (f / period)          # kořen bez lineárního posunu (z se nepoužije)
        for sname, tname in zm.MIXAMO_TO_ZDZ.items():
            delta = _Q(frames[i]["rot"][sname]) @ rest_inv[sname]
            w = turn @ delta @ C_TURN.inverted() @ align[tname]
            world[tname].append(_q(w))
        h = turn_m @ (Vector(root[i]) - shift)
        pelvis.append((scale * h.x, scale * h.y, scale * root[i][2]))
        for s, n in (("l", "Left"), ("r", "Right")):
            a = turn_m @ (Vector(pos[i][f"{n}Foot"]) - shift)
            ankles[s].append((scale * a.x, scale * a.y, scale * pos[i][f"{n}Foot"][2]))

    # Šev rozložit po smyčce (výšku jen tam, kde se rychle mění), kořen vodorovně doprostřed.
    world = {t: zm.blend_seam_quats(v) for t, v in world.items()}
    pelvis = zm.blend_seam_heights(pelvis)
    ankles = {s: zm.blend_seam_heights(v) for s, v in ankles.items()}

    # Svisle se měří od země, pro každou nohu zvlášť a až po uzavření švu: kotník v opoře
    # (kvantil výšky toho kotníku ve smyčce) = klidová výška kotníku cíle, takže chodidlo v opoře
    # stojí na zemi i u zdroje, který má kotníky v různé výšce. Pánev od průměru obou zemí.
    lift = {}
    for s in "lr":
        zs = sorted(a[2] for a in ankles[s])
        lift[s] = rest_t[f"shin_{s}"][1].z - zs[int(GROUND_QUANTILE * (len(zs) - 1))]
    lift["pelvis"] = (lift["l"] + lift["r"]) / 2 - rest_t["pelvis"][0].z
    pelvis = [(p[0], p[1], p[2] + lift["pelvis"]) for p in pelvis]
    ankles = {s: [(a[0], a[1], a[2] + lift[s]) for a in v] for s, v in ankles.items()}
    mx = sum(p[0] for p in pelvis) / period
    my = sum(p[1] for p in pelvis) / period
    pelvis = [(p[0] - mx, p[1] - my, p[2]) for p in pelvis]
    ankles = {s: [(a[0] - mx, a[1] - my, a[2]) for a in v] for s, v in ankles.items()}

    # Začátek smyčky na dopad levé nohy (pravidlo 47).
    fwd_l = [ankles["l"][f][1] - pelvis[f][1] for f in range(period)]
    gap = max(20, period // 4)
    strikes = zm.strike_frames(fwd_l, gap)
    first = strikes[0] if strikes else 0
    cycles = max(1, len(strikes))
    pass_k = zm.pass_frames(fwd_l, first)
    world = {t: zm.rotate_loop(v, first) for t, v in world.items()}
    pelvis = zm.rotate_loop(pelvis, first)
    ankles = {s: zm.rotate_loop(v, first) for s, v in ankles.items()}

    # Zámek chodidla v opoře: zdroj při dopadu a odvalu klouže, procedurální chůze ne.
    ankles = {s: zm.plant_feet(v, speed, rest_t[f"shin_{s}"][1].z + PLANT_Z) for s, v in ankles.items()}
    poses = _poses(rest_t, world, pelvis, ankles, period)
    return {
        "poses": poses, "speed": speed, "cycles": cycles, "seam": seam, "scale": scale,
        "pass_phase": min(0.45, max(0.1, pass_k / (period / cycles))),
        "loop": (start, period), "offset": first, "range": (lo, hi), "action": src["clips"][clip]["action"],
        "slide": foot_slide(rest_t, poses, speed),
    }


def _convert(frames: list, idx: list, root: list, shift: list, turn: Quaternion, basis: tuple) -> tuple:
    """Snímky `idx` zdroje → (světové rotace cílových kostí, pánev, kotníky) v osách modelu.
    `shift[k]` = kořen, který se odečte u k-tého snímku (vodorovný posun mimo animaci). Výška
    kořene a kotníků zůstává absolutní (zemi řeší volající)."""
    scale, align, rest_inv = basis
    turn_m = turn.to_matrix()
    world, pelvis, ankles = {t: [] for t in zm.ZDZ_TO_MIXAMO}, [], {"l": [], "r": []}
    for k, i in enumerate(idx):
        for sname, tname in zm.MIXAMO_TO_ZDZ.items():
            delta = _Q(frames[i]["rot"][sname]) @ rest_inv[sname]
            world[tname].append(_q(turn @ delta @ C_TURN.inverted() @ align[tname]))
        h = turn_m @ (Vector(root[i]) - Vector(shift[k]))
        pelvis.append((scale * h.x, scale * h.y, scale * root[i][2]))
        for s, n in (("l", "Left"), ("r", "Right")):
            a = turn_m @ (Vector(frames[i]["pos"][f"{n}Foot"]) - Vector(shift[k]))
            ankles[s].append((scale * a.x, scale * a.y, scale * frames[i]["pos"][f"{n}Foot"][2]))
    return world, pelvis, ankles


def _ground(rest_t: dict, src: dict, scale: float, pelvis: list, ankles: dict) -> tuple:
    """Země podle výšky kotníku zdroje ve stoji naplocho (`SOURCE_ANKLE_Z`): nezávisí na tom,
    jestli ve klipu některá noha stojí (klek, výpad)."""
    ground = (src.get("ankle_z") or zm.SOURCE_ANKLE_Z[src["family"]]) * scale
    lift = {s: rest_t[f"shin_{s}"][1].z - ground for s in "lr"}
    dz = (lift["l"] + lift["r"]) / 2 - rest_t["pelvis"][0].z
    return ([(p[0], p[1], p[2] + dz) for p in pelvis],
            {s: [(a[0], a[1], a[2] + lift[s]) for a in v] for s, v in ankles.items()})


def _prepare(arm, src: dict, clip: str) -> tuple:
    rest_t = rig.rest_joints(arm)
    srest = src["rest"]
    frames = src["clips"][clip]["frames"]
    pos = [fr["pos"] for fr in frames]
    root = [tuple((Vector(p["LeftUpLeg"]) + Vector(p["RightUpLeg"])) / 2) for p in pos]
    scale = _scale(rest_t, srest)
    align, rest_inv = _align(rest_t, srest)
    return rest_t, frames, pos, root, scale, (scale, align, rest_inv)


def is_static(src: dict, clip: str) -> bool:
    """Klip ze zdroje, který se nikam neposouvá (stání, rozhlížení, hledání): čistá vodorovná
    rychlost kořene pod `STATIC_SPEED` (v jednotkách zdroje, Tripo i Mixamo jsou v metrech)."""
    pos = [fr["pos"] for fr in src["clips"][clip]["frames"]]
    root = [tuple((Vector(p["LeftUpLeg"]) + Vector(p["RightUpLeg"])) / 2) for p in pos]
    return zm.net_speed(root) < STATIC_SPEED


def _yaw_report(world: dict) -> dict:
    """Výchylky yaw (°) kostí vůči pánvi: {kost: (největší odchylka od průměru, největší
    absolutní úhel)}. Pánev = směr těla (nohy se při rozhlížení neotáčejí)."""
    base = zm.unwrap([zm.yaw_of(q) for q in world["pelvis"]])
    out = {}
    for bone in ("spine", "chest", "head"):
        rel = [a - b for a, b in zip(zm.unwrap([zm.yaw_of(q) for q in world[bone]]), base)]
        out[bone] = (math.degrees(zm.yaw_peak(rel)), math.degrees(max(abs(r) for r in rel)))
    return out


def _amplify_turn(world: dict, head_deg: float, trunk_deg: float) -> tuple[dict, float, float]:
    """Rozhlížení: otočení hlavy a trupu kolem svislé osy se zesílí tak, aby výchylka hlavy vůči
    směru těla (pánvi) dosáhla `head_deg` a trupu (hrudník, páteř) `trunk_deg`. Paže se otočí
    s hrudníkem (jinak by se proti němu protáčely), pánev a nohy zůstanou. Vrací (svět, zesílení
    hlavy, zesílení trupu)."""
    base = zm.unwrap([zm.yaw_of(q) for q in world["pelvis"]])

    def rel(bone: str) -> list[float]:
        return [a - b for a, b in zip(zm.unwrap([zm.yaw_of(q) for q in world[bone]]), base)]

    g_head = zm.gain_for_peak(zm.yaw_peak(rel("head")), math.radians(head_deg))
    g_trunk = zm.gain_for_peak(zm.yaw_peak(rel("chest")), math.radians(trunk_deg), max_gain=7.2)
    out = dict(world)
    out["head"] = zm.apply_yaw_extra(world["head"], zm.yaw_gain_extra(rel("head"), g_head))
    chest_extra = zm.yaw_gain_extra(rel("chest"), g_trunk)
    out["chest"] = zm.apply_yaw_extra(world["chest"], chest_extra)
    out["spine"] = zm.apply_yaw_extra(world["spine"], zm.yaw_gain_extra(rel("spine"), g_trunk))
    for bone in ("upper_arm_l", "upper_arm_r", "forearm_l", "forearm_r", "hand_l", "hand_r"):
        out[bone] = zm.apply_yaw_extra(world[bone], chest_extra)
    return out, g_head, g_trunk


def retarget_static(arm, src: dict, clip: str, turn_deg: tuple[float, float] | None = None) -> dict:
    """Smyčka na místě (rychlost 0): nejčistší smyčka v celém klipu podle podobnosti póz,
    bez zámku chodidla a bez rotace na dopad (nohy se nepřenášejí). Lineární posun kořene za
    smyčku se odečte, vodorovná poloha pánve se vystředí.
    `turn_deg` = (hlava, trup): rozhlížení se zesílí na tyto výchylky (viz `_amplify_turn`)."""
    rest_t, frames, pos, root, scale, basis = _prepare(arm, src, clip)
    n = len(frames)
    feats = zm.pose_features(pos)
    min_p = round(STATIC_MIN_FRAC * (n - 1))
    max_p = min(round(STATIC_MAX_S * zm.FPS), n - 1 - 8)
    start, period, seam = zm.find_cycle(feats, 0, n - 1, min(min_p, max_p), max_p)
    drift = Vector(zm.loop_drift(root, start, period))
    hip0 = Vector(root[start])
    idx = [start + f for f in range(period + 1)]
    shift = [hip0 + drift * (f / period) for f in range(period + 1)]
    world, pelvis, ankles = _convert(frames, idx, root, shift, C_TURN, basis)
    yaw = {"before": _yaw_report(world)}
    if turn_deg is not None:
        world, g_head, g_trunk = _amplify_turn(world, *turn_deg)
        yaw.update(after=_yaw_report(world), gain=(g_head, g_trunk))
    world = {t: zm.blend_seam_quats(v) for t, v in world.items()}
    pelvis = zm.blend_seam_heights(pelvis)
    ankles = {s: zm.blend_seam_heights(v) for s, v in ankles.items()}
    pelvis, ankles = _ground(rest_t, src, scale, pelvis, ankles)
    mx = sum(p[0] for p in pelvis) / period
    my = sum(p[1] for p in pelvis) / period
    pelvis = [(p[0] - mx, p[1] - my, p[2]) for p in pelvis]
    ankles = {s: [(a[0] - mx, a[1] - my, a[2]) for a in v] for s, v in ankles.items()}
    poses = _poses(rest_t, world, pelvis, ankles, period, floor=True)
    if turn_deg is not None:
        yaw["final"] = _yaw_report(world)
    return {
        "poses": poses, "speed": 0.0, "cycles": 1, "seam": seam, "scale": scale, "pass_phase": None,
        "loop": (start, period), "offset": 0, "range": (0, n - 1), "action": src["clips"][clip]["action"],
        "slide": foot_slide(rest_t, poses, 0.0), "kind": "loop", "delta": None, "yaw": yaw,
    }


def pose_quats(pose) -> dict:
    """Lokální rotace kostí pózy jako kvaterniony (w, x, y, z)."""
    return {n: _q(Euler(r, "XYZ").to_quaternion()) for n, r in pose.rot.items()}


def pose_gap(a, b) -> tuple[float, str]:
    """Největší rozdíl rotace kosti (rad) mezi dvěma pózami a ta kost (kritérium švu, pravidlo 49)."""
    return zm.pose_gap(pose_quats(a), pose_quats(b))


def blend_pose(a, b, w: float):
    """Póza mezi `a` (w = 0) a `b` (w = 1): rotace kostí slerpem, pánev lineárně."""
    out = rig.Pose()
    for name in rig.BONE_NAMES:
        qa, qb = _q(Euler(a.rot[name], "XYZ").to_quaternion()), _q(Euler(b.rot[name], "XYZ").to_quaternion())
        q = _Q(zm.q_slerp(qa, qb, w))
        out.rot[name] = list(q.to_euler("XYZ", Euler(b.rot[name], "XYZ")))
    out.pelvis_loc = [x + (y - x) * w for x, y in zip(a.pelvis_loc, b.pelvis_loc)]
    return out


def _keep_above_floor(rest_t: dict, pose) -> None:
    """Přechod mezi dvěma pózami (slerp kostí) může zanořit chodidlo: zvedne pánev o rozdíl."""
    low = min(min(h.z, t.z) for h, t in rig.fk(rest_t, pose).values())
    if low < rig.FLOOR_Z - FLOOR_TOL:
        pose.pelvis_loc[2] += rig.FLOOR_Z - low


def bridge_poses(rest_t: dict, a, b, n: int) -> list:
    """`n + 1` póz plynule (smoothstep) z `a` do `b`; první je `a`, poslední `b`."""
    out = []
    for f in range(n + 1):
        pose = blend_pose(a, b, zm.smoothstep(f / n))
        if 0 < f < n:
            _keep_above_floor(rest_t, pose)
        out.append(pose)
    return out


def retarget_oneshot(arm, src: dict, clip: str, seam_pose=None, ease_s: float = 0.25,
                     match_s: float = 0.4) -> dict:
    """Jednorázový klip: celý pohyb bez nehybného začátku a konce (`zm.trim_oneshot`), bez
    hledání smyčky a bez šití švu. Posun kořene za klip (`delta`, osy modelu, m) se z animace
    odečte (lineárně v čase) a zapíše do extras; hra postavu o tolik posune sama.

    `seam_pose` = styčná póza (pravidla 49 a 52, průchozí póza pohybového klipu): začátek i konec
    se ořízne na snímek, který se jí v okně `match_s` nejvíc podobá, a prvních a posledních
    `ease_s` sekund se z ní plynule (smoothstep, slerp kostí) převede do pohybu ze zdroje.
    Střed zůstane beze změny."""
    rest_t, frames, pos, root, scale, basis = _prepare(arm, src, clip)
    first, last = zm.trim_oneshot(zm.pose_features(pos))

    def build(first: int, last: int) -> tuple:
        n = last - first
        drift = zm.root_delta(root, first, last)
        delta = zm.to_model_frame(drift)
        idx = [first + f for f in range(n + 1)]
        shift = [(root[first][0] + drift[0] * f / n, root[first][1] + drift[1] * f / n, 0.0) for f in range(n + 1)]
        world, pelvis, ankles = _convert(frames, idx, root, shift, C_TURN, basis)
        pelvis, ankles = _ground(rest_t, src, scale, pelvis, ankles)
        return _poses(rest_t, world, pelvis, ankles, n + 1, floor=True), (scale * delta[0], scale * delta[1]), n

    poses, d, n = build(first, last)
    seam = None
    if seam_pose is not None:
        gaps = [pose_gap(seam_pose, p) for p in poses]
        match = round(match_s * zm.FPS)
        s0, s1 = zm.best_frame([g[0] for g in gaps], 0, match), zm.best_frame([g[0] for g in gaps], n - match, n)
        seam = {"before": (gaps[0][0], gaps[n][0]), "picked": (s0, n - s1),
                "natural_bone": (gaps[0][1], gaps[n][1]), "matched": (gaps[s0][0], gaps[s1][0])}
        if (s0, s1) != (0, n):
            first, last = first + s0, first + s1
            poses, d, n = build(first, last)
        ease = round(ease_s * zm.FPS)
        weights = zm.ease_weights(n + 1, ease, ease)
        blended = []
        for pose, w in zip(poses, weights):
            out = blend_pose(seam_pose, pose, w) if w < 1.0 else pose
            if 0.0 < w < 1.0:
                _keep_above_floor(rest_t, out)
            blended.append(out)
        poses = blended
        seam["after"] = (pose_gap(seam_pose, poses[0])[0], pose_gap(seam_pose, poses[-1])[0])
    return {
        "poses": poses, "speed": 0.0, "cycles": 0, "seam": 0.0, "scale": scale, "pass_phase": None,
        "loop": (first, n), "offset": 0, "range": (first, last), "action": src["clips"][clip]["action"],
        "slide": _oneshot_slide(rest_t, poses, d), "kind": "oneshot", "delta": d, "seam_info": seam,
    }


def _poses(rest_t: dict, world: dict, pelvis: list, ankles: dict, n: int, floor: bool = False) -> list:
    """Světové rotace kostí → `Pose` (rotace vůči rodiči), nohy přes IK na kotníky.
    `floor`: podlahová pojistka pro klipy bez opory (klek, výpad): kdyby po IK některý konec kosti
    ležel pod zemí, zvedne se pánev i kotníky o ten rozdíl a nohy se vyřeší znovu."""
    out, prev = [], None
    for f in range(n):
        pose = rig.Pose()
        pose.pelvis_loc = list(pelvis[f])
        mats = {b: _Q(world[b][f]).to_matrix() for b in world}
        for name, parent in rig.BONES:
            w_par = mats[parent] if parent else Matrix.Identity(3)
            compat = prev.rot[name] if prev else (0.0, 0.0, 0.0)
            pose.rot[name] = list((w_par.inverted() @ mats[name]).to_euler("XYZ", Euler(compat, "XYZ")))
        feet = {s: mats[f"foot_{s}"].to_euler("XYZ") for s in "lr"}
        raise_by = 0.0
        for _round in range(2 if floor else 1):
            pose.pelvis_loc = [pelvis[f][0], pelvis[f][1], pelvis[f][2] + raise_by]
            for s in "lr":
                foot = feet[s]
                target = Vector(ankles[s][f]) + Vector((0.0, 0.0, raise_by))
                for _ in range(3):
                    rig.solve_leg(rest_t, pose, s, target, foot.x, foot.z, foot.y)
                    low = min(p.z for p in rig.fk(rest_t, pose)[f"foot_{s}"])
                    if low >= TOE_CLEAR - 1e-4:
                        break
                    target = target + Vector((0.0, 0.0, TOE_CLEAR - low))
            if not floor:
                break
            low = min(min(h.z, t.z) for h, t in rig.fk(rest_t, pose).values())
            if low >= rig.FLOOR_Z - FLOOR_TOL:
                break
            raise_by += rig.FLOOR_Z - low
        out.append(pose)
        prev = pose
    return out


def foot_slide(rest_t: dict, poses: list, speed: float, delta=None) -> float:
    """Největší posun kotníku vůči zemi (pás jede dozadu rychlostí `speed`) během jedné opory,
    jako `foot_slides` v check_characters (stejná míra jako u procedurálních klipů)."""
    n = len(poses)
    worst = 0.0
    if delta is not None:                       # jednorázový klip: posun kořene `delta` (x, y) za celý klip
        return _oneshot_slide(rest_t, poses, delta)
    for s in "lr":
        stance_z = rest_t[f"shin_{s}"][1].z + STANCE_Z
        pts = []
        for f, pose in enumerate(poses):
            a = rig.fk(rest_t, pose)[f"shin_{s}"][1]
            pts.append((a.x, a.y + speed * f / zm.FPS, a.z))
        stance = [p[2] < stance_z for p in pts]
        if all(stance) or not any(stance):
            continue
        begin = stance.index(False)
        seg = []
        for k in range(1, n + 1):
            f = (begin + k) % n
            if stance[f]:
                p = pts[f]
                if f < begin:
                    p = (p[0], p[1] + speed * n / zm.FPS, p[2])
                seg.append(p)
            elif seg:
                worst = max(worst, max(math.hypot(p[0] - seg[0][0], p[1] - seg[0][1]) for p in seg))
                seg = []
        if seg:
            worst = max(worst, max(math.hypot(p[0] - seg[0][0], p[1] - seg[0][1]) for p in seg))
    return worst


def _oneshot_slide(rest_t: dict, poses: list, delta) -> float:
    """Největší posun kotníku vůči zemi během jedné souvislé opory jednorázového klipu, když se
    postava posouvá o `delta` (x, y) lineárně za celý klip (hra to dělá z `zdz_root_delta_<klip>`)."""
    n = len(poses)
    worst = 0.0
    for s in "lr":
        stance_z = rest_t[f"shin_{s}"][1].z + STANCE_Z
        seg = []
        for f, pose in enumerate(poses + [None]):
            if pose is not None:
                a = rig.fk(rest_t, pose)[f"shin_{s}"][1]
                k = f / max(1, n - 1)
                p = (a.x + delta[0] * k, a.y + delta[1] * k, a.z)
            if pose is not None and p[2] < stance_z:
                seg.append(p)
            elif seg:
                worst = max(worst, max(math.hypot(q[0] - seg[0][0], q[1] - seg[0][1]) for q in seg))
                seg = []
    return worst


def loco_pass_pose(entry: dict):
    """Průchozí póza nad levou nohou (pravidlo 52) z převedeného pohybového klipu (`zdz_pass_phase`)."""
    poses = entry["poses"]
    return poses[zm.pass_index(round(entry["pass_phase"], 4), len(poses), entry["cycles"])]


def _store_clip(arm, name: str, res: dict, source: str) -> None:
    """Klip z převodu do kostry (NLA stopa) a jeho metadata v extras."""
    poses, n = res["poses"], len(res["poses"])
    if res["kind"] == "oneshot":
        m = n - 1
        rig.add_oneshot(arm, name, m, lambda t, poses=poses, m=m: poses[int(round(t * m))])
        arm[f"zdz_root_delta_{name}"] = [round(res["delta"][0], 4), round(res["delta"][1], 4)]
    else:
        rig.add_clip(arm, name, n, lambda u, poses=poses, n=n: poses[int(round(u * n)) % n])
        arm[f"zdz_cycles_{name}"] = res["cycles"]
        if res["pass_phase"] is not None:
            arm[f"zdz_pass_phase_{name}"] = round(res["pass_phase"], 4)
    arm[f"zdz_kind_{name}"] = res["kind"]
    arm[f"zdz_speed_{name}"] = round(res["speed"], 4)
    arm[f"zdz_source_{name}"] = f"{source}#{res['action']}"


def _log_clip(name: str, res: dict) -> None:
    s0, per = res["loop"]
    extra = f", posun {res['delta'][0]:.2f}/{res['delta'][1]:.2f} m" if res["delta"] else ""
    pp = f", průchod {res['pass_phase']:.2f}" if res["pass_phase"] is not None else ""
    print(f"[zdz] {name} ← {res['action']} ({res['kind']}): snímky {s0}–{s0 + per} z úseku "
          f"{res['range'][0]}–{res['range'][1]}, {per / zm.FPS:.2f} s, {res['cycles']} dvojkr., "
          f"šev {res['seam']:.4f}, měřítko {res['scale']:.2f}, rychlost {res['speed']:.2f} m/s"
          f"{pp}{extra}, klouzání {res['slide']:.3f} m")


def add_motion_clips(arm, specs: list[dict]) -> None:
    """Klipy z `assets.toml` (`motion_clips`) jako nové klipy na kostře `arm`.
    spec = {"name", "source" (cesta vůči art/source/), "action" (začátek jména akce; u zdroje bez
    kostry, tedy Tripa, se smí vynechat), "loop" (výchozí true; false = jednorázový klip)}.
    Smyčka s čistou rychlostí kořene pod `STATIC_SPEED` je smyčka na místě (rychlost 0).
    Styčné pózy (pravidla 46, 49, 52), vždy na klip převedený dřív (pořadí v seznamu):
    - `seam = "<pohybový klip>"` (jednorázový): začátek i konec = jeho průchozí póza nad levou
      nohou, `ease_s` (0,25 s) plynulého přechodu a `match_s` (0,4 s) okno hledání nejbližšího snímku,
    - `whole = true` (smyčka s pohybem): zdroj je přesně jeden cyklus, smyčka = celý klip,
    - `turn_deg = [hlava, trup]` (smyčka na místě): rozhlížení zesílené na tyto výchylky vůči tělu,
    - `start_like = "<klip>"` (smyčka na místě): smyčka začne snímkem nejbližším první póze toho klipu
      (stání), šev smyčky zůstane,
    - `bridge = ["<od>", "<do>"]` (bez zdroje): jednorázový přechod z průchozí pózy pohybového
      klipu `od` do první pózy klipu `do`, `bridge_s` (0,35 s)."""
    by_source: dict[str, list[dict]] = {}
    bridges = []
    for spec in specs:
        if "bridge" in spec:
            bridges.append(spec)
        else:
            by_source.setdefault(spec["source"], []).append(spec)
    names = list(arm.get("zdz_motion_clips", []))
    done: dict[str, dict] = {}
    rest_t = rig.rest_joints(arm)
    for source, group in by_source.items():
        path = SOURCE_ROOT / source
        src = sample_source(path, [g.get("action", "") for g in group])
        for spec in group:
            name = spec["name"]
            want = spec.get("action", "")
            if name in arm["zdz_clips"]:
                raise ValueError(f"klip {name} už na kostře je (motion_clips nepřepisují klipy)")
            if not spec.get("loop", True):
                seam_pose = loco_pass_pose(done[spec["seam"]]) if "seam" in spec else None
                res = retarget_oneshot(arm, src, want, seam_pose, spec.get("ease_s", 0.25), spec.get("match_s", 0.4))
                if seam_pose is not None:
                    arm[f"zdz_seam_{name}"] = spec["seam"]
            elif is_static(src, want):
                res = retarget_static(arm, src, want, tuple(spec["turn_deg"]) if "turn_deg" in spec else None)
                res["kind"], res["delta"] = "loop", None
                if "start_like" in spec:
                    ref = done[spec["start_like"]]["poses"][0]
                    gaps = [pose_gap(ref, p)[0] for p in res["poses"]]
                    k = zm.best_frame(gaps, 0, len(gaps) - 1)
                    res["poses"] = zm.rotate_loop(res["poses"], k)
                    res["like"] = (gaps[0], gaps[k], k)
                    arm[f"zdz_start_like_{name}"] = spec["start_like"]
            else:
                res = retarget(arm, src, want, spec.get("whole", False))
                res["kind"], res["delta"] = "loop", None
            _store_clip(arm, name, res, source)
            done[name] = {"poses": res["poses"], "pass_phase": res["pass_phase"], "cycles": res["cycles"]}
            names.append(name)
            _log_clip(name, res)
            si = res.get("seam_info")
            if si:
                print(f"[zdz]   šev {spec['seam']} (průchozí póza): přirozený začátek/konec {si['before'][0]:.3f}/"
                      f"{si['before'][1]:.3f} rad (kost {si['natural_bone'][0]}/{si['natural_bone'][1]}), vybrané snímky (ořez {si['picked'][0]}/{si['picked'][1]}) "
                      f"{si['matched'][0]:.3f}/{si['matched'][1]:.3f} rad, po přechodu {si['after'][0]:.4f}/"
                      f"{si['after'][1]:.4f} rad")
            if res.get("like"):
                print(f"[zdz]   začátek jako {spec['start_like']}: {res['like'][0]:.3f} rad → {res['like'][1]:.3f} rad "
                      f"(posun smyčky o {res['like'][2]} snímků)")
            if res.get("yaw") and "after" in res["yaw"]:
                y = res["yaw"]
                fmt = lambda r: ", ".join(f"{b} {v[0]:.0f}° (max {v[1]:.0f}°)" for b, v in r.items())
                print(f"[zdz]   otáčení vůči pánvi (odchylka od průměru): před {fmt(y['before'])}; "
                      f"po {fmt(y['final'])}; zesílení hlava {y['gain'][0]:.2f}, trup {y['gain'][1]:.2f}")
    for spec in bridges:
        name, (a_name, b_name) = spec["name"], spec["bridge"]
        if name in arm["zdz_clips"]:
            raise ValueError(f"klip {name} už na kostře je (motion_clips nepřepisují klipy)")
        a, b = loco_pass_pose(done[a_name]), done[b_name]["poses"][0]
        m = max(2, round(spec.get("bridge_s", 0.35) * zm.FPS))
        poses = bridge_poses(rest_t, a, b, m)
        res = {"poses": poses, "kind": "oneshot", "delta": (0.0, 0.0), "speed": 0.0, "cycles": 0, "seam": 0.0,
               "scale": 1.0, "pass_phase": None, "loop": (0, m), "range": (0, m),
               "action": f"přechod {a_name} (průchod) → {b_name}", "slide": _oneshot_slide(rest_t, poses, (0.0, 0.0))}
        _store_clip(arm, name, res, f"{a_name}>{b_name}")
        arm[f"zdz_seam_{name}"] = f"{a_name}>{b_name}"
        done[name] = {"poses": poses, "pass_phase": None, "cycles": 0}
        names.append(name)
        _log_clip(name, res)
    arm["zdz_motion_clips"] = names
