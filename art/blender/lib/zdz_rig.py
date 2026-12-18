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


def clip_info(arm) -> list[tuple[str, float]]:
    return [(c, float(arm[f"zdz_len_{c}"])) for c in arm["zdz_clips"]]
