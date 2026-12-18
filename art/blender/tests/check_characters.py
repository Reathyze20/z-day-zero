"""Kontroly vygenerovaných modelů postav (docs/design/postavy.md, sekce 7).

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_characters.py

Čte JSON chunk z game/assets/models/*.glb (bez bpy). Chybějící .glb se přeskočí
(modely vznikají až buildem), ale když existuje jeden, musí být v pořádku oba.
"""
import json
import struct
import sys
import traceback
from pathlib import Path

MODELS = Path(__file__).resolve().parents[3] / "game" / "assets" / "models"
CLIPS = {
    "postava_hrac": {"idle", "sneak", "walk", "run"},
    "zombie_zakladni": {"idle", "shamble", "run"},
}
MAX_TRIS = 4000  # art-style.md, rozhodnutí režiséra 2026-12-18
EXPECTED_BONES = 16


def read_glb(path: Path) -> dict:
    data = path.read_bytes()
    magic, _version, _length = struct.unpack("<4sII", data[:12])
    assert magic == b"glTF", f"{path.name}: není GLB"
    chunk_len, chunk_type = struct.unpack("<I4s", data[12:20])
    assert chunk_type == b"JSON", f"{path.name}: první chunk není JSON"
    return json.loads(data[20:20 + chunk_len])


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
