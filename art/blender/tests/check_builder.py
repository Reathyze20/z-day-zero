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


def check_frustum_faces_point_away_from_center():
    reset_scene()
    b = Builder()
    b.frustum((0, 0), 0, 1, (2, 2), (1, 1), "beton")
    obj = b.to_object("jehlan")
    assert len(obj.data.polygons) == 6
    for poly in obj.data.polygons:
        assert poly.normal.dot(Vector(poly.center) - Vector((0, 0, 0.5))) > 0


def check_rotated_turns_only_inner_geometry():
    reset_scene()
    import math
    b = Builder()
    b.box((0, 0, 0.5), (1, 1, 1), "beton")
    with b.rotated((0, 0, 0), "X", math.pi / 2):
        b.box((0, 0, 1.0), (0.2, 0.2, 0.2), "beton")   # nahoře -> po otočení o 90° kolem X leží na -Y
    obj = b.to_object("otoceny")
    ys = [v.co.y for v in obj.data.vertices]
    assert min(ys) < -0.9, min(ys)


def check_rigged_parts_get_vertex_groups_and_armature_modifier():
    import zdz_rig as rig
    reset_scene()
    b = Builder()
    arm = rig.make_armature()
    b.skeleton = arm
    with b.part("pelvis"):
        b.box((0, 0, 0.95), (0.3, 0.2, 0.2), "dziny_modre")
    with b.part("head"):
        b.box((0, 0, 1.65), (0.2, 0.2, 0.25), "kuze")
    root = b.to_object("postava_test")
    assert root.type == "ARMATURE" and len(root.data.bones) == len(rig.BONE_NAMES)
    kids = {c.name: c for c in root.children}
    assert set(kids) == {"mesh_pelvis", "mesh_head"}, sorted(kids)
    for bone, mesh in (("pelvis", kids["mesh_pelvis"]), ("head", kids["mesh_head"])):
        assert [g.name for g in mesh.vertex_groups] == [bone]
        assert mesh.modifiers[0].type == "ARMATURE" and mesh.modifiers[0].object is root
    try:
        b2 = Builder()
        b2.skeleton = rig.make_armature()
        with b2.part("neexistuje"):
            b2.box((0, 0, 0), (1, 1, 1), "beton")
        b2.to_object("x")
    except ValueError:
        pass
    else:
        raise AssertionError("díl bez kosti musí selhat")


def check_leg_ik_reaches_target():
    import math
    import zdz_rig as rig
    for x, dz in ((0.0, 0.8), (0.3, 0.7), (-0.4, 0.7), (0.45, 0.6)):
        thigh, shin = rig.leg_ik(x, dz)
        ax = rig.THIGH_LEN * math.sin(thigh) + rig.SHIN_LEN * math.sin(thigh + shin)
        az = rig.THIGH_LEN * math.cos(thigh) + rig.SHIN_LEN * math.cos(thigh + shin)
        assert abs(ax - x) < 1e-6 and abs(az - dz) < 1e-6, (x, dz, ax, az)


def check_glow_material_only_where_faces_glow():
    reset_scene()
    b = Builder()
    b.box((0, 0, 0.5), (1, 1, 1), "beton")
    plain = b.to_object("bez_oci")
    assert [m.name for m in plain.data.materials] == ["ZDZ_Palette"], plain.data.materials[:]
    reset_scene()
    b = Builder()
    b.box((0, 0, 0.5), (1, 1, 1), "beton")
    with b.glowing():
        b.box((0, 0, 1.2), (0.1, 0.1, 0.1), "oci_zare")
    lit = b.to_object("s_ocima")
    names = [m.name for m in lit.data.materials]
    assert names == ["ZDZ_Palette", "ZDZ_Glow"], names
    glowing = sum(1 for f in lit.data.polygons if f.material_index == 1)
    assert glowing == 6, glowing  # jen 6 stěn kostky očí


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
