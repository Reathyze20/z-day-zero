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

import math
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

import zdz_motion as zm
import zdz_rig as rig

SOURCE_ROOT = Path(__file__).resolve().parents[2] / "source"
C_TURN = Quaternion((0.0, 0.0, 1.0), math.pi)   # zdroj hledí −Y, cíl +Y (levá zdroje = +X)
MIN_LOOP_S = 0.5      # kratší smyčka by byla jen krok jedné nohy
MAX_LOOP_S = 4.0
TOE_CLEAR = 0.005     # konec chodidla nejníž takhle nad zemí (m)
PLANT_Z = 0.012       # kotník do výšky klidu + PLANT_Z = opora pro zámek chodidla (m)
STANCE_Z = 0.005      # kotník do výšky klidu + STANCE_Z = opora (jako ANKLE_STANCE v check_characters)
GROUND_QUANTILE = 0.25  # výška kotníku v opoře = tento kvantil výšky kotníku ve smyčce (každá noha zvlášť)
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


def sample_source(path: Path, wanted: list[str]) -> dict:
    """Naimportuje glb, navzorkuje akce `wanted` po snímcích 60 fps a import smaže.
    Vrací {"rest": {...}, "clips": {akce: [snímek → {"rot": {kost: q}, "pos": {kost: v}}]}}
    (vše ve světových osách zdroje, kvaterniony a vektory jako n-tice)."""
    scene = bpy.context.scene
    keep = (scene.render.fps, scene.render.fps_base, scene.frame_current)
    before = {t: set(getattr(bpy.data, t)) for t in _ID_TYPES}
    scene.render.fps, scene.render.fps_base = zm.FPS, 1.0
    try:
        bpy.ops.import_scene.gltf(filepath=str(path))
        new_objs = [o for o in bpy.data.objects if o not in before["objects"]]
        src = next(o for o in new_objs if o.type == "ARMATURE")
        mw = src.matrix_world.copy()
        mw3 = mw.to_3x3().normalized()
        bones = {zm.mixamo_name(b.name): b for b in src.data.bones}
        rest = {n: {"head": tuple(mw @ b.head_local), "tail": tuple(mw @ b.tail_local),
                    "rot": _q((mw3 @ b.matrix_local.to_3x3()).to_quaternion())}
                for n, b in bones.items()}
        names = set(zm.MIXAMO_TO_ZDZ) | set(zm.CYCLE_JOINTS) | {"Hips", "LeftUpLeg", "RightUpLeg"}
        ad = src.animation_data or src.animation_data_create()
        clips = {}
        for want in wanted:
            act = _find_action(src, want)
            for t in ad.nla_tracks:
                t.mute = True
            ad.action = act
            if act.slots:
                ad.action_slot = act.slots[0]
            f0, f1 = act.frame_range
            frames = []
            for f in range(math.ceil(f0), math.floor(f1) + 1):
                scene.frame_set(f)
                fr = {"rot": {}, "pos": {}}
                for n in names:
                    if n not in bones:
                        continue
                    pb = src.pose.bones[bones[n].name]
                    fr["rot"][n] = _q((mw3 @ pb.matrix.to_3x3().normalized()).to_quaternion())
                    fr["pos"][n] = tuple(mw @ pb.head)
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
    return {"rest": rest, "clips": clips}


# --- převod -----------------------------------------------------------------------------------

def _leg_len(head_tail) -> float:
    return sum((Vector(b) - Vector(a)).length for a, b in head_tail)


def _source_dir(rest: dict, bone: str) -> Vector:
    r = rest[bone]
    return (Vector(r["tail"]) - Vector(r["head"])).normalized()


def retarget(arm, src: dict, clip: str) -> dict:
    """Klip `clip` ze `sample_source` → smyčka pro `arm`: {"poses": [Pose], "speed", "cycles",
    "pass_phase", "seam", "loop", "slide"}. Nic nezapisuje do kostry."""
    rest_t = rig.rest_joints(arm)
    srest = src["rest"]
    frames = src["clips"][clip]["frames"]
    pos = [fr["pos"] for fr in frames]
    hips = [p["Hips"] for p in pos]

    lo, hi = zm.moving_range(hips)
    feats = zm.pose_features(pos)
    start, period, seam = zm.find_cycle(feats, lo, hi, round(MIN_LOOP_S * zm.FPS),
                                        min(round(MAX_LOOP_S * zm.FPS), hi - lo - 8))

    # Měřítko podle délky nohou (kyčel → koleno → kotník), průměr obou stran.
    leg_t = sum(_leg_len([(rest_t[f"thigh_{s}"][0], rest_t[f"thigh_{s}"][1]),
                          (rest_t[f"shin_{s}"][0], rest_t[f"shin_{s}"][1])]) for s in "lr") / 2
    leg_s = sum(_leg_len([(srest[f"{s}UpLeg"]["head"], srest[f"{s}Leg"]["head"]),
                          (srest[f"{s}Leg"]["head"], srest[f"{s}Foot"]["head"])]) for s in ("Left", "Right")) / 2
    scale = leg_t / leg_s

    # Kořen cíle (hlava pánve) leží ve výšce kyčlí: odpovídá mu střed kyčelních kloubů zdroje
    # (Hips zdroje je výš). Z jeho posunu za smyčku je směr a rychlost chůze.
    root = [tuple((Vector(p["LeftUpLeg"]) + Vector(p["RightUpLeg"])) / 2) for p in pos]
    drift = Vector(zm.loop_drift(root, start, period))
    turn_c = C_TURN.to_matrix()
    heading = zm.heading_angle(tuple(turn_c @ drift))
    turn = Quaternion((0.0, 0.0, 1.0), heading) @ C_TURN        # zdroj → cíl (osy i směr chůze)
    turn_m = turn.to_matrix()
    speed = math.hypot(drift.x, drift.y) * scale / (period / zm.FPS)

    # Natočení klidových směrů: cílová kost → směr zdrojové kosti (po otočení C).
    align = {}
    for sname, tname in zm.MIXAMO_TO_ZDZ.items():
        d_t = (rest_t[tname][1] - rest_t[tname][0]).normalized()
        d_s = C_TURN @ _source_dir(srest, sname)
        align[tname] = d_t.rotation_difference(d_s)
    rest_inv = {s: _Q(srest[s]["rot"]).inverted() for s in zm.MIXAMO_TO_ZDZ}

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


def _poses(rest_t: dict, world: dict, pelvis: list, ankles: dict, n: int) -> list:
    """Světové rotace kostí → `Pose` (rotace vůči rodiči), nohy přes IK na kotníky."""
    out, prev = [], None
    for f in range(n):
        pose = rig.Pose()
        pose.pelvis_loc = list(pelvis[f])
        mats = {b: _Q(world[b][f]).to_matrix() for b in world}
        for name, parent in rig.BONES:
            w_par = mats[parent] if parent else Matrix.Identity(3)
            compat = prev.rot[name] if prev else (0.0, 0.0, 0.0)
            pose.rot[name] = list((w_par.inverted() @ mats[name]).to_euler("XYZ", Euler(compat, "XYZ")))
        for s in "lr":
            foot = mats[f"foot_{s}"].to_euler("XYZ")
            target = Vector(ankles[s][f])
            for _ in range(3):
                rig.solve_leg(rest_t, pose, s, target, foot.x, foot.z, foot.y)
                low = min(p.z for p in rig.fk(rest_t, pose)[f"foot_{s}"])
                if low >= TOE_CLEAR - 1e-4:
                    break
                target = target + Vector((0.0, 0.0, TOE_CLEAR - low))
        out.append(pose)
        prev = pose
    return out


def foot_slide(rest_t: dict, poses: list, speed: float) -> float:
    """Největší posun kotníku vůči zemi (pás jede dozadu rychlostí `speed`) během jedné opory,
    jako `foot_slides` v check_characters (stejná míra jako u procedurálních klipů)."""
    n = len(poses)
    worst = 0.0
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


def add_motion_clips(arm, specs: list[dict]) -> None:
    """Klipy z `assets.toml` (`motion_clips`) jako nové smyčky na kostře `arm`.
    spec = {"name", "source" (cesta vůči art/source/), "action" (začátek jména akce)}."""
    by_source: dict[str, list[dict]] = {}
    for spec in specs:
        by_source.setdefault(spec["source"], []).append(spec)
    names = list(arm.get("zdz_motion_clips", []))
    for source, group in by_source.items():
        path = SOURCE_ROOT / source
        src = sample_source(path, [g["action"] for g in group])
        for spec in group:
            name = spec["name"]
            if name in arm["zdz_clips"]:
                raise ValueError(f"klip {name} už na kostře je (motion_clips nepřepisují klipy)")
            res = retarget(arm, src, spec["action"])
            poses, n = res["poses"], len(res["poses"])
            rig.add_clip(arm, name, n, lambda u, poses=poses, n=n: poses[int(round(u * n)) % n])
            arm[f"zdz_cycles_{name}"] = res["cycles"]
            arm[f"zdz_speed_{name}"] = round(res["speed"], 4)
            arm[f"zdz_pass_phase_{name}"] = round(res["pass_phase"], 4)
            arm[f"zdz_source_{name}"] = f"{source}#{res['action']}"
            names.append(name)
            s0, per = res["loop"]
            print(f"[zdz] {name} ← {res['action']}: snímky {s0}–{s0 + per} z úseku {res['range'][0]}–"
                  f"{res['range'][1]}, {per / zm.FPS:.2f} s, {res['cycles']} dvojkr., šev {res['seam']:.4f}, "
                  f"měřítko {res['scale']:.2f}, rychlost {res['speed']:.2f} m/s, "
                  f"průchod {res['pass_phase']:.2f}, klouzání {res['slide']:.3f} m")
    arm["zdz_motion_clips"] = names
