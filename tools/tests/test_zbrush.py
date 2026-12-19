"""Testy čisté logiky předávky přes ZBrush (art/blender/lib/zdz_zbrush.py).
Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "art" / "blender" / "lib"))
import zdz_zbrush as zb  # noqa: E402


def box(height: float = 1.8, scale: float = 1.0) -> zb.ObjMesh:
    """Kvádr v osách OBJ (Y nahoru), spodní polovina skupina `pants`, horní `jacket`:
    8 vrcholů dole, 4 nahoře, boky z quadů."""
    w, d = 0.4 * scale, 0.2 * scale
    h = height * scale
    verts = []
    for y in (0.0, h / 2, h):
        verts += [(-w, y, -d), (w, y, -d), (w, y, d), (-w, y, d)]
    faces, groups = [], []
    for ring, group in ((0, "pants"), (1, "jacket")):
        a, b = ring * 4, ring * 4 + 4
        for k in range(4):
            faces.append((a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k))
            groups.append(group)
    faces.append((3, 2, 1, 0))
    groups.append("pants")
    faces.append((8, 9, 10, 11))
    groups.append("jacket")
    return zb.ObjMesh(verts, faces, groups)


class AxesTest(unittest.TestCase):
    def test_game_obj_roundtrip(self):
        v = (0.1, 0.2, 1.7)
        self.assertEqual(zb.obj_to_game(zb.game_to_obj(v)), v)

    def test_obj_up_is_game_z_and_obj_front_is_game_y(self):
        self.assertEqual(zb.obj_to_game((0.0, 1.0, 0.0)), (-0.0, 0.0, 1.0))   # Y nahoru → Z
        self.assertEqual(zb.obj_to_game((0.0, 0.0, 1.0))[1], 1.0)            # +Z (dopředu) → +Y

    def test_normalize_puts_feet_on_ground_and_scales_height(self):
        verts = [(1.0, 2.0, 5.0), (3.0, 4.0, 6.0)]
        scale, offset = zb.normalize(verts, 1.8)
        out = zb.apply_transform(verts, scale, offset)
        lo, hi = zb.bounds(out)
        self.assertAlmostEqual(lo[2], 0.0)
        self.assertAlmostEqual(hi[2], 1.8)
        self.assertAlmostEqual(lo[0] + hi[0], 0.0)
        self.assertAlmostEqual(lo[1] + hi[1], 0.0)

    def test_check_upright_rejects_lying_figure(self):
        zb.check_upright([zb.obj_to_game(v) for v in box().verts])
        lying = [(x, z, y) for x, y, z in box().verts]               # Y a Z prohozené
        with self.assertRaises(ValueError):
            zb.check_upright([zb.obj_to_game(v) for v in lying])


class ObjTest(unittest.TestCase):
    def test_format_parse_roundtrip_keeps_groups_and_order(self):
        mesh = box()
        text = zb.format_obj(mesh, header=["test"], vertex_colors=[(255, 128, 0)] * len(mesh.verts))
        self.assertIn("#MRGB ffff8000", text)
        back = zb.parse_obj(text)
        self.assertEqual(back.faces, mesh.faces)
        self.assertEqual(back.groups, mesh.groups)
        for a, b in zip(back.verts, mesh.verts):
            for p, q in zip(a, b):
                self.assertAlmostEqual(p, q, places=5)

    def test_parse_handles_uv_normals_and_negative_indices(self):
        text = "v 0 0 0\nv 1 0 0\nv 0 1 0\nvt 0 0\ng arm\nf 1/1/1 2/1/1 -1/1/1\n"
        mesh = zb.parse_obj(text)
        self.assertEqual(mesh.faces, [(0, 1, 2)])
        self.assertEqual(mesh.groups, ["arm"])

    def test_parse_rejects_bad_index_and_empty(self):
        with self.assertRaises(ValueError):
            zb.parse_obj("v 0 0 0\nf 1 2 3\n")
        with self.assertRaises(ValueError):
            zb.parse_obj("v 0 0 0\n")

    def test_mrgb_lines_split_by_64(self):
        lines = zb.mrgb_lines([(0, 0, 0)] * 65)
        self.assertEqual(len(lines), 2)
        self.assertEqual(len(lines[0].split()[1]), 64 * 8)


class TopologyTest(unittest.TestCase):
    def test_same_mesh_with_reordered_and_rotated_faces_matches(self):
        human = box()
        zombie = zb.ObjMesh(list(human.verts), [f[1:] + f[:1] for f in reversed(human.faces)],
                            list(reversed(human.groups)))
        order = zb.match_topology(human, zombie)
        n = len(human.faces)
        self.assertEqual(order, [n - 1 - i for i in range(n)])

    def test_different_vertex_count_is_error(self):
        human = box()
        zombie = zb.ObjMesh(human.verts + [(0.0, 0.0, 0.0)], list(human.faces), list(human.groups))
        with self.assertRaisesRegex(zb.TopologyError, "počet vrcholů"):
            zb.match_topology(human, zombie)

    def test_different_face_count_is_error(self):
        human = box()
        zombie = zb.ObjMesh(list(human.verts), human.faces[:-1], human.groups[:-1])
        with self.assertRaisesRegex(zb.TopologyError, "počet ploch"):
            zb.match_topology(human, zombie)

    def test_swapped_vertex_order_is_error(self):
        human = box()
        perm = list(range(len(human.verts)))
        perm[0], perm[5] = perm[5], perm[0]
        zombie = zb.ObjMesh([human.verts[i] for i in perm],
                            [tuple(perm.index(i) for i in f) for f in human.faces], list(human.groups))
        with self.assertRaisesRegex(zb.TopologyError, "README"):
            zb.match_topology(human, zombie)

    def test_max_shift(self):
        d, at = zb.max_shift([(0, 0, 0), (1, 1, 1)], [(0, 0, 0.1), (1, 1, 1.5)])
        self.assertAlmostEqual(d, 0.5)
        self.assertEqual(at, 1)


class TriangulateTest(unittest.TestCase):
    def test_quad_splits_along_shorter_diagonal(self):
        verts = [(0, 0, 0), (1, 0, 0), (2, 1, 0), (0, 1, 0)]   # úhlopříčka 1-3 je kratší
        tris, src = zb.triangulate([(0, 1, 2, 3)], verts)
        self.assertEqual(tris, [(0, 1, 3), (1, 2, 3)])
        self.assertEqual(src, [0, 0])

    def test_ngon_fan_and_source_index(self):
        tris, src = zb.triangulate([(0, 1, 2), (0, 1, 2, 3, 4)], [(0, 0, 0)] * 5)
        self.assertEqual(len(tris), 4)
        self.assertEqual(src, [0, 1, 1, 1])

    def test_quad_avoids_triangle_that_already_exists(self):
        verts = [(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)]
        faces = [(0, 1, 2, 3), (2, 1, 0)]                      # kratší by zdvojila (0, 1, 2)
        tris, _src = zb.triangulate(faces, verts)
        keys = [frozenset(t) for t in tris]
        self.assertEqual(len(keys), len(set(keys)))

    def test_used_vertices_drop_loose(self):
        self.assertEqual(zb.used_vertices([(3, 1, 2)]), [1, 2, 3])


class GroupsTest(unittest.TestCase):
    def test_group_colors_maps_every_face(self):
        mesh = box()
        colors = zb.group_colors(mesh.groups, {"pants": "kalhoty_seda", "jacket": "bunda_modra"}, "t")
        self.assertEqual(colors[0], "kalhoty_seda")
        self.assertEqual(colors[-1], "bunda_modra")

    def test_group_colors_lists_missing_groups_with_position(self):
        mesh = box()
        summary = zb.group_summary(mesh, [zb.obj_to_game(v) for v in mesh.verts])
        with self.assertRaisesRegex(ValueError, r"'jacket' \(5 ploch, těžiště z = 1\.\d\d m\)"):
            zb.group_colors(mesh.groups, {"pants": "kalhoty_seda"}, "t", summary)

    def test_clean_islands_merges_small_but_keeps_listed(self):
        faces = [(0, 1, 2), (1, 2, 3), (2, 3, 4), (3, 4, 5), (4, 5, 6)]
        adj = zb.face_adjacency(faces)
        keys = ["a", "a", "b", "a", "a"]
        self.assertEqual(zb.clean_islands(keys, adj, 2), ["a"] * 5)
        self.assertEqual(zb.clean_islands(keys, adj, 2, keep={"b"}), keys)

    def test_diffuse_averages_with_neighbours(self):
        adj = [[1], [0]]
        out = zb.diffuse([[1.0, 0.0], [0.0, 1.0]], adj, 1)
        self.assertEqual(out, [[0.5, 0.5], [0.5, 0.5]])

    def test_vertex_majority(self):
        maj = zb.vertex_majority([(0, 1, 2), (1, 2, 3), (2, 3, 4)], ["a", "b", "b"], 6)
        self.assertEqual(maj, ["a", "a", "b", "b", "b", None])

    def test_suggest_groups_by_position_ignores_names_and_scale(self):
        ref = box()
        exported = box(scale=10.0)                    # jiné měřítko exportu
        exported.groups = ["Group1" if g == "pants" else "Group2" for g in exported.groups]
        out = zb.suggest_groups(ref, exported)
        self.assertEqual(out["Group1"][0], "pants")
        self.assertEqual(out["Group2"][0], "jacket")
        self.assertGreaterEqual(out["Group1"][1], 0.8)


if __name__ == "__main__":
    unittest.main()
