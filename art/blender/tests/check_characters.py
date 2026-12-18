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
}
# Nesmyčkové klipy zombie (P1a, docs/design/animace.md).
ONESHOTS = {"fall_back", "fall_fwd", "getup_back", "getup_belly", "stagger_back", "stagger_fwd"}
for _name in ("zombie_zakladni", "stavbar_zombie"):
    CLIPS[_name] = CLIPS[_name] | ONESHOTS
LOOPS = {"idle", "sneak", "walk", "run", "shamble"} | VARIANTS
# Minimální délka smyčky zombie v sekundách (pravidlo 39), platí i pro variantu b.
LOOP_MIN_S = {"idle": 6.0, "shamble": 3.0, "walk": 3.0, "run": 2.0}
SEAM_ROT_TOL = 0.05   # rad na kost (pravidlo 49)
SEAM_LOC_TOL = 0.02   # m, posun pánve
# Fáze kroku (pravidlo 47): levá noha dopadá v 0, pravá v 0,5 (zdz_rig.LEFT_STRIKE, RIGHT_STRIKE).
# V dopadu levé (u = 0 smyčky shamble) začíná i končí zapotácení.
LEFT_STRIKE_SHAMBLE = 0.0
STEP_PHASE = {"left": 0.0, "right": 0.5}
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


def check_contact_poses_match():
    """Styčné pózy (pravidlo 49): pád → vstávání → idle, zapotácení ↔ shamble v dopadu levé."""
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
        for shamble in ("shamble", "shamble_b"):
            contact = sample(tr[shamble], LEFT_STRIKE_SHAMBLE)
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
