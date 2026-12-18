"""Kontroly výběru dílů v nástroji na přemalbu (paint_tripo.py), běží uvnitř Blenderu.

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_paint_parts.py

Testovací pás: 4 čtverce (každý 2 trojúhelníky) vedle sebe, za druhým se pás láme o 90° nahoru.
Čtverec 0 má barvu 0, čtverce 1–3 barvu 1. Trojúhelníky čtverce q mají indexy 2q a 2q+1.
"""
import importlib.util
import sys
import traceback
from pathlib import Path

import bpy
import numpy as np

TOOL = Path(__file__).resolve().parents[1] / "setup" / "paint_tripo.py"
_spec = importlib.util.spec_from_file_location("paint_tripo_check", TOOL)
tool = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(tool)  # main() je pod __main__, tady se nespustí


def strip():
    verts = []
    for i in range(5):
        for y in (0.0, 1.0):
            verts.append((float(i), y, 0.0) if i <= 2 else (2.0, y, float(i - 2)))
    faces = []
    for q in range(4):
        a, b, c, d = 2 * q, 2 * q + 2, 2 * q + 3, 2 * q + 1
        faces += [(a, b, c), (a, c, d)]
    mesh = bpy.data.meshes.new("check_strip")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    normals = np.zeros(len(faces) * 3)
    mesh.polygons.foreach_get("normal", normals)
    keys = np.array([0, 0, 1, 1, 1, 1, 1, 1])
    return mesh, normals.reshape(-1, 3), keys


def quads(*qs):
    out = np.zeros(8, bool)
    for q in qs:
        out[2 * q:2 * q + 2] = True
    return out


ALL = np.ones(8, bool)
NO_LIMIT = np.pi


def check_face_pairs_are_faces_sharing_an_edge():
    mesh, _, _ = strip()
    pairs = {tuple(sorted(p)) for p in tool.face_pairs(mesh).tolist()}
    # 4 úhlopříčky uvnitř čtverců + 3 hrany mezi čtverci (hrana b–c trojúhelníku 2q
    # je hrana a–d trojúhelníku 2q+3)
    assert pairs == {(0, 1), (2, 3), (4, 5), (6, 7), (0, 3), (2, 5), (4, 7)}, pairs


def check_part_is_connected_area_of_same_color():
    mesh, normals, keys = strip()
    part = tool.part_faces(2, tool.face_pairs(mesh), keys, normals, NO_LIMIT, ALL)
    assert (part == quads(1, 2, 3)).all(), part


def check_sharp_fold_splits_part():
    mesh, normals, keys = strip()
    part = tool.part_faces(2, tool.face_pairs(mesh), keys, normals, np.radians(45), ALL)
    assert (part == quads(1)).all(), part


def check_without_colors_whole_connected_mesh_is_one_part():
    mesh, normals, _ = strip()
    part = tool.part_faces(7, tool.face_pairs(mesh), None, normals, NO_LIMIT, ALL)
    assert part.all(), part


def check_hidden_faces_are_never_part_and_block_spreading():
    mesh, normals, keys = strip()
    visible = ~quads(2)
    part = tool.part_faces(2, tool.face_pairs(mesh), keys, normals, NO_LIMIT, visible)
    assert (part == quads(1)).all(), part


def check_click_adds_part_or_removes_already_selected_part():
    part = quads(1, 2)
    selected = quads(0)
    added = tool.toggle_part(selected, part, seed=2)
    assert (added == quads(0, 1, 2)).all(), added
    removed = tool.toggle_part(added, part, seed=2)
    assert (removed == quads(0)).all(), removed


def main():
    failed = 0
    checks = [(n, f) for n, f in globals().items() if n.startswith("check_") and callable(f)]
    for name, fn in checks:
        try:
            fn()
            print(f"  ok    {name}")
        except Exception:
            failed += 1
            print(f"  FAIL  {name}")
            traceback.print_exc()
    print(f"[zdz-check] paint_parts: {len(checks)} kontrol, {failed} selhalo")
    sys.exit(1 if failed else 0)


main()
