"""Kontroly knihovny zdz_common (běží uvnitř Blenderu).

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_builder.py

Každá funkce `check_*` je jedna kontrola; selhání = výjimka, výsledek = exit code.
"""
import sys
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

from zdz_common import Builder, reset_scene, validate_meta  # noqa: E402


def check_parts_become_separate_child_objects():
    reset_scene()
    b = Builder()
    with b.part("Floor_0"):
        b.box((0, 0, 1), (2, 2, 2), "beton")
    with b.part("Roof"):
        b.box((0, 0, 2.5), (2, 2, 1), "strecha_taska")
    root = b.to_object("dum")
    names = sorted(c.name for c in root.children)
    assert names == ["Floor_0", "Roof"], names
    assert all(c.type == "MESH" for c in root.children)


def check_without_parts_stays_single_mesh():
    reset_scene()
    b = Builder()
    b.box((0, 0, 1), (2, 2, 2), "beton")
    obj = b.to_object("jednoduchy")
    assert obj.type == "MESH" and not obj.children


def check_convex_faces_point_away_from_center():
    reset_scene()
    b = Builder()
    # klín (hranol střechy): 6 bodů, 5 ploch
    pts = [(-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0), (-1, 0, 1), (1, 0, 1)]
    faces = [(0, 1, 2, 3), (0, 1, 5, 4), (2, 3, 4, 5), (0, 3, 4), (1, 2, 5)]
    b.convex(pts, faces, "strecha_taska")
    obj = b.to_object("klin")
    center = sum((Vector(p) for p in pts), Vector()) / len(pts)
    for poly in obj.data.polygons:
        outward = Vector(poly.center) - center
        assert poly.normal.dot(outward) > 0, f"plocha {poly.index} míří dovnitř"


def _meta(**over):
    meta = {
        "asset": "x", "footprint": {"width": 9.0, "depth": 8.0}, "floor_height": 2.8, "floors": 2,
        "doors": [{"id": "front", "kind": "entrance", "floor": 0, "pos": [0.0, -4.0], "facing": "-y", "width": 1.0}],
    }
    meta.update(over)
    return meta


def check_validate_meta_accepts_good_data():
    validate_meta(_meta(), ["Floor_0", "Floor_1", "Roof"])


def check_validate_meta_rejects_floor_count_mismatch():
    try:
        validate_meta(_meta(floors=3), ["Floor_0", "Floor_1", "Roof"])
    except ValueError:
        return
    raise AssertionError("měla selhat: floors=3, ale části jsou jen dvě")


def check_validate_meta_rejects_door_outside_footprint():
    bad = _meta(doors=[{"id": "front", "kind": "entrance", "floor": 0, "pos": [20.0, 0.0], "facing": "+x", "width": 1.0}])
    try:
        validate_meta(bad, ["Floor_0", "Floor_1", "Roof"])
    except ValueError:
        return
    raise AssertionError("měla selhat: dveře mimo půdorys")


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
    print(f"[zdz-check] {len(checks)} kontrol, {failed} selhalo")
    sys.exit(1 if failed else 0)


main()
