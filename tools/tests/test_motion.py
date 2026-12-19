"""Testy čisté logiky převodu pohybů na zdz_rig (art/blender/lib/zdz_motion.py).
Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import math
import random
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "art" / "blender" / "lib"))
import zdz_motion as zm  # noqa: E402

ZDZ_BONES = {"pelvis", "spine", "chest", "head", "upper_arm_r", "forearm_r", "hand_r", "upper_arm_l",
             "forearm_l", "hand_l", "thigh_r", "shin_r", "foot_r", "thigh_l", "shin_l", "foot_l"}


def walk(frames: int, period: int, speed: float = 0.01, still: tuple[int, int] = (0, 0),
         noise: float = 0.0, seed: int = 1) -> list[dict]:
    """Syntetická chůze po −Y: kořen jde rovnoměrně (kromě stání na začátku a na konci),
    chodidla a ruce kmitají s periodou `period` snímků, levá a pravá v protifázi."""
    rng = random.Random(seed)
    out, y = [], 0.0
    for f in range(frames):
        moving = still[0] <= f < frames - still[1]
        if moving:
            y -= speed
        ph = 2 * math.pi * f / period
        amp = 1.0 if moving else 0.0

        def jit():
            return rng.uniform(-noise, noise)
        hips = (0.0, y, 0.5 + 0.02 * amp * math.cos(2 * ph))
        fr = {"Hips": hips}
        for name, sx, sgn in (("Left", 0.1, 1), ("Right", -0.1, -1)):
            fr[f"{name}Foot"] = (sx, y - 0.2 * amp * sgn * math.sin(ph) + jit(), 0.05 + 0.04 * amp * max(0.0, sgn * math.cos(ph)))
            fr[f"{name}Leg"] = (sx, y - 0.1 * amp * sgn * math.sin(ph), 0.27 + jit())
            fr[f"{name}Hand"] = (sx * 2, y + 0.15 * amp * sgn * math.sin(ph) + jit(), 0.5)
        fr["Head"] = (0.0, y - 0.05, 1.0 + jit())
        out.append(fr)
    return out


class MappingTest(unittest.TestCase):
    def test_every_zdz_bone_has_one_source(self):
        self.assertEqual(set(zm.MIXAMO_TO_ZDZ.values()), ZDZ_BONES)
        self.assertEqual(len(zm.MIXAMO_TO_ZDZ), len(ZDZ_BONES))

    def test_fingers_toes_and_ends_are_dropped(self):
        for bone in ("LeftHandIndex1", "RightToeBase", "LeftToe_End", "HeadTop_End", "Neck", "Spine",
                     "LeftShoulder"):
            self.assertNotIn(bone, zm.MIXAMO_TO_ZDZ)

    def test_prefix_is_stripped(self):
        self.assertEqual(zm.mixamo_name("mixamorig:LeftArm"), "LeftArm")
        self.assertEqual(zm.mixamo_name("mixamorig1:Hips"), "Hips")
        self.assertEqual(zm.mixamo_name("Hips"), "Hips")


class QuatTest(unittest.TestCase):
    def test_pow_scales_angle(self):
        q = (math.cos(0.5), math.sin(0.5), 0.0, 0.0)          # 1 rad kolem X
        half = zm.q_pow(q, 0.5)
        self.assertAlmostEqual(zm.q_angle(half, (1, 0, 0, 0)), 0.5, places=6)
        self.assertAlmostEqual(zm.q_angle(zm.q_mul(half, half), q), 0.0, places=6)

    def test_rotate(self):
        q = (math.cos(math.pi / 4), 0.0, 0.0, math.sin(math.pi / 4))  # 90° kolem Z
        v = zm.q_rotate(q, (1.0, 0.0, 0.0))
        for a, b in zip(v, (0.0, 1.0, 0.0)):
            self.assertAlmostEqual(a, b, places=6)


class CycleTest(unittest.TestCase):
    def test_moving_range_skips_start_and_stop(self):
        frames = walk(300, 50, still=(40, 60))
        lo, hi = zm.moving_range([f["Hips"] for f in frames])
        self.assertGreaterEqual(lo, 30)
        self.assertLessEqual(lo, 75)
        self.assertGreaterEqual(hi, 210)
        self.assertLessEqual(hi, 260)

    def test_finds_period_of_clean_cycle(self):
        frames = walk(260, 50)
        start, period, err = zm.find_cycle(zm.pose_features(frames), 10, 250, 30, 80)
        self.assertEqual(period, 50)
        self.assertLess(err, 1e-9)

    def test_finds_cycle_despite_noise(self):
        frames = walk(260, 47, noise=0.01)
        _start, period, _err = zm.find_cycle(zm.pose_features(frames), 10, 250, 30, 80)
        self.assertIn(period, (46, 47, 48))

    def test_single_step_is_not_a_cycle(self):
        """Půlperioda (krok jedné nohy) má levou a pravou prohozenou: smyčka z ní by skákala."""
        frames = walk(260, 60)
        _start, period, _err = zm.find_cycle(zm.pose_features(frames), 10, 250, 20, 80)
        self.assertEqual(period, 60)

    def test_respects_minimum_length(self):
        frames = walk(400, 50)
        _start, period, _err = zm.find_cycle(zm.pose_features(frames), 10, 390, 120)
        self.assertEqual(period % 50, 0)
        self.assertGreaterEqual(period, 120)

    def test_too_short_range_raises(self):
        frames = walk(100, 50)
        with self.assertRaises(ValueError):
            zm.find_cycle(zm.pose_features(frames), 10, 60, 50)

    def test_prefers_matching_part_of_irregular_motion(self):
        """Uprostřed klipu je jiný krok (zakopnutí): smyčka ho nesmí mít na švu."""
        frames = walk(300, 50)
        for f in range(120, 140):
            frames[f]["Head"] = (0.3, frames[f]["Head"][1], 0.8)
        start, period, err = zm.find_cycle(zm.pose_features(frames), 10, 290, 40, 60)
        self.assertEqual(period, 50)
        self.assertLess(err, 1e-9)
        for seam in (start, start + period):
            self.assertFalse(115 <= seam <= 145, f"šev ve snímku {seam}")


class LoopTest(unittest.TestCase):
    def test_in_place_removes_drift(self):
        frames = walk(200, 50, speed=0.02)
        hips = [f["Hips"] for f in frames]
        drift = zm.loop_drift(hips, 20, 100)
        self.assertAlmostEqual(drift[1], -2.0, places=6)
        local = zm.in_place(hips, 20, 100)
        self.assertEqual(len(local), 101)
        for a, b in zip(local[0], local[-1]):
            self.assertAlmostEqual(a, b, places=9)
        self.assertLess(max(abs(p[1]) for p in local), 1e-9)

    def test_heading_turns_drift_to_plus_y(self):
        for drift in ((0.0, -1.0, 0.0), (1.0, 0.0, 0.0), (-0.3, 0.7, 0.0)):
            th = zm.heading_angle(drift)
            q = (math.cos(th / 2), 0.0, 0.0, math.sin(th / 2))
            v = zm.q_rotate(q, drift)
            self.assertAlmostEqual(v[0], 0.0, places=9)
            self.assertGreater(v[1], 0.0)

    def test_blend_seam_vectors_closes_loop(self):
        vals = [(f * 0.1, 0.0, 1.0) for f in range(11)]   # na konci o 1,0 jinde než na začátku
        out = zm.blend_seam_vectors(vals)
        self.assertEqual(len(out), 10)
        step = [out[f + 1][0] - out[f][0] for f in range(9)]
        wrap = out[0][0] - out[-1][0]
        for s in step + [wrap]:
            self.assertAlmostEqual(s, 0.0, places=9)

    def test_blend_seam_heights_keeps_stance(self):
        # Kotník: opora ve výšce 0,08 (snímky 5–14), švih jinde; konec je fázově posunutý,
        # takže výška na švu nesedí o 0,02. Opora se nesmí posunout, smyčka se uzavře.
        z = [0.20, 0.16, 0.12, 0.09, 0.08] + [0.08] * 10 + [0.10, 0.14, 0.18, 0.22, 0.24, 0.22]
        vals = [(0.0, -0.01 * f, h) for f, h in enumerate(z)]
        out = zm.blend_seam_heights(vals)
        n = len(vals) - 1
        self.assertEqual(len(out), n)
        stance = [out[f][2] for f in range(5, 15)]   # opora zůstane rovná (jen celá posunutá)
        self.assertLess(max(stance) - min(stance), 1e-4)
        wrap = vals[n][2] - vals[n - 1][2]          # rychlost švu ze zdroje
        self.assertLess(abs((out[0][2] - out[-1][2]) - wrap), 0.03)
        self.assertAlmostEqual(out[0][1] - out[-1][1], 0.0, delta=0.011)

    def test_blend_seam_scalars_linear_default(self):
        out = zm.blend_seam_scalars([0.0, 1.0, 2.0, 3.0, 4.0])
        self.assertEqual(out, [0.0, 0.0, 0.0, 0.0])

    def test_blend_seam_quats_closes_loop(self):
        n = 20
        vals = [(math.cos(0.01 * f), 0.0, 0.0, math.sin(0.01 * f)) for f in range(n + 1)]
        out = zm.blend_seam_quats(vals)
        self.assertEqual(len(out), n)
        steps = [zm.q_angle(out[f], out[f + 1]) for f in range(n - 1)]
        wrap = zm.q_angle(out[-1], out[0])
        self.assertLess(max(steps + [wrap]), 1e-6)
        self.assertAlmostEqual(zm.q_angle(out[0], vals[0]), 0.0, places=9)

    def test_rotate_loop(self):
        self.assertEqual(zm.rotate_loop([0, 1, 2, 3], 1), [1, 2, 3, 0])
        self.assertEqual(zm.rotate_loop([0, 1, 2, 3], -1), [3, 0, 1, 2])


class PlantTest(unittest.TestCase):
    def test_plant_feet_locks_stance(self):
        # Kotník na místě: 30 snímků opory, kdy klouže 1 mm/snímek proti zemi, pak švih.
        n, speed = 60, 0.6                       # zem jede dozadu 0,01 m/snímek
        track = []
        for f in range(n):
            if 10 <= f < 40:
                track.append((0.0, 0.2 - 0.009 * (f - 10), 0.08))   # klouže o 0,001 m/snímek
            else:
                track.append((0.0, 0.0, 0.15))
        out = zm.plant_feet(track, speed, 0.09, blend=4)
        self.assertEqual(len(out), n)
        ground = [out[f][1] + speed / zm.FPS * f for f in range(10, 40)]
        self.assertLess(max(ground) - min(ground), 1e-9)
        for f in range(n):
            self.assertEqual(out[f][2], track[f][2])            # výška beze změny
        self.assertEqual(out[25][0], 0.0)
        self.assertEqual(out[50], track[50])                    # mimo přechod beze změny

    def test_plant_feet_across_seam(self):
        # Opora přes šev smyčky (snímky 50–59 a 0–9): zámek drží i přes konec smyčky.
        n, speed = 60, 0.6
        track = []
        for f in range(n):
            t = (f - 50) % n                    # čas od začátku opory
            if t < 20:
                track.append((0.0, 0.1 - 0.011 * t, 0.08))
            else:
                track.append((0.0, 0.0, 0.15))
        out = zm.plant_feet(track, speed, 0.09, blend=3)
        step = speed / zm.FPS
        ground = [out[(50 + t) % n][1] + step * t for t in range(20)]
        self.assertLess(max(ground) - min(ground), 1e-9)

    def test_plant_feet_no_stance(self):
        track = [(0.0, 0.0, 0.2)] * 10
        self.assertEqual(zm.plant_feet(track, 1.0, 0.09), track)


class StepTest(unittest.TestCase):
    def test_strikes_and_pass(self):
        n, period = 120, 60
        forward = [0.25 * math.cos(2 * math.pi * (f - 10) / period) for f in range(n)]
        self.assertEqual(zm.strike_frames(forward, 30), [10, 70])
        self.assertIn(zm.pass_frames(forward, 10), (15, 16))   # čtvrt periody, kotník pod pánví

    def test_strike_ignores_small_wobble(self):
        n = 100
        forward = [0.25 * math.cos(2 * math.pi * f / n) + 0.01 * math.sin(2 * math.pi * 9 * f / n)
                   for f in range(n)]
        self.assertEqual(len(zm.strike_frames(forward, 30)), 1)


class SkeletonFamilyTest(unittest.TestCase):
    """Výběr mapy kostí podle jmen zdroje (Mixamo vs. vlastní kostra Tripa)."""

    TRIPO = ["Hips", "Spine1", "Spine2", "Chest", "Neck1", "Neck2", "Head", "Jaw", "LeftEye",
             "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "LeftLeg", "LeftShin",
             "LeftFoot", "LeftToeBase", "RightLeg", "RightShin", "RightFoot"]

    def test_detects_mixamo(self):
        names = ["mixamorig:Hips", "mixamorig:Spine", "mixamorig:LeftUpLeg", "mixamorig:LeftLeg"]
        self.assertEqual(zm.skeleton_family(names), "mixamo")
        self.assertEqual(zm.skeleton_family(["Hips", "LeftUpLeg", "LeftLeg"]), "mixamo")

    def test_detects_tripo(self):
        self.assertEqual(zm.skeleton_family(self.TRIPO), "tripo")

    def test_unknown_skeleton_raises(self):
        with self.assertRaises(ValueError):
            zm.skeleton_family(["root", "bone1", "bone2"])

    def test_tripo_map_covers_every_zdz_bone_once(self):
        mapped = list(zm.TRIPO_TO_ZDZ.values())
        self.assertEqual(sorted(mapped), sorted(ZDZ_BONES))

    def test_tripo_ignores_jaw_eyes_and_ends(self):
        for name in ("Jaw", "LeftEye", "RightEye", "LeftHandThumbEnd", "LeftHandMiddleEnd",
                     "LeftToeBase", "Neck1", "Neck2", "LeftShoulder", "Spine1"):
            self.assertNotIn(name, zm.TRIPO_TO_ZDZ)

    def test_tripo_thigh_is_leg_and_shin_is_shin(self):
        self.assertEqual(zm.TRIPO_TO_ZDZ["LeftLeg"], "thigh_l")
        self.assertEqual(zm.TRIPO_TO_ZDZ["LeftShin"], "shin_l")
        self.assertEqual(zm.TRIPO_TO_ZDZ["RightFoot"], "foot_r")

    def test_canonical_name_unifies_families(self):
        # Tripo `LeftLeg` (stehno) = Mixamo `LeftUpLeg`, Tripo `LeftShin` = Mixamo `LeftLeg`
        self.assertEqual(zm.canonical_name("LeftLeg", "tripo"), "LeftUpLeg")
        self.assertEqual(zm.canonical_name("LeftShin", "tripo"), "LeftLeg")
        self.assertEqual(zm.canonical_name("Chest", "tripo"), "Spine2")
        self.assertEqual(zm.canonical_name("mixamorig:LeftLeg", "mixamo"), "LeftLeg")
        self.assertEqual(zm.canonical_name("Jaw", "tripo"), "Jaw")

    def test_every_tripo_bone_has_tail_rule(self):
        for bone in zm.TRIPO_TO_ZDZ:
            self.assertIn(bone, zm.TRIPO_TAIL)


class OneShotTest(unittest.TestCase):
    """Jednorázové klipy: ořez, posun kořene a jeho odečtení."""

    def test_net_speed_of_in_place_and_travelling(self):
        still = [(0.01 * math.sin(f), 0.0, 1.0) for f in range(120)]
        self.assertLess(zm.net_speed(still), 0.05)
        going = [(0.0, -0.01 * f, 1.0) for f in range(121)]
        self.assertAlmostEqual(zm.net_speed(going), 0.6, places=6)   # 1,2 m za 2 s

    def test_to_model_frame_turns_source_forward_to_plus_y(self):
        # zdroj hledí do −Y, levá strana zdroje je +X; v modelu je dopředu +Y, levá −X
        fx, fy, _ = zm.to_model_frame((0.0, -1.0, 0.0), 0.0)
        self.assertAlmostEqual(fx, 0.0)
        self.assertAlmostEqual(fy, 1.0)
        lx, ly, _ = zm.to_model_frame((1.0, 0.0, 0.0), 0.0)
        self.assertAlmostEqual(lx, -1.0)
        self.assertAlmostEqual(ly, 0.0)

    def test_root_delta_is_measured_between_first_and_last(self):
        pts = [(0.0, -0.1 * f, 1.0) for f in range(11)]
        d = zm.root_delta(pts, 2, 10)
        self.assertAlmostEqual(d[1], -0.8)

    def test_subtracting_delta_leaves_start_and_end_at_zero(self):
        pts = [(0.0, -f * f * 0.01, 1.0) for f in range(21)]   # zrychluje, ne lineární
        flat = zm.in_place(pts, 0, 20)
        self.assertEqual(len(flat), 21)
        for v in (flat[0], flat[-1]):
            self.assertAlmostEqual(v[1], 0.0)
        self.assertGreater(abs(flat[10][1]), 0.1)      # nelineární zbytek zůstává v animaci

    def test_trim_oneshot_cuts_still_head_and_tail(self):
        # 30 snímků stání, 60 snímků pohybu, 40 snímků stání
        feats = [[0.0, 0.0]] * 30
        feats += [[0.01 * k, 0.02 * k] for k in range(60)]
        feats += [[0.01 * 59, 0.02 * 59]] * 40
        first, last = zm.trim_oneshot(feats, eps=1e-4, pad=5)
        self.assertEqual(first, 25)
        self.assertEqual(last, 30 + 59 + 5)

    def test_trim_oneshot_keeps_moving_clip(self):
        feats = [[0.01 * k] for k in range(50)]
        self.assertEqual(zm.trim_oneshot(feats, eps=1e-4, pad=5), (0, 49))

    def test_trim_oneshot_fully_still_keeps_everything(self):
        feats = [[1.0, 2.0]] * 20
        self.assertEqual(zm.trim_oneshot(feats, eps=1e-4, pad=3), (0, 19))

    def test_trim_oneshot_never_leaves_less_than_two_frames(self):
        feats = [[0.0]] * 10 + [[1.0]] + [[1.0]] * 10
        first, last = zm.trim_oneshot(feats, eps=1e-4, pad=0)
        self.assertGreaterEqual(last - first, 1)


class StaticLoopTest(unittest.TestCase):
    def test_long_period_preferred_for_in_place_loop(self):
        n, period = 300, 150
        feats = [[math.sin(2 * math.pi * f / period), math.cos(2 * math.pi * f / period)]
                 for f in range(n)]
        start, per, err = zm.find_cycle(feats, 0, n - 1, 100, 280)
        self.assertEqual(per % period, 0)
        self.assertLess(err, 1e-6)


class YawGainTest(unittest.TestCase):
    def test_yaw_of_roundtrip(self):
        for a in (-2.5, -0.4, 0.0, 0.7, 3.0):
            self.assertAlmostEqual(zm.yaw_of(zm.q_yaw(a)), a, places=6)

    def test_gain_scales_deviation_from_mean(self):
        yaws = [0.3 * math.sin(2 * math.pi * f / 20) + 0.1 for f in range(20)]
        qs = [zm.q_yaw(y) for y in yaws]
        out = [zm.yaw_of(q) for q in zm.apply_yaw_gain(qs, 2.0)]
        mean = sum(yaws) / len(yaws)
        for y, o in zip(yaws, out):
            self.assertAlmostEqual(o - mean, 2.0 * (y - mean), places=6)

    def test_gain_one_is_identity(self):
        qs = [zm.q_yaw(0.2 * f) for f in range(5)]
        self.assertEqual(zm.apply_yaw_gain(qs, 1.0), qs)

    def test_keeps_pitch_and_stays_periodic(self):
        pitch = (math.cos(0.2), math.sin(0.2), 0.0, 0.0)             # sklon kolem X
        qs = [zm.q_mul(zm.q_yaw(0.4 * math.sin(2 * math.pi * f / 16)), pitch) for f in range(16)]
        out = zm.apply_yaw_gain(qs, 1.8)
        self.assertAlmostEqual(zm.q_angle(out[0], zm.q_mul(zm.q_yaw(zm.yaw_of(out[0])), pitch)), 0.0, places=5)
        self.assertAlmostEqual(zm.yaw_of(out[0]), 0.0, places=6)     # f=0 a f=8 mají yaw 0 = průměr
        self.assertAlmostEqual(max(zm.yaw_of(q) for q in out), 1.8 * 0.4, places=2)

    def test_unwrap_handles_pi_jump(self):
        u = zm.unwrap([3.0, -3.1, -3.0])
        self.assertTrue(all(abs(u[i + 1] - u[i]) < 1.0 for i in range(2)))


class SeamBlendTest(unittest.TestCase):
    def test_slerp_ends_and_midpoint(self):
        a, b = zm.q_yaw(0.2), zm.q_yaw(1.0)
        self.assertLess(zm.q_angle(zm.q_slerp(a, b, 0.0), a), 1e-9)
        self.assertLess(zm.q_angle(zm.q_slerp(a, b, 1.0), b), 1e-9)
        self.assertAlmostEqual(zm.yaw_of(zm.q_slerp(a, b, 0.5)), 0.6, places=6)

    def test_slerp_takes_shortest_way(self):
        a, b = zm.q_yaw(3.0), zm.q_yaw(-3.0)                      # rozdíl 0,28 rad přes π
        mid = zm.q_slerp(a, b, 0.5)
        self.assertLess(zm.q_angle(mid, zm.q_yaw(math.pi)), 1e-6)

    def test_weights_start_and_end_in_seam_pose(self):
        w = zm.ease_weights(60, 15, 12)
        self.assertEqual((w[0], w[-1]), (0.0, 0.0))
        self.assertEqual(w[30], 1.0)
        self.assertEqual(len(w), 60)

    def test_weights_are_monotonic_in_the_ramps(self):
        w = zm.ease_weights(80, 20, 20)
        self.assertTrue(all(w[i] <= w[i + 1] for i in range(20)))
        self.assertTrue(all(w[i] >= w[i + 1] for i in range(60, 79)))

    def test_weights_are_smooth(self):
        w = zm.ease_weights(80, 20, 20)
        self.assertLess(max(abs(w[i + 1] - w[i]) for i in range(79)), 0.12)   # žádný skok váhy

    def test_weights_short_clip_does_not_overlap(self):
        w = zm.ease_weights(10, 8, 8)
        self.assertEqual((w[0], w[-1]), (0.0, 0.0))
        self.assertTrue(all(0.0 <= x <= 1.0 for x in w))

    def test_weights_without_edge_keep_source(self):
        w = zm.ease_weights(10, 3, 0)
        self.assertEqual((w[0], w[-1]), (0.0, 0.0))     # krajní snímky jsou vždy styčná póza
        self.assertEqual(w[5], 1.0)
        self.assertEqual(w[8], 1.0)

    def test_best_frame_picks_minimum_in_window(self):
        gaps = [0.9, 0.5, 0.2, 0.6, 0.1, 0.8]
        self.assertEqual(zm.best_frame(gaps, 0, 3), 2)
        self.assertEqual(zm.best_frame(gaps, 3, 5), 4)

    def test_best_frame_tie_prefers_earlier(self):
        self.assertEqual(zm.best_frame([0.3, 0.3, 0.3], 0, 2), 0)

    def test_best_frame_clamps_window(self):
        self.assertEqual(zm.best_frame([0.5, 0.1], 0, 99), 1)

    def test_pass_index_inside_first_cycle(self):
        self.assertEqual(zm.pass_index(0.16, 97, 2), 8)           # 0,16 · 48,5 = 7,76
        self.assertEqual(zm.pass_index(0.25, 40, 1), 10)

    def test_pose_gap_names_the_worst_bone(self):
        a = {"head": zm.q_yaw(0.0), "chest": zm.q_yaw(0.1)}
        b = {"head": zm.q_yaw(0.5), "chest": zm.q_yaw(0.15), "other": zm.q_yaw(3.0)}
        gap, bone = zm.pose_gap(a, b)
        self.assertAlmostEqual(gap, 0.5, places=6)
        self.assertEqual(bone, "head")

    def test_pose_gap_identical_is_zero(self):
        a = {"head": zm.q_yaw(0.3)}
        self.assertEqual(zm.pose_gap(a, dict(a))[0], 0.0)


class YawPeakTest(unittest.TestCase):
    def test_peak_is_deviation_from_mean(self):
        yaws = [0.1 + 0.4 * math.sin(2 * math.pi * f / 24) for f in range(24)]
        self.assertAlmostEqual(zm.yaw_peak(yaws), 0.4, places=2)

    def test_gain_hits_target_peak(self):
        yaws = [0.3 * math.sin(2 * math.pi * f / 30) for f in range(30)]
        gain = zm.gain_for_peak(zm.yaw_peak(yaws), math.radians(65))
        out = [zm.yaw_of(q) for q in zm.apply_yaw_gain([zm.q_yaw(y) for y in yaws], gain)]
        self.assertAlmostEqual(zm.yaw_peak(out), math.radians(65), places=2)

    def test_gain_never_below_one_and_capped(self):
        self.assertEqual(zm.gain_for_peak(1.0, 0.5), 1.0)
        self.assertEqual(zm.gain_for_peak(0.01, 1.0, max_gain=3.0), 3.0)
        self.assertEqual(zm.gain_for_peak(0.0, 1.0), 1.0)

    def test_extra_applies_to_other_bones_rigidly(self):
        qs = [zm.q_yaw(0.1 * f) for f in range(4)]
        out = zm.apply_yaw_extra(qs, [0.2, 0.2, 0.2, 0.2])
        for q, o in zip(qs, out):
            self.assertAlmostEqual(zm.yaw_of(o) - zm.yaw_of(q), 0.2, places=6)


if __name__ == "__main__":
    unittest.main()
