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


if __name__ == "__main__":
    unittest.main()
