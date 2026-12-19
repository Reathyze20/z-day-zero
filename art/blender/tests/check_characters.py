"""Kontroly vygenerovaných modelů postav (docs/design/postavy.md, sekce 7).

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_characters.py

Čte game/assets/models/*.glb (JSON i binární chunk, bez bpy). Chybějící .glb se přeskočí
(modely vznikají až buildem), ale když existuje jeden, musí být v pořádku všechny.

Styčné pózy (docs/design/animace.md, pravidlo 49) se porovnávají po kostech s tolerancí
SEAM_ROT_TOL (úhel rozdílu rotací) a SEAM_LOC_TOL (posun pánve).
"""
import json
import math
import struct
import sys
import traceback
from pathlib import Path

MODELS = Path(__file__).resolve().parents[3] / "game" / "assets" / "models"
# Pohybové smyčky zombie a jejich varianty b (pravidla 39 a 40).
ZOMBIE_LOOPS = {"idle", "walk", "shamble", "run"}
VARIANTS = {f"{c}_b" for c in ZOMBIE_LOOPS}
CLIPS = {
    "postava_hrac": {"idle", "sneak", "walk", "run"},
    "zombie_zakladni": ZOMBIE_LOOPS | VARIANTS,
    "stavbar_zombie": ZOMBIE_LOOPS | VARIANTS,
    "stavbar_zombie_mx": ZOMBIE_LOOPS | VARIANTS,    # jen lokálně (Mixamo, .gitignore)
}
# Nesmyčkové klipy zombie (P1a, docs/design/animace.md).
ONESHOTS = {"fall_back", "fall_fwd", "getup_back", "getup_belly", "stagger_back", "stagger_fwd"}
for _name in ("zombie_zakladni", "stavbar_zombie", "stavbar_zombie_mx"):
    CLIPS[_name] = CLIPS[_name] | ONESHOTS
LOOPS = {"idle", "sneak", "walk", "run", "shamble"} | VARIANTS
# Minimální délka smyčky zombie v sekundách (pravidlo 39), platí i pro variantu b.
LOOP_MIN_S = {"idle": 6.0, "shamble": 3.0, "walk": 3.0, "run": 2.0}
SEAM_ROT_TOL = 0.05   # rad na kost (pravidlo 49)
SEAM_LOC_TOL = 0.02   # m, posun pánve
# Fáze kroku (pravidlo 47): levá noha dopadá v 0, pravá v 0,5 (zdz_rig.LEFT_STRIKE, RIGHT_STRIKE).
# Zapotácení začíná i končí v průchozí póze nad levou nohou (pravidlo 52), fáze dvojkroku je
# v extras kostry `zdz_pass_phase_<klip>`.
STEP_PHASE = {"left": 0.0, "right": 0.5}
FPS = 60
# Skok úhlové rychlosti kosti na švu (rad za snímek, rozdíl rychlostí před a za švem).
# Šev smyčky nesmí být ostřejší než nejostřejší místo uvnitř téhož klipu (+ SEAM_VEL_TOL):
# chůze má v dopadu a odrazu záměrné změny rychlosti 0,2–0,8, šev nemá vyčnívat.
SEAM_VEL_TOL = 0.05
# Napojení klipů (konec vstávání → idle, konec zapotácení → shamble): pevný strop.
SEAM_VEL_MAX = 0.2
# Uvnitř nesmyčkových klipů: dopad a vymrštění jsou záměrně rychlé (0,6–0,7 rad za snímek),
# hlídá se jen přetočení kosti (IK flip, úhel přes 2π), které dává skoky přes 1 rad.
MAX_ONESHOT_STEP = 0.8
START_LIKE_MAX = 2.0  # rad: nejvíc, co smí být začátek smyčky na místě daleko od stání (klek)
MOTION_FLOOR_TOL = 0.01   # převzaté klipy: hlava žádné kosti níž než 1 cm pod zemí (m)
# Zásah na začátku zapotácení (Key 0.12 „snap“): záměrné cuknutí, kritérium 9 ho vyjímá.
STAGGER_HIT = 0.12
# Klouzání chodidla v opoře: kotník do výšky ANKLE_STANCE nad zemí, posun ve světě za jednu oporu.
ANKLE_STANCE = 0.085
MAX_FOOT_SLIDE = 0.15  # m na krok
MAX_TRIS = 4000  # art-style.md, rozhodnutí režiséra 2026-12-18
EXPECTED_BONES = 16


def read_glb(path: Path) -> dict:
    data = path.read_bytes()
    magic, _version, _length = struct.unpack("<4sII", data[:12])
    assert magic == b"glTF", f"{path.name}: není GLB"
    chunk_len, chunk_type = struct.unpack("<I4s", data[12:20])
    assert chunk_type == b"JSON", f"{path.name}: první chunk není JSON"
    gltf = json.loads(data[20:20 + chunk_len])
    off = 20 + chunk_len
    if off + 8 <= len(data):
        bin_len, bin_type = struct.unpack("<I4s", data[off:off + 8])
        if bin_type == b"BIN\0":
            gltf["_bin"] = data[off + 8:off + 8 + bin_len]
    return gltf


def _accessor(gltf: dict, index: int) -> list:
    acc = gltf["accessors"][index]
    view = gltf["bufferViews"][acc["bufferView"]]
    width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[acc["type"]]
    assert acc["componentType"] == 5126, "animace: čekám float32"
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    flat = struct.unpack_from(f"<{width * acc['count']}f", gltf["_bin"], start)
    return [flat[i:i + width] for i in range(0, len(flat), width)] if width > 1 else list(flat)


def clip_tracks(gltf: dict, clip: str) -> dict:
    """{(kost, 'rotation'|'translation'): (časy, hodnoty)} jednoho klipu."""
    anim = next(a for a in gltf["animations"] if a["name"] == clip)
    tracks = {}
    for ch in anim["channels"]:
        path = ch["target"]["path"]
        if path not in ("rotation", "translation"):
            continue
        smp = anim["samplers"][ch["sampler"]]
        bone = gltf["nodes"][ch["target"]["node"]]["name"]
        tracks[(bone, path)] = (_accessor(gltf, smp["input"]), _accessor(gltf, smp["output"]))
    return tracks


def _normalize(q):
    n = math.sqrt(sum(c * c for c in q)) or 1.0
    return tuple(c / n for c in q)


def sample(tracks: dict, u: float) -> dict:
    """Póza v poměrném čase u ∈ [0, 1] klipu (lineárně, rotace nlerp)."""
    out = {}
    for key, (times, values) in tracks.items():
        t = times[0] + u * (times[-1] - times[0])
        i = 0
        while i < len(times) - 2 and times[i + 1] < t:
            i += 1
        if len(times) == 1 or times[i + 1] == times[i]:
            v = values[i]
        else:
            s = min(1.0, max(0.0, (t - times[i]) / (times[i + 1] - times[i])))
            a, b = values[i], values[i + 1]
            if key[1] == "rotation" and sum(x * y for x, y in zip(a, b)) < 0:
                b = tuple(-c for c in b)
            v = tuple(x * (1 - s) + y * s for x, y in zip(a, b))
            if key[1] == "rotation":
                v = _normalize(v)
        out[key] = v
    return out


def pose_diff(a: dict, b: dict) -> tuple[float, str, float]:
    """Největší úhel rozdílu rotace (rad, kost) a největší rozdíl posunu (m)."""
    rot, worst, loc = 0.0, "", 0.0
    for key in a.keys() & b.keys():
        if key[1] == "rotation":
            dot = min(1.0, abs(sum(x * y for x, y in zip(_normalize(a[key]), _normalize(b[key])))))
            ang = 2 * math.acos(dot)
            if ang > rot:
                rot, worst = ang, key[0]
        else:
            loc = max(loc, math.dist(a[key], b[key]))
    return rot, worst, loc


def _seam(name: str, label: str, a: dict, b: dict) -> None:
    rot, bone, loc = pose_diff(a, b)
    assert rot <= SEAM_ROT_TOL and loc <= SEAM_LOC_TOL, (
        f"{name}: šev {label}: rotace {rot:.3f} rad ({bone}), posun {loc:.3f} m "
        f"(tolerance {SEAM_ROT_TOL} rad, {SEAM_LOC_TOL} m)")


def triangles(gltf: dict) -> int:
    total = 0
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            total += gltf["accessors"][prim["indices"]]["count"] // 3
    return total


def bones(gltf: dict) -> list[str]:
    assert len(gltf.get("skins", [])) == 1, "model musí mít právě jednu kostru (skin)"
    return sorted(gltf["nodes"][i]["name"] for i in gltf["skins"][0]["joints"])


def load_models() -> dict[str, dict]:
    found = {n: read_glb(MODELS / f"{n}.glb") for n in CLIPS if (MODELS / f"{n}.glb").exists()}
    if not found:
        print("[zdz-check] postavy: .glb zatím neexistují, kontrola přeskočena")
    return found


def check_triangle_budget():
    for name, gltf in load_models().items():
        tris = triangles(gltf)
        assert tris < MAX_TRIS, f"{name}: {tris} trojúhelníků (limit {MAX_TRIS})"


def check_skeleton_has_expected_bones():
    for name, gltf in load_models().items():
        assert len(bones(gltf)) == EXPECTED_BONES, f"{name}: {len(bones(gltf))} kostí"


def check_models_share_bone_names():
    models = load_models()
    assert set(models) in (set(), set(CLIPS)), f"chybí model: {sorted(set(CLIPS) - set(models))}"
    if models:
        assert bones(models["postava_hrac"]) == bones(models["zombie_zakladni"]), "kostry se liší"


def check_models_have_expected_clips():
    for name, gltf in load_models().items():
        got = {a["name"] for a in gltf.get("animations", [])}
        missing = CLIPS[name] - got
        assert not missing, f"{name}: chybí klipy {sorted(missing)} (jsou {sorted(got)})"


def _animated(name: str, gltf: dict) -> bool:
    return "_bin" in gltf and ONESHOTS <= CLIPS[name]


def check_loops_are_seamless():
    """Smyčky: poslední snímek = první (pravidlo 49)."""
    for name, gltf in load_models().items():
        for clip in CLIPS[name] & LOOPS:
            if "_bin" not in gltf:
                continue
            tr = clip_tracks(gltf, clip)
            _seam(name, f"{clip} konec → začátek", sample(tr, 1.0), sample(tr, 0.0))


def check_oneshots_are_not_loops():
    """Nesmyčkové klipy nekončí v počáteční póze (jinak je to smyčka)."""
    for name, gltf in load_models().items():
        if not _animated(name, gltf):
            continue
        for clip in ONESHOTS:
            tr = clip_tracks(gltf, clip)
            rot, _bone, loc = pose_diff(sample(tr, 0.0), sample(tr, 1.0))
            if clip.startswith("stagger"):
                continue  # zapotácení začíná i končí stejnou pózou (kontakt shamble)
            assert rot > 0.5 or loc > 0.3, f"{name}: {clip} končí skoro v počáteční póze"


def _pass_u(extras: dict, clip: str) -> float:
    """Poměrný čas klipu průchozí pózy nad levou nohou v prvním dvojkroku (pravidlo 52)."""
    return extras[f"zdz_pass_phase_{clip}"] / extras[f"zdz_cycles_{clip}"]


def check_contact_poses_match():
    """Styčné pózy (pravidla 49 a 52): pád → vstávání → idle, zapotácení ↔ shamble v průchozí
    póze nad levou nohou."""
    for name, gltf in load_models().items():
        if not _animated(name, gltf):
            continue
        tr = {c: clip_tracks(gltf, c) for c in ONESHOTS | {"idle", "idle_b", "shamble", "shamble_b"}}
        for fall, getup in (("fall_back", "getup_back"), ("fall_fwd", "getup_belly")):
            _seam(name, f"{fall} konec → {getup} začátek", sample(tr[fall], 1.0), sample(tr[getup], 0.0))
            _seam(name, f"idle 0 → {fall} začátek", sample(tr["idle"], 0.0), sample(tr[fall], 0.0))
        for getup in ("getup_back", "getup_belly"):
            for idle in ("idle", "idle_b"):
                _seam(name, f"{getup} konec → {idle} 0", sample(tr[getup], 1.0), sample(tr[idle], 0.0))
        extras = _armature_extras(gltf)
        for shamble in ("shamble", "shamble_b"):
            contact = sample(tr[shamble], _pass_u(extras, shamble))
            for st in ("stagger_back", "stagger_fwd"):
                _seam(name, f"{shamble} kontakt → {st} začátek", contact, sample(tr[st], 0.0))
                _seam(name, f"{st} konec → {shamble} kontakt", sample(tr[st], 1.0), contact)


def _clip_seconds(tracks: dict) -> float:
    return max(times[-1] for times, _v in tracks.values()) - min(times[0] for times, _v in tracks.values())


def check_zombie_loops_are_long():
    """Dlouhé cykly (pravidlo 39): idle aspoň 6 s, walk a shamble 3 s, run 2 s (i varianty b)."""
    for name, gltf in load_models().items():
        if not _animated(name, gltf):
            continue
        for clip in sorted(ZOMBIE_LOOPS | VARIANTS):
            seconds = _clip_seconds(clip_tracks(gltf, clip))
            need = LOOP_MIN_S[clip.removesuffix("_b")]
            assert seconds >= need - 1e-3, f"{name}: {clip} trvá {seconds:.2f} s, minimum {need} s"


def check_variants_share_start_pose():
    """Varianty a/b mají v u = 0 stejnou pózu (pravidla 40 a 49), přepnutí varianty na hranici
    smyčky nesekne."""
    for name, gltf in load_models().items():
        if not _animated(name, gltf):
            continue
        for clip in sorted(ZOMBIE_LOOPS):
            _seam(name, f"{clip} 0 ↔ {clip}_b 0", sample(clip_tracks(gltf, clip), 0.0),
                  sample(clip_tracks(gltf, f"{clip}_b"), 0.0))


def _armature_extras(gltf: dict) -> dict:
    joints = set(gltf["skins"][0]["joints"])
    for node in gltf["nodes"]:
        extras = node.get("extras", {})
        if "zdz_clips" in extras:
            return extras
    raise AssertionError(f"chybí extras kostry (zdz_clips), uzly kostí {len(joints)}")


def check_step_metadata():
    """Pravidlo 47 v glb: fáze dopadu nohou a počet dvojkroků každé pohybové smyčky."""
    for name, gltf in load_models().items():
        if not _animated(name, gltf):
            continue
        extras = _armature_extras(gltf)
        assert extras.get("zdz_step_phase") == STEP_PHASE, f"{name}: zdz_step_phase {extras.get('zdz_step_phase')}"
        for clip in sorted((ZOMBIE_LOOPS - {"idle"}) | (VARIANTS - {"idle_b"})):
            cycles = extras.get(f"zdz_cycles_{clip}")
            assert isinstance(cycles, int) and 4 <= cycles <= 8, f"{name}: zdz_cycles_{clip} = {cycles}"
            seconds = _clip_seconds(clip_tracks(gltf, clip))
            assert abs(extras[f"zdz_len_{clip}"] - seconds) < 0.02, f"{name}: zdz_len_{clip} nesouhlasí"


def check_strides_differ():
    """Dlouhý cyklus není jeden krok dokola (pravidlo 39): stejná fáze v různých dvojkrocích
    má jinou pózu aspoň u jednoho dvojkroku."""
    for name, gltf in load_models().items():
        if not _animated(name, gltf):
            continue
        extras = _armature_extras(gltf)
        for clip in sorted((ZOMBIE_LOOPS - {"idle"}) | (VARIANTS - {"idle_b"})):
            cycles = extras[f"zdz_cycles_{clip}"]
            tr = clip_tracks(gltf, clip)
            worst = 0.0
            for k in range(1, cycles):
                for phase in (0.25, 0.5, 0.75):
                    rot, _b, _l = pose_diff(sample(tr, phase / cycles), sample(tr, (k + phase) / cycles))
                    worst = max(worst, rot)
            assert worst > 0.1, f"{name}: {clip} má dvojkroky skoro stejné (max {worst:.3f} rad)"


# --- dopředná kinematika z glb (kvaterniony glTF: x, y, z, w) ---------------------------------

def _qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def _qrot(q, v):
    x, y, z, w = _qmul(_qmul(q, (*v, 0.0)), (-q[0], -q[1], -q[2], q[3]))
    return (x, y, z)


def _rotvec(a, b):
    """Rotační vektor z kvaternionu a do b (lokálně), rad."""
    q = _qmul((-a[0], -a[1], -a[2], a[3]), b)
    if q[3] < 0:
        q = tuple(-c for c in q)
    s = math.sqrt(q[0] ** 2 + q[1] ** 2 + q[2] ** 2)
    if s < 1e-9:
        return (0.0, 0.0, 0.0)
    ang = 2 * math.atan2(s, q[3])
    return tuple(c / s * ang for c in q[:3])


def fk(gltf: dict, pose: dict) -> dict:
    """{kost: světová poloha hlavy kosti} (glTF: Y nahoru, postava kouká do -Z)."""
    parent = {c: i for i, n in enumerate(gltf["nodes"]) for c in n.get("children", [])}
    joints = gltf["skins"][0]["joints"]
    out_p, out_q = {}, {}

    def world(i):
        if i in out_p:
            return out_p[i], out_q[i]
        node = gltf["nodes"][i]
        name = node.get("name")
        t = pose.get((name, "translation"), node.get("translation", (0.0, 0.0, 0.0)))
        r = pose.get((name, "rotation"), node.get("rotation", (0.0, 0.0, 0.0, 1.0)))
        if i in parent:
            pp, pq = world(parent[i])
            rt = _qrot(pq, t)
            p, q = tuple(a + b for a, b in zip(pp, rt)), _qmul(pq, r)
        else:
            p, q = tuple(t), tuple(r)
        out_p[i], out_q[i] = p, q
        return p, q

    return {gltf["nodes"][j]["name"]: world(j)[0] for j in joints}


def _frames(tracks: dict) -> int:
    return round(_clip_seconds(tracks) * FPS)


def _frame_poses(tracks: dict, start: int = 0, count: int | None = None) -> list[dict]:
    n = _frames(tracks)
    count = n + 1 if count is None else count
    return [sample(tracks, min(1.0, max(0.0, (start + k) / n))) for k in range(count)]


def _velocity(a: dict, b: dict) -> dict:
    return {key[0]: _rotvec(a[key], b[key]) for key in a if key[1] == "rotation" and key in b}


def _vel_jump(before: tuple[dict, dict], after: tuple[dict, dict]) -> tuple[float, str]:
    """Největší rozdíl úhlové rychlosti kosti (rad za snímek) mezi dvojicemi snímků."""
    va, vb = _velocity(*before), _velocity(*after)
    worst, bone = 0.0, ""
    for k in va.keys() & vb.keys():
        d = math.dist(va[k], vb[k])
        if d > worst:
            worst, bone = d, k
    return worst, bone


def check_seams_keep_angular_velocity():
    """Šev bez cuknutí (pravidlo 46, kritérium 9): úhlová rychlost kosti se na švu nezmění skokem.
    Smyčky (konec → začátek) proti nejostřejšímu místu uvnitř klipu, konec vstávání → idle
    a konec zapotácení → shamble proti SEAM_VEL_MAX. Pád → vstávání ve hře neběží hned po sobě
    (zombie mezi tím leží, vstávání začíná záměrným cuknutím), tam stačí styčná póza
    (check_contact_poses_match). Začátek zapotácení je zásah, ten se nekontroluje."""
    for name, gltf in load_models().items():
        if "_bin" not in gltf:
            continue
        for clip in sorted(CLIPS[name] & LOOPS):
            tr = clip_tracks(gltf, clip)
            n = _frames(tr)
            fr = _frame_poses(tr)
            inner = max(_vel_jump((fr[f - 1], fr[f]), (fr[f], fr[f + 1]))[0] for f in range(1, n))
            jump, bone = _vel_jump((fr[n - 1], fr[n]), (fr[0], fr[1]))
            assert jump <= inner + SEAM_VEL_TOL, (
                f"{name}: {clip} šev smyčky, skok rychlosti {jump:.3f} rad/snímek ({bone}), "
                f"uvnitř klipu nejvýš {inner:.3f}")
        if not _animated(name, gltf):
            continue
        extras = _armature_extras(gltf)
        tr = {c: clip_tracks(gltf, c) for c in ONESHOTS | {"idle", "shamble"}}

        def tail(c):
            n = _frames(tr[c])
            return sample(tr[c], (n - 1) / n), sample(tr[c], 1.0)

        def head(c, u0=0.0):
            n = _frames(tr[c])
            return sample(tr[c], u0), sample(tr[c], u0 + 1 / n)

        pairs = [("getup_back", tail("getup_back"), head("idle")),
                 ("getup_belly", tail("getup_belly"), head("idle"))]
        u = _pass_u(extras, "shamble")
        pairs += [(st, tail(st), head("shamble", u)) for st in ("stagger_back", "stagger_fwd")]
        for label, a, b in pairs:
            jump, bone = _vel_jump(a, b)
            assert jump <= SEAM_VEL_MAX, f"{name}: šev za {label}, skok rychlosti {jump:.3f} rad/snímek ({bone})"


def max_rotation_step(tracks: dict, u_from: float = 0.0) -> tuple[float, str, int]:
    """Největší změna rotace kosti mezi dvěma snímky od `u_from` (kritérium 9: 0,35 rad)."""
    n = _frames(tracks)
    worst, bone, at = 0.0, "", 0
    prev = sample(tracks, u_from)
    for f in range(math.ceil(u_from * n) + 1, n + 1):
        cur = sample(tracks, f / n)
        rot, b, _loc = pose_diff(prev, cur)
        if rot > worst:
            worst, bone, at = rot, b, f
        prev = cur
    return worst, bone, at


def check_oneshots_jump_outside_hit():
    """Uvnitř nesmyčkových klipů se žádná kost nepřetočí: mimo zásah (u zapotácení prvních
    STAGGER_HIT) skok rotace za snímek nejvýš MAX_ONESHOT_STEP. Kritérium 9 (0,35 rad) platí
    pro přechody mezi klipy ve hře, ty hlídá check_seams_keep_angular_velocity."""
    for name, gltf in load_models().items():
        if not _animated(name, gltf):
            continue
        for clip in sorted(ONESHOTS):
            u0 = STAGGER_HIT if clip.startswith("stagger") else 0.0
            worst, bone, at = max_rotation_step(clip_tracks(gltf, clip), u0)
            assert worst <= MAX_ONESHOT_STEP, f"{name}: {clip} skok {worst:.3f} rad ve snímku {at} ({bone})"


def foot_slides(gltf: dict, clip: str, speed: float) -> list[float]:
    """Posun kotníku ve světě během každé opory (kotník do ANKLE_STANCE), postava jde rychlostí
    `speed` (m/s) dopředu (-Z). Vrací posun pro každou oporu obou nohou."""
    tr = clip_tracks(gltf, clip)
    n = _frames(tr)
    pts = []
    for f in range(n):
        j = fk(gltf, sample(tr, f / n))
        pts.append({s: (j[f"foot_{s}"][0], j[f"foot_{s}"][1], j[f"foot_{s}"][2] - speed * f / FPS)
                    for s in ("l", "r")})
    slides = []
    for s in ("l", "r"):
        stance = [pts[f][s][1] < ANKLE_STANCE for f in range(n)]
        if all(stance) or not any(stance):
            continue
        start = stance.index(False)  # projde smyčku od švihu, ať opora není rozdělená švem
        seg = []
        for k in range(1, n + 1):
            f = (start + k) % n
            if stance[f]:
                p = pts[f][s]
                if f < start:  # za švem smyčky: celá smyčka posunula postavu o speed * délka
                    p = (p[0], p[1], p[2] - speed * n / FPS)
                seg.append(p)
            elif seg:
                slides.append(max(math.hypot(p[0] - seg[0][0], p[2] - seg[0][2]) for p in seg))
                seg = []
        if seg:
            slides.append(max(math.hypot(p[0] - seg[0][0], p[2] - seg[0][2]) for p in seg))
    return slides


def feet_drag(gltf: dict, clip: str, margin: float = 0.05) -> bool:
    """Chůze, kde se chodidlo táhne špičkou po zemi (Mixamo zombie walk): kotník nikdy neklesne do
    ANKLE_STANCE (špička chodidla leží na zemi a zvedá ho), ale každá noha se v nějakém snímku dostane
    do `margin` nad něj. Opory kotníku tam nejsou, klouzání se po nich nedá změřit."""
    tr = clip_tracks(gltf, clip)
    n = _frames(tr)
    js = [fk(gltf, sample(tr, f / n)) for f in range(n)]
    return all(min(j[f"foot_{s}"][1] for j in js) < ANKLE_STANCE + margin for s in ("l", "r"))


def check_feet_do_not_slide():
    """Chodidlo v opoře neklouže víc než MAX_FOOT_SLIDE na krok při referenční rychlosti
    klipu (`zdz_speed_<klip>`, pravidlo 52)."""
    for name, gltf in load_models().items():
        if "_bin" not in gltf:
            continue
        extras = _armature_extras(gltf)
        for clip in sorted(CLIPS[name] & LOOPS):
            if clip.removesuffix("_b") == "idle":
                continue
            slides = foot_slides(gltf, clip, extras[f"zdz_speed_{clip}"])
            assert slides and max(slides) <= MAX_FOOT_SLIDE, (
                f"{name}: {clip} chodidlo ujede {max(slides, default=0):.3f} m za oporu")


def check_transition_metadata():
    """Metadata navazování (pravidla 52, 54, 57): průchozí póza a rychlost u pohybových klipů,
    fáze navázání z idle u zombie, místo přerušení zapotácení uvnitř klipu."""
    for name, gltf in load_models().items():
        if "_bin" not in gltf:
            continue
        extras = _armature_extras(gltf)
        for clip in sorted(CLIPS[name] & LOOPS):
            if clip.removesuffix("_b") == "idle":
                continue
            phase = extras.get(f"zdz_pass_phase_{clip}")
            assert isinstance(phase, float) and 0.1 <= phase <= 0.45, f"{name}: zdz_pass_phase_{clip} = {phase}"
            assert extras.get(f"zdz_speed_{clip}", 0) > 0, f"{name}: chybí zdz_speed_{clip}"
            if _animated(name, gltf):
                ex = extras.get(f"zdz_idle_exit_{clip}")
                assert isinstance(ex, float) and 0.0 <= ex < 0.5, f"{name}: zdz_idle_exit_{clip} = {ex}"
        if _animated(name, gltf):
            for clip in ("stagger_back", "stagger_fwd"):
                t = extras.get(f"zdz_interrupt_{clip}")
                length = extras[f"zdz_len_{clip}"]
                assert isinstance(t, float) and 0.0 < t < length, f"{name}: zdz_interrupt_{clip} = {t}"


def _lowest_joint(gltf: dict, tr: dict) -> tuple[float, str, int]:
    """Nejnižší poloha hlavy kosti (glTF: Y nahoru) přes všechny snímky: (výška, kost, snímek)."""
    n = _frames(tr)
    worst = (math.inf, "", 0)
    for f in range(n + 1):
        for bone, p in fk(gltf, sample(tr, f / n)).items():
            if p[1] < worst[0]:
                worst = (p[1], bone, f)
    return worst


def check_motion_clips():
    """Převzaté pohyby (`motion_clips` v assets.toml, zdz_retarget). Každý klip: `zdz_kind_<klip>`
    (loop / oneshot), délka v extras sedí, žádný kloub pod zemí (`MOTION_FLOOR_TOL`).
    Smyčka: bezešvá (póza i úhlová rychlost), `zdz_cycles_` aspoň 1; je-li `zdz_speed_` > 0
    (chůze, běh, slídění), navíc fáze průchodu a klouzání chodidla; rychlost 0 = smyčka na místě
    (stání, klek), klouzání se tam neměří (nohy se nehýbou s postavou).
    Jednorázový klip: `zdz_root_delta_<klip>` = 2 konečná čísla (posun kořene v osách modelu, m),
    žádná kost se nepřetočí víc než MAX_ONESHOT_STEP za snímek.
    Pravidlo 39 (minimální délka) se nehlídá: smyčka je jeden čistý cyklus zdroje."""
    for name, gltf in load_models().items():
        if "_bin" not in gltf:
            continue
        extras = _armature_extras(gltf)
        for clip in extras.get("zdz_motion_clips", []):
            tr = clip_tracks(gltf, clip)
            assert tr, f"{name}: převzatý klip {clip} v glb chybí"
            kind = extras.get(f"zdz_kind_{clip}", "loop")
            assert kind in ("loop", "oneshot"), f"{name}: zdz_kind_{clip} = {kind}"
            assert abs(extras[f"zdz_len_{clip}"] - _clip_seconds(tr)) < 0.02, f"{name}: zdz_len_{clip} nesouhlasí"
            low, bone, at = _lowest_joint(gltf, tr)
            assert low >= -MOTION_FLOOR_TOL, f"{name}: {clip} kloub {bone} pod zemí ({low:.3f} m, snímek {at})"
            if kind == "oneshot":
                delta = extras.get(f"zdz_root_delta_{clip}")
                assert (isinstance(delta, list) and len(delta) == 2
                        and all(isinstance(v, (int, float)) and math.isfinite(v) for v in delta)), (
                    f"{name}: zdz_root_delta_{clip} = {delta}")
                worst, bone, at = max_rotation_step(tr)
                assert worst <= MAX_ONESHOT_STEP, f"{name}: {clip} skok {worst:.3f} rad ve snímku {at} ({bone})"
                continue
            _seam(name, f"{clip} konec → začátek", sample(tr, 1.0), sample(tr, 0.0))
            n = _frames(tr)
            fr = _frame_poses(tr)
            inner = max(_vel_jump((fr[f - 1], fr[f]), (fr[f], fr[f + 1]))[0] for f in range(1, n))
            jump, bone = _vel_jump((fr[n - 1], fr[n]), (fr[0], fr[1]))
            assert jump <= inner + SEAM_VEL_TOL, (
                f"{name}: {clip} šev smyčky, skok rychlosti {jump:.3f} rad/snímek ({bone}), uvnitř {inner:.3f}")
            speed = extras.get(f"zdz_speed_{clip}")
            assert isinstance(speed, (int, float)) and speed >= 0, f"{name}: zdz_speed_{clip} = {speed}"
            cycles = extras.get(f"zdz_cycles_{clip}")
            assert isinstance(cycles, int) and cycles >= 1, f"{name}: zdz_cycles_{clip} = {cycles}"
            if speed == 0:
                continue
            phase = extras.get(f"zdz_pass_phase_{clip}")
            assert isinstance(phase, float) and 0.1 <= phase <= 0.45, f"{name}: zdz_pass_phase_{clip} = {phase}"
            slides = foot_slides(gltf, clip, speed)
            if not slides and feet_drag(gltf, clip):
                print(f"[zdz-check] {name}: {clip}: chodidla se táhnou špičkou po zemi (kotník nikdy v opoře), klouzání po opoře se neměří")
                continue
            assert slides and max(slides) <= MAX_FOOT_SLIDE, (
                f"{name}: {clip} chodidlo ujede {max(slides, default=0):.3f} m za oporu")


def check_motion_seams():
    """Styčné pózy převzatých pohybů (pravidla 49 a 52). Jednorázový klip se `zdz_seam_<klip>`
    = pohybový klip (výpad, náraz) začíná i končí průchozí pózou nad levou nohou toho klipu
    (tolerance SEAM_ROT_TOL); přechod `a>b` (příchod do držení) začíná průchozí pózou `a`
    a končí první pózou `b`. Smyčky na místě `zdz_start_like_<klip>` se stáním (idle) srovnají
    jen měřením: rozdíl se vytiskne a nesmí přesáhnout START_LIKE_MAX (klek nad tělem je od stání
    daleko, tam navázání řeší hra přechodem)."""
    for name, gltf in load_models().items():
        if "_bin" not in gltf:
            continue
        extras = _armature_extras(gltf)
        for clip in extras.get("zdz_motion_clips", []):
            seam = extras.get(f"zdz_seam_{clip}")
            tr = clip_tracks(gltf, clip) if seam or extras.get(f"zdz_start_like_{clip}") else None
            if seam:
                if ">" in seam:
                    a_name, b_name = seam.split(">")
                    a = sample(clip_tracks(gltf, a_name), _pass_u(extras, a_name))
                    _seam(name, f"{a_name} průchod → {clip} začátek", a, sample(tr, 0.0))
                    _seam(name, f"{clip} konec → {b_name} začátek", sample(tr, 1.0), sample(clip_tracks(gltf, b_name), 0.0))
                else:
                    a = sample(clip_tracks(gltf, seam), _pass_u(extras, seam))
                    _seam(name, f"{seam} průchod → {clip} začátek", a, sample(tr, 0.0))
                    _seam(name, f"{clip} konec → {seam} průchod", sample(tr, 1.0), a)
            like = extras.get(f"zdz_start_like_{clip}")
            if like:
                rot, bone, loc = pose_diff(sample(clip_tracks(gltf, like), 0.0), sample(tr, 0.0))
                print(f"[zdz-check] {name}: {clip} začátek vs {like} začátek: {rot:.3f} rad ({bone}), {loc:.3f} m")
                assert rot <= START_LIKE_MAX, f"{name}: {clip} začátek je od {like} {rot:.3f} rad ({bone})"


def main() -> int:
    failed = 0
    for name, fn in sorted(globals().items()):
        if name.startswith("check_") and callable(fn):
            try:
                fn()
                print(f"[zdz-check] ok   {name}")
            except Exception:
                failed += 1
                print(f"[zdz-check] FAIL {name}")
                traceback.print_exc()
    return failed


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
