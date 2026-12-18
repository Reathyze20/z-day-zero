"""Sdílená kostra postav a pomocné funkce pro animační smyčky (běží uvnitř Blenderu).

Obě postavy (`postava_hrac`, `zombie_zakladni`) mají STEJNOU kostru (stejná jména, stejné
klidové pozice kloubů), takže klipy jdou přehrát na obou. Tvar a oblečení určuje geometrie,
hrbení zombie je v pózách klipů.

Osy modelu (Blender): X = doprava postavy (její pravá ruka je +X), Y = dopředu, Z = nahoru.
Znaménka úhlů (otáčení kolem X): kladný úhel mává končetinou visící dolů DOPŘEDU; trupem
nahoru ukloní DOZADU, takže předklon je záporný úhel.

Typické použití v generátoru:

    arm = rig.make_armature()
    b.skeleton = arm
    with b.part("thigh_r"):
        b.box(...)
    ...
    rig.add_clip(arm, "walk", n_frames, lambda u: rig.gait_pose(u, rig.GaitSpec(...)))
"""
from __future__ import annotations

import math

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 60

# --- kostra --------------------------------------------------------------------------

# (kost, rodič) v pořadí tvorby. Levá strana = -X (postava hledí do +Y).
BONES = [
    ("pelvis", None), ("spine", "pelvis"), ("chest", "spine"), ("head", "chest"),
    ("upper_arm_r", "chest"), ("forearm_r", "upper_arm_r"), ("hand_r", "forearm_r"),
    ("upper_arm_l", "chest"), ("forearm_l", "upper_arm_l"), ("hand_l", "forearm_l"),
    ("thigh_r", "pelvis"), ("shin_r", "thigh_r"), ("foot_r", "shin_r"),
    ("thigh_l", "pelvis"), ("shin_l", "thigh_l"), ("foot_l", "shin_l"),
]
BONE_NAMES = [n for n, _p in BONES]

# Rozměry kostry v metrech (výška 1,8 m).
HIP_Z = 0.92        # kyčel
KNEE_Z = 0.50
ANKLE_Z = 0.08
LEG = HIP_Z - ANKLE_Z          # 0,84 m hlavní délka nohy
THIGH_LEN = HIP_Z - KNEE_Z     # 0,42
SHIN_LEN = KNEE_Z - ANKLE_Z    # 0,42
HIP_X = 0.09
SHOULDER_X = 0.23
SHOULDER_Z = 1.42
ELBOW_Z = 1.12
WRIST_Z = 0.85
HAND_END_Z = 0.72


def joints() -> dict[str, tuple[tuple, tuple]]:
    """kost → (hlava, ocas) v klidové pozici (stoj, ruce podél těla)."""
    j = {
        "pelvis": ((0, 0, HIP_Z), (0, 0, 1.0)),
        "spine": ((0, 0, 1.0), (0, 0, 1.18)),
        "chest": ((0, 0, 1.18), (0, 0, 1.45)),
        "head": ((0, 0, 1.45), (0, 0, 1.80)),
    }
    for side, sx in (("r", 1), ("l", -1)):
        x = sx * SHOULDER_X
        j[f"upper_arm_{side}"] = ((x, 0, SHOULDER_Z), (x, 0, ELBOW_Z))
        j[f"forearm_{side}"] = ((x, 0, ELBOW_Z), (x, 0, WRIST_Z))
        j[f"hand_{side}"] = ((x, 0, WRIST_Z), (x, 0, HAND_END_Z))
        hx = sx * HIP_X
        j[f"thigh_{side}"] = ((hx, 0, HIP_Z), (hx, 0, KNEE_Z))
        j[f"shin_{side}"] = ((hx, 0, KNEE_Z), (hx, 0, ANKLE_Z))
        j[f"foot_{side}"] = ((hx, 0, ANKLE_Z), (hx, 0.16, 0.04))
    return j


def make_armature(name: str = "Armature", positions: dict | None = None) -> bpy.types.Object:
    """Kostra `BONES`. `positions` (kost → (hlava, ocas)) přepíše klidové pozice z `joints()`
    pro postavu jiných proporcí (model z Tripa): jména a hierarchie zůstanou, klipy fungují dál."""
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    pos = {**joints(), **(positions or {})}
    for bone_name, parent in BONES:
        eb = data.edit_bones.new(bone_name)
        eb.head, eb.tail = Vector(pos[bone_name][0]), Vector(pos[bone_name][1])
        if parent:
            eb.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.select_set(False)
    arm["zdz_clips"] = []
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    bpy.context.scene.render.fps = FPS
    return arm


# --- póza a klipy ---------------------------------------------------------------------

class Pose:
    """Póza v osách modelu: `rot[kost] = (rx, ry, rz)` (rad, Euler XYZ kolem os modelu,
    relativně k rodiči v klidové pozici) a `pelvis_loc` (x, y, z) posun pánve v metrech."""

    def __init__(self):
        self.rot: dict[str, list[float]] = {n: [0.0, 0.0, 0.0] for n in BONE_NAMES}
        self.pelvis_loc = [0.0, 0.0, 0.0]

    def add(self, bone: str, rx=0.0, ry=0.0, rz=0.0):
        r = self.rot[bone]
        r[0] += rx
        r[1] += ry
        r[2] += rz

    def copy(self) -> "Pose":
        out = Pose()
        out.rot = {n: list(r) for n, r in self.rot.items()}
        out.pelvis_loc = list(self.pelvis_loc)
        return out


def _rest_rotation(arm, bone: str) -> Matrix:
    return arm.data.bones[bone].matrix_local.to_3x3()


def apply_pose(arm, pose: Pose, frame: int | None = None, previous: dict | None = None):
    """Nastaví pózu na kostře a (je-li `frame`) vloží klíče. Rotace v osách modelu se
    převede do lokálního rámce kosti: q = Rrest⁻¹ · R · Rrest."""
    previous = previous if previous is not None else {}
    for name in BONE_NAMES:
        pb = arm.pose.bones[name]
        rest = _rest_rotation(arm, name)
        world = Euler(pose.rot[name], "XYZ").to_matrix()
        q = (rest.inverted() @ world @ rest).to_quaternion()
        if name in previous:
            q.make_compatible(previous[name])
        previous[name] = q
        pb.rotation_quaternion = q
        if frame is not None:
            pb.keyframe_insert("rotation_quaternion", frame=frame)
    pelvis = arm.pose.bones["pelvis"]
    pelvis.location = _rest_rotation(arm, "pelvis").inverted() @ Vector(pose.pelvis_loc)
    if frame is not None:
        pelvis.keyframe_insert("location", frame=frame)


def add_clip(arm, name: str, frames: int, fn) -> None:
    """Vytvoří smyčku `name` o `frames` snímcích (klíče 0..frames, poslední = první).
    `fn(u)` vrací `Pose` pro fázi u ∈ [0, 1). Klip se uloží jako NLA stopa téhož jména
    (z ní ho exportér udělá pojmenovanou animaci)."""
    if arm.animation_data is None:
        arm.animation_data_create()
    ad = arm.animation_data
    ad.action = bpy.data.actions.new(name)
    previous: dict = {}
    for f in range(frames + 1):
        apply_pose(arm, fn((f % frames) / frames), frame=f, previous=previous)
    action = ad.action
    ad.action = None
    track = ad.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, action)
    strip.name = name
    arm["zdz_clips"] = list(arm["zdz_clips"]) + [name]
    arm[f"zdz_len_{name}"] = frames / FPS


def add_oneshot(arm, name: str, frames: int, fn) -> None:
    """Jednorázový klip `name` (klíče 0..frames, poslední snímek NENÍ první, hra ho nesmyčkuje).
    `fn(t)` vrací `Pose` pro t ∈ [0, 1] včetně konce. Uloží se jako NLA stopa jako `add_clip`."""
    if arm.animation_data is None:
        arm.animation_data_create()
    ad = arm.animation_data
    ad.action = bpy.data.actions.new(name)
    previous: dict = {}
    for f in range(frames + 1):
        apply_pose(arm, fn(f / frames), frame=f, previous=previous)
    action = ad.action
    ad.action = None
    track = ad.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, action)
    strip.name = name
    arm["zdz_clips"] = list(arm["zdz_clips"]) + [name]
    arm[f"zdz_len_{name}"] = frames / FPS


def clip_frames(period: float) -> int:
    """Počet snímků smyčky pro dobu `period` s (zaokrouhleno, aspoň 4)."""
    return max(4, round(period * FPS))


def preview_pose(arm, clip: str, frame: int) -> None:
    """Pro náhled: ztlumí všechny stopy kromě `clip` a nastaví snímek."""
    for track in arm.animation_data.nla_tracks:
        track.mute = track.name != clip
    bpy.context.scene.frame_set(frame)


def unmute_all(arm) -> None:
    for track in arm.animation_data.nla_tracks:
        track.mute = False


# --- 2-článková noha (IK v rovině Y-Z) ----------------------------------------------------

def leg_ik(x: float, dz: float) -> tuple[float, float]:
    """Úhly (stehno, holeň relativně ke stehnu) tak, aby kotník byl `x` m před kyčlí
    a `dz` m pod ní. Kolena míří dopředu. Při přílišné vzdálenosti se dz zkrátí
    (chodidlo se lehce zvedne), vodorovná poloha zůstává."""
    reach = (THIGH_LEN + SHIN_LEN) * 0.999
    if x * x + dz * dz > reach * reach:
        dz = math.sqrt(max(reach * reach - x * x, 1e-4))
    r = math.hypot(x, dz)
    alpha = math.atan2(x, dz)
    cos_delta = (THIGH_LEN ** 2 + r * r - SHIN_LEN ** 2) / (2 * THIGH_LEN * r)
    delta = math.acos(max(-1.0, min(1.0, cos_delta)))
    cos_gamma = (THIGH_LEN ** 2 + SHIN_LEN ** 2 - r * r) / (2 * THIGH_LEN * SHIN_LEN)
    flex = math.pi - math.acos(max(-1.0, min(1.0, cos_gamma)))
    return alpha + delta, -flex


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# --- chůze / běh ---------------------------------------------------------------------------

class GaitSpec:
    """Parametry smyčky chůze/běhu.

    speed   referenční rychlost (m/s), podle ní se z periody dopočte rozsah kroku
    period  přibližná doba cyklu (levá + pravá noha) v s; přesně se zaokrouhlí na snímky
    duty    podíl cyklu, kdy je noha na zemi (chůze ~0,55-0,7, sprint ~0,35)
    """

    def __init__(self, speed, period, duty, **kw):
        self.speed, self.period, self.duty = speed, period, duty
        self.drop = kw.pop("drop", 0.04)           # o kolik je pánev níž než ve stoje
        self.bob = kw.pop("bob", 0.03)             # svislé houpání pánve (+ = nahoře uprostřed opory)
        self.lift = kw.pop("lift", 0.10)           # zdvih nohy v přenosu
        self.lift_l = kw.pop("lift_l", None)       # jiný zdvih levé nohy (šoupání)
        self.lean = kw.pop("lean", 0.05)           # předklon trupu (rad celkem)
        self.head_down = kw.pop("head_down", 0.0)  # svěšení hlavy navíc
        self.twist = kw.pop("twist", 0.15)         # rotace hrudníku proti pánvi (rad)
        self.arm_swing = kw.pop("arm_swing", 0.5)  # rozmach paží (rad)
        self.arm_fwd = kw.pop("arm_fwd", 0.0)      # paže trvale dopředu (rad)
        self.arm_in = kw.pop("arm_in", 0.0)        # paže dovnitř (rad)
        self.elbow = kw.pop("elbow", 0.25)         # základní ohnutí lokte
        self.elbow_swing = kw.pop("elbow_swing", 0.3)
        self.sway = kw.pop("sway", 0.012)          # boční houpání pánve (m)
        self.head_roll = kw.pop("head_roll", 0.0)  # kolébání hlavy do stran (rad)
        self.reach_slack = kw.pop("reach_slack", 0.05)
        self.arm_swing_l = kw.pop("arm_swing_l", None)
        self.arm_fwd_l = kw.pop("arm_fwd_l", None)  # jiná trvalá poloha levé paže (jedna visí)
        if kw:
            raise TypeError(f"Neznámé parametry GaitSpec: {sorted(kw)}")
        self.frames = clip_frames(period)
        self.cycle = self.frames / FPS
        # Za dobu opory (duty·cyklus) se chodidlo posune vůči pánvi o v·duty·cyklus,
        # tedy ±amp. Přesně to znamená, že nohy po zemi neklouzou.
        self.amp = speed * duty * self.cycle / 2


def _leg_track(spec: GaitSpec, phase: float, side_lift: float):
    """(x chodidla před kyčlí, zdvih, v opoře?, fáze opory 0..1) pro fázi nohy 0..1."""
    if phase < spec.duty:
        s = phase / spec.duty
        return spec.amp * (1 - 2 * s), 0.0, True, s
    s = (phase - spec.duty) / (1 - spec.duty)
    eased = (1 - math.cos(math.pi * s)) / 2
    return -spec.amp + 2 * spec.amp * eased, side_lift * math.sin(math.pi * s), False, 0.0


def gait_hip_heights(spec: GaitSpec) -> list[float]:
    """Výška kyčlí (m nad zemí) pro každý snímek cyklu: žádaná výška, snížená tam, kde
    by opěrná noha nedosáhla; nakonec zjemněná klouzavým průměrem."""
    n = spec.frames
    heights = []
    for f in range(n):
        u = f / n
        wanted = HIP_Z - spec.drop + spec.bob * math.cos(4 * math.pi * (u - spec.duty / 2))
        for phase in (u % 1.0, (u + 0.5) % 1.0):
            x, _lift, stance, _s = _leg_track(spec, phase, 0.0)
            if stance:
                limit = ANKLE_Z + math.sqrt(max((LEG * 0.995) ** 2 - x * x, 1e-3)) + spec.reach_slack
                wanted = min(wanted, limit)
        heights.append(wanted)
    k = max(1, round(n / 14))
    out = []
    for f in range(n):
        out.append(sum(heights[(f + i) % n] for i in range(-k, k + 1)) / (2 * k + 1))
    return out


def gait_pose(u: float, spec: GaitSpec, hips: list[float] | None = None) -> Pose:
    pose = Pose()
    hips = hips if hips is not None else gait_hip_heights(spec)
    n = spec.frames
    f = int(round(u * n)) % n
    hip_z = hips[f]
    pose.pelvis_loc = [spec.sway * math.sin(2 * math.pi * u), 0.0, hip_z - HIP_Z]

    xn = {}
    for side, offset in (("r", 0.0), ("l", 0.5)):
        lift_h = spec.lift_l if (side == "l" and spec.lift_l is not None) else spec.lift
        x, lift, stance, s = _leg_track(spec, (u + offset) % 1.0, lift_h)
        xn[side] = x / spec.amp if spec.amp else 0.0
        thigh, shin = leg_ik(x, hip_z - ANKLE_Z - lift)
        pose.add(f"thigh_{side}", rx=thigh)
        pose.add(f"shin_{side}", rx=shin)
        # Chodidlo: v opoře naplocho, na konci opory se odvalí přes špičku, v přenosu špičkou nahoru.
        if stance:
            foot_world = -0.45 * _smoothstep((s - 0.7) / 0.3)
        else:
            foot_world = 0.15 * math.sin(math.pi * ((u + offset) % 1.0 - spec.duty) / (1 - spec.duty))
        pose.add(f"foot_{side}", rx=foot_world - (thigh + shin))

    twist = -spec.twist * (xn["r"] - xn["l"]) / 2
    pose.add("chest", rz=twist)
    pose.add("pelvis", rz=-twist * 0.6)
    pose.add("head", rz=-twist * 0.4)
    _upper_body(pose, spec.lean, spec.head_down)
    for side, sx in (("r", 1), ("l", -1)):
        swing = spec.arm_swing_l if (side == "l" and spec.arm_swing_l is not None) else spec.arm_swing
        forward = -xn[side]          # paže jde opačně než noha téže strany
        fwd = spec.arm_fwd_l if (side == "l" and spec.arm_fwd_l is not None) else spec.arm_fwd
        pose.add(f"upper_arm_{side}", rx=fwd + swing * forward, ry=sx * spec.arm_in)
        pose.add(f"forearm_{side}", rx=spec.elbow + spec.elbow_swing * (1 + forward) / 2)
    if spec.head_roll:
        pose.add("head", ry=spec.head_roll * math.sin(2 * math.pi * u))
    return pose


def _upper_body(pose: Pose, lean: float, head_down: float) -> None:
    pose.add("spine", rx=-0.45 * lean)
    pose.add("chest", rx=-0.55 * lean)
    pose.add("head", rx=0.55 * lean - head_down)


# --- idle ------------------------------------------------------------------------------------

def idle_pose(u: float, lean=0.0, head_down=0.0, arm_fwd=0.0, arm_in=0.04, elbow=0.1,
              breath=0.012, head_yaw=0.12, sway=0.1, knee=0.0, arm_asym=0.0,
              arm_wave=0.05) -> Pose:
    """Stání: dýchání, pomalé přenášení váhy, rozhlížení. `knee` = ohnutí kolen (rad)."""
    pose = Pose()
    w = 2 * math.pi * u
    pose.pelvis_loc = [0.012 * math.sin(w), 0.0, breath * (math.sin(2 * w) - 1) - LEG * (1 - math.cos(knee))]
    for side in ("r", "l"):
        # Ohnutá kolena: stehno dopředu, holeň zpět, chodidlo naplocho (kotník zůstane pod kyčlí).
        pose.add(f"thigh_{side}", rx=knee)
        pose.add(f"shin_{side}", rx=-2 * knee)
        pose.add(f"foot_{side}", rx=knee)
    pose.add("pelvis", rz=0.03 * sway * math.sin(w))
    pose.add("chest", rz=-0.03 * sway * math.sin(w) + 0.02 * math.sin(2 * w), ry=0.02 * math.sin(w))
    pose.add("spine", rx=0.015 * math.sin(2 * w))
    pose.add("head", rz=head_yaw * math.sin(w + 0.6), rx=0.02 * math.sin(2 * w + 1.0))
    _upper_body(pose, lean, head_down)
    for side, sx in (("r", 1), ("l", -1)):
        phase = 0.0 if side == "r" else math.pi
        pose.add(f"upper_arm_{side}", rx=arm_fwd + arm_wave * math.sin(w + phase) + (arm_asym if side == "l" else 0),
                 ry=sx * arm_in)
        pose.add(f"forearm_{side}", rx=elbow + 0.5 * arm_wave * (1 + math.sin(w + phase)))
        pose.add(f"hand_{side}", rx=0.05 * math.sin(w + phase))
    return pose


# --- sada klipů zombie ----------------------------------------------------------------------

# Referenční rychlosti musí souhlasit s game/scripts/anim/locomotion_anim.gd.
REF_SHAMBLE, REF_RUN = 2.2, 6.0

# Shrbení zombie (předklon trupu, svěšená hlava) v idle a shamble.
HUNCH = dict(lean=0.50, head_down=0.18)


def add_zombie_clips(arm, hunch: dict | None = None, idle: dict | None = None,
                     shamble: dict | None = None) -> None:
    """Klipy zombie `idle`, `shamble`, `run` (ZombieVisual je vybírá podle rychlosti).
    `hunch` přepíše shrbení (model, který je shrbený už v klidu, potřebuje méně),
    `idle` a `shamble` přepíšou libovolné parametry daného klipu (paže, lokty…)."""
    hunch = HUNCH if hunch is None else hunch
    idle_kw = dict(arm_fwd=0.6, arm_in=0.1, elbow=0.8, knee=0.08, head_yaw=0.38, arm_wave=0.08,
                   arm_asym=0.06, **hunch)
    idle_kw.update(idle or {})
    add_clip(arm, "idle", clip_frames(3.4), lambda u: idle_pose(u, **idle_kw))
    shamble_kw = dict(drop=0.07, bob=0.015, lift=0.07, lift_l=0.02, twist=0.12, arm_swing=0.18,
                      arm_swing_l=0.10, arm_fwd=0.6, arm_in=0.1, elbow=0.8, elbow_swing=0.15,
                      sway=0.03, head_roll=0.10, **hunch)
    shamble_kw.update(shamble or {})
    specs = {
        "shamble": GaitSpec(REF_SHAMBLE, 0.62, 0.70, **shamble_kw),
        "run": GaitSpec(REF_RUN, 0.50, 0.34, drop=0.12, bob=-0.03, lift=0.20, lean=0.62,
                        head_down=0.10, twist=0.30, arm_swing=0.35, arm_fwd=1.0, arm_in=0.08,
                        elbow=0.35, elbow_swing=0.20, sway=0.015, head_roll=0.10),
    }
    for name, spec in specs.items():
        hips = gait_hip_heights(spec)
        add_clip(arm, name, spec.frames, lambda u, s=spec, h=hips: gait_pose(u, s, h))
    shamble_spec = specs["shamble"]
    add_zombie_oneshots(arm, idle_pose(0.0, **idle_kw),
                        gait_pose(LEFT_STRIKE_SHAMBLE, shamble_spec, gait_hip_heights(shamble_spec)))


# --- dopředná kinematika (bez Blenderu: z klidových kloubů a pózy) ---------------------------

def rest_joints(arm) -> dict[str, tuple[Vector, Vector]]:
    """kost → (hlava, ocas) v klidu, v osách modelu (z kostry, platí i pro Tripo proporce)."""
    return {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}


def _euler(r) -> Matrix:
    return Euler(r, "XYZ").to_matrix()


def fk(rest: dict, pose: Pose) -> dict[str, tuple[Vector, Vector]]:
    """kost → (hlava, ocas) v póze. Rotace kosti ve světě W = W_rodiče · R (R v osách modelu,
    viz `apply_pose`), hlava = hlava rodiče + W_rodiče · (klidový posun od rodiče)."""
    return fk_world(rest, pose)[0]


def fk_world(rest: dict, pose: Pose) -> tuple[dict, dict]:
    """Jako `fk`, navíc kost → světová rotace W (3×3)."""
    out: dict = {}
    world: dict = {}
    for name, parent in BONES:
        h0, t0 = rest[name]
        if parent is None:
            w_parent = Matrix.Identity(3)
            head = h0 + Vector(pose.pelvis_loc)
        else:
            w_parent = world[parent]
            head = out[parent][0] + w_parent @ (h0 - rest[parent][0])
        w = w_parent @ _euler(pose.rot[name])
        world[name] = w
        out[name] = (head, head + w @ (t0 - h0))
    return out, world


def _mid(seg) -> Vector:
    return (seg[0] + seg[1]) / 2


# --- jednorázové klipy z klíčových póz -------------------------------------------------------

EASE = {
    "lin": lambda t: t,
    "in": lambda t: t * t,                    # zrychluje (pád, gravitace)
    "out": lambda t: 1 - (1 - t) ** 2,         # dobíhá
    "snap": lambda t: 1 - (1 - t) ** 3,        # cuknutí: skoro celý pohyb hned na začátku
    "smooth": _smoothstep,
}


class Key:
    """Klíčová póza v čase t ∈ [0, 1]. `ease` platí pro úsek, který v tomto klíči končí.
    `feet[strana] = (y, z, pitch)`: kotník v osách modelu (y, výška z) a sklon chodidla
    ve světě (0 = naplocho, + = špička nahoru). Když ho mají oba klíče úseku, interpolují se
    polohy kotníků a nohy se dopočítají IK (chodidlo na zemi nekmitá). `arc[strana]` = zdvih
    kotníku uprostřed úseku (krok). `hands[strana] = (zápěstí, pól lokte, směr dlaně | None)`
    (vektory v osách modelu): ruka opřená o zem; mají-li ji oba klíče, paže jde přes IK."""

    def __init__(self, t: float, pose: Pose, ease: str = "smooth", feet: dict | None = None,
                 arc: dict | None = None, hands: dict | None = None):
        self.t, self.pose, self.ease = t, pose, ease
        self.feet = feet or {}
        self.arc = arc or {}
        self.hands = hands or {}


def _lerp_pose(a: Pose, b: Pose, w: float) -> Pose:
    """Mezipóza: rotace kostí sférickou interpolací (nejkratší cestou, i když klíč vznikl
    z IK v jiné větvi Eulerových úhlů), posun pánve lineárně."""
    out = Pose()
    for n in BONE_NAMES:
        qa = Euler(a.rot[n], "XYZ").to_quaternion()
        qb = Euler(b.rot[n], "XYZ").to_quaternion()
        compat = Euler([x * (1 - w) + y * w for x, y in zip(a.rot[n], b.rot[n])], "XYZ")
        out.rot[n] = list(qa.slerp(qb, w).to_euler("XYZ", compat))
    out.pelvis_loc = [x * (1 - w) + y * w for x, y in zip(a.pelvis_loc, b.pelvis_loc)]
    return out


def solve_leg(rest: dict, pose: Pose, side: str, ankle: Vector, pitch: float) -> None:
    """Natočí stehno, holeň a chodidlo (rx) tak, aby kotník byl v `ankle` (osy modelu)
    a chodidlo mělo sklon `pitch`. Počítá v rámci pánve (pánev může ležet i stát)."""
    w_pelvis = _euler(pose.rot["pelvis"])
    p_head = rest["pelvis"][0] + Vector(pose.pelvis_loc)
    hip0, ankle0 = rest[f"thigh_{side}"][0], rest[f"shin_{side}"][1]
    hip = p_head + w_pelvis @ (hip0 - rest["pelvis"][0])
    v = w_pelvis.inverted() @ (ankle - hip)
    thigh, shin = leg_ik(v.y, -v.z)
    # Klidová noha nemusí být svislá (Tripo proporce): úhel klidu se odečte.
    rest_v = ankle0 - hip0
    thigh -= math.atan2(rest_v.y, -rest_v.z)
    pose.rot[f"thigh_{side}"][0] = thigh
    pose.rot[f"shin_{side}"][0] = shin
    pose.rot[f"foot_{side}"][0] = pitch - (pose.rot["pelvis"][0] + thigh + shin)


def _local(w_parent: Matrix, w: Matrix, compat) -> list[float]:
    """Světová rotace kosti → R v osách modelu vůči rodiči (Euler blízko `compat`)."""
    return list((w_parent.inverted() @ w).to_euler("XYZ", Euler(compat, "XYZ")))


def solve_arm(rest: dict, pose: Pose, side: str, wrist: Vector, pole: Vector,
              hand_dir: Vector | None = None) -> None:
    """Natočí paži tak, aby zápěstí bylo v `wrist` (osy modelu), loket na straně `pole`
    (směr od ramene) a dlaň (je-li `hand_dir`) mířila daným směrem. Nejmenší natočení
    od pózy hrudníku, kroucení paže se neřeší (low-poly ho neukáže)."""
    up, fo, ha = f"upper_arm_{side}", f"forearm_{side}", f"hand_{side}"
    j, world = fk_world(rest, pose)
    w_chest = world["chest"]
    sh = j[up][0]
    a = (rest[up][1] - rest[up][0]).length
    b = (rest[fo][1] - rest[fo][0]).length
    d = Vector(wrist) - sh
    r = min(max(d.length, abs(a - b) + 1e-3), (a + b) * 0.999)
    dirn = d.normalized()
    pp = Vector(pole) - dirn * Vector(pole).dot(dirn)
    pp = pp.normalized() if pp.length > 1e-6 else dirn.orthogonal().normalized()
    cos_a = (a * a + r * r - b * b) / (2 * a * r)
    sin_a = math.sqrt(max(0.0, 1 - cos_a * cos_a))
    elbow = sh + dirn * (a * cos_a) + pp * (a * sin_a)
    target = sh + dirn * r
    u0 = w_chest @ (rest[up][1] - rest[up][0])
    w_up = u0.rotation_difference(elbow - sh).to_matrix() @ w_chest
    pose.rot[up] = _local(w_chest, w_up, pose.rot[up])
    f0 = w_up @ (rest[fo][1] - rest[fo][0])
    w_fo = f0.rotation_difference(target - elbow).to_matrix() @ w_up
    pose.rot[fo] = _local(w_up, w_fo, pose.rot[fo])
    if hand_dir is not None:
        h0 = w_fo @ (rest[ha][1] - rest[ha][0])
        w_ha = h0.rotation_difference(Vector(hand_dir)).to_matrix() @ w_fo
        pose.rot[ha] = _local(w_fo, w_ha, pose.rot[ha])


def hands_of(rest: dict, pose: Pose, sides=("r", "l")) -> dict:
    """Zápěstí, pól (loket) a směr dlaně pózy, pro klíč s `hands`, který na ni navazuje."""
    j = fk(rest, pose)
    out = {}
    for side in sides:
        up, fo, ha = j[f"upper_arm_{side}"], j[f"forearm_{side}"], j[f"hand_{side}"]
        out[side] = (fo[1].copy(), up[1] - up[0], (ha[1] - ha[0]).normalized())
    return out


def feet_of(rest: dict, pose: Pose) -> dict:
    """Polohy kotníků a sklon chodidel pózy (pro klíče, které na ni navazují)."""
    j = fk(rest, pose)
    out = {}
    for side in ("r", "l"):
        ankle = j[f"shin_{side}"][1]
        pitch = sum(pose.rot[b][0] for b in ("pelvis", f"thigh_{side}", f"shin_{side}", f"foot_{side}"))
        out[side] = (ankle.y, ankle.z, pitch)
    return out


def _ankle(rest: dict, side: str, y: float, z: float) -> Vector:
    a0 = rest[f"shin_{side}"][1]
    return Vector((a0.x, y, z))


# Podlaha pro kontrolu průniku: konce kostí (osy končetin) nesmí pod 0 m. Co pod ni klesne
# (např. koleno při pádu na břicho), to pojistka zvedne posunem celé pánve.
FLOOR_Z = 0.0


def _floor(rest: dict, pose: Pose, lifts: list) -> Pose:
    low = min(min(h.z, t.z) for h, t in fk(rest, pose).values())
    lift = max(0.0, FLOOR_Z - low)
    lifts.append(lift)
    if lift > 0:
        pose.pelvis_loc[2] += lift
    return pose


def keyed(rest: dict, keys: list[Key]):
    """`fn(t)` pro `add_oneshot`: interpolace klíčů s easingem, nohy s `feet` a ruce
    s `hands` přes IK, pojistka proti průniku podlahou (`fn.lifts` = o kolik zvedla)."""
    lifts: list = []

    def fn(t: float) -> Pose:
        return _floor(rest, _keyed_raw(t), lifts)

    def _keyed_raw(t: float) -> Pose:
        if t <= keys[0].t:
            return keys[0].pose.copy()
        for a, b in zip(keys, keys[1:]):
            if t <= b.t:
                s = (t - a.t) / (b.t - a.t)
                if s >= 1.0:
                    return b.pose.copy()
                w = EASE[b.ease](s)
                pose = _lerp_pose(a.pose, b.pose, w)
                for side in ("r", "l"):
                    if side in a.feet and side in b.feet:
                        fa, fb = a.feet[side], b.feet[side]
                        y = fa[0] * (1 - w) + fb[0] * w
                        z = fa[1] * (1 - w) + fb[1] * w + b.arc.get(side, 0.0) * math.sin(math.pi * s)
                        pitch = fa[2] * (1 - w) + fb[2] * w
                        solve_leg(rest, pose, side, _ankle(rest, side, y, z), pitch)
                for side in ("r", "l"):
                    if side in a.hands and side in b.hands:
                        (wa, pa, da), (wb, pb, db) = a.hands[side], b.hands[side]
                        hd = None
                        if da is not None and db is not None:
                            hd = Vector(da).lerp(Vector(db), w)
                        solve_arm(rest, pose, side, Vector(wa).lerp(Vector(wb), w),
                                  Vector(pa).lerp(Vector(pb), w), hd)
                return pose
        return keys[-1].pose.copy()
    fn.lifts = lifts
    return fn


def _key_pose(rest: dict, pose: Pose, feet: dict | None = None, hands: dict | None = None) -> Pose:
    """Póza klíče s nohama a pažemi dopočtenými z `feet` a `hands` (aby klíč seděl
    s interpolací)."""
    for side, (y, z, pitch) in (feet or {}).items():
        solve_leg(rest, pose, side, _ankle(rest, side, y, z), pitch)
    for side, (wrist, pole, hand_dir) in (hands or {}).items():
        solve_arm(rest, pose, side, Vector(wrist), Vector(pole), hand_dir)
    return pose


LEGS_ZERO = {f"{b}_{s}": (0.0, 0.0, 0.0) for b in ("thigh", "shin", "foot") for s in ("r", "l")}


def _self_ik(rest: dict, pose: Pose) -> tuple[Pose, dict]:
    """Paže pózy přes vlastní IK (opory = kde ruce jsou); klíč pak sedí s interpolací `hands`."""
    hands = hands_of(rest, pose)
    return _key_pose(rest, pose, hands=hands), hands


def _hand(x: float, y: float, z: float, pole, hand_dir=None) -> tuple:
    """Opora ruky: zápěstí (x, y, z), pól lokte, směr dlaně (vše osy modelu)."""
    return (Vector((x, y, z)), Vector(pole), Vector(hand_dir) if hand_dir is not None else None)


def _ground(rest: dict, pose: Pose, clear: float, chest_y: float | None = None) -> Pose:
    """Posune pánev tak, aby nejnižší kloub trupu (pánev, páteř, hrudník, střed hlavy) byl
    `clear` m nad zemí (tloušťka těla), a případně střed hrudníku na `chest_y`."""
    j = fk(rest, pose)
    pts = [j["pelvis"][0], j["spine"][0], j["chest"][0], j["chest"][1], _mid(j["head"])]
    pose.pelvis_loc[2] += clear - min(p.z for p in pts)
    if chest_y is not None:
        pose.pelvis_loc[1] += chest_y - _mid(j["chest"]).y
    return pose


def _p(base: Pose | None = None, loc=None, **bones) -> Pose:
    """Póza = základ + přírůstky rotací (kost=(rx, ry, rz)); `loc` přepíše posun pánve."""
    pose = base.copy() if base is not None else Pose()
    for name, r in bones.items():
        pose.add(name, *r)
    if loc is not None:
        pose.pelvis_loc = list(loc)
    return pose


def _set(pose: Pose, **bones) -> Pose:
    """Přepíše rotace kostí (kost=(rx, ry, rz))."""
    for name, r in bones.items():
        pose.rot[name] = list(r)
    return pose


# Tloušťka těla: osa trupu ležící postavy je tolik nad zemí (záda / břicho).
LIE_CLEAR = 0.12
# Ležící tělo: střed hrudníku od počátku modelu (pravidlo 13: nejvýš 0,4 m).
LIE_CHEST_Y = 0.30


def lie_back(rest: dict) -> Pose:
    """Leží na zádech, hlava k -Y (pád dozadu), nohy k +Y. Pravá ruka vyhozená do strany
    nad rameno, levá u boku, levé koleno pokrčené a padlé ven, hlava otočená na stranu."""
    pose = _set(Pose(),
                pelvis=(math.pi / 2 + 0.06, 0.10, 0.06), spine=(0.04, 0, 0), chest=(0.05, -0.08, 0.04),
                head=(0.12, 0.10, 0.75),
                upper_arm_r=(-0.15, -1.45, 0), forearm_r=(0.1, -0.9, 0), hand_r=(0.3, 0, 0),
                upper_arm_l=(-0.12, 0.38, 0), forearm_l=(0.55, 0, 0), hand_l=(0.25, 0, 0),
                thigh_r=(0.05, 0, -0.35), shin_r=(-0.05, 0, 0), foot_r=(-0.65, 0, 0),
                thigh_l=(0.55, 0.55, 0.30), shin_l=(-0.95, 0, 0), foot_l=(-0.35, 0, 0))
    pose.pelvis_loc = [0.03, 0.0, 0.0]
    pose = _ground(rest, pose, LIE_CLEAR, -LIE_CHEST_Y)
    return _key_pose(rest, pose, hands=hands_of(rest, pose))


def lie_belly(rest: dict) -> Pose:
    """Leží na břiše, hlava k +Y (pád dopředu). Pravá ruka natažená nad hlavu, levá u boku,
    levá noha pokrčená do strany (žabka), hlava otočená tváří na stranu."""
    pose = _set(Pose(),
                pelvis=(-math.pi / 2, -0.12, -0.06), spine=(-0.02, 0, 0), chest=(0.0, 0.06, 0),
                head=(0.35, -0.25, -0.9),
                upper_arm_r=(2.95, -0.35, 0), forearm_r=(0.35, 0, 0), hand_r=(0.1, 0, 0),
                upper_arm_l=(-0.25, 0.25, 0), forearm_l=(0.25, 0, 0), hand_l=(0.0, 0, 0),
                thigh_r=(-0.05, -0.12, 0), shin_r=(-0.25, 0, 0), foot_r=(-1.0, 0, 0),
                thigh_l=(0.15, 0.55, 0), shin_l=(-0.6, 0, 0), foot_l=(-0.8, 0, 0))
    pose.pelvis_loc = [-0.03, 0.0, 0.0]
    pose = _ground(rest, pose, LIE_CLEAR, LIE_CHEST_Y)
    # Paže přes vlastní IK: klipy, které ruku k póze vedou přes `hands`, v ní skončí přesně.
    return _key_pose(rest, pose, hands=hands_of(rest, pose))


# Délky (snímky při 60 fps) a okamžiky, na které se klipy natahují (programátor: docs/design/animace.md).
FALL_FRAMES = 36            # 0,6 s
FALL_IMPACT = 0.5           # dopad na zem: konec `tune_fall_time`, pak dobíhání
GETUP_FRAMES = 54           # 0,9 s
GETUP_RISE = 2 / 3          # konec přípravy na zemi, odsud zvednutí (`tune_get_up_time`)
STAGGER_FRAMES = 42         # 0,7 s

# Fáze shamble (P1a), kdy dopadá levá noha: začátek a konec zapotácení (pravidlo 49).
LEFT_STRIKE_SHAMBLE = 0.5


def fall_back_keys(rest: dict, idle0: Pose) -> list[Key]:
    lie = lie_back(rest)
    hit = _p(idle0, pelvis=(0.12, 0, 0), spine=(0.2, 0, 0), chest=(0.35, 0, 0.1), head=(0.45, 0, 0),
             upper_arm_r=(0.9, -0.5, 0), upper_arm_l=(0.6, 0.5, 0), forearm_r=(0.3, 0, 0), forearm_l=(0.2, 0, 0),
             thigh_r=(0.25, 0, 0), thigh_l=(0.2, 0, 0), shin_r=(-0.55, 0, 0), shin_l=(-0.45, 0, 0),
             foot_r=(0.3, 0, 0), foot_l=(0.25, 0, 0))
    hit.pelvis_loc = [idle0.pelvis_loc[0], -0.06, idle0.pelvis_loc[2] - 0.07]
    air = _set(idle0.copy(), pelvis=(0.85, 0.05, 0.04), spine=(0.08, 0, 0), chest=(0.1, 0, 0.1),
               head=(-0.35, 0, 0.2),
               upper_arm_r=(2.1, -0.7, 0), forearm_r=(0.4, 0, 0), upper_arm_l=(1.0, 0.9, 0), forearm_l=(0.6, 0, 0),
               thigh_r=(0.9, 0, -0.1), shin_r=(-0.7, 0, 0), thigh_l=(0.7, 0.1, 0.1), shin_l=(-1.0, 0, 0),
               foot_r=(0.2, 0, 0), foot_l=(0.1, 0, 0))
    air.pelvis_loc = [0.02, -0.06, -0.45]
    impact = _p(lie, pelvis=(0.12, 0, 0), head=(0.35, 0, -0.2), upper_arm_r=(0.2, 0, 0), upper_arm_l=(0.15, 0, 0),
                thigh_r=(0.5, 0, 0), thigh_l=(0.4, 0, 0), shin_r=(-0.25, 0, 0), shin_l=(0.0, 0, 0))
    impact = _ground(rest, impact, LIE_CLEAR - 0.015)
    bounce = _p(lie, pelvis=(-0.04, 0, 0), head=(-0.2, 0, 0.1), upper_arm_r=(0.25, 0, 0), upper_arm_l=(0.2, 0, 0),
                thigh_r=(0.25, 0, 0), thigh_l=(0.25, 0, 0), shin_r=(-0.1, 0, 0))
    bounce = _ground(rest, bounce, LIE_CLEAR + 0.025)
    return [Key(0.0, idle0), Key(0.12, hit, "snap"), Key(0.32, air, "in"), Key(FALL_IMPACT, impact, "in"),
            Key(0.64, bounce, "out"), Key(1.0, lie, "smooth")]


def fall_fwd_keys(rest: dict, idle0: Pose) -> list[Key]:
    """Rána zezadu: cuk hlavou dozadu, kolena se podlomí (chodidla stojí), pád na kolena,
    pak na břicho; levá dlaň plácne o zem, pravá ruka zůstane natažená nad hlavou."""
    lie = lie_belly(rest)
    stand = feet_of(rest, idle0)
    hit = _p(idle0, pelvis=(-0.05, 0, 0), spine=(0.1, 0, 0), chest=(0.2, 0, -0.1), head=(0.45, 0, 0),
             upper_arm_r=(-0.9, -0.4, 0), upper_arm_l=(-0.7, 0.4, 0), forearm_r=(-0.3, 0, 0), forearm_l=(-0.2, 0, 0))
    hit.pelvis_loc = [idle0.pelvis_loc[0], 0.06, idle0.pelvis_loc[2] - 0.10]
    hit = _key_pose(rest, hit, stand)
    # Na kolenou: kotníky za koleny na zemi, špičky dolů.
    knees_feet = {"r": (-0.30, ANKLE_Z + 0.03, -1.2), "l": (-0.36, ANKLE_Z + 0.03, -1.3)}
    knees = _set(idle0.copy(), pelvis=(-0.55, 0, 0.05), spine=(-0.2, 0, 0), chest=(-0.15, 0, 0.1),
                 head=(0.55, 0, 0.1),
                 upper_arm_r=(1.8, -0.3, 0), forearm_r=(0.3, 0, 0), upper_arm_l=(1.4, 0.35, 0), forearm_l=(0.5, 0, 0))
    knees.pelvis_loc = [0.0, 0.10, 0.50 - HIP_Z]
    knees = _key_pose(rest, knees, knees_feet)
    slap = {"l": _hand(-0.40, LIE_CHEST_Y + 0.12, ANKLE_Z, (-1, -0.3, 0.6), (-0.2, 1, 0))}
    impact = _p(lie, pelvis=(0.12, 0, 0), head=(0.3, 0, 0.3), upper_arm_r=(-0.35, 0, 0),
                thigh_r=(0.2, 0, 0), thigh_l=(0.0, 0, 0), shin_r=(-0.8, 0, 0), shin_l=(-0.5, 0, 0))
    impact = _ground(rest, impact, LIE_CLEAR - 0.015)
    impact = _key_pose(rest, impact, hands=slap)
    bounce = _p(lie, pelvis=(-0.04, 0, 0), head=(-0.1, 0, 0), shin_r=(-0.4, 0, 0), shin_l=(-0.2, 0, 0))
    bounce = _ground(rest, bounce, LIE_CLEAR + 0.02)
    bounce = _key_pose(rest, bounce, hands=slap)
    lie_hands = hands_of(rest, lie, ("l",))
    return [Key(0.0, idle0, feet=stand), Key(0.12, hit, "snap", feet=stand), Key(0.32, knees, "in", feet=knees_feet),
            Key(FALL_IMPACT, impact, "in", feet=feet_of(rest, impact)),
            Key(0.64, bounce, "out", hands=slap), Key(1.0, lie, "smooth", hands=lie_hands)]


def getup_back_keys(rest: dict, idle0: Pose) -> list[Key]:
    """Ze zad: cuknutí hlavou, dlaně na zem, kolena přitažená, odšoupnutí zadkem dozadu
    a sed opřený o dlaně (hlava pod 0,5 m), pak rychlé lámané zvednutí přes chodidla do idle."""
    lie = lie_back(rest)
    lie_hands = hands_of(rest, lie)
    twitch = _p(lie, head=(-0.45, 0, -0.35), chest=(-0.08, 0, 0), upper_arm_r=(0, 0.5, 0), forearm_r=(0, 0.4, 0),
                thigh_l=(0.2, 0, 0), shin_l=(-0.3, 0, 0))
    twitch, twitch_hands = _self_ik(rest, twitch)
    hy = lie.pelvis_loc[1]
    curl = _set(lie.copy(), pelvis=(math.pi / 2 - 0.05, 0.05, 0.03), spine=(-0.25, 0, 0), chest=(-0.2, 0, 0),
                head=(-0.3, 0, -0.2),
                thigh_r=(1.2, 0, -0.1), shin_r=(-1.9, 0, 0), foot_r=(0.4, 0, 0),
                thigh_l=(0.9, 0.3, 0.2), shin_l=(-1.4, 0, 0), foot_l=(0.2, 0, 0))
    curl = _ground(rest, curl, LIE_CLEAR)
    hip_y = fk(rest, curl)["pelvis"][0].y
    curl_hands = {"r": _hand(0.34, hip_y - 0.30, ANKLE_Z, (1, -0.4, 0.3), (0.3, 0.6, 0)),
                  "l": _hand(-0.34, hip_y - 0.26, ANKLE_Z, (-1, -0.4, 0.3), (-0.3, 0.6, 0))}
    curl = _key_pose(rest, curl, hands=curl_hands)
    # Konec přípravy: odšoupnutý dozadu, sedí opřený o dlaně, chodidla u zadku (hlava pod 0,5 m).
    scoot = 0.24
    prep = _set(lie.copy(), pelvis=(1.44, 0.0, 0.0), spine=(-0.15, 0, 0), chest=(-0.12, 0, 0.05),
                head=(-0.25, 0, 0.1), **LEGS_ZERO)
    prep.pelvis_loc = [0.0, hy - scoot, 0.0]
    prep = _ground(rest, prep, LIE_CLEAR - 0.01)
    hip_y = fk(rest, prep)["pelvis"][0].y
    foot_y = {"r": hip_y + 0.33, "l": hip_y + 0.42}
    prep_feet = {s: (foot_y[s], ANKLE_Z, 0.0) for s in ("r", "l")}
    prep_hands = {"r": _hand(0.30, hip_y - 0.28, ANKLE_Z, (0.3, -1, 0.2), (0.2, -1, 0)),
                  "l": _hand(-0.30, hip_y - 0.24, ANKLE_Z, (-0.3, -1, 0.2), (-0.2, -1, 0))}
    prep = _key_pose(rest, prep, prep_feet, prep_hands)
    # Zvednutí: cuk dopředu přes chodidla (pánev nad špičky), pak vymrštění do idle.
    lurch = _set(idle0.copy(), pelvis=(-0.35, 0, 0.05), spine=(-0.45, 0, 0), chest=(-0.4, 0, 0.1),
                 head=(0.55, 0, 0.15),
                 upper_arm_r=(1.1, -0.2, 0), forearm_r=(0.7, 0, 0), upper_arm_l=(0.7, 0.25, 0), forearm_l=(0.9, 0, 0))
    lurch.pelvis_loc = [0.0, (foot_y["r"] + foot_y["l"]) / 2 - 0.12, 0.42 - HIP_Z]
    lurch = _key_pose(rest, lurch, prep_feet)
    rise_feet = {"r": (0.06, ANKLE_Z + 0.03, 0.1), "l": (0.12, ANKLE_Z + 0.06, 0.2)}
    rise = _p(idle0, spine=(-0.15, 0, 0), chest=(-0.2, 0, 0.05), head=(0.25, 0, 0.1),
              upper_arm_r=(0.4, 0, 0), upper_arm_l=(0.3, 0, 0))
    rise.pelvis_loc = [0.0, 0.06, idle0.pelvis_loc[2] - 0.10]
    rise = _key_pose(rest, rise, rise_feet)
    return [Key(0.0, lie, hands=lie_hands), Key(0.10, twitch, "snap", hands=twitch_hands),
            Key(0.36, curl, "smooth", hands=curl_hands),
            Key(GETUP_RISE, prep, "smooth", feet=prep_feet, hands=prep_hands),
            Key(0.81, lurch, "smooth", feet=prep_feet), Key(0.92, rise, "out", feet=rise_feet, arc={"r": 0.05}),
            Key(1.0, idle0, "smooth", feet=feet_of(rest, idle0))]


def getup_belly_keys(rest: dict, idle0: Pose) -> list[Key]:
    """Z břicha: cuknutí, dlaně pod ramena, vzepření, pravé chodidlo pod tělo, levé koleno
    na zemi, hlava visí dolů (pod 0,5 m), pak rychlé zvednutí: odraz, levá přikročí, idle."""
    lie = lie_belly(rest)
    lie_hands = hands_of(rest, lie)
    # Cuk: hlava se otočí, levá dlaň se přisune pod rameno, pravá ruka se stáhne z hlavy.
    twitch = _p(lie, head=(0.3, 0, 0.5))
    twitch_hands = dict(lie_hands)
    wl, pl, dl = lie_hands["l"]
    twitch_hands["l"] = (wl + Vector((0.0, 0.18, 0.0)), pl, dl)
    wr, pr, dr = lie_hands["r"]
    twitch_hands["r"] = (wr + Vector((0.0, -0.15, 0.0)), pr, dr)
    twitch = _key_pose(rest, twitch, hands=twitch_hands)
    lie_feet = feet_of(rest, lie)
    push = _set(lie.copy(), pelvis=(-1.45, -0.05, 0), spine=(0.1, 0, 0), chest=(0.1, 0, 0), head=(0.0, 0, 0.3))
    push = _ground(rest, push, LIE_CLEAR + 0.08)
    sh = fk(rest, push)
    push_hands = {s: _hand(sh[f"upper_arm_{s}"][0].x * 1.25, sh[f"upper_arm_{s}"][0].y + 0.05, ANKLE_Z,
                           (sx, -1, 0.3), (0.2 * sx, 1, 0)) for s, sx in (("r", 1), ("l", -1))}
    push = _key_pose(rest, push, lie_feet, push_hands)
    # Konec přípravy: pravé chodidlo pod tělem, levé koleno na zemi, dlaně na zemi, hlava visí.
    prep = _set(lie.copy(), pelvis=(-1.25, 0.0, 0.05), spine=(-0.35, 0, 0), chest=(-0.45, 0, 0.1),
                head=(0.15, 0, 0.15), **LEGS_ZERO)
    prep.pelvis_loc = [0.0, -0.20, 0.50 - HIP_Z]
    hip_y = fk(rest, prep)["pelvis"][0].y
    prep_feet = {"r": (hip_y + 0.12, ANKLE_Z, 0.0), "l": (hip_y - 0.40, ANKLE_Z + 0.02, -1.25)}
    sh = fk(rest, prep)
    prep_hands = {s: _hand(sh[f"upper_arm_{s}"][0].x * 1.2, sh[f"upper_arm_{s}"][0].y + 0.02, ANKLE_Z,
                           (sx * 0.6, -1, 0.3), (0.2 * sx, 1, 0)) for s, sx in (("r", 1), ("l", -1))}
    prep = _key_pose(rest, prep, prep_feet, prep_hands)
    lurch_feet = {"r": prep_feet["r"], "l": (-0.12, ANKLE_Z + 0.14, 0.3)}
    lurch = _set(idle0.copy(), pelvis=(-0.45, 0, 0.05), spine=(-0.35, 0, 0), chest=(-0.3, 0, 0.1),
                 head=(0.6, 0, 0.1),
                 upper_arm_r=(0.9, -0.2, 0), forearm_r=(0.6, 0, 0), upper_arm_l=(0.3, 0.3, 0), forearm_l=(0.8, 0, 0))
    lurch.pelvis_loc = [0.0, hip_y + 0.06, 0.62 - HIP_Z]
    lurch = _key_pose(rest, lurch, lurch_feet)
    rise_feet = {"r": (0.0, ANKLE_Z, 0.0), "l": (0.04, ANKLE_Z + 0.03, 0.1)}
    rise = _p(idle0, spine=(-0.12, 0, 0), chest=(-0.15, 0, 0.05), head=(0.2, 0, 0.1),
              upper_arm_r=(0.3, 0, 0), upper_arm_l=(0.25, 0, 0))
    rise.pelvis_loc = [0.0, 0.02, idle0.pelvis_loc[2] - 0.08]
    rise = _key_pose(rest, rise, rise_feet)
    return [Key(0.0, lie, hands=lie_hands), Key(0.10, twitch, "snap", hands=twitch_hands),
            Key(0.38, push, "smooth", feet=lie_feet, hands=push_hands),
            Key(GETUP_RISE, prep, "smooth", feet=prep_feet, hands=prep_hands, arc={"r": 0.10}),
            Key(0.81, lurch, "smooth", feet=lurch_feet, arc={"l": 0.06}),
            Key(0.92, rise, "out", feet=rise_feet), Key(1.0, idle0, "smooth", feet=feet_of(rest, idle0))]


def _stagger_keys(rest: dict, contact: Pose, back: bool) -> list[Key]:
    """Zapotácení. Začne i skončí pózou shamble v dopadu levé nohy (pravidlo 49). Kotníky
    jsou v osách modelu: odhoz (hra posune zombii o 0,3–0,8 m) se schová do kroků."""
    f0 = feet_of(rest, contact)
    ly, ry = f0["l"][0], f0["r"][0]
    d = 1.0 if back else -1.0          # +: tělo hozené dozadu (rána zepředu)
    whip = dict(spine=(0.25 * d, 0, 0), chest=(0.35 * d, 0, 0.12), head=(0.5 * d, 0, -0.15))
    if back:
        arms = dict(upper_arm_r=(0.8, -0.55, 0), upper_arm_l=(1.1, 0.5, 0), forearm_r=(0.4, 0, 0),
                    forearm_l=(-0.2, 0, 0))
    else:
        arms = dict(upper_arm_r=(-0.9, -0.5, 0), upper_arm_l=(-0.5, 0.6, 0), forearm_r=(0.2, 0, 0),
                    forearm_l=(0.5, 0, 0))
    hit = _p(contact, pelvis=(0.1 * d, 0, 0.08), **whip, **arms)
    hit.pelvis_loc = [contact.pelvis_loc[0] + 0.02, contact.pelvis_loc[1], contact.pelvis_loc[2] - 0.05]
    k = []
    k.append(Key(0.0, contact))
    if back:
        # Levá (právě dopadla, nezatížená) ucukne dozadu, pravá stojí a v modelu ujede o odhoz.
        hit_feet = {"r": (ry + 0.22, ANKLE_Z, 0.0), "l": (ly - 0.25, ANKLE_Z + 0.10, 0.25)}
        step1_feet = {"r": (ry + 0.24, ANKLE_Z, 0.0), "l": (-0.32, ANKLE_Z, 0.0)}
        step1 = _p(contact, pelvis=(0.05, 0.05, 0.1), spine=(0.12, 0, 0.1), chest=(0.15, 0.05, 0.1),
                   head=(0.25, 0.1, 0.1), upper_arm_r=(1.2, -0.8, 0), upper_arm_l=(0.2, 0.9, 0),
                   forearm_r=(0.6, 0, 0), forearm_l=(0.4, 0, 0))
        step1.pelvis_loc = [0.03, -0.08, contact.pelvis_loc[2] - 0.07]
        step2_feet = {"r": (-0.22, ANKLE_Z, 0.0), "l": (-0.30, ANKLE_Z, 0.0)}
        step2 = _p(contact, pelvis=(-0.08, -0.06, -0.1), spine=(-0.15, 0, -0.1), chest=(-0.2, -0.08, -0.12),
                   head=(-0.1, -0.1, 0.2), upper_arm_r=(0.1, -0.5, 0), upper_arm_l=(0.9, 0.7, 0),
                   forearm_r=(0.2, 0, 0), forearm_l=(0.5, 0, 0))
        step2.pelvis_loc = [-0.02, -0.18, contact.pelvis_loc[2] - 0.09]
        settle_feet = {"r": (ry, ANKLE_Z, 0.0), "l": (ly, ANKLE_Z + 0.08, 0.15)}
        arcs = ({"l": 0.10}, {"l": 0.06}, {"r": 0.12})
    else:
        # Levá stojí a v modelu ujede vzad, pravá zakopne dlouhým krokem dopředu.
        hit_feet = {"l": (ly - 0.22, ANKLE_Z, 0.0), "r": (ry + 0.15, ANKLE_Z + 0.12, 0.2)}
        step1_feet = {"l": (ly - 0.26, ANKLE_Z, -0.2), "r": (0.42, ANKLE_Z, 0.0)}
        step1 = _p(contact, pelvis=(-0.12, -0.05, -0.08), spine=(-0.15, 0, -0.1), chest=(-0.25, -0.06, -0.1),
                   head=(0.15, 0.1, -0.2), upper_arm_r=(1.2, -0.6, 0), upper_arm_l=(-0.4, 0.8, 0),
                   forearm_r=(0.3, 0, 0), forearm_l=(0.7, 0, 0))
        step1.pelvis_loc = [0.02, 0.14, contact.pelvis_loc[2] - 0.12]
        step2_feet = {"l": (0.30, ANKLE_Z, 0.0), "r": (0.20, ANKLE_Z, 0.0)}
        step2 = _p(contact, pelvis=(0.06, 0.05, 0.08), spine=(0.1, 0, 0.1), chest=(0.15, 0.06, 0.1),
                   head=(0.1, -0.1, 0.15), upper_arm_r=(0.3, -0.7, 0), upper_arm_l=(0.8, 0.6, 0),
                   forearm_r=(0.6, 0, 0), forearm_l=(0.2, 0, 0))
        step2.pelvis_loc = [-0.03, 0.18, contact.pelvis_loc[2] - 0.07]
        settle_feet = {"r": (ry, ANKLE_Z, 0.0), "l": (ly, ANKLE_Z + 0.08, 0.15)}
        arcs = ({"r": 0.12}, {"r": 0.08}, {"l": 0.10})
    hit = _key_pose(rest, hit, hit_feet)
    step1 = _key_pose(rest, step1, step1_feet)
    step2 = _key_pose(rest, step2, step2_feet)
    settle = _p(contact, spine=(-0.05 * d, 0, 0), chest=(-0.05 * d, 0, 0), head=(-0.08 * d, 0, 0))
    settle.pelvis_loc = [contact.pelvis_loc[0], contact.pelvis_loc[1], contact.pelvis_loc[2] + 0.02]
    settle = _key_pose(rest, settle, settle_feet)
    k += [Key(0.12, hit, "snap", feet=hit_feet, arc=arcs[0]),
          Key(0.36, step1, "out", feet=step1_feet, arc=arcs[1]),
          Key(0.62, step2, "smooth", feet=step2_feet, arc=arcs[2]),
          Key(0.88, settle, "smooth", feet=settle_feet, arc={"l": 0.05}),
          Key(1.0, contact, "smooth")]
    return k


def _check_oneshots(arm, rest: dict, fns: dict) -> list[str]:
    """Kontrola pravidel 13 a 14 (a průniku kloubů pod zem) z dopředné kinematiky."""
    notes = []
    for name in ("fall_back", "fall_fwd"):
        chest = _mid(fk(rest, fns[name](1.0))["chest"])
        dist = math.hypot(chest.x, chest.y)
        notes.append(f"{name} hrudník {dist:.2f} m")
        if dist > 0.4:
            raise ValueError(f"{name}: hrudník ležícího těla {dist:.2f} m od počátku (pravidlo 13: max 0,4)")
    for name in ("getup_back", "getup_belly"):
        top = max(_mid(fk(rest, fns[name](f / GETUP_FRAMES))["head"]).z
                  for f in range(round(GETUP_RISE * GETUP_FRAMES) + 1))
        notes.append(f"{name} hlava v přípravě max {top:.2f} m")
        if top >= 0.5:
            raise ValueError(f"{name}: hlava v přípravě {top:.2f} m (pravidlo 14: pod 0,5)")
    low = []
    for name, fn in fns.items():
        frames = round(arm[f"zdz_len_{name}"] * FPS)
        z = min(min(seg[0].z, seg[1].z) for f in range(frames + 1) for seg in fk(rest, fn(f / frames)).values())
        low.append(f"{name} {z:+.2f}")
    notes.append("nejnižší kloub " + ", ".join(low))
    # Pojistka podlahy (`_floor`): o kolik nejvíc zvedla pánev; velké číslo = špatné klíče.
    lifts = [f"{name} {max(fn.lifts, default=0.0):.2f}" for name, fn in fns.items()]
    notes.append("pojistka podlahy max " + ", ".join(lifts))
    return notes


def add_zombie_oneshots(arm, idle0: Pose, contact: Pose) -> None:
    """Nesmyčkové klipy zombie (docs/design/animace.md, P1a):

    fall_back / fall_fwd    pád na záda / břicho, 0,6 s; dopad v polovině (FALL_IMPACT), pak dobíhání
    getup_back / getup_belly vstávání 0,9 s; do 2/3 (GETUP_RISE) příprava na zemi, pak zvednutí
    stagger_back / stagger_fwd zapotácení 0,7 s po ráně zepředu / zezadu

    Styčné pózy (pravidlo 49): konec fall_back = začátek getup_back (leží na zádech), konec
    fall_fwd = začátek getup_belly (na břiše), konec getup_* = `idle` snímek 0, začátek a konec
    stagger_* = `contact` (pohyb v dopadu levé nohy)."""
    rest = rest_joints(arm)
    fns = {
        "fall_back": keyed(rest, fall_back_keys(rest, idle0)),
        "fall_fwd": keyed(rest, fall_fwd_keys(rest, idle0)),
        "getup_back": keyed(rest, getup_back_keys(rest, idle0)),
        "getup_belly": keyed(rest, getup_belly_keys(rest, idle0)),
        "stagger_back": keyed(rest, _stagger_keys(rest, contact, back=True)),
        "stagger_fwd": keyed(rest, _stagger_keys(rest, contact, back=False)),
    }
    frames = {"fall_back": FALL_FRAMES, "fall_fwd": FALL_FRAMES, "getup_back": GETUP_FRAMES,
              "getup_belly": GETUP_FRAMES, "stagger_back": STAGGER_FRAMES, "stagger_fwd": STAGGER_FRAMES}
    for name, fn in fns.items():
        add_oneshot(arm, name, frames[name], fn)
    print("[zdz] animace: " + "; ".join(_check_oneshots(arm, rest, fns)))


def clip_info(arm) -> list[tuple[str, float]]:
    return [(c, float(arm[f"zdz_len_{c}"])) for c in arm["zdz_clips"]]
