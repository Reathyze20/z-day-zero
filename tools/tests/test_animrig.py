"""Testy čisté logiky ovládacího rigu a klipu ruční animace (art/blender/lib/zdz_animrig.py).
Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import math
import random
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "art" / "blender" / "lib"))
import zdz_animrig as ar  # noqa: E402


def stavbar_joints() -> dict:
    """Kopie `stavbar_zombie._joints()` (generátor potřebuje bpy); shodu hlídá check_animrig.py."""
    j = {
        "pelvis": ((0, -0.02, 0.92), (0, -0.02, 1.0)),
        "spine": ((0, -0.02, 1.0), (0, -0.03, 1.18)),
        "chest": ((0, -0.03, 1.18), (0, -0.01, 1.48)),
        "head": ((0, -0.01, 1.48), (0, 0.08, 1.80)),
    }
    for side, sx in (("r", 1), ("l", -1)):
        shoulder, elbow = (sx * 0.27, -0.05, 1.40), (sx * 0.40, -0.06, 1.10)
        wrist, hand_end = (sx * 0.46, 0.03, 0.85), (sx * 0.48, 0.06, 0.66)
        hip, knee = (sx * 0.13, -0.01, 0.92), (sx * 0.17, 0.0, 0.50)
        ankle, toe = (sx * 0.20, -0.04, 0.08), (sx * 0.21, 0.13, 0.03)
        j[f"upper_arm_{side}"] = (shoulder, elbow)
        j[f"forearm_{side}"] = (elbow, wrist)
        j[f"hand_{side}"] = (wrist, hand_end)
        j[f"thigh_{side}"] = (hip, knee)
        j[f"shin_{side}"] = (knee, ankle)
        j[f"foot_{side}"] = (ankle, toe)
    return j


def rest_basis(head, tail):
    """Klidová matice kosti jako v Blenderu (osa Y podél kosti, roll 0 stačí pro test)."""
    y = ar.v_sub(tail, head)
    n = ar.v_len(y)
    y = ar.v_scale(y, 1 / n)
    up = (0.0, 0.0, 1.0) if abs(y[2]) < 0.9 else (0.0, 1.0, 0.0)
    x = (y[1] * up[2] - y[2] * up[1], y[2] * up[0] - y[0] * up[2], y[0] * up[1] - y[1] * up[0])
    x = ar.v_scale(x, 1 / ar.v_len(x))
    z = (x[1] * y[2] - x[2] * y[1], x[2] * y[0] - x[0] * y[2], x[0] * y[1] - x[1] * y[0])
    return tuple(tuple((x, y, z)[c][r] for c in range(3)) for r in range(3))  # sloupce x, y, z


def random_pose(rng: random.Random) -> dict:
    rot = {}
    for name in ar.GAME_BONE_NAMES:
        m = ar.euler_xyz(*(rng.uniform(-0.6, 0.6) for _ in range(3)))
        rot[name] = ar.quat_from_mat(m)
    return {"rot": rot, "pelvis_loc": (rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.05))}


def posed_matrices(joints: dict, pose: dict, travel=(0.0, 0.0, 0.0)) -> tuple[dict, dict]:
    """Klid a póza herních kostí v prostoru armatury, jak je přečte Blender (R = W · Rklid)."""
    rest = {b: (rest_basis(*joints[b]), joints[b][0]) for b in ar.GAME_BONE_NAMES}
    world = {}
    out = ar.fk(joints, pose)
    posed = {}
    for name, parent in ar.GAME_BONES:
        r = ar.mat_from_quat(pose["rot"][name])
        world[name] = r if parent is None else ar.m_mul(world[parent], r)
        posed[name] = (ar.m_mul(world[name], rest[name][0]), ar.v_add(out[name][0], travel))
    return rest, posed


def q_close(tc: unittest.TestCase, a, b, tol=1e-6):
    tc.assertLess(ar.quat_angle(a, b), tol, f"{a} != {b}")


class LayoutTest(unittest.TestCase):
    def setUp(self):
        self.j = stavbar_joints()
        self.lay = ar.control_layout(self.j)

    def test_all_controls_present(self):
        for name in ar.CONTROLS + ("MCH_foot_l", "MCH_foot_r"):
            self.assertIn(name, self.lay)

    def test_no_name_clash_with_game_bones(self):
        self.assertFalse(set(self.lay) & set(ar.GAME_BONE_NAMES))

    def test_controls_point_forward_horizontally(self):
        # Lokální osy ovladačů = osy modelu: kost míří do +Y a leží vodorovně.
        for name in ar.CONTROLS:
            head, tail, _p = self.lay[name]
            d = ar.v_sub(tail, head)
            self.assertAlmostEqual(d[0], 0.0)
            self.assertAlmostEqual(d[2], 0.0)
            self.assertGreater(d[1], 0.0, name)

    def test_feet_on_ground_under_heel(self):
        for s in ("l", "r"):
            heel, _t, parent = self.lay[f"CTRL_foot_{s}"]
            ankle = self.j[f"foot_{s}"][0]
            self.assertEqual(heel[2], 0.0)
            self.assertLess(heel[1], ankle[1])
            self.assertAlmostEqual(heel[0], ankle[0])
            self.assertIsNone(parent, "chodidlo musí být ve světě, ne pod kořenem")

    def test_mch_foot_matches_game_foot(self):
        for s in ("l", "r"):
            h, t, parent = self.lay[f"MCH_foot_{s}"]
            self.assertEqual((h, t), tuple(self.j[f"foot_{s}"]))
            self.assertEqual(parent, f"CTRL_toe_{s}")

    def test_knee_pole_in_front_of_knee(self):
        for s in ("l", "r"):
            pole = self.lay[f"CTRL_knee_{s}"][0]
            knee = self.j[f"shin_{s}"][0]
            self.assertGreater(pole[1], knee[1] + 0.3)
            self.assertAlmostEqual(pole[2], knee[2])

    def test_body_at_pelvis_under_root(self):
        head, _t, parent = self.lay["CTRL_body"]
        self.assertEqual(head, self.j["pelvis"][0])
        self.assertEqual(parent, "CTRL_root")

    def test_sides_mirror(self):
        for base in ("CTRL_foot", "CTRL_toe", "CTRL_knee"):
            l, r = self.lay[f"{base}_l"][0], self.lay[f"{base}_r"][0]
            self.assertAlmostEqual(l[0], -r[0])
            self.assertAlmostEqual(l[1], r[1])


class MirrorTest(unittest.TestCase):
    def test_names(self):
        self.assertEqual(ar.mirror_name("CTRL_foot_l"), "CTRL_foot_r")
        self.assertEqual(ar.mirror_name("upper_arm_r"), "upper_arm_l")
        self.assertEqual(ar.mirror_name("CTRL_body"), "CTRL_body")

    def test_mirror_twice_is_identity(self):
        self.assertEqual(ar.mirror_loc(ar.mirror_loc((0.1, 0.2, 0.3))), (0.1, 0.2, 0.3))
        self.assertEqual(ar.mirror_euler(ar.mirror_euler((0.1, 0.2, 0.3))), (0.1, 0.2, 0.3))

    def test_mirror_euler_matches_mirrored_matrix(self):
        # zrcadlení S·R·S (S = převrácení X) = Euler s opačným Y a Z
        s = ((-1, 0, 0), (0, 1, 0), (0, 0, 1))
        r = (0.3, -0.5, 0.7)
        want = ar.m_mul(s, ar.m_mul(ar.euler_xyz(*r), s))
        got = ar.euler_xyz(*ar.mirror_euler(r))
        for i in range(3):
            for k in range(3):
                self.assertAlmostEqual(want[i][k], got[i][k])

    def test_half_target(self):
        self.assertEqual(ar.half_target(0, 52, 0.8), (26, 0.4))
        f, dy = ar.half_target(30, 52, 0.8)
        self.assertEqual(f, 4)
        self.assertAlmostEqual(dy, -0.4)


class MathTest(unittest.TestCase):
    def test_quat_roundtrip(self):
        rng = random.Random(3)
        for _ in range(50):
            m = ar.euler_xyz(*(rng.uniform(-3, 3) for _ in range(3)))
            back = ar.mat_from_quat(ar.quat_from_mat(m))
            for i in range(3):
                for k in range(3):
                    self.assertAlmostEqual(m[i][k], back[i][k], places=9)

    def test_euler_order_matches_blender(self):
        # Blender XYZ: nejdřív X, potom Y, potom Z (matice Rz·Ry·Rx).
        m = ar.euler_xyz(math.pi / 2, 0, math.pi / 2)
        v = ar.m_vec(m, (0.0, 1.0, 0.0))  # Y → (X o 90°) Z → (Z o 90°) Z
        for a, b in zip(v, (0.0, 0.0, 1.0)):
            self.assertAlmostEqual(a, b)

    def test_quat_angle(self):
        q = ar.quat_from_mat(ar.euler_xyz(0.3, 0, 0))
        self.assertAlmostEqual(ar.quat_angle(q, (1, 0, 0, 0)), 0.3)
        self.assertAlmostEqual(ar.quat_angle(q, tuple(-c for c in q)), 0.0, places=6)


class PoseTest(unittest.TestCase):
    def setUp(self):
        self.j = stavbar_joints()

    def test_rest_is_identity(self):
        rest, posed = posed_matrices(self.j, {"rot": {b: (1, 0, 0, 0) for b in ar.GAME_BONE_NAMES},
                                               "pelvis_loc": (0, 0, 0)})
        pose = ar.pose_from_matrices(rest, posed)
        for b in ar.GAME_BONE_NAMES:
            q_close(self, pose["rot"][b], (1, 0, 0, 0))
        self.assertEqual(pose["pelvis_loc"], (0.0, 0.0, 0.0))

    def test_roundtrip_random_poses(self):
        rng = random.Random(7)
        for _ in range(20):
            want = random_pose(rng)
            rest, posed = posed_matrices(self.j, want)
            got = ar.pose_from_matrices(rest, posed)
            for b in ar.GAME_BONE_NAMES:
                q_close(self, got["rot"][b], want["rot"][b])
            for a, c in zip(got["pelvis_loc"], want["pelvis_loc"]):
                self.assertAlmostEqual(a, c)

    def test_travel_is_removed(self):
        want = random_pose(random.Random(11))
        rest, posed = posed_matrices(self.j, want, travel=(0.0, 0.43, 0.0))
        got = ar.pose_from_matrices(rest, posed, travel=(0.0, 0.43, 0.0))
        for a, c in zip(got["pelvis_loc"], want["pelvis_loc"]):
            self.assertAlmostEqual(a, c)

    def test_travel_at_linear(self):
        p = ar.travel_at((0, 0, 0), (0, 0.866, 0), 26, 0, 52)
        self.assertAlmostEqual(p[1], 0.433)
        self.assertAlmostEqual(ar.travel_at((0, 0, 0), (0, 1, 0), 52, 0, 52)[1], 1.0)

    def test_loop_offset_local_of_forward_bone(self):
        # Ovladač míří do +Y vodorovně: lokální osy = osy modelu, posun se nemění.
        lay = ar.control_layout(self.j)
        h, t, _p = lay["CTRL_root"]
        off = ar.loop_offset_local(rest_basis(h, t), (0, 0.87, 0))
        for a, b in zip(off, (0, 0.87, 0)):
            self.assertAlmostEqual(a, b)


def planted_walk(n=52, step=0.866, slide_l=0.0):
    """Kotníky ve světě pro jednoduchou chůzi: levá dopadá v 0, pravá v n/2, opora 60 %."""
    duty = 0.6
    out = {"l": [], "r": []}
    for side, phase in (("l", 0.0), ("r", 0.5)):
        for f in range(n):
            u = (f / n - phase) % 1.0
            base = phase * step
            if u < duty:  # na zemi: stojí (případně klouže o slide_l)
                y = base + (slide_l * u / duty if side == "l" else 0.0)
                z = 0.08
            else:  # přenos: dopředu o dva kroky (dvojkrok) a nahoru
                s = (u - duty) / (1 - duty)
                y = base + (slide_l if side == "l" else 0.0) + 2 * step * s
                z = 0.2
            out[side].append((0.2 if side == "r" else -0.2, y, z))
    return out


class SlideTest(unittest.TestCase):
    def test_contact_intervals(self):
        self.assertEqual(ar.contact_intervals([0, 0, 1, 1, 0], 0.5), [(0, 2), (4, 5)])
        self.assertEqual(ar.contact_intervals([1, 1], 0.5), [])

    def test_planted_foot_does_not_slide(self):
        feet = planted_walk()
        w, _where = ar.worst_slide({"ankle_l": feet["l"], "ankle_r": feet["r"]},
                                   {"ankle_l": 0.08, "ankle_r": 0.08})
        self.assertLess(w, 1e-9)

    def test_sliding_foot_is_reported(self):
        feet = planted_walk(slide_l=0.05)
        w, where = ar.worst_slide({"ankle_l": feet["l"], "ankle_r": feet["r"]},
                                  {"ankle_l": 0.08, "ankle_r": 0.08})
        self.assertGreater(w, 0.04)
        self.assertIn("ankle_l", where)

    def test_strike_frame(self):
        z = [0.08] * 10 + [0.2] * 5 + [0.08] * 5
        self.assertEqual(ar.strike_frame(z, 0.09), 15)
        self.assertIsNone(ar.strike_frame([0.2] * 5, 0.09))
        # dopad přes šev smyčky: poslední snímek ve vzduchu, první na zemi
        self.assertEqual(ar.strike_frame([0.08, 0.08, 0.2], 0.09), 0)

    def test_rotate(self):
        self.assertEqual(ar.rotate([1, 2, 3, 4], 1), [2, 3, 4, 1])
        self.assertEqual(ar.rotate([1, 2, 3, 4], -1), [4, 1, 2, 3])

    def test_pass_phase_in_place(self):
        n = 52
        # klip na místě: levá stojí a jede dozadu, pravá ji v polovině opory míjí zezadu
        ankle_l, ankle_r = [], []
        for f in range(n):
            u = f / n
            ankle_l.append((-0.2, 0.3 - 0.6 * u, 0.08) if u < 0.6 else (-0.2, 0.0, 0.2))
            ankle_r.append((0.2, -0.3 + 0.9 * u, 0.15) if u < 0.6 else (0.2, 0.0, 0.08))
        ph = ar.pass_phase(ankle_l, ankle_r, 0.09)
        self.assertIsNotNone(ph)
        self.assertAlmostEqual(ph, 0.4, delta=0.03)


class ClipFileTest(unittest.TestCase):
    def setUp(self):
        self.j = stavbar_joints()
        rng = random.Random(5)
        self.poses = [random_pose(rng) for _ in range(8)]

    def test_roundtrip(self):
        clip = ar.make_clip("walk_rucni", self.poses, 1.0, self.j, cycles=1, slide=0.004)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "a" / "clip.json"
            ar.write_clip(path, clip)
            back = ar.read_clip(path)
        self.assertEqual(back["frames"], 8)
        self.assertEqual(back["clip"], "walk_rucni")
        self.assertEqual(back["slide"], 0.004)
        for a, b in zip(back["poses"], self.poses):
            for bone in ar.GAME_BONE_NAMES:
                q_close(self, a["rot"][bone], b["rot"][bone], 1e-5)
        self.assertAlmostEqual(ar.rest_mismatch(back, self.j), 0.0)

    def test_rejects_bad_clips(self):
        good = ar.make_clip("walk_rucni", self.poses, 1.0, self.j)
        bad = [dict(good, format="x"), dict(good, fps=30), dict(good, frames=7),
               dict(good, poses=good["poses"][:2], frames=2)]
        missing = dict(good, poses=[dict(p, rot={k: v for k, v in p["rot"].items() if k != "head"})
                                    for p in good["poses"]])
        bad.append(missing)
        unnorm = dict(good, poses=[dict(good["poses"][0], rot=dict(good["poses"][0]["rot"], head=[2, 0, 0, 0]))]
                      + good["poses"][1:])
        bad.append(unnorm)
        for clip in bad:
            with self.assertRaises(ValueError):
                ar.validate_clip(clip)

    def test_rest_mismatch(self):
        clip = ar.make_clip("walk_rucni", self.poses, 1.0, self.j)
        other = dict(self.j, head=((0, -0.01, 1.50), (0, 0.08, 1.80)))
        self.assertAlmostEqual(ar.rest_mismatch(clip, other), 0.02)

    def test_seam_error(self):
        self.assertAlmostEqual(ar.seam_error(self.poses[0], self.poses[0]), 0.0, places=6)
        self.assertGreater(ar.seam_error(self.poses[0], self.poses[1]), 0.1)


class OneshotTest(unittest.TestCase):
    def test_clip_names_walk_unchanged(self):
        n = ar.clip_names("walk")
        self.assertEqual((n["clip"], n["json"], n["blend"], n["oneshot"]),
                         ("walk_rucni", "stavbar_walk_rucni.json", "stavbar_walk.blend", False))

    def test_clip_names_lunge(self):
        n = ar.clip_names("lunge")
        self.assertEqual((n["clip"], n["action"], n["json"], n["blend"], n["oneshot"]),
                         ("lunge_rucni", "stavbar_lunge_rucni", "stavbar_lunge_rucni.json",
                          "stavbar_lunge.blend", True))

    def test_oneshot_frames_minimum(self):
        self.assertEqual(ar.check_oneshot_frames(36), 36)
        with self.assertRaises(ValueError):
            ar.check_oneshot_frames(ar.MIN_ONESHOT_FRAMES - 1)

    def test_lunge_keys_split_60_40(self):
        keys = ar.lunge_keys(36)
        frames = [f for _n, f in keys]
        self.assertEqual(frames[0], 0)
        self.assertEqual(frames[-1], 35)
        self.assertEqual(frames, sorted(frames))
        self.assertEqual(len(set(frames)), len(frames))
        windup = dict(keys)["nápřah"]
        self.assertAlmostEqual(windup / 35, ar.LUNGE_SPLIT, delta=0.03)

    def test_jump_error_zero_for_same_pose(self):
        pose = {"rot": {b: (1.0, 0.0, 0.0, 0.0) for b in ar.GAME_BONE_NAMES}, "pelvis_loc": (0.0, 0.0, 0.0)}
        self.assertEqual(ar.jump_error(pose, pose), 0.0)
        moved = dict(pose, pelvis_loc=(0.0, 0.0, -0.1))
        self.assertGreater(ar.jump_error(moved, pose), ar.JUMP_OK)

    def test_loop_flag_validated(self):
        j = stavbar_joints()
        pose = {"rot": {b: (1.0, 0.0, 0.0, 0.0) for b in ar.GAME_BONE_NAMES}, "pelvis_loc": (0.0, 0.0, 0.0)}
        clip = ar.make_clip("lunge_rucni", [pose] * 12, 0.0, j, loop=False)
        ar.validate_clip(clip)
        clip["loop"] = "ne"
        with self.assertRaises(ValueError):
            ar.validate_clip(clip)


if __name__ == "__main__":
    unittest.main()
