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
import random
import zlib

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
    # Konvence fáze kroku (pravidlo 47): v dvojkroku dopadá levá v 0, pravá v 0,5.
    arm["zdz_step_phase"] = {"left": LEFT_STRIKE, "right": RIGHT_STRIKE}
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
        if hasattr(self, "ik_feet"):
            out.ik_feet = self.ik_feet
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
#
# Fáze kroku (pravidlo 47, docs/design/animace.md): v každém pohybovém klipu dopadá LEVÁ noha
# ve fázi 0 dvojkroku a PRAVÁ v polovině (0,5). Dlouhý klip má `cycles` dvojkroků, takže levá
# dopadá v u = i / cycles a pravá v u = (i + 0,5) / cycles (u = poměrný čas klipu 0..1).
# Počet dvojkroků je u kostry v `zdz_cycles_<klip>` a jde do glb (extras armatury).

LEFT_STRIKE = 0.0
RIGHT_STRIKE = 0.5


class GaitSpec:
    """Parametry smyčky chůze/běhu.

    speed   referenční rychlost (m/s), podle ní se z periody dopočte rozsah kroku
    period  přibližná doba dvojkroku (levá + pravá noha) v s; přesně se zaokrouhlí na snímky
    duty    podíl dvojkroku, kdy je noha na zemi (chůze ~0,55-0,7, sprint ~0,35)
    duty_r  jiná opora pravé nohy (kulhání: na bolavé noze stojí kratší dobu). Rozsah kroku se
            dopočte pro každou nohu zvlášť, takže ani kulhající noha po zemi neklouže.

    Kulhání (`duty_r`, `hip_hike`, `limp_dip`, `limp_lurch`, `swing_out_r`) patří noze
    `limp_side` (výchozí "r", pravá) a jiný zdvih `lift_l` té druhé, zdravé. Jména parametrů
    zůstávají podle výchozí strany; s `limp_side="l"` jde totéž zrcadlově na levou. Fáze kroku
    se nemění (levá dopadá v 0, pravidlo 47), paže zůstávají (`arm_*_l` je vždy levá).
    """

    def __init__(self, speed, period, duty, **kw):
        self.speed, self.period, self.duty = speed, period, duty
        self.duty_r = kw.pop("duty_r", None)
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
        self.hip_hike = kw.pop("hip_hike", 0.0)    # zvednutí pravého boku v přenosu (tuhá noha), rad
        self.limp_dip = kw.pop("limp_dip", 0.0)    # propad pánve na pravé (bolavé) noze, m
        # Vyrovnání páteře proti `hip_hike` (1 = trup zůstane svisle, 0 = nakloní se s boky).
        self.hike_counter = kw.pop("hike_counter", 0.7)
        # Kulhání shora: v opoře na pravé noze se trup a hlava nakloní nad ni (rad).
        self.limp_lurch = kw.pop("limp_lurch", 0.0)
        # Tuhá pravá noha: v přenosu švihne obloukem do strany (rad od svislice uprostřed přenosu).
        self.swing_out_r = kw.pop("swing_out_r", 0.0)
        # Silnější oblouk tuhé nohy (varianty, které kulhají víc než schválené): přídavek s ostřejším
        # průběhem (sin³), ať se noha do strany vychýlí hlavně ve vzduchu a u země po ní neklouže.
        self.swing_out_extra = kw.pop("swing_out_extra", 0.0)
        # Kulhající noha ("r" / "l"), viz docstring.
        self.limp_side = kw.pop("limp_side", "r")
        if self.limp_side not in ("r", "l"):
            raise ValueError(f"limp_side musí být 'r' nebo 'l', ne {self.limp_side!r}")
        self.rest = kw.pop("rest", None)           # klidové klouby kostry (Tripo proporce), jinak `joints()`
        if kw:
            raise TypeError(f"Neznámé parametry GaitSpec: {sorted(kw)}")
        self.frames = clip_frames(period)
        self.cycle = self.frames / FPS
        # Za dobu opory (duty·cyklus) se chodidlo posune vůči pánvi o v·duty·cyklus,
        # tedy ±amp. Přesně to znamená, že nohy po zemi neklouzou.
        self.amp = speed * duty * self.cycle / 2

    def duty_of(self, side: str) -> float:
        return self.duty_r if (side == self.limp_side and self.duty_r is not None) else self.duty

    def amp_of(self, side: str) -> float:
        return self.speed * self.duty_of(side) * self.cycle / 2

    def lift_of(self, side: str) -> float:
        return self.lift_l if (side != self.limp_side and self.lift_l is not None) else self.lift

    def limp_sign(self) -> int:
        """+1 = kulhá pravá (+X), -1 = levá: znaménko bočních pohybů kulhání."""
        return 1 if self.limp_side == "r" else -1


SIDE_OFFSET = (("l", LEFT_STRIKE), ("r", RIGHT_STRIKE))

# Zpoždění paží a hlavy za nohama a pánví (snímky), překrývání pohybu (pravidlo 53, game-anim.md).
OVERLAP_FRAMES = 3


def default_rest() -> dict[str, tuple[Vector, Vector]]:
    """Klidové klouby sdílené kostry (`joints()`) jako vektory, pro IK bez Blender kostry."""
    return {n: (Vector(h), Vector(t)) for n, (h, t) in joints().items()}


def pass_phases(spec: GaitSpec) -> dict[str, float]:
    """Průchozí pózy dvojkroku (pravidlo 52): fáze, kdy druhá noha míjí opěrnou pod tělem.
    "left" = opora na levé (pravá uprostřed přenosu), "right" = opora na pravé. Nominálně 25 %
    a 75 %, s kulháním (`duty_r`) se posunou."""
    return {"left": spec.duty_of("r") / 2, "right": 0.5 + spec.duty_of("l") / 2}


def pass_phase_left(spec: GaitSpec) -> float:
    """Průchozí póza nad levou nohou zaokrouhlená na snímek klipu (šev zapotácení a výpadu)."""
    return round(pass_phases(spec)["left"] * spec.frames) / spec.frames


def _leg_track(spec: GaitSpec, phase: float, side_lift: float, side: str = "l", warp: float = 0.0):
    """(x chodidla před kyčlí, zdvih, v opoře?, fáze opory 0..1) pro fázi nohy 0..1 (0 = dopad).
    `warp` (−0,6..0,6) mění jen časování přenosu: kladný = noha vyrazí rychle a dobrzdí,
    záporný = váhavý odraz a rychlý doskok. Polohy na zemi ani začátek a konec přenosu ne."""
    duty, amp = spec.duty_of(side), spec.amp_of(side)
    if phase < duty:
        s = phase / duty
        return amp * (1 - 2 * s), 0.0, True, s
    s = (phase - duty) / (1 - duty)
    # Hladké přečasování: krajní rychlost zůstane (derivace v 0 a 1 je 1), takže noha odlepí
    # i dosedne rychlostí opory.
    s += 2.5 * warp * s * s * (1 - s) * (1 - s)
    # Přenos jako Hermitova křivka: v odrazu i dopadu má chodidlo vůči tělu rychlost opory
    # (ve světě stojí), takže po dopadu neklouže. Kousek za tělo dojede po odrazu, kousek
    # před dopad se vrátí (stažení nohy před došlapem).
    m = -2 * amp / duty * (1 - duty)
    s2, s3 = s * s, s * s * s
    x = (-amp * (2 * s3 - 3 * s2 + 1) + m * (s3 - 2 * s2 + s) + amp * (-2 * s3 + 3 * s2) + m * (s3 - s2))
    return x, side_lift * math.sin(math.pi * s), False, 0.0


def _hips(spec: GaitSpec, cycles: int = 1, bob_mult=None, sway_mult=None) -> list[float]:
    """Výška kyčlí (m nad zemí) pro každý snímek smyčky o `cycles` dvojkrocích: žádaná výška
    (houpání, propad na bolavé noze), snížená tam, kde by opěrná noha nedosáhla (i šikmo do
    strany, když se pánev přelije nad chodidlo); nakonec zjemněná klouzavým průměrem
    (cyklicky, takže smyčka nemá šev)."""
    rest = spec.rest or default_rest()
    n = spec.frames * cycles
    heights, limits = [], []
    for f in range(n):
        big_u = f / spec.frames
        bob = spec.bob * (bob_mult(big_u) if bob_mult else 1.0)
        wanted = HIP_Z - spec.drop + bob * math.cos(4 * math.pi * (big_u - spec.duty / 2))
        pelvis_x = -spec.sway * (sway_mult(big_u) if sway_mult else 1.0) * math.sin(2 * math.pi * big_u)
        reach = 9.0
        for side, offset in SIDE_OFFSET:
            phase = (big_u + offset) % 1.0
            x, _lift, stance, s = _leg_track(spec, phase, 0.0, side)
            if stance:
                hip0, ankle0 = rest[f"thigh_{side}"][0], rest[f"shin_{side}"][1]
                dx = ankle0.x - hip0.x - pelvis_x
                dy = ankle0.y + x - hip0.y
                leg = (rest[f"thigh_{side}"][1] - hip0).length + (ankle0 - rest[f"shin_{side}"][0]).length
                limit = ankle0.z + math.sqrt(max((min(leg, LEG) * 0.995) ** 2 - dy * dy - dx * dx, 1e-3)) \
                    + spec.reach_slack
                reach = min(reach, limit)
                wanted = min(wanted, limit)
                if side == spec.limp_side and spec.limp_dip:
                    wanted -= spec.limp_dip * math.sin(math.pi * s)
        heights.append(wanted)
        limits.append(reach)
    k = max(1, round(spec.frames / 14))
    # Průměr zvedá pánev v dopadu (tam je dosah nejmenší) a noha by visela nad zemí, proto
    # se výsledek znovu omezí dosahem opěrné nohy.
    return [min(limits[f], sum(heights[(f + i) % n] for i in range(-k, k + 1)) / (2 * k + 1))
            for f in range(n)]


def gait_hip_heights(spec: GaitSpec) -> list[float]:
    """Výšky kyčlí jednoho dvojkroku (klipy hráče)."""
    return _hips(spec)


# Část švihu, za kterou chodidlo z odvalu přes špičku dojde do přenosu (špička nahoru).
FOOT_UNROLL = 0.35


def _gait_core(big_u: float, spec: GaitSpec, hip_z: float, m: dict | None = None) -> Pose:
    """Póza chůze v čase `big_u` (počet dvojkroků od začátku, levá dopadá v celých číslech).
    `m` = odchylky dlouhého cyklu (viz `gait_variation`), bez nich základní krok."""
    m = m or {}
    get = m.get
    rest = spec.rest or default_rest()
    pose = Pose()
    w = 2 * math.pi * big_u
    # Pánev jde nad opěrnou nohu: po dopadu levé doleva (-X).
    pose.pelvis_loc = [-spec.sway * get("sway", 1.0) * math.sin(w), 0.0, hip_z - HIP_Z]

    # Paže a hlava jdou za tělem o pár snímků (překrývání pohybu, game-anim.md kap. 4).
    lag = OVERLAP_FRAMES / spec.frames

    feet, xn, xn_lag = {}, {}, {}
    hike = lurch = 0.0
    limp_sx = spec.limp_sign()
    for side, offset in SIDE_OFFSET:
        duty = spec.duty_of(side)
        phase = (big_u + offset) % 1.0
        drag = get(f"drag_{side}", 0.0)
        lift_h = spec.lift_of(side) * get(f"lift_{side}", 1.0) * (1 - 0.7 * drag)
        x, lift, stance, s = _leg_track(spec, phase, lift_h, side, get(f"warp_{side}", 0.0))
        amp = spec.amp_of(side)
        xn[side] = x / amp if amp else 0.0
        # Pro paže stačí základní časování (bez `warp`), jinak by zpoždění na hranici dvojkroků skočilo.
        lagged = _leg_track(spec, (big_u - lag + offset) % 1.0, 0.0, side)[0]
        xn_lag[side] = lagged / amp if amp else 0.0
        # Chodidlo: v opoře naplocho, na konci opory se odvalí přes špičku, v přenosu špičkou
        # nahoru; táhnutá noha (`drag`) jde špičkou skoro po zemi.
        a0 = rest[f"shin_{side}"][1]
        ax = a0.x
        if stance:
            foot_world = -0.45 * _smoothstep((s - 0.7) / 0.3)
            if side == spec.limp_side:
                lurch = limp_sx * spec.limp_lurch * math.sin(math.pi * s)
        else:
            sw = (phase - duty) / (1 - duty)
            # Odval přes špičku (-0,45 na konci opory) doznívá do švihu, ať chodidlo necukne.
            foot_world = (-0.45 * (1 - _smoothstep(sw / FOOT_UNROLL))
                          + 0.15 * (1 - drag) * math.sin(math.pi * sw))
            if side == spec.limp_side:
                hike = limp_sx * spec.hip_hike * math.sin(math.pi * sw)
                # Tuhá noha švihne obloukem ven (kotník do strany, koleno skoro rovné).
                ax += limp_sx * LEG * math.sin(spec.swing_out_r * math.sin(math.pi * sw))
                if spec.swing_out_extra:
                    ax += limp_sx * LEG * math.sin(spec.swing_out_extra * math.sin(math.pi * sw) ** 3)
        soft = 0.0 if stance else _smoothstep(sw / 0.25) * _smoothstep((1 - sw) / 0.25)
        feet[side] = (Vector((ax, a0.y + x, a0.z + lift)), foot_world, soft)

    if hike:
        # Tuhá (kulhající) noha: bok se v přenosu zvedne (pánev se nakloní) a trup se srovná zpátky
        # (`hike_counter`), ať se kymácí hlavně boky.
        pose.add("pelvis", ry=-hike)
        pose.add("spine", ry=spec.hike_counter * hike)
    if lurch:
        # Kulhání: v opoře na bolavé noze se trup a hlava přelijí nad ni (shora čitelné).
        pose.add("spine", ry=0.6 * lurch)
        pose.add("chest", ry=0.4 * lurch)

    twist = -spec.twist * get("twist", 1.0) * (xn["r"] - xn["l"]) / 2
    twist_lag = -spec.twist * get("twist", 1.0) * (xn_lag["r"] - xn_lag["l"]) / 2
    pose.add("chest", rz=twist)
    pose.add("pelvis", rz=-twist * 0.6)
    pose.add("head", rz=-twist_lag * 0.4)
    _upper_body(pose, spec.lean + get("lean", 0.0), spec.head_down)
    for side, sx in (("r", 1), ("l", -1)):
        swing = spec.arm_swing_l if (side == "l" and spec.arm_swing_l is not None) else spec.arm_swing
        swing *= get(f"arm_{side}", 1.0)
        forward = -xn_lag[side]      # paže jde opačně než noha téže strany, o kus později
        fwd = spec.arm_fwd_l if (side == "l" and spec.arm_fwd_l is not None) else spec.arm_fwd
        # `arm_out` = paže ven od těla: visící ven do strany (ry), předpažená stočená ven (rz).
        out = get(f"arm_out_{side}", 0.0)
        pose.add(f"upper_arm_{side}", rx=fwd + swing * forward + get(f"arm_add_{side}", 0.0),
                 ry=sx * (spec.arm_in - out), rz=-sx * 0.6 * out)
        pose.add(f"forearm_{side}", rx=spec.elbow + spec.elbow_swing * (1 + forward) / 2
                 + get(f"elbow_add_{side}", 0.0))
    if spec.head_roll:
        pose.add("head", ry=-spec.head_roll * get("head_roll", 1.0) * math.sin(w - 2 * math.pi * lag))
    for bone in ("spine", "chest", "head"):
        if bone in m:
            pose.add(bone, *m[bone])
    # Nohy až nakonec přes IK na cíle v osách modelu: rotace a houpání pánve s chodidlem
    # na zemi nehnou (dřív hnuly a noha v opoře klouzala).
    for side, (ankle, pitch, soft) in feet.items():
        solve_leg(rest, pose, side, ankle, pitch, soft=soft)
    return pose


def gait_pose(u: float, spec: GaitSpec, hips: list[float] | None = None) -> Pose:
    """Póza jednoho dvojkroku ve fázi u ∈ [0, 1) (klipy hráče). Levá dopadá v 0, pravá v 0,5."""
    hips = hips if hips is not None else gait_hip_heights(spec)
    return _gait_core(u, spec, hips[int(round(u * spec.frames)) % spec.frames])


def _upper_body(pose: Pose, lean: float, head_down: float) -> None:
    pose.add("spine", rx=-0.45 * lean)
    pose.add("chest", rx=-0.55 * lean)
    pose.add("head", rx=0.55 * lean - head_down)


# --- dlouhé cykly bez opakování (pravidla 39 a 40) ---------------------------------------------

def _rng(name: str) -> random.Random:
    """Deterministický generátor z jména klipu (stejný build = stejné klipy, co-op vidí totéž)."""
    return random.Random(zlib.crc32(name.encode("utf-8")))


def _cos_knots(values: list[float], x: float) -> float:
    """Periodická kosinová interpolace hodnot v celých číslech (hodnota 0 je i v x = len)."""
    n = len(values)
    i = int(math.floor(x)) % n
    t = x - math.floor(x)
    w = (1 - math.cos(math.pi * t)) / 2
    return values[i] * (1 - w) + values[(i + 1) % n] * w


def _bump(t: float, attack: float = 0.18) -> float:
    """Událost: rychlý náběh (cuknutí), pomalé doznění, 0 mimo [0, 1]."""
    if t <= 0.0 or t >= 1.0:
        return 0.0
    if t < attack:
        return 1 - (1 - t / attack) ** 3
    return 1 - _smoothstep((t - attack) / (1 - attack))


class Style:
    """Povaha pohybu typu zombie (pravidlo 38) pro dlouhé cykly: jak moc se dvojkroky liší
    (`amount`), jak často noha táhne po zemi (`drag` = pravděpodobnost na přenos, `drag_side`
    = která), jak moc se ve stoje rozhlíží (`idle_look`) a kolik pomalých změn postoje (podlomení
    kolen, pokrčení ramen) má postávání (`idle_events`). Ostré prvky (cuknutí hlavy, máchnutí
    rukou) v klipech nejsou, jsou to herní události (pravidla 44 a 53). `seed` = přídavek k jménu
    klipu pro náhodné odchylky: varianta postavy má jiné dvojkroky než ostatní ("" = podle jména)."""

    def __init__(self, amount=1.0, drag=0.25, drag_side="l", idle_look=0.22, idle_events=3, seed=""):
        self.amount, self.drag, self.drag_side = amount, drag, drag_side
        self.idle_look, self.idle_events = idle_look, idle_events
        self.seed = seed


def _flat_first(x: float) -> float:
    """Přemapování uzlů dlouhého cyklu: první polovina dvojkroku 0 má přesně hodnotu uzlu 0
    (základní krok, v ní leží dopad i průchozí póza nad levou nohou), k uzlu 1 se přejde ve
    druhé polovině. Dál beze změny (x ∈ [0, počet dvojkroků))."""
    return max(0.0, 2 * x - 1) if x < 1.0 else x


# Trvalý rozdíl varianty `*_b` ve vodorovné rovině (rad, pravidlo 58): hrudník a hlava natočené
# kolem svislé osy (+ = doleva), levá paže víc vpředu a odtažená do strany.
ALT_CHEST_YAW = 0.20
ALT_HEAD_YAW = 0.30
ALT_ARM_FWD_L = 0.30
ALT_ARM_OUT_L = 0.60


def gait_variation(name: str, cycles: int, style: Style):
    """Odchylky dlouhého cyklu `name` o `cycles` dvojkrocích → (m(U), násobek houpání(U),
    násobek kolébání do stran(U)).

    Každý dvojkrok má jiný švih paží, natočení trupu, předklon a náklon hlavy (plynule
    navazují), každý přenos nohy jiný zdvih a časování a některý táhne nohu po zemi. Žádné
    ostré prvky: cuknutí hlavy a máchnutí rukou jsou herní události (pravidla 44 a 53).
    Délka kroku a doba opory se NEMĚNÍ (nohy neklouzou a rychlost klipu je stejná). První
    polovina dvojkroku 0 je základní krok, takže všechny varianty klipu mají v dopadu levé
    (u = 0) i v průchozí póze nad levou nohou stejnou pózu (pravidla 40, 49 a 52).

    Varianta `*_b` má mimo dvojkrok 0 jiný základ, aby byla shora z nejvzdálenějšího zoomu
    poznat (pravidlo 58, recenze kola 2): trvale natočený hrudník a hlava kolem svislé osy,
    levá paže vpředu a odtažená do strany (vyčnívá z obrysu trupu), víc rotace trupu v kroku,
    kolébání hlavy a předklonu. Posuny varianty b jsou konstanty bez losování, takže varianta a
    má tytéž náhodné odchylky jako dřív; povaha typu (kulhání, táhnutí nohy) zůstává."""
    r = _rng(name + style.seed)
    a = style.amount
    alt = name.endswith("_b")

    def knots(lo, hi, base=0.0, shift=0.0):
        return [base] + [base + shift + a * r.uniform(lo, hi) for _ in range(cycles - 1)]

    k = {
        "arm_r": knots(-0.4, 0.5, 1.0), "arm_l": knots(-0.4, 0.5, 1.0),
        "twist": knots(-0.35, 0.35, 1.0, 0.8 if alt else 0.0),
        "sway": knots(-0.3, 0.45, 1.0), "bob": knots(-0.4, 0.6, 1.0),
        "head_roll": knots(-0.3, 0.5, 1.0, 0.6 if alt else 0.0),
        "lean": knots(-0.05, 0.07, 0.0, 0.04 if alt else 0.0),
        "arm_add_l": knots(-0.05, 0.05, 0.0, ALT_ARM_FWD_L if alt else 0.0),
        "arm_add_r": knots(-0.05, 0.05, 0.0, -0.08 if alt else 0.0),
        "chest": [knots(-0.03, 0.03), knots(-0.06, 0.06), knots(-0.05, 0.05, 0.0, ALT_CHEST_YAW if alt else 0.0)],
        "head": [knots(-0.08, 0.06), knots(-0.06, 0.06), knots(-0.10, 0.10, 0.0, ALT_HEAD_YAW if alt else 0.0)],
        # Bez losování (nesmí posunout náhodnou řadu varianty a).
        "arm_out_l": [0.0] + [ALT_ARM_OUT_L if alt else 0.0] * (cycles - 1),
    }
    swings = {}
    for side in ("l", "r"):
        lifts = [1.0] + [1 + a * r.uniform(-0.4, 0.35) for _ in range(cycles - 1)]
        warps = [0.0] + [max(-0.6, min(0.6, a * r.uniform(-0.45, 0.45))) for _ in range(cycles - 1)]
        p_drag = style.drag if side == style.drag_side else style.drag * 0.3
        drags = [0.0] + [(r.uniform(0.6, 1.0) if r.random() < p_drag else 0.0) for _ in range(cycles - 1)]
        swings[side] = (lifts, warps, drags)
    scalar = ("arm_r", "arm_l", "twist", "sway", "lean", "head_roll", "arm_add_l", "arm_add_r", "arm_out_l")

    def at(big_u: float) -> float:
        return _flat_first(big_u % cycles)

    def m(big_u: float) -> dict:
        x = at(big_u)
        out = {key: _cos_knots(k[key], x) for key in scalar}
        out["chest"] = [_cos_knots(v, x) for v in k["chest"]]
        out["head"] = [_cos_knots(v, x) for v in k["head"]]
        for side, offset in SIDE_OFFSET:
            idx = int(math.floor(big_u + offset)) % cycles
            lifts, warps, drags = swings[side]
            out[f"lift_{side}"], out[f"warp_{side}"], out[f"drag_{side}"] = lifts[idx], warps[idx], drags[idx]
        return out

    return m, (lambda big_u: _cos_knots(k["bob"], at(big_u))), (lambda big_u: _cos_knots(k["sway"], at(big_u)))


def gait_meta(arm, name: str, spec: GaitSpec) -> None:
    """Metadata pohybového klipu pro hru (extras kostry, pravidla 47 a 52):
    `zdz_pass_phase_<klip>` = fáze dvojkroku průchozí pózy nad levou nohou (šev zapotácení
    a výpadu; nominálně 0,25, s delší oporou později; na celý snímek) a `zdz_speed_<klip>` = referenční rychlost
    (m/s), na kterou je krok klipu stavěný (nohy neklouzou)."""
    arm[f"zdz_pass_phase_{name}"] = pass_phase_left(spec)
    arm[f"zdz_speed_{name}"] = spec.speed


def add_long_gait(arm, name: str, spec: GaitSpec, cycles: int, style: Style) -> None:
    """Smyčka `name` z `cycles` různých dvojkroků (pravidlo 39), bez švu."""
    m, bob, sway = gait_variation(name, cycles, style)
    hips = _hips(spec, cycles, bob, sway)
    n = spec.frames * cycles
    add_clip(arm, name, n, lambda u: _gait_core(u * cycles, spec, hips[int(round(u * n)) % n], m(u * cycles)))
    arm[f"zdz_cycles_{name}"] = cycles
    gait_meta(arm, name, spec)


# --- idle ------------------------------------------------------------------------------------

# Asymetrický postoj zombie (pravidlo 54): váha na levé noze, pravá volná kousek vzadu a víc do
# strany, chodidla zhruba na šířku ramen a špičkami ven. Kotník strana → (x, posun y, natočení
# špičky rz). x se zvětší aspoň na klidovou šířku kostry (Tripo stavbař stojí rozkročený).
STANCE_FEET = {"l": (-0.17, 0.05, 0.12), "r": (0.19, -0.10, -0.18)}
STANCE_PELVIS_X = -0.05      # pánev nad levou (opěrnou) nohou
STANCE_HIP_DROP = 0.06       # pravý bok klesne (volná noha), rad
STANCE_SPINE = -0.09         # trup se srovná zpátky nad opěrnou nohu, rad
STANCE_REACH = 0.975         # noha ve stoje nanejvýš takhle natažená (koleno nikdy nezamkne)


def _stance_targets(rest: dict, stance: float) -> dict:
    out = {}
    for side, (x, dy, yaw) in STANCE_FEET.items():
        a0 = rest[f"shin_{side}"][1]
        wide = max(abs(x), abs(a0.x) + (0.02 if side == "r" else 0.0))
        tx = a0.x + stance * (math.copysign(wide, x) - a0.x)
        out[side] = (Vector((tx, a0.y + stance * dy, a0.z)), stance * yaw)
    return out


def _stance_drop(rest: dict, pose: Pose, targets: dict, sway: float) -> float:
    """O kolik musí pánev klesnout, aby obě nohy dosáhly na cíle i v krajích kolébání."""
    w_pelvis = _euler(pose.rot["pelvis"])
    drop = 0.0
    for dx in (-sway, sway):
        for side, (ankle, _yaw) in targets.items():
            hip0 = rest[f"thigh_{side}"][0]
            leg = (rest[f"thigh_{side}"][1] - hip0).length + \
                (rest[f"shin_{side}"][1] - rest[f"shin_{side}"][0]).length
            hip = rest["pelvis"][0] + Vector(pose.pelvis_loc) + Vector((dx, 0, 0)) \
                + w_pelvis @ (hip0 - rest["pelvis"][0])
            d = ankle - hip
            horiz = d.x * d.x + d.y * d.y
            need_z = math.sqrt(max((STANCE_REACH * leg) ** 2 - horiz, 1e-4))
            drop = max(drop, -d.z - need_z)
    return drop


def idle_pose(u: float, lean=0.0, head_down=0.0, arm_fwd=0.0, arm_in=0.04, elbow=0.1,
              breath=0.012, head_yaw=0.12, sway=0.1, knee=0.0, arm_asym=0.0,
              arm_wave=0.05, stance=0.0, rest: dict | None = None) -> Pose:
    """Stání: dýchání, pomalé přenášení váhy, rozhlížení. `knee` = ohnutí kolen (rad).

    `stance` (0..1) = asymetrický postoj zombie (pravidlo 54, `STANCE_FEET`): nohy přes IK na
    pevné cíle na zemi (`pose.ik_feet`, aby je vrstvy postávání mohly znovu dopočítat), pánev
    nad levou nohou se sklopeným pravým bokem. `rest` = klidové klouby kostry (Tripo proporce).
    S `stance` = 0 je to symetrický postoj hráče (nohy bez IK, jako dřív)."""
    pose = Pose()
    w = 2 * math.pi * u
    pose.pelvis_loc = [0.012 * math.sin(w), 0.0, breath * (math.sin(2 * w) - 1) - LEG * (1 - math.cos(knee))]
    if not stance:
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
    if stance:
        rest = rest or default_rest()
        pose.add("pelvis", ry=stance * STANCE_HIP_DROP)
        pose.add("spine", ry=stance * STANCE_SPINE)
        targets = _stance_targets(rest, stance)
        base = pose.copy()
        base.pelvis_loc = [stance * STANCE_PELVIS_X, 0.0, pose.pelvis_loc[2] - breath * (math.sin(2 * w) - 1)]
        pose.pelvis_loc[0] += stance * STANCE_PELVIS_X
        pose.pelvis_loc[2] -= _stance_drop(rest, base, targets, 0.012 + 0.03)
        pose.ik_feet = targets
        solve_feet(rest, pose)
    return pose


def solve_feet(rest: dict, pose: Pose) -> Pose:
    """Nohy pózy s `ik_feet` (postoj) znovu na jejich cíle, chodidla naplocho."""
    for side, (ankle, yaw) in getattr(pose, "ik_feet", {}).items():
        solve_leg(rest, pose, side, ankle, 0.0, yaw)
    return pose


def idle_variation(name: str, style: Style, rest: dict | None = None):
    """Vrstvy dlouhého postávání (pravidlo 39): rozhlížení, kymácení trupu a paží ze tří
    harmonických (2., 3. a 5. násobek smyčky, fáze z jména) a pár pomalých změn postoje
    (podlomení kolen, pokrčení ramen). Ostré prvky (cuknutí hlavy, škubnutí rukou) v klipu
    nejsou, jsou to herní události (pravidla 44, 53 a 54). Všechno je v u = 0 nulové, takže
    `idle` i `idle_b` začínají stejnou pózou, na kterou končí vstávání (pravidlo 49)."""
    r = _rng(name + style.seed)
    a = style.amount
    rest = rest or default_rest()

    def layer(amp):
        terms = [(h, a * amp * r.uniform(0.4, 1.0) / h ** 0.5, r.uniform(0, 2 * math.pi)) for h in (2, 3, 5)]
        return lambda u: sum(c * (math.sin(2 * math.pi * h * u + ph) - math.sin(ph)) for h, c, ph in terms)

    look = style.idle_look
    layers = {
        ("head", 2): layer(look), ("head", 0): layer(0.06), ("head", 1): layer(0.05),
        ("chest", 2): layer(0.05), ("chest", 1): layer(0.04), ("spine", 0): layer(0.03),
        ("upper_arm_r", 0): layer(0.08), ("upper_arm_l", 0): layer(0.08),
        ("forearm_r", 0): layer(0.10), ("forearm_l", 0): layer(0.10),
    }
    events = []
    n = max(1, style.idle_events)
    span = 0.9 / n
    for i in range(n):
        start = 0.05 + i * span + r.uniform(0.0, span * 0.4)
        events.append((start, span * r.uniform(0.55, 0.7), r.choice(("sag", "shrug", "sag")), r.choice((-1.0, 1.0))))

    def apply(pose: Pose, u: float) -> Pose:
        for (bone, axis), fn in layers.items():
            pose.rot[bone][axis] += fn(u)
        for start, length, kind, sign in events:
            e = _bump((u - start) / length, attack=0.45)
            if not e:
                continue
            if kind == "sag":
                # Podlomení kolen: chodidla stojí, pánev klesne, nohy se dopočítají.
                pose.pelvis_loc[2] -= 0.05 * e
                pose.add("head", rx=-0.10 * e)
                pose.add("chest", rx=-0.04 * e)
            else:
                pose.add("chest", rx=0.10 * e, rz=sign * 0.07 * e)
                pose.add("upper_arm_r", ry=-0.10 * e)
                pose.add("upper_arm_l", ry=0.10 * e)
        return solve_feet(rest, pose)

    return apply


# Varianta postávání `idle_b`: jinam se dívá a jinak drží paže (rozdíl shora). Násobky / přírůstky
# k parametrům typu; do základu se přelije a před koncem smyčky vrátí (u = 0 je stejné jako `idle`).
IDLE_B = {"head_yaw": ("mul", 1.6), "arm_asym": ("add", 0.25), "sway": ("mul", 1.4)}


def _idle_kw_at(name: str, idle_kw: dict, u: float) -> dict:
    if not name.endswith("_b"):
        return idle_kw
    env = _smoothstep(u / 0.15) * _smoothstep((1 - u) / 0.15)
    kw = dict(idle_kw)
    for key, (op, val) in IDLE_B.items():
        base = kw.get(key, _IDLE_DEFAULTS[key])
        kw[key] = base * (1 + env * (val - 1)) if op == "mul" else base + env * val
    return kw


_IDLE_DEFAULTS = {"head_yaw": 0.12, "arm_asym": 0.0, "sway": 0.1}


def add_long_idle(arm, name: str, seconds: float, beats: int, idle_kw: dict, style: Style) -> None:
    """Postávání `name` (aspoň 6 s, pravidlo 39): základ `idle_pose` hraje `beats`× za smyčku,
    přes něj vrstvy a pomalé změny postoje z `idle_variation`."""
    apply = idle_variation(name, style, idle_kw.get("rest"))
    add_clip(arm, name, clip_frames(seconds),
             lambda u: apply(idle_pose((u * beats) % 1.0, **_idle_kw_at(name, idle_kw, u)), u))
    arm[f"zdz_cycles_{name}"] = 0


def idle_start(idle_kw: dict) -> Pose:
    """Póza `idle` (i `idle_b`) v u = 0: na ni končí vstávání a z ní začíná pád."""
    return idle_pose(0.0, **idle_kw)


# --- sada klipů zombie ----------------------------------------------------------------------

# Referenční rychlosti musí souhlasit s game/scripts/anim/locomotion_anim.gd.
REF_SHAMBLE, REF_RUN, REF_WALK = 2.2, 6.0, 1.0

# Shrbení zombie (předklon trupu, svěšená hlava) v idle a shamble.
HUNCH = dict(lean=0.50, head_down=0.18)

# Délky smyček (pravidlo 39): klip → (počet dvojkroků varianty a, varianty b). Idle v sekundách
# a počtu nádechů základu. Minimum: idle 6 s, shamble a walk 3 s, run 2 s.
CYCLES = {"shamble": (5, 6), "walk": (4, 5), "run": (5, 4)}
IDLE_LEN = {"idle": (6.8, 2), "idle_b": (7.4, 2)}
LOCO_MIN_S = {"idle": 6.0, "shamble": 3.0, "walk": 3.0, "run": 2.0}

# Výchozí doba opory pohybových klipů zombie (podíl dvojkroku), když ji typ nepřepíše.
LOCO_DUTY = {"shamble": 0.70, "walk": 0.70, "run": 0.34}

# Povaha základní zombie: volná, rozklimbaná, táhne levou nohu.
STYLE_LOOSE = Style(amount=1.0, drag=0.3, drag_side="l")


def add_zombie_clips(arm, hunch: dict | None = None, idle: dict | None = None,
                     shamble: dict | None = None, walk: dict | None = None, run: dict | None = None,
                     style: Style | None = None, speed_scale: float = 1.0) -> None:
    """Pohybové klipy zombie `idle`, `walk`, `shamble`, `run` a jejich varianty `*_b`
    (dlouhé cykly, pravidla 39 a 40) a nesmyčkové klipy (`add_zombie_oneshots`).
    `hunch` přepíše shrbení, `idle` / `shamble` / `walk` / `run` libovolné parametry klipu,
    `style` povahu variací (pravidlo 38). `speed_scale` násobí referenční rychlosti v osách
    kostry: zvětšená kostra (měřítko objektu `h`) s `speed_scale = 1/h` jde ve světě
    rychlostí REF_* (hra přehrává klipy podle REF_*, nohy neklouzou)."""
    hunch = HUNCH if hunch is None else hunch
    style = style or STYLE_LOOSE
    rest = rest_joints(arm)
    idle_kw = dict(arm_fwd=0.6, arm_in=0.1, elbow=0.8, knee=0.08, head_yaw=0.38, arm_wave=0.08,
                   arm_asym=0.06, stance=1.0, **hunch)
    idle_kw.update(idle or {})
    idle_kw["rest"] = rest
    for name, (seconds, beats) in IDLE_LEN.items():
        add_long_idle(arm, name, seconds, beats, idle_kw, style)
    shamble_kw = dict(drop=0.07, bob=0.015, lift=0.07, lift_l=0.02, twist=0.12, arm_swing=0.18,
                      arm_swing_l=0.10, arm_fwd=0.6, arm_in=0.1, elbow=0.8, elbow_swing=0.15,
                      sway=0.03, head_roll=0.10, **hunch)
    shamble_kw.update(shamble or {})
    shamble_period = shamble_kw.pop("period", 0.62)
    walk_kw = dict(drop=0.05, bob=0.012, lift=0.06, lift_l=0.025, twist=0.10, arm_swing=0.12,
                   arm_swing_l=0.07, arm_fwd=0.55, arm_in=0.1, elbow=0.8, elbow_swing=0.12,
                   sway=0.035, head_roll=0.12, **hunch)
    walk_kw.update(walk or {})
    walk_period = walk_kw.pop("period", 0.95)
    run_kw = dict(drop=0.12, bob=-0.03, lift=0.20, lean=0.62, head_down=0.10, twist=0.30, arm_swing=0.35,
                  arm_fwd=1.0, arm_in=0.08, elbow=0.35, elbow_swing=0.20, sway=0.015, head_roll=0.10)
    run_kw.update(run or {})
    run_period = run_kw.pop("period", 0.50)
    shamble_duty = shamble_kw.pop("duty", LOCO_DUTY["shamble"])
    walk_duty = walk_kw.pop("duty", LOCO_DUTY["walk"])
    run_duty = run_kw.pop("duty", LOCO_DUTY["run"])
    specs = {
        "shamble": GaitSpec(REF_SHAMBLE * speed_scale, shamble_period, shamble_duty, rest=rest, **shamble_kw),
        "walk": GaitSpec(REF_WALK * speed_scale, walk_period, walk_duty, rest=rest, **walk_kw),
        "run": GaitSpec(REF_RUN * speed_scale, run_period, run_duty, rest=rest, **run_kw),
    }
    for name, spec in specs.items():
        for clip, cycles in zip((name, f"{name}_b"), loop_cycles(name, spec.cycle)):
            add_long_gait(arm, clip, spec, cycles, style)
    _check_loco(arm, specs)
    idle0 = idle_start(idle_kw)
    exits = []
    for name, spec in specs.items():
        phase = idle_exit_phase(rest, idle0, spec)
        for clip in (name, f"{name}_b"):
            arm[f"zdz_idle_exit_{clip}"] = phase
        exits.append(f"{name} {phase:.3f}")
    print("[zdz] idle → pohyb ve fázi: " + ", ".join(exits))
    add_zombie_oneshots(arm, idle0, specs["shamble"])


def gait_base(spec: GaitSpec, phase: float) -> Pose:
    """Póza základního dvojkroku (shodná pro obě varianty v první polovině) ve fázi `phase`."""
    hips = _hips(spec)
    return _gait_core(phase, spec, hips[int(round(phase * spec.frames)) % spec.frames])


def pose_distance(rest: dict, a: Pose, b: Pose) -> float:
    """Jak daleko jsou dvě pózy (pro volbu fáze navázání): posun kotníků a pánve v metrech
    plus průměrné pootočení kostí v radiánech × 0,25."""
    ja, jb = fk(rest, a), fk(rest, b)
    d = sum((ja[f"shin_{s}"][1] - jb[f"shin_{s}"][1]).length for s in ("r", "l"))
    d += (Vector(a.pelvis_loc) - Vector(b.pelvis_loc)).length
    ang = sum(Euler(a.rot[n], "XYZ").to_quaternion().rotation_difference(
        Euler(b.rot[n], "XYZ").to_quaternion()).angle for n in BONE_NAMES) / len(BONE_NAMES)
    return d + 0.25 * ang


def idle_exit_phase(rest: dict, idle0: Pose, spec: GaitSpec) -> float:
    """Fáze dvojkroku (z první poloviny, společné všem variantám), ze které se z postoje `idle`
    rozejde nejkratším přechodem (pravidlo 54). Měří se na snímcích klipu."""
    best = min(range(spec.frames // 2),
               key=lambda f: pose_distance(rest, idle0, gait_base(spec, f / spec.frames)))
    return best / spec.frames


def set_interrupt(arm, clip: str, t: float) -> None:
    """Místo čistého přerušení (pravidlo 57): od `t` (s od začátku klipu) smí logika klip utnout
    a pohyb naváže z aktuální pózy. Do glb jako `zdz_interrupt_<klip>` (extras kostry)."""
    arm[f"zdz_interrupt_{clip}"] = t


def loop_cycles(name: str, period: float) -> tuple[int, int]:
    """Počet dvojkroků variant a, b: podle `CYCLES`, ale aspoň na minimální délku smyčky
    (rychlejší krok = víc dvojkroků) a varianta b vždy jiná délka než a (smyčky se nesejdou)."""
    need = math.ceil(LOCO_MIN_S[name] / period - 1e-9)
    a, b = (max(c, need) for c in CYCLES[name])
    return a, (b + 1 if b == a else b)


def _check_loco(arm, specs: dict) -> None:
    """Pravidla 39 a 47 při buildu: délky smyček a levá noha na zemi vpředu v u = 0."""
    rest = rest_joints(arm)
    notes = []
    for clip in arm["zdz_clips"]:
        base = clip.removesuffix("_b")
        if base not in LOCO_MIN_S:
            continue
        length = float(arm[f"zdz_len_{clip}"])
        if length < LOCO_MIN_S[base] - 1e-6:
            raise ValueError(f"{clip}: smyčka {length:.2f} s, pravidlo 39 chce aspoň {LOCO_MIN_S[base]} s")
        notes.append(f"{clip} {length:.2f} s")
    for name, spec in specs.items():
        j = fk(rest, _gait_core(LEFT_STRIKE, spec, _hips(spec)[0]))
        left, right = j["shin_l"][1], j["shin_r"][1]
        if not (left.z < ANKLE_Z + 0.06 and left.y > right.y + 0.1):
            raise ValueError(f"{name}: v u = 0 nedopadá levá noha (pravidlo 47): L z {left.z:.3f} y {left.y:.3f}, P y {right.y:.3f}")
        notes.append(f"{name} krok {spec.speed * spec.cycle:.2f} m / {spec.cycle:.2f} s")
    print("[zdz] pohyb: " + "; ".join(notes))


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
    `feet[strana] = (y, z, pitch[, x, yaw, roll])`: kotník v osách modelu (y, výška z, x; bez x
    klidové) a natočení chodidla ve světě (0 = naplocho, + pitch = špička nahoru). Když ho mají
    oba klíče úseku, interpolují se
    polohy kotníků a nohy se dopočítají IK (chodidlo na zemi nekmitá). `arc[strana]` = zdvih
    kotníku uprostřed úseku (krok). `hands[strana] = (zápěstí, pól lokte, směr dlaně | None)`
    (vektory v osách modelu): ruka opřená o zem; mají-li ji oba klíče, paže jde přes IK."""

    def __init__(self, t: float, pose: Pose, ease: str = "smooth", feet: dict | None = None,
                 arc: dict | None = None, hands: dict | None = None, track=None):
        self.t, self.pose, self.ease = t, pose, ease
        self.feet = feet or {}
        self.arc = arc or {}
        self.hands = hands or {}
        self.track = track            # fn(s ∈ [0, 1]) → Pose: úsek přehraje jiný klip (smyčku)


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


def _knee_angle(t0: Vector, s0: Vector, dist: float) -> float:
    """Ohnutí holeně (rx vůči stehnu) tak, aby kyčel–kotník měřilo `dist`; koleno dopředu.
    Klidová noha smí být ohnutá i rozkročená (Tripo proporce): počítá se se skutečnými vektory."""
    p_ang = math.atan2(t0.z, t0.y)
    q_ang = math.atan2(s0.z, s0.y)
    pq = math.hypot(t0.y, t0.z) * math.hypot(s0.y, s0.z)
    c = (dist * dist - t0.length_squared - s0.length_squared - 2 * t0.x * s0.x) / (2 * pq)
    straight = p_ang - q_ang
    return straight - math.acos(max(-1.0, min(1.0, c)))


# Měkký dosah švihové nohy: od tohoto podílu délky nohy se kotník k cíli jen blíží (koleno
# se dorovná plynule, ne v jednom snímku).
SOFT_REACH = 0.9


def solve_leg(rest: dict, pose: Pose, side: str, ankle: Vector, pitch: float,
              yaw: float = 0.0, roll: float = 0.0, soft: float = 0.0) -> None:
    """Natočí stehno, holeň a chodidlo tak, aby kotník byl v `ankle` (osy modelu, i do strany)
    a chodidlo mělo ve světě natočení Euler(pitch, roll, yaw) (0 = jako v klidu, naplocho).
    Počítá v rámci pánve (pánev může ležet, stát i se naklánět). Zkroucení stehna (rz) z pózy
    zůstane, takže póza, ze které se cíle odečetly (`feet_of`), vyjde znovu přesně.
    `soft` (0..1): váha měkkého dosahu u natažené nohy (viz SOFT_REACH)."""
    th, sh, fo = f"thigh_{side}", f"shin_{side}", f"foot_{side}"
    w_pelvis = _euler(pose.rot["pelvis"])
    p_head = rest["pelvis"][0] + Vector(pose.pelvis_loc)
    hip0 = rest[th][0]
    t0 = rest[th][1] - hip0
    s0 = rest[sh][1] - rest[sh][0]
    hip = p_head + w_pelvis @ (hip0 - rest["pelvis"][0])
    v = w_pelvis.inverted() @ (Vector(ankle) - hip)
    reach = 0.999 * math.sqrt(t0.length_squared + s0.length_squared + 2 * t0.x * s0.x
                              + 2 * math.hypot(t0.y, t0.z) * math.hypot(s0.y, s0.z))
    if v.length > reach:
        v = v * (reach / v.length)
    start = SOFT_REACH * reach
    if soft > 0 and v.length > start:
        # Měkké IK (váha `soft`, ve švihu 0 → 1 → 0, takže odraz i dopad sedí přesně).
        span = reach - start
        d = start + span * (1 - math.exp(-(v.length - start) / span))
        v = v * ((v.length + (d - v.length) * soft) / v.length)
    k = _knee_angle(t0, s0, v.length)
    leg = t0 + Matrix.Rotation(k, 3, "X") @ s0
    gamma = pose.rot[th][2]
    vp = Matrix.Rotation(-gamma, 3, "Z") @ v
    yz = math.sqrt(max(leg.y ** 2 + leg.z ** 2 - vp.y ** 2, 1e-9))
    zz = -yz
    alpha = math.atan2(zz, vp.y) - math.atan2(leg.z, leg.y)
    beta = math.atan2(vp.x, vp.z) - math.atan2(leg.x, zz)
    pose.rot[th] = [_wrap(alpha), _wrap(beta), gamma]
    pose.rot[sh] = [k, 0.0, 0.0]
    w_shin = w_pelvis @ _euler(pose.rot[th]) @ _euler(pose.rot[sh])
    pose.rot[fo] = _local(w_shin, _euler((pitch, roll, yaw)), pose.rot[fo])


def _wrap(a: float) -> float:
    return (a + math.pi) % (2 * math.pi) - math.pi


def _local(w_parent: Matrix, w: Matrix, compat) -> list[float]:
    """Světová rotace kosti → R v osách modelu vůči rodiči (Euler blízko `compat`)."""
    return list((w_parent.inverted() @ w).to_euler("XYZ", Euler(compat, "XYZ")))


# Pod tento podíl (sinus úhlu pólu od osy paže) se pól lokte doplňuje náhradním.
ELBOW_POLE_MIN = 0.35


def _elbow_side(side: str, dirn: Vector, pole: Vector, w_chest: Matrix) -> Vector:
    """Jednotkový směr lokte kolmo na osu rameno–zápěstí `dirn`. Pól skoro v ose (natažená
    paže) stranu lokte neurčuje a malá změna cíle by loket protočila kolem osy, takže se plynule
    doplní náhradním (loket dolů, dozadu a ven vůči hrudníku)."""
    pp = pole - dirn * pole.dot(dirn)
    fb = w_chest @ Vector((0.4 if side == "r" else -0.4, -0.6, -0.7))
    fb = fb - dirn * fb.dot(dirn)
    k = min(1.0, pp.length / (ELBOW_POLE_MIN * max(pole.length, 1e-6)))
    out = (pp.normalized() if pp.length > 1e-9 else pp) * k + (fb.normalized() if fb.length > 1e-9 else fb) * (1 - k)
    return out.normalized() if out.length > 1e-6 else dirn.orthogonal().normalized()


def _frame(u: Vector, p: Vector) -> Matrix:
    """Ortonormální báze (sloupce): osa `u`, `p` kolmo na ni, jejich vektorový součin."""
    x = u.normalized()
    y = p - x * p.dot(x)
    y = y.normalized() if y.length > 1e-9 else x.orthogonal().normalized()
    m = Matrix((x, y, x.cross(y)))
    return m.transposed()


def solve_arm(rest: dict, pose: Pose, side: str, wrist: Vector, pole: Vector,
              hand_dir: Vector | None = None) -> None:
    """Natočí paži tak, aby zápěstí bylo v `wrist` (osy modelu), loket na straně `pole`
    (směr od ramene) a dlaň (je-li `hand_dir`) mířila daným směrem. Nadloktí drží rovinu paže,
    předloktí a dlaň nejmenší natočení od rodiče."""
    up, fo, ha = f"upper_arm_{side}", f"forearm_{side}", f"hand_{side}"
    j, world = fk_world(rest, pose)
    sh = j[up][0]
    a = (rest[up][1] - rest[up][0]).length
    b = (rest[fo][1] - rest[fo][0]).length
    d = Vector(wrist) - sh
    r = min(max(d.length, abs(a - b) + 1e-3), (a + b) * 0.999)
    dirn = d.normalized()
    w_chest = world["chest"]
    pp = _elbow_side(side, dirn, Vector(pole), w_chest)
    cos_a = (a * a + r * r - b * b) / (2 * a * r)
    sin_a = math.sqrt(max(0.0, 1 - cos_a * cos_a))
    elbow = sh + dirn * (a * cos_a) + pp * (a * sin_a)
    target = sh + dirn * r
    # Nadloktí natočené podle roviny paže (osa + strana lokte), ne nejmenším natočením od klidu:
    # to se u paže zvednuté proti klidovému směru (nad hlavu) v jednom snímku přetočí.
    u_rest = rest[up][1] - rest[up][0]
    sw_rest = (rest[fo][1] - rest[up][0]).normalized()
    side_rest = _elbow_side(side, sw_rest, u_rest, Matrix.Identity(3))
    w_up = _frame(elbow - sh, pp) @ _frame(w_chest @ u_rest, w_chest @ side_rest).transposed() @ w_chest
    pose.rot[up] = _local(w_chest, w_up, pose.rot[up])
    f0 = w_up @ (rest[fo][1] - rest[fo][0])
    w_fo = f0.rotation_difference(target - elbow).to_matrix() @ w_up
    pose.rot[fo] = _local(w_up, w_fo, pose.rot[fo])
    if hand_dir is not None:
        h0 = w_fo @ (rest[ha][1] - rest[ha][0])
        w_ha = h0.rotation_difference(Vector(hand_dir)).to_matrix() @ w_fo
        pose.rot[ha] = _local(w_fo, w_ha, pose.rot[ha])


def _slerp_dir(a, b, w: float) -> Vector:
    """Směr mezi `a` a `b` otočením (ne lerpem vektorů, který u skoro opačných směrů projde
    blízko nuly a ruka nebo loket se pak v jednom snímku přetočí)."""
    a, b = Vector(a), Vector(b)
    la, lb = a.length, b.length
    if la < 1e-9 or lb < 1e-9:
        return a.lerp(b, w)
    ua, ub = a / la, b / lb
    if ua.dot(ub) < -0.9999:
        q = Quaternion(ua.orthogonal().normalized(), math.pi * w)
    else:
        q = Quaternion().slerp(ua.rotation_difference(ub), w)
    return (q @ ua) * (la + (lb - la) * w)


def hands_of(rest: dict, pose: Pose, sides=("r", "l")) -> dict:
    """Zápěstí, pól (loket) a směr dlaně pózy, pro klíč s `hands`, který na ni navazuje.
    Pól je strana lokte kolmo na osu rameno–zápěstí: `solve_arm` s ním pózu zopakuje přesně
    i u skoro natažené paže (směr nadloktí by tam byl skoro v ose a IK by doplnilo náhradní
    stranu, takže by konec pádu a začátek vstávání neseděly)."""
    j = fk(rest, pose)
    out = {}
    for side in sides:
        up, fo, ha = j[f"upper_arm_{side}"], j[f"forearm_{side}"], j[f"hand_{side}"]
        pole = up[1] - up[0]
        axis = fo[1] - up[0]
        if axis.length > 1e-6:
            perp = pole - axis.normalized() * pole.dot(axis.normalized())
            if perp.length > 1e-4:
                pole = perp.normalized()
        out[side] = (fo[1].copy(), pole, (ha[1] - ha[0]).normalized())
    return out


def feet_of(rest: dict, pose: Pose) -> dict:
    """Chodidla pózy pro klíče, které na ni navazují: strana → (y, z, pitch, x, yaw, roll)
    (kotník v osách modelu a světové natočení chodidla Euler XYZ)."""
    j, world = fk_world(rest, pose)
    out = {}
    for side in ("r", "l"):
        ankle = j[f"shin_{side}"][1]
        e = world[f"foot_{side}"].to_euler("XYZ")
        out[side] = (ankle.y, ankle.z, e.x, ankle.x, e.z, e.y)
    return out


def _foot6(rest: dict, side: str, f) -> tuple:
    """Cíl chodidla doplněný na (y, z, pitch, x, yaw, roll): chybějící x = klidové x kotníku,
    natočení do stran 0."""
    f = tuple(f)
    x = rest[f"shin_{side}"][1].x
    return f + (x, 0.0, 0.0)[len(f) - 3:] if len(f) < 6 else f


def _solve_foot(rest: dict, pose: Pose, side: str, f, lift: float = 0.0) -> None:
    y, z, pitch, x, yaw, roll = _foot6(rest, side, f)
    solve_leg(rest, pose, side, Vector((x, y, z + lift)), pitch, yaw, roll)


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


# Skupiny kostí pro postupné dosednutí (pravidlo 56): pánev s nohama, páteř, hrudník, hlava, paže.
LAG_GROUPS = {
    "body": ("pelvis", "thigh_r", "shin_r", "foot_r", "thigh_l", "shin_l", "foot_l"),
    "spine": ("spine",), "chest": ("chest",), "head": ("head",),
    "arms": ("upper_arm_r", "forearm_r", "hand_r", "upper_arm_l", "forearm_l", "hand_l"),
}
# Náskok skupin ve snímcích: pánev dosedne první, hrudník a hlava o 1–3 snímky později, ruce poslední.
LEADS_FALL = {"body": 5, "spine": 4, "chest": 3, "head": 2, "arms": 0}
LEADS_GETUP = {"body": 3, "spine": 2.5, "chest": 2, "head": 1, "arms": 0}


def _key_elbow(rest: dict, key: Key, side: str) -> tuple[Vector, Vector]:
    """Osa rameno–zápěstí a strana lokte (kolmo na osu) v klíči, jak je vyřešilo IK."""
    cache = key.__dict__.setdefault("_elbow", {})
    if side not in cache:
        j, world = fk_world(rest, key.pose)
        wrist, pole, _ = key.hands[side]
        dirn = (Vector(wrist) - j[f"upper_arm_{side}"][0]).normalized()
        cache[side] = (dirn, _elbow_side(side, dirn, Vector(pole), world["chest"]))
    return cache[side]


def _elbow_between(rest: dict, pose: Pose, side: str, a: Key, b: Key, wrist: Vector, w: float) -> Vector:
    """Strana lokte mezi klíči: otočením kolem osy paže, ne lerpem pólů. Lerp pólů na opačných
    stranách osy projde nulou a loket se v jednom snímku přehodí; takhle se plynule otočí kolem
    paže (o úhel změřený jednou pro celý úsek, ať se směr otáčení cestou nemění)."""
    da, sa = _key_elbow(rest, a, side)
    db, sb = _key_elbow(rest, b, side)
    cache = b.__dict__.setdefault("_elbow_turn", {})
    key = (id(a), side)
    if key not in cache:
        sa_b = da.rotation_difference(db) @ sa
        cache[key] = math.atan2(sa_b.cross(sb).dot(db), sa_b.dot(sb))
    dirn = (wrist - fk(rest, pose)[f"upper_arm_{side}"][0]).normalized()
    return Quaternion(dirn, cache[key] * w) @ (da.rotation_difference(dirn) @ sa)


def keyed(rest: dict, keys: list[Key], frames: int | None = None, leads: dict | None = None,
          lead_from: float = 0.0, lead_ramp: float = 0.2):
    """`fn(t)` pro `add_oneshot`: interpolace klíčů s easingem, nohy s `feet` a ruce
    s `hands` přes IK, pojistka proti průniku podlahou (`fn.lifts` = o kolik zvedla).

    `leads` (skupina → snímky z `LAG_GROUPS`, klip má `frames` snímků): skupiny jdou s náskokem,
    takže do koncové pózy dorazí po částech (pánev první, ruce poslední, pravidlo 56). Náskok
    naběhne od `lead_from` během `lead_ramp` (vstávání až od zvednutí, aby příprava na zemi
    zůstala pod 0,5 m) a na konci se ořízne, první i poslední snímek jsou přesně klíče.
    Klíč s `track` přehraje v úseku, který v něm končí, přímo `track(s)` (navázání na smyčku)."""
    lifts: list = []
    # Klíč s `hands` přesně tak, jak paži vyřeší IK: jinak by první a poslední snímek (póza
    # klíče z FK) a sousední snímek (IK) měly paži jinak natočenou a ve švu by cukla.
    for k in keys:
        if k.hands:
            k.pose = _key_pose(rest, k.pose.copy(), hands=k.hands)

    def fn(t: float) -> Pose:
        if not leads or t <= 0.0 or t >= 1.0:
            return _floor(rest, _keyed_raw(t)[0], lifts)
        ramp = _smoothstep((t - lead_from) / lead_ramp)
        parts = {g: _keyed_raw(min(1.0, t + leads.get(g, 0) / frames * ramp)) for g in LAG_GROUPS}
        pose = parts["body"][0].copy()
        for g, bones in LAG_GROUPS.items():
            for bone in bones:
                pose.rot[bone] = list(parts[g][0].rot[bone])
        # Ruce opřené o zem: po složení (hrudník je jinde) znovu přes IK na cíle své skupiny.
        for side, target in parts["arms"][1].items():
            solve_arm(rest, pose, side, *target)
        return _floor(rest, pose, lifts)

    def _keyed_raw(t: float) -> tuple[Pose, dict]:
        if t <= keys[0].t:
            return keys[0].pose.copy(), {}
        for a, b in zip(keys, keys[1:]):
            if t <= b.t:
                s = (t - a.t) / (b.t - a.t)
                if s >= 1.0:
                    return b.pose.copy(), {}
                if b.track is not None:
                    return b.track(s), {}
                w = EASE[b.ease](s)
                pose = _lerp_pose(a.pose, b.pose, w)
                for side in ("r", "l"):
                    if side in a.feet and side in b.feet:
                        fa, fb = _foot6(rest, side, a.feet[side]), _foot6(rest, side, b.feet[side])
                        # Úhly chodidla (pitch, yaw, roll) po nejkratší cestě, ať se neprotočí o 2π.
                        fb = tuple(q if i in (0, 1, 3) else p + _wrap(q - p)
                                   for i, (p, q) in enumerate(zip(fa, fb)))
                        f = [p * (1 - w) + q * w for p, q in zip(fa, fb)]
                        _solve_foot(rest, pose, side, f, b.arc.get(side, 0.0) * math.sin(math.pi * s))
                hands = {}
                for side in ("r", "l"):
                    if side in a.hands and side in b.hands:
                        (wa, pa, da), (wb, pb, db) = a.hands[side], b.hands[side]
                        hd = None
                        if da is not None and db is not None:
                            hd = _slerp_dir(da, db, w)
                        wrist = Vector(wa).lerp(Vector(wb), w)
                        hands[side] = (wrist, _elbow_between(rest, pose, side, a, b, wrist, w), hd)
                        solve_arm(rest, pose, side, *hands[side])
                return pose, hands
        return keys[-1].pose.copy(), {}
    fn.lifts = lifts
    return fn


def _key_pose(rest: dict, pose: Pose, feet: dict | None = None, hands: dict | None = None) -> Pose:
    """Póza klíče s nohama a pažemi dopočtenými z `feet` a `hands` (aby klíč seděl
    s interpolací)."""
    for side, f in (feet or {}).items():
        _solve_foot(rest, pose, side, f)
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
    """Leží na břiše, hlava k +Y (pád dopředu). Pravá ruka natažená šikmo nad hlavu, levá
    odhozená od boku, levá noha pokrčená daleko do strany (žabka), hlava otočená tváří na stranu.
    Končetiny od těla, aby ležící tělo nebylo shora jen úzká čárka (recenze kola 1)."""
    pose = _set(Pose(),
                pelvis=(-math.pi / 2, -0.12, -0.06), spine=(-0.02, 0, 0), chest=(0.0, 0.06, 0),
                head=(0.35, -0.25, -0.9),
                upper_arm_r=(2.95, -1.0, 0), forearm_r=(0.35, 0, 0), hand_r=(0.1, 0, 0),
                upper_arm_l=(-0.25, 0.8, 0), forearm_l=(0.25, 0, 0), hand_l=(0.0, 0, 0),
                thigh_r=(-0.05, -0.12, 0), shin_r=(-0.25, 0, 0), foot_r=(-1.0, 0, 0),
                thigh_l=(0.15, 0.9, 0), shin_l=(-0.6, 0, 0), foot_l=(-0.8, 0, 0))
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

# Zapotácení končí úsekem, který přehraje přímo shamble do průchozí pózy (snímky; pravidlo 52).
STAGGER_TRACK_FRAMES = 8


def fall_back_keys(rest: dict, idle0: Pose) -> list[Key]:
    lie = lie_back(rest)
    # Záklon hlavně v hrudníku, hlava jen dotočí a pravá paže ucukne dolů a ven (rz), ve vzduchu stranou od hlavy
    # (recenze kola 2: hlava v záklonu s paží nad ní četla jako vytažený krk).
    hit = _p(idle0, pelvis=(0.12, 0, 0), spine=(0.2, 0, 0), chest=(0.50, 0, 0.1), head=(0.30, 0, 0),
             upper_arm_r=(-0.2, -0.6, -0.5), upper_arm_l=(0.6, 0.5, 0), forearm_r=(-0.1, 0, 0), forearm_l=(0.2, 0, 0),
             thigh_r=(0.25, 0, 0), thigh_l=(0.2, 0, 0), shin_r=(-0.55, 0, 0), shin_l=(-0.45, 0, 0),
             foot_r=(0.3, 0, 0), foot_l=(0.25, 0, 0))
    hit.pelvis_loc = [idle0.pelvis_loc[0], -0.06, idle0.pelvis_loc[2] - 0.07]
    air = _set(idle0.copy(), pelvis=(0.85, 0.05, 0.04), spine=(0.08, 0, 0), chest=(0.1, 0, 0.1),
               head=(-0.35, 0, 0.2),
               upper_arm_r=(1.3, -1.0, -0.6), forearm_r=(0.2, 0, 0), upper_arm_l=(1.0, 0.9, 0), forearm_l=(0.6, 0, 0),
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
    """Ze zad: cuknutí hlavou, kolena přitažená, trup se zvedne na dlaně, odšoupnutí zadkem
    dozadu do shrbeného sedu (hlava pod 0,5 m), pak zvednutí přes chodidla do idle.
    Klíče jsou rozložené tak, aby se tělo v každé osmině viditelně hýbalo a zvednutí nezabral
    jeden úsek (pravidlo 56, recenze kola 2): mezi-klíč `prop` v přípravě, `rock` ve zvednutí."""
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
    # Opora: trup zvednutý na dlaních, chodidla přitažená, zadek ještě na místě.
    prop = _set(lie.copy(), pelvis=(1.40, 0.0, 0.03), spine=(-0.20, 0, 0), chest=(-0.12, 0, 0.05),
                head=(-0.15, 0.1, 0.4), **LEGS_ZERO)
    prop.pelvis_loc = [0.0, hy - 0.06, 0.0]
    prop = _ground(rest, prop, LIE_CLEAR - 0.01)
    hip_y = fk(rest, prop)["pelvis"][0].y
    prop_feet = {"r": (hip_y + 0.40, ANKLE_Z, 0.1), "l": (hip_y + 0.50, ANKLE_Z, 0.1)}
    prop_hands = {"r": _hand(0.32, hip_y - 0.30, ANKLE_Z, (0.6, -1, 0.2), (0.3, 0.6, 0)),
                  "l": _hand(-0.32, hip_y - 0.26, ANKLE_Z, (-0.6, -1, 0.2), (-0.3, 0.6, 0))}
    prop = _key_pose(rest, prop, prop_feet, prop_hands)
    # Konec přípravy: odšoupnutý dozadu, shrbený sed opřený o dlaně, chodidla u zadku
    # (hlava pod 0,5 m).
    scoot = 0.24
    prep = _set(lie.copy(), pelvis=(1.42, 0.0, 0.0), spine=(-0.22, 0, 0), chest=(-0.16, 0, 0.05),
                head=(0.05, 0, -0.1), **LEGS_ZERO)
    prep.pelvis_loc = [0.0, hy - scoot, 0.0]
    prep = _ground(rest, prep, LIE_CLEAR - 0.01)
    hip_y = fk(rest, prep)["pelvis"][0].y
    foot_y = {"r": hip_y + 0.33, "l": hip_y + 0.42}
    prep_feet = {s: (foot_y[s], ANKLE_Z, 0.0) for s in ("r", "l")}
    prep_hands = {"r": _hand(0.30, hip_y - 0.28, ANKLE_Z, (0.3, -1, 0.2), (0.3, 0.6, 0)),
                  "l": _hand(-0.30, hip_y - 0.24, ANKLE_Z, (-0.3, -1, 0.2), (-0.3, 0.6, 0))}
    prep = _key_pose(rest, prep, prep_feet, prep_hands)
    # Zvednutí: přehoupnutí trupu přes chodidla (zadek těsně nad zemí, paže vpřed jako
    # protiváha), cuk nahoru do podřepu, pak vymrštění do idle.
    rock = _set(idle0.copy(), pelvis=(0.25, 0, 0.04), spine=(-0.55, 0, 0), chest=(-0.45, 0, 0.08),
                head=(0.5, 0, 0.12),
                upper_arm_r=(0.9, -0.25, 0), forearm_r=(0.5, 0, 0), upper_arm_l=(0.6, 0.3, 0), forearm_l=(0.7, 0, 0))
    rock.pelvis_loc = [0.0, (foot_y["r"] + foot_y["l"]) / 2 - 0.24, 0.27 - HIP_Z]
    rock = _key_pose(rest, rock, prep_feet)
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
    return [Key(0.0, lie, hands=lie_hands), Key(0.09, twitch, "snap", hands=twitch_hands),
            Key(0.33, curl, "smooth", hands=curl_hands),
            Key(0.51, prop, "smooth", feet=prop_feet, hands=prop_hands),
            Key(GETUP_RISE, prep, "smooth", feet=prep_feet, hands=prep_hands),
            Key(0.775, rock, "in", feet=prep_feet), Key(0.86, lurch, "lin", feet=prep_feet),
            Key(0.935, rise, "out", feet=rise_feet, arc={"r": 0.05}),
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
    # Vzepření: hrudník nahoru na dlaních, levé koleno přitažené k boku (žabka se sbalí).
    push = _set(lie.copy(), pelvis=(-1.45, -0.05, 0), spine=(0.16, 0, 0), chest=(0.18, 0, 0), head=(-0.45, 0, 0.3))
    push.rot["thigh_l"][2] = 1.0       # koleno do strany, ne do země
    push = _ground(rest, push, LIE_CLEAR + 0.08)
    sh = fk(rest, push)
    push_hands = {s: _hand(sh[f"upper_arm_{s}"][0].x * 1.25, sh[f"upper_arm_{s}"][0].y + 0.05, ANKLE_Z,
                           (sx, -1, 0.3), (0.2 * sx, 1, 0)) for s, sx in (("r", 1), ("l", -1))}
    hip_l = sh["thigh_l"][0]
    push_feet = {"r": lie_feet["r"], "l": (hip_l.y - 0.25, ANKLE_Z + 0.04, -1.0, hip_l.x - 0.45, 0.0, 0.0)}
    push = _key_pose(rest, push, push_feet, push_hands)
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
    return [Key(0.0, lie, hands=lie_hands), Key(0.10, twitch, "snap", feet=lie_feet, hands=twitch_hands),
            Key(0.22, push, "smooth", feet=push_feet, hands=push_hands, arc={"l": 0.06}),
            Key(GETUP_RISE, prep, "smooth", feet=prep_feet, hands=prep_hands, arc={"r": 0.10}),
            Key(0.81, lurch, "smooth", feet=lurch_feet, arc={"l": 0.06}),
            Key(0.92, rise, "out", feet=rise_feet), Key(1.0, idle0, "smooth", feet=feet_of(rest, idle0))]


def _feet_with(f: tuple, dy: float = 0.0, z: float | None = None, pitch: float | None = None) -> tuple:
    """Cíl chodidla (y, z, pitch, x, yaw, roll) posunutý o `dy`, s jinou výškou / natočením."""
    y, fz, fp, x, yaw, roll = f
    return (y + dy, fz if z is None else z, fp if pitch is None else pitch, x, yaw, roll)


def _stagger_keys(rest: dict, spec: GaitSpec, back: bool) -> tuple[list[Key], float]:
    """Zapotácení → (klíče, okamžik t, od kterého klip přehrává shamble). Začne i skončí
    v průchozí póze shamble nad levou nohou (pravidlo 52): levá stojí, pravá prochází pod tělem.
    Konec není zastavení: tělo se srovná do dvojí opory a poslední úsek přímo přehraje shamble
    až do průchozí pózy, takže pohyb naváže bez švu. Kotníky jsou v osách modelu: odhoz (hra
    posune zombii o 0,3–0,8 m) se schová do kroků (opěrné chodidlo v modelu ujede o odhoz)."""
    p = pass_phase_left(spec)
    contact = gait_base(spec, p)
    t_track = 1 - STAGGER_TRACK_FRAMES / STAGGER_FRAMES
    delta = STAGGER_TRACK_FRAMES / spec.frames
    settle_phase = p - delta
    if settle_phase < 0:
        raise ValueError(f"zapotácení: úsek shamble {delta:.2f} dvojkroku je delší než fáze průchodu {p:.2f}")
    settle = gait_base(spec, settle_phase)
    f0, fs = feet_of(rest, contact), feet_of(rest, settle)
    fl, fr = f0["l"], f0["r"]
    d = 1.0 if back else -1.0          # +: tělo hozené dozadu (rána zepředu)
    # Záklon hlavně v hrudníku, hlava jen dotočí (recenze kola 2: hlava v záklonu s paží nad ní
    # četla jako vytažený krk). Předklon po ráně zezadu zůstává jako v kole 2.
    chest_w, head_w = (0.45, 0.25) if back else (0.30, 0.40)
    whip = dict(spine=(0.22 * d, 0, 0), chest=(chest_w * d, 0, 0.12), head=(head_w * d, 0, -0.15))
    if back:
        arms = dict(upper_arm_r=(-0.5, -0.6, -0.5), upper_arm_l=(0.8, 0.45, 0), forearm_r=(-0.1, 0, 0),
                    forearm_l=(-0.15, 0, 0))
        # Pravá paže ucukne dolů a ven (rz), ne nahoru: u stavbaře s paží trvale vpředu
        # (arm_fwd 0,95) by se v záklonu zvedla a loktem přešla přes obličej. Pravá noha (ve vzduchu pod tělem)
        # ucukne dozadu, levá stojí a v modelu ujede o odhoz.
        hit_feet = {"l": _feet_with(fl, 0.10), "r": _feet_with(fr, -0.15, ANKLE_Z + 0.10, 0.2)}
        step1_feet = {"l": _feet_with(fl, 0.22), "r": _feet_with(fr, -0.40, ANKLE_Z, 0.0)}
        step1 = _p(contact, pelvis=(0.05, 0.05, 0.1), spine=(0.12, 0, 0.1), chest=(0.15, 0.05, 0.1),
                   head=(0.25, 0.1, 0.1), upper_arm_r=(-0.4, -0.7, -0.7), upper_arm_l=(0.2, 0.9, 0),
                   forearm_r=(0.0, 0, 0), forearm_l=(0.4, 0, 0))
        step1.pelvis_loc = [contact.pelvis_loc[0] + 0.03, -0.10, contact.pelvis_loc[2] - 0.07]
        # Houpnutí: váha se přelije zpátky dopředu na levou, chodidla stojí.
        step2_feet = {"l": _feet_with(fl, 0.26), "r": _feet_with(fr, -0.42, ANKLE_Z, 0.0)}
        step2 = _p(contact, pelvis=(-0.06, -0.05, -0.08), spine=(-0.12, 0, -0.08), chest=(-0.15, -0.08, -0.1),
                   head=(-0.1, -0.1, 0.2), upper_arm_r=(0.1, -0.5, 0), upper_arm_l=(0.7, 0.6, 0),
                   forearm_r=(0.2, 0, 0), forearm_l=(0.4, 0, 0))
        step2.pelvis_loc = [contact.pelvis_loc[0] - 0.03, 0.0, contact.pelvis_loc[2] - 0.08]
        arcs = ({"r": 0.06}, {"r": 0.04}, {})
    else:
        # Rána zezadu: předklon, ruce do stran (shora čitelné, recenze kola 1), pravá (ve vzduchu)
        # zakopne dlouhým krokem dopředu, levá stojí a v modelu ujede vzad.
        arms = dict(upper_arm_r=(-0.5, -0.6, 0), upper_arm_l=(-0.4, 0.6, 0), forearm_r=(0.2, 0, 0),
                    forearm_l=(0.4, 0, 0))
        hit_feet = {"l": _feet_with(fl, -0.12), "r": _feet_with(fr, 0.15, ANKLE_Z + 0.12, 0.2)}
        step1_feet = {"l": _feet_with(fl, -0.28, pitch=-0.2), "r": _feet_with(fr, 0.40, ANKLE_Z, 0.0)}
        step1 = _p(contact, pelvis=(-0.12, -0.05, -0.08), spine=(-0.25, 0, -0.1), chest=(-0.35, -0.06, -0.1),
                   head=(0.35, 0.1, -0.2), upper_arm_r=(-0.3, -0.9, 0), upper_arm_l=(-0.3, 0.9, 0),
                   forearm_r=(0.3, 0, 0), forearm_l=(0.5, 0, 0))
        step1.pelvis_loc = [contact.pelvis_loc[0] + 0.02, 0.14, contact.pelvis_loc[2] - 0.12]
        step2_feet = {"l": _feet_with(fl, -0.30), "r": _feet_with(fr, 0.42, ANKLE_Z, 0.0)}
        step2 = _p(contact, pelvis=(0.06, 0.05, 0.08), spine=(0.1, 0, 0.1), chest=(0.12, 0.06, 0.1),
                   head=(0.1, -0.1, 0.15), upper_arm_r=(0.3, -0.6, 0), upper_arm_l=(0.6, 0.5, 0),
                   forearm_r=(0.5, 0, 0), forearm_l=(0.2, 0, 0))
        step2.pelvis_loc = [contact.pelvis_loc[0] - 0.03, 0.16, contact.pelvis_loc[2] - 0.07]
        arcs = ({"r": 0.10}, {"r": 0.08}, {})
    hit = _p(contact, pelvis=(0.1 * d, 0, 0.08), **whip, **arms)
    hit.pelvis_loc = [contact.pelvis_loc[0] + 0.02, contact.pelvis_loc[1], contact.pelvis_loc[2] - 0.05]
    hit = _key_pose(rest, hit, hit_feet)
    step1 = _key_pose(rest, step1, step1_feet)
    step2 = _key_pose(rest, step2, step2_feet)
    # Srovnání do dvojí opory shamble: ta noha, která je v cíli dál od svého místa, udělá krok.
    gap = {s: abs(step2_feet[s][0] - fs[s][0]) for s in ("l", "r")}
    arc_settle = {max(gap, key=gap.get): 0.08}
    keys = [Key(0.0, contact, feet=f0),
            Key(0.12, hit, "snap", feet=hit_feet, arc=arcs[0]),
            Key(0.36 if back else 0.34, step1, "out", feet=step1_feet, arc=arcs[1]),
            Key(0.60, step2, "smooth", feet=step2_feet, arc=arcs[2]),
            Key(t_track, settle, "smooth", feet=fs, arc=arc_settle),
            Key(1.0, contact, "lin", track=lambda s: gait_base(spec, settle_phase + s * delta))]
    return keys, t_track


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
        top, top_f = max((_mid(fk(rest, fns[name](f / GETUP_FRAMES))["head"]).z, f)
                         for f in range(round(GETUP_RISE * GETUP_FRAMES) + 1))
        notes.append(f"{name} hlava v přípravě max {top:.2f} m")
        if top >= 0.5:
            raise ValueError(f"{name}: hlava v přípravě {top:.2f} m ve snímku {top_f} (pravidlo 14: pod 0,5)")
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


def add_zombie_oneshots(arm, idle0: Pose, shamble: GaitSpec) -> None:
    """Nesmyčkové klipy zombie (docs/design/animace.md, P1a):

    fall_back / fall_fwd    pád na záda / břicho, 0,6 s; dopad v polovině (FALL_IMPACT), pak dobíhání
    getup_back / getup_belly vstávání 0,9 s; do 2/3 (GETUP_RISE) příprava na zemi, pak zvednutí
    stagger_back / stagger_fwd zapotácení 0,7 s po ráně zepředu / zezadu

    Styčné pózy (pravidla 49 a 52): konec fall_back = začátek getup_back (leží na zádech), konec
    fall_fwd = začátek getup_belly (na břiše), konec getup_* = `idle` snímek 0, začátek a konec
    stagger_* = shamble v průchozí póze nad levou nohou (`zdz_pass_phase_shamble`). Pád a vstávání
    dosedají po částech (pravidlo 56, `LEADS_*`); první a poslední snímek jsou přesně styčné pózy.
    `zdz_interrupt_stagger_*` = od kdy klip přehrává shamble (čisté přerušení, pravidlo 57)."""
    rest = rest_joints(arm)
    st_back, t_back = _stagger_keys(rest, shamble, back=True)
    st_fwd, t_fwd = _stagger_keys(rest, shamble, back=False)
    fns = {
        "fall_back": keyed(rest, fall_back_keys(rest, idle0), FALL_FRAMES, LEADS_FALL,
                           lead_from=FALL_IMPACT, lead_ramp=0.1),
        "fall_fwd": keyed(rest, fall_fwd_keys(rest, idle0), FALL_FRAMES, LEADS_FALL,
                          lead_from=FALL_IMPACT, lead_ramp=0.1),
        "getup_back": keyed(rest, getup_back_keys(rest, idle0), GETUP_FRAMES, LEADS_GETUP,
                            lead_from=GETUP_RISE, lead_ramp=0.1),
        "getup_belly": keyed(rest, getup_belly_keys(rest, idle0), GETUP_FRAMES, LEADS_GETUP,
                             lead_from=GETUP_RISE, lead_ramp=0.1),
        "stagger_back": keyed(rest, st_back),
        "stagger_fwd": keyed(rest, st_fwd),
    }
    frames = {"fall_back": FALL_FRAMES, "fall_fwd": FALL_FRAMES, "getup_back": GETUP_FRAMES,
              "getup_belly": GETUP_FRAMES, "stagger_back": STAGGER_FRAMES, "stagger_fwd": STAGGER_FRAMES}
    for name, fn in fns.items():
        add_oneshot(arm, name, frames[name], fn)
    set_interrupt(arm, "stagger_back", round(t_back * STAGGER_FRAMES) / FPS)
    set_interrupt(arm, "stagger_fwd", round(t_fwd * STAGGER_FRAMES) / FPS)
    print("[zdz] animace: " + "; ".join(_check_oneshots(arm, rest, fns)))


def clip_info(arm) -> list[tuple[str, float]]:
    return [(c, float(arm[f"zdz_len_{c}"])) for c in arm["zdz_clips"]]
