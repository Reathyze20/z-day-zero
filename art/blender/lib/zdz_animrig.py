"""Čistá logika ovládacího rigu pro ruční animaci a převodu klíčované akce na herní klip.

Bez Blenderu a bez `mathutils`, testuje se v `tools/tests/test_animrig.py`. Část s Blenderem
(stavba rigu, vzorkování akce, přidání klipu při buildu) je v `zdz_animrig_bl.py`, scéna
a panel v `art/blender/setup/anim_scene.py`.

Ovládací rig = herní kostra `zdz_rig` (16 kostí, stejná jména a klidová póza) + ovládací kosti
jen pro Blender (`CTRL_*`, `MCH_*`), do hry nejdou:

    CTRL_root       kořen na zemi, jede dopředu stálou rychlostí (= kapsle postavy ve hře)
    CTRL_body       tělo / pánev, dítě kořene: houpání, kolébání, propad na bolavé noze
    CTRL_foot_l/r   chodidlo (IK), pivot pod patou; ve SVĚTĚ, ne pod kořenem, takže noha
                    na zemi stojí, i když kořen jede dál (klouzání je vidět na mřížce)
    CTRL_toe_l/r    odval přes špičku (pivot na špičce, otáčí se jen kolem X)
    CTRL_knee_l/r   kam míří koleno (pole target IK), dítě chodidla
    MCH_foot_l/r    pomocná kost = herní chodidlo, cíl IK (kotník), dítě špičky

Herní klip je „na místě“: od póz se odečte rovnoměrný pohyb kořene (lineárně mezi začátkem
a koncem cyklu), z něj je rychlost klipu (m/s). Póza je ve formátu `zdz_rig.Pose`: rotace kosti
vůči rodiči v osách modelu (kvaternion (w, x, y, z)) a posun pánve.

Konvence: vektor = (x, y, z), matice 3×3 = n-tice řádků, osy modelu X doprava, Y dopředu, Z nahoru.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

FPS = 60
FORMAT = "zdz_hand_clip"
VERSION = 1

# Herní kostra (kopie `zdz_rig.BONES`, ten potřebuje bpy; shodu hlídá check_animrig.py).
GAME_BONES = [
    ("pelvis", None), ("spine", "pelvis"), ("chest", "spine"), ("head", "chest"),
    ("upper_arm_r", "chest"), ("forearm_r", "upper_arm_r"), ("hand_r", "forearm_r"),
    ("upper_arm_l", "chest"), ("forearm_l", "upper_arm_l"), ("hand_l", "forearm_l"),
    ("thigh_r", "pelvis"), ("shin_r", "thigh_r"), ("foot_r", "shin_r"),
    ("thigh_l", "pelvis"), ("shin_l", "thigh_l"), ("foot_l", "shin_l"),
]
GAME_BONE_NAMES = [n for n, _p in GAME_BONES]
PARENT = dict(GAME_BONES)

# --- rozložení ovládacích kostí --------------------------------------------------------------

ROOT_LEN = 0.35
BODY_LEN = 0.25
HEEL_BACK = 0.06       # pata za kotníkem (pivot chodidla na zemi)
TOE_LEN = 0.05
KNEE_POLE_FWD = 0.45   # cíl kolena před kolenem
POLE_LEN = 0.05

# Kosti, které se klíčují (zbytek herních kostí řídí IK a pomocné kosti).
CONTROLS = ("CTRL_root", "CTRL_body", "CTRL_foot_l", "CTRL_foot_r", "CTRL_toe_l", "CTRL_toe_r",
            "CTRL_knee_l", "CTRL_knee_r")
FK_BONES = ("pelvis", "spine", "chest", "head", "upper_arm_l", "forearm_l", "hand_l",
            "upper_arm_r", "forearm_r", "hand_r")
IK_BONES = ("thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r")
# Ovladače ve světě (ne pod kořenem): smyčka u nich posouvá klíč o krok cyklu.
WORLD_CONTROLS = ("CTRL_root", "CTRL_foot_l", "CTRL_foot_r")


def control_layout(joints: dict) -> dict[str, tuple[tuple, tuple, str | None]]:
    """Ovládací kosti z klidových kloubů herní kostry (kost → (hlava, ocas)):
    jméno → (hlava, ocas, rodič). Ovladače leží vodorovně a míří dopředu (+Y), takže jejich
    lokální osy jsou osy modelu (X doprava, Y dopředu, Z nahoru)."""
    pelvis_head = joints["pelvis"][0]
    out: dict = {
        "CTRL_root": ((0.0, 0.0, 0.0), (0.0, ROOT_LEN, 0.0), None),
        "CTRL_body": (tuple(pelvis_head), (pelvis_head[0], pelvis_head[1] + BODY_LEN, pelvis_head[2]),
                      "CTRL_root"),
    }
    for s in ("l", "r"):
        ankle, toe = joints[f"foot_{s}"]
        knee = joints[f"shin_{s}"][0]
        heel = (ankle[0], ankle[1] - HEEL_BACK, 0.0)
        out[f"CTRL_foot_{s}"] = (heel, (ankle[0], toe[1], 0.0), None)
        out[f"CTRL_toe_{s}"] = ((toe[0], toe[1], 0.0), (toe[0], toe[1] + TOE_LEN, 0.0), f"CTRL_foot_{s}")
        out[f"MCH_foot_{s}"] = (tuple(ankle), tuple(toe), f"CTRL_toe_{s}")
        pole = (knee[0], knee[1] + KNEE_POLE_FWD, knee[2])
        out[f"CTRL_knee_{s}"] = (pole, (pole[0], pole[1] + POLE_LEN, pole[2]), f"CTRL_foot_{s}")
    return out


# --- zrcadlení půlkroku -------------------------------------------------------------------------

def mirror_name(name: str) -> str:
    """Kost na druhé straně (`foot_l` ↔ `foot_r`), střed zůstává."""
    if name.endswith("_l"):
        return name[:-2] + "_r"
    if name.endswith("_r"):
        return name[:-2] + "_l"
    return name


def mirror_loc(v) -> tuple:
    """Posun kosti zrcadlený podle roviny X = 0 (kosti stran jsou zrcadlové, jako v Blenderu
    u Vložit zrcadlově)."""
    return (-v[0], v[1], v[2])


def mirror_euler(r) -> tuple:
    """Rotace Euler kosti zrcadlená podle roviny X = 0 (osy Y a Z mění znaménko)."""
    return (r[0], -r[1], -r[2])


def half_target(frame: int, frames: int, stride: float) -> tuple[int, float]:
    """Kam padne zrcadlená póza o půl dvojkroku dál: (snímek, posun dopředu ovladačů ve světě).
    Za koncem smyčky se vrátí na začátek a o celý krok zpátky."""
    t = frame + frames // 2
    if t >= frames:
        return t - frames, stride / 2 - stride
    return t, stride / 2


# --- vektory, matice, kvaterniony --------------------------------------------------------------

def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_scale(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def v_len(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def m_mul(a, b):
    return tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3))


def m_t(a):
    return tuple(tuple(a[j][i] for j in range(3)) for i in range(3))


def m_vec(a, v):
    return tuple(sum(a[i][k] * v[k] for k in range(3)) for i in range(3))


IDENTITY = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))


def euler_xyz(rx: float, ry: float, rz: float):
    """Matice z Eulerových úhlů XYZ (jako `mathutils.Euler(r, "XYZ").to_matrix()` = Rz·Ry·Rx)."""
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    mx = ((1, 0, 0), (0, cx, -sx), (0, sx, cx))
    my = ((cy, 0, sy), (0, 1, 0), (-sy, 0, cy))
    mz = ((cz, -sz, 0), (sz, cz, 0), (0, 0, 1))
    return m_mul(mz, m_mul(my, mx))


def quat_from_mat(m) -> tuple:
    """Kvaternion (w, x, y, z) z rotační matice, w ≥ 0."""
    tr = m[0][0] + m[1][1] + m[2][2]
    if tr > 0:
        s = math.sqrt(tr + 1.0) * 2
        q = (0.25 * s, (m[2][1] - m[1][2]) / s, (m[0][2] - m[2][0]) / s, (m[1][0] - m[0][1]) / s)
    elif m[0][0] > m[1][1] and m[0][0] > m[2][2]:
        s = math.sqrt(1.0 + m[0][0] - m[1][1] - m[2][2]) * 2
        q = ((m[2][1] - m[1][2]) / s, 0.25 * s, (m[0][1] + m[1][0]) / s, (m[0][2] + m[2][0]) / s)
    elif m[1][1] > m[2][2]:
        s = math.sqrt(1.0 + m[1][1] - m[0][0] - m[2][2]) * 2
        q = ((m[0][2] - m[2][0]) / s, (m[0][1] + m[1][0]) / s, 0.25 * s, (m[1][2] + m[2][1]) / s)
    else:
        s = math.sqrt(1.0 + m[2][2] - m[0][0] - m[1][1]) * 2
        q = ((m[1][0] - m[0][1]) / s, (m[0][2] + m[2][0]) / s, (m[1][2] + m[2][1]) / s, 0.25 * s)
    n = math.sqrt(sum(c * c for c in q))
    q = tuple(c / n for c in q)
    return q if q[0] >= 0 else tuple(-c for c in q)


def mat_from_quat(q):
    w, x, y, z = q
    return ((1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)),
            (2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)),
            (2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)))


def quat_angle(a, b) -> float:
    """Úhel mezi dvěma rotacemi (rad), nezávisle na znaménku kvaternionu."""
    # relativní rotace conj(a)·b; atan2 je přesný i u malých úhlů (acos u 1 ztrácí přesnost)
    aw, ax, ay, az = a
    bw, bx, by, bz = b
    w = aw * bw + ax * bx + ay * by + az * bz
    x = aw * bx - ax * bw - ay * bz + az * by
    y = aw * by + ax * bz - ay * bw - az * bx
    z = aw * bz - ax * by + ay * bx - az * bw
    return 2 * math.atan2(math.sqrt(x * x + y * y + z * z), abs(w))


# --- póza z kostry ----------------------------------------------------------------------------

def pose_from_matrices(rest: dict, posed: dict, travel=(0.0, 0.0, 0.0)) -> dict:
    """Herní póza z poloh herních kostí v prostoru armatury.

    rest[kost] = (Rklid 3×3, hlava v klidu), posed[kost] = (R 3×3, hlava) v póze.
    Světová změna kosti W = R · Rklid⁻¹, rotace pro `zdz_rig.Pose` = W_rodiče⁻¹ · W (rodič podle
    HERNÍ kostry, v Blenderu může mít pánev rodiče `CTRL_body`). `travel` = posun kořene, který se
    odečte (klip na místě). Vrací {"rot": {kost: (w, x, y, z)}, "pelvis_loc": (x, y, z)}."""
    world = {}
    rot = {}
    for name, parent in GAME_BONES:
        w = m_mul(posed[name][0], m_t(rest[name][0]))
        world[name] = w
        local = w if parent is None else m_mul(m_t(world[parent]), w)
        rot[name] = quat_from_mat(local)
    pelvis_loc = v_sub(v_sub(posed["pelvis"][1], travel), rest["pelvis"][1])
    return {"rot": rot, "pelvis_loc": pelvis_loc}


def fk(joints: dict, pose: dict) -> dict:
    """Klouby v póze (kost → (hlava, ocas)) z klidových kloubů a pózy (jako `zdz_rig.fk`)."""
    out, world = {}, {}
    for name, parent in GAME_BONES:
        h0, t0 = joints[name]
        r = mat_from_quat(pose["rot"][name])
        if parent is None:
            w = r
            head = v_add(h0, pose["pelvis_loc"])
        else:
            w = m_mul(world[parent], r)
            head = v_add(out[parent][0], m_vec(world[parent], v_sub(h0, joints[parent][0])))
        world[name] = w
        out[name] = (head, v_add(head, m_vec(w, v_sub(t0, h0))))
    return out


def travel_at(root_start, root_end, frame: int, start: int, frames: int):
    """Rovnoměrný pohyb kořene: poloha ve snímku `frame` cyklu [start, start + frames]."""
    t = (frame - start) / frames
    return v_add(root_start, v_scale(v_sub(root_end, root_start), t))


def loop_offset_local(rest_rot, world_offset) -> tuple:
    """Posun klíče na konci cyklu v lokálních osách kosti (location kanály) pro posun
    `world_offset` v prostoru armatury. Kost bez rodiče: lokální = Rklid⁻¹ · posun."""
    return m_vec(m_t(rest_rot), world_offset)


# --- kontrola klouzání a fáze kroku --------------------------------------------------------------

# Bod chodidla je „na zemi“, když je nanejvýš takhle nad svou klidovou výškou (m).
CONTACT_TOL = 0.015
# Klouzání do 1 cm je shora ze hry nepostřehnutelné (mřížka po 25 cm).
SLIDE_OK = 0.01


def contact_intervals(heights: list[float], z_on: float) -> list[tuple[int, int]]:
    """Souvislé úseky snímků [a, b), kdy je výška ≤ `z_on`."""
    out, start = [], None
    for f, z in enumerate(heights):
        if z <= z_on and start is None:
            start = f
        elif z > z_on and start is not None:
            out.append((start, f))
            start = None
    if start is not None:
        out.append((start, len(heights)))
    return out


def slide(points: list, z_on: float) -> list[tuple[int, int, float]]:
    """Klouzání bodu chodidla po zemi: pro každý úsek na zemi (a, b, největší vodorovný posun
    od polohy na začátku úseku v m). `points` = poloha bodu ve světě po snímcích."""
    out = []
    for a, b in contact_intervals([p[2] for p in points], z_on):
        x0, y0 = points[a][0], points[a][1]
        drift = max(math.hypot(p[0] - x0, p[1] - y0) for p in points[a:b])
        out.append((a, b, drift))
    return out


def worst_slide(feet: dict, rest_z: dict) -> tuple[float, str]:
    """Nejhorší klouzání ze všech bodů chodidel. feet[bod] = poloha po snímcích, rest_z[bod] =
    klidová výška bodu. Vrací (m, popis "bod snímky a–b")."""
    worst, where = 0.0, ""
    for name, pts in sorted(feet.items()):
        for a, b, d in slide(pts, rest_z[name] + CONTACT_TOL):
            if d > worst:
                worst, where = d, f"{name} snímky {a}–{b - 1}"
    return worst, where


def strike_frame(heights: list[float], z_on: float) -> int | None:
    """První snímek cyklu, kdy bod dopadne (před ním ve vzduchu, v něm na zemi), cyklicky."""
    n = len(heights)
    for f in range(n):
        if heights[f] <= z_on < heights[f - 1]:
            return f
    return None


def rotate(seq: list, k: int) -> list:
    """Cyklický posun: nový začátek je prvek `k`."""
    k %= len(seq)
    return seq[k:] + seq[:k]


def pass_phase(ankle_l: list, ankle_r: list, z_on: float) -> float | None:
    """Fáze průchozí pózy nad levou nohou (pravidlo 52): levá na zemi a pravý kotník ji míjí
    zezadu dopředu (pozice na místě, osa Y). None = nenašla se."""
    n = len(ankle_l)
    for f in range(n):
        g = (f + 1) % n
        if ankle_l[f][2] <= z_on and ankle_l[g][2] <= z_on:
            d0, d1 = ankle_r[f][1] - ankle_l[f][1], ankle_r[g][1] - ankle_l[g][1]
            if d0 < 0 <= d1:
                return (f + (-d0 / (d1 - d0) if d1 != d0 else 0.0)) / n
    return None


def seam_error(a: dict, b: dict) -> float:
    """Jak moc se liší dvě pózy (šev smyčky): největší úhel kosti (rad) + posun pánve (m)."""
    ang = max(quat_angle(a["rot"][n], b["rot"][n]) for n in GAME_BONE_NAMES)
    return ang + v_len(v_sub(a["pelvis_loc"], b["pelvis_loc"]))


# --- jednorázové klipy (útok, ...) ---------------------------------------------------------------

# Skok proti klidové póze do této hodnoty (rad + m, jako `seam_error`) je ve hře nepostřehnutelný.
JUMP_OK = 0.05
MIN_ONESHOT_FRAMES = 12
DEFAULT_ONESHOT_FRAMES = 36
# Podíl klipu, kdy útok vrcholí: prvních 60 % přikrčení a zvednuté ruce, zbylých 40 % natažení
# (pravidlo 28 v docs/design/animace.md).
LUNGE_SPLIT = 0.6
WALK_CLIP = "walk"


def clip_names(clip: str) -> dict:
    """Jména souborů a klipu pro ruční animaci `clip` (chůze = původní jména)."""
    if clip == WALK_CLIP:
        return {"clip": "walk_rucni", "action": "stavbar_walk_rucni", "json": "stavbar_walk_rucni.json",
                "blend": "stavbar_walk.blend", "oneshot": False}
    return {"clip": f"{clip}_rucni", "action": f"stavbar_{clip}_rucni", "json": f"stavbar_{clip}_rucni.json",
            "blend": f"stavbar_{clip}.blend", "oneshot": True}


def check_oneshot_frames(frames: int) -> int:
    """Počet snímků jednorázového klipu (snímky 0..frames-1), nebo ValueError."""
    if frames < MIN_ONESHOT_FRAMES:
        raise ValueError(f"jednorázový klip má mít aspoň {MIN_ONESHOT_FRAMES} snímků, ne {frames}")
    return int(frames)


def lunge_keys(frames: int) -> list[tuple[str, int]]:
    """Doporučené klíčové pózy výpadu (jméno, snímek) pro klip o `frames` snímcích 0..frames-1:
    klid, příprava (nápřah, přikrčení a zvednuté ruce) do 60 %, zásah (natažení), návrat do klidu."""
    last = frames - 1
    split = round(last * LUNGE_SPLIT)
    return [("klid", 0), ("příprava", round(split * 0.5)), ("nápřah", split),
            ("zásah", split + max(1, round((last - split) * 0.35))), ("návrat", last)]


def jump_error(pose: dict, idle: dict) -> float:
    """Skok mezi pózou klipu a klidovou pózou (stejná míra jako šev smyčky)."""
    return seam_error(pose, idle)


# --- soubor klipu ------------------------------------------------------------------------------

def make_clip(name: str, poses: list[dict], speed: float, joints: dict, **meta) -> dict:
    """Klip pro build: `poses` = snímky 0..n-1 smyčky (snímek n = snímek 0)."""
    def r(v, k=6):
        return [round(float(c), k) for c in v]
    return {
        "format": FORMAT, "version": VERSION, "clip": name, "fps": FPS, "frames": len(poses),
        "speed": round(float(speed), 5), "bones": GAME_BONE_NAMES,
        "rest": {b: [r(h), r(t)] for b, (h, t) in joints.items() if b in PARENT},
        "poses": [{"pelvis_loc": r(p["pelvis_loc"]), "rot": {b: r(q, 7) for b, q in p["rot"].items()}}
                  for p in poses],
        **meta,
    }


def validate_clip(clip: dict) -> None:
    """Vyhodí ValueError, když soubor klipu není použitelný pro build."""
    if clip.get("format") != FORMAT:
        raise ValueError(f"není klip ruční animace (format {clip.get('format')!r})")
    if clip.get("version") != VERSION:
        raise ValueError(f"neznámá verze klipu {clip.get('version')!r}")
    if clip.get("fps") != FPS:
        raise ValueError(f"klip má {clip.get('fps')} fps, hra chce {FPS}")
    poses = clip.get("poses") or []
    if len(poses) < 4 or len(poses) != clip.get("frames"):
        raise ValueError(f"klip má {len(poses)} snímků, hlavička {clip.get('frames')} (min. 4)")
    if not isinstance(clip.get("loop", True), bool):
        raise ValueError(f"loop musí být true/false, ne {clip.get('loop')!r}")
    for i, p in enumerate(poses):
        missing = set(GAME_BONE_NAMES) - set(p["rot"])
        if missing:
            raise ValueError(f"snímek {i}: chybí kosti {sorted(missing)}")
        for b, q in p["rot"].items():
            if abs(math.sqrt(sum(c * c for c in q)) - 1) > 1e-3:
                raise ValueError(f"snímek {i}, kost {b}: kvaternion není jednotkový")
        if len(p["pelvis_loc"]) != 3:
            raise ValueError(f"snímek {i}: pelvis_loc nemá 3 složky")


def write_clip(path: Path, clip: dict) -> None:
    validate_clip(clip)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(clip, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")


def read_clip(path: Path) -> dict:
    clip = json.loads(Path(path).read_text(encoding="utf-8"))
    validate_clip(clip)
    return clip


def rest_mismatch(clip: dict, joints: dict) -> float:
    """Největší rozdíl klidových kloubů klipu a kostry buildu (m). Klip je klíčovaný na kostře
    s klidem `clip["rest"]`; jiný klid = jiné proporce, póza by seděla jen přibližně."""
    worst = 0.0
    for b, (h, t) in clip["rest"].items():
        if b in joints:
            worst = max(worst, v_len(v_sub(h, joints[b][0])), v_len(v_sub(t, joints[b][1])))
    return worst
