"""Testy rozboru záznamů pokusů (tools/analyze_runs.py). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import json
import math
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import analyze_runs as ar  # noqa: E402

HEADER = {"t": 0.0, "a": 1, "k": "run", "version": "0.0.2", "scene": "res://scenes/level/zombie_arena.tscn",
          "seed": None, "started": "2026-12-16T10:00:00", "interval": 0.1, "walls": [[6.0, 4.0, 1.0, 1.0]],
          "player_fields": ["id", "x", "z", "yaw", "mode", "stamina", "item", "grabbed", "swinging"],
          "zombie_fields": ["id", "x", "z", "yaw", "state", "lk_x", "lk_z", "tgt_x", "tgt_z", "hp", "sees",
                            "lost", "search_left", "dist"]}


def ev(t: float, k: str, a: int = 1, **data) -> dict:
    return {"t": round(t, 2), "a": a, "k": k, **data}


def pl(x: float, z: float, mode: str = "walk") -> list:
    return [1, x, z, 0.0, mode, 100.0, None, 0, 0]


def zb(zid: int, x: float, z: float, state: str, player: tuple[float, float], sees: int = 1,
       tgt: tuple[float, float] | None = None, search_left: float = 0.0) -> list:
    tx, tz = tgt if tgt is not None else (None, None)
    return [zid, x, z, 0.0, state, None, None, tx, tz, 100.0, sees, 0.0, search_left,
            round(math.hypot(x - player[0], z - player[1]), 2)]


def sample(t: float, player: tuple[float, float], zombies: list[list], a: int = 1) -> dict:
    return ev(t, "s", a, p=[pl(*player)], z=zombies, nb=["TURNED"])


class Parse(unittest.TestCase):
    def test_attempt_lines_split_the_run(self) -> None:
        rows = [HEADER, ev(0, "attempt", quick=False), sample(0.1, (0, 0), []),
                ev(0.5, "attempt", quick=True), sample(0.6, (0, 0), []), ev(2.0, "outcome", outcome="CAUGHT"),
                ev(3.0, "attempt", a=2, quick=False), sample(3.1, (0, 0), []), ev(4.0, "end", a=2)]
        run = ar.parse(rows)
        self.assertEqual(run.version, "0.0.2")
        self.assertEqual([(x.index, x.quick, x.outcome) for x in run.attempts],
                         [(1, False, None), (1, True, "CAUGHT"), (2, False, None)])
        self.assertEqual([(x.start, x.end) for x in run.attempts], [(0, 0.5), (0.5, 3.0), (3.0, 4.0)])
        self.assertEqual(run.attempts[1].samples[0].players[0]["x"], 0)

    def test_bot_tags_on_attempt_line(self) -> None:
        rows = [HEADER, ev(0, "attempt", quick=False),
                ev(0.5, "attempt", quick=True, scenario="pillar_walk", sid="H1", seed=1001, rep=1),
                ev(3.0, "bot_end", reason="timeout")]
        run = ar.parse(rows)
        self.assertEqual([(x.scenario, x.sid, x.seed) for x in run.attempts],
                         [(None, None, None), ("pillar_walk", "H1", 1001)])
        self.assertEqual(run.attempts[1].events[-1]["reason"], "timeout")



def attempt(rows: list[dict], quick: bool = False) -> "ar.Attempt":
    return ar.parse([HEADER, ev(0, "attempt", quick=quick), *rows]).attempts[0]


class Summary(unittest.TestCase):
    def test_combat_counts_swings_hits_items_and_noise(self) -> None:
        a = attempt([ev(1, "pick", pid=1, item="chair"), ev(2, "swing_start", pid=1, item="chair"),
                     ev(2.4, "noise", x=0, z=0, r=6.8, src="hit"), ev(2.4, "hit", zid=1, dmg=8.8, killed=False),
                     ev(2.4, "swing", pid=1, item="chair", zid=1), ev(3, "swing_start", pid=1, item="chair"),
                     ev(3.1, "swing_int", pid=1, item="chair"), ev(4, "noise", x=0, z=0, r=10, src="break"),
                     ev(4, "break", item="chair"), ev(5, "noise", x=0, z=0, r=18, src="step"),
                     ev(6, "kill", zid=1), ev(6, "pick", pid=1, item="pan")])
        c = ar.combat(a)
        self.assertEqual((c["swings"], c["hits"], c["interrupted"], c["kills"], c["broken"]), (1, 1, 1, 1, 1))
        self.assertEqual(c["items"], ["chair", "pan"])
        self.assertEqual(c["max_noise"], {"hit": 6.8, "break": 10, "step": 18})


    def test_zombie_state_time_and_min_distance(self) -> None:
        rows = [sample(0.1 * i, (0, 0), [zb(1, 5 - 0.1 * i, 0, "CHASE" if i < 20 else "SEARCH", (0, 0))])
                for i in range(1, 31)]
        z = ar.zombie_stats(attempt(rows))
        self.assertEqual(list(z), [1])
        self.assertAlmostEqual(z[1]["states"]["CHASE"], 1.9)
        self.assertAlmostEqual(z[1]["states"]["SEARCH"], 1.1)
        self.assertAlmostEqual(z[1]["min_dist"], 2.0)


    def test_sight_losses_in_chase(self) -> None:
        # Vidí 0.1–0.5, nevidí 0.6–0.9 (znovu vidí v 1.0), nevidí od 1.5, v 2.0 přejde do SEARCH.
        sees = {i: 0 if 6 <= i <= 9 or i >= 15 else 1 for i in range(1, 25)}
        rows = [sample(0.1 * i, (0, 0), [zb(1, 3, 0, "CHASE" if i < 20 else "SEARCH", (0, 0), sees=sees[i])])
                for i in range(1, 25)]
        losses = ar.sight_losses(attempt(rows))
        self.assertEqual([(x["zid"], x["t"], x["dur"], x["dist"], x["then"]) for x in losses],
                         [(1, 0.6, 0.4, 3.0, "CHASE"), (1, 1.5, 0.5, 3.0, "SEARCH")])


    def test_search_points_and_distance_from_player(self) -> None:
        # Hráč stojí v (0, 0); SEARCH 0.2–0.7 přes body (3, 4) a (0, 8), pak WANDER.
        tg = {2: (3, 4), 3: (3, 4), 4: (3, 4), 5: (0, 8), 6: (0, 8), 7: (0, 8), 8: None}
        rows = [sample(0.1, (0, 0), [zb(1, 2, 0, "CHASE", (0, 0), tgt=(0, 0))])]
        rows += [sample(0.1 * i, (0, 0), [zb(1, 2, 0, "SEARCH" if i < 8 else "WANDER", (0, 0), sees=0,
                                             tgt=tg[i])]) for i in range(2, 9)]
        found = ar.searches(attempt(rows))
        self.assertEqual(len(found), 1)
        x = found[0]
        self.assertEqual((x["zid"], x["t"], x["dur"], x["points"], x["then"]), (1, 0.2, 0.6, 2, "WANDER"))
        self.assertEqual((x["near"], x["far"], x["end_dist"]), (5.0, 8.0, 2.0))



class Findings(unittest.TestCase):
    def test_close_loss_only_under_threshold(self) -> None:
        rows = []
        for i in range(1, 30):
            near = i < 15
            x = 2.0 if near else ar.CLOSE_LOSS_DIST + 2.0
            seen = 0 if i in (5, 6, 20, 21) else 1
            rows.append(sample(0.1 * i, (0, 0), [zb(1, x, 0, "CHASE", (0, 0), sees=seen)]))
        found = ar.find_close_loss(attempt(rows))
        self.assertEqual([(f["kind"], f["t"]) for f in found], [("close_loss", 0.5)])
        self.assertIn("2.0 m", found[0]["text"])


    def test_search_end_near_needs_wander_close_to_player(self) -> None:
        near = ar.SEARCH_END_NEAR_DIST - 1.0
        rows = [ev(1.0, "zstate", zid=1, **{"from": "SEARCH"}, to="WANDER", x=0, z=0, dist=near),
                ev(2.0, "zstate", zid=1, **{"from": "SEARCH"}, to="CHASE", x=0, z=0, dist=1.0),
                ev(3.0, "zstate", zid=2, **{"from": "SEARCH"}, to="WANDER", x=0, z=0,
                   dist=ar.SEARCH_END_NEAR_DIST + 1.0)]
        found = ar.find_search_end_near(attempt(rows))
        self.assertEqual([(f["kind"], f["t"]) for f in found], [("search_end_near", 1.0)])


    def test_flicker_needs_more_than_two_chase_search_switches_in_window(self) -> None:
        """Pravidlo 88: kmitání = víc než FLICKER_MAX přechodů CHASE <-> SEARCH jedné zombie za FLICKER_WINDOW s."""
        def zs(t: float, zid: int, a: str, b: str) -> dict:
            return ev(t, "zstate", zid=zid, **{"from": a}, to=b, why="", x=0, z=0, dist=2.0)
        rows = [zs(1.0, 1, "CHASE", "SEARCH"), zs(1.3, 1, "SEARCH", "CHASE"), zs(1.6, 1, "CHASE", "SEARCH"),
                zs(1.8, 1, "SEARCH", "CHASE"),
                # Dva přechody za 1 s nejsou kmitání, tři rozložené přes 2 s taky ne.
                zs(5.0, 2, "CHASE", "SEARCH"), zs(5.5, 2, "SEARCH", "CHASE"), zs(6.6, 2, "CHASE", "SEARCH"),
                # Jiné přechody se nepočítají.
                zs(8.0, 3, "CHASE", "SEARCH"), zs(8.2, 3, "SEARCH", "INVESTIGATE"), zs(8.4, 3, "INVESTIGATE", "SEARCH"),
                zs(8.6, 3, "SEARCH", "CHASE")]
        found = ar.find_flicker(attempt(rows))
        self.assertEqual([(f["kind"], f["t"]) for f in found], [("flicker", 1.0)])
        self.assertIn("4", found[0]["text"])
        self.assertEqual(ar.KIND_LABEL["flicker"], "kmitání")


    def test_stuck_zombie_with_target_that_does_not_move(self) -> None:
        n = int((ar.STUCK_TIME + 1.0) / 0.1)
        rows = [sample(0.1 * i, (0, 0), [
            zb(1, 5.0, 0.0, "CHASE", (0, 0), tgt=(0, 0)),  # stojí s cílem: zaseklá
            zb(2, -5.0 + 0.05 * i, 3.0, "CHASE", (0, 0), tgt=(0, 0)),  # jde k cíli
            zb(3, 0.0, 5.0, "SEARCH", (0, 0), sees=0, tgt=(0, 9), search_left=2.0),  # rozhlíží se
            zb(4, 0.5, 0.0, "CHASE", (0, 0), tgt=(0, 0)),  # u cíle
        ]) for i in range(1, n)]
        found = ar.find_stuck(attempt(rows))
        self.assertEqual([(f["kind"], f["t"]) for f in found], [("stuck", 0.1)])
        self.assertIn("zombie 1", found[0]["text"])


    def test_multi_zombie_fight_episode(self) -> None:
        far = ar.MULTI_DIST + 2.0
        rows = []
        for i in range(1, 40):
            second = 2.0 if 10 <= i < 30 else far
            rows.append(sample(0.1 * i, (0, 0), [zb(1, 1.0, 0, "ATTACK", (0, 0)), zb(2, second, 0, "CHASE", (0, 0)),
                                                 zb(3, 0, 1.0, "WANDER", (0, 0))]))
        found = ar.find_multi(attempt(rows))
        self.assertEqual([(f["kind"], f["t"]) for f in found], [("multi", 1.0)])
        self.assertIn("2 zombie", found[0]["text"])


    def test_circling_obstacle_in_chase(self) -> None:
        # Hráč krouží kolem sloupu (6, 4) v poloměru 2 m, zombie je naproti a nedostane se k němu.
        rows = []
        for i in range(1, 90):
            ang = 1.5 * 0.1 * i
            p = (6 + 2 * math.cos(ang), 4 + 2 * math.sin(ang))
            zx, zz = 6 - 2 * math.cos(ang), 4 - 2 * math.sin(ang)
            rows.append(sample(0.1 * i, p, [zb(1, zx, zz, "CHASE", p, sees=0, tgt=p)]))
        found = ar.find_circling(attempt(rows))
        self.assertEqual([(f["kind"], f["t"]) for f in found], [("circling", 0.1)])
        self.assertRegex(found[0]["text"], r"kolem \[(5\.[89]|6\.[01]); (3\.[89]|4\.[01])\]")

    def test_no_circling_when_running_away_or_caught(self) -> None:
        away = [sample(0.1 * i, (0.6 * i, 0), [zb(1, 0.6 * i - 3, 0, "CHASE", (0.6 * i, 0), sees=0)])
                for i in range(1, 90)]
        self.assertEqual(ar.find_circling(attempt(away)), [])
        caught = []
        for i in range(1, 90):
            ang = 1.5 * 0.1 * i
            p = (6 + 2 * math.cos(ang), 4 + 2 * math.sin(ang))
            caught.append(sample(0.1 * i, p, [zb(1, p[0] + 1.0, p[1], "CHASE", p, sees=1, tgt=p)]))
        self.assertEqual(ar.find_circling(attempt(caught)), [])



class Irritation(unittest.TestCase):
    """zivy_svet F: podráždění na úroveň 2, podráždění až do honu (CHASE do 15 s), strhnutí a nejdelší řetěz."""

    def test_irritation_to_chase_pulls_and_chain(self) -> None:
        def st(t: float, zid: int, a: str, b: str) -> dict:
            return ev(t, "zstate", zid=zid, to=b, x=0, z=0, dist=3.0, **{"from": a})
        rows = [ev(1.0, "irritated", zid=1, level=1, src="player"),
                ev(2.0, "irritated", zid=1, level=2, src="player"),
                st(10.0, 1, "INVESTIGATE", "CHASE"),
                ev(3.0, "irritated", zid=2, level=2, src="zombie"),
                st(20.0, 2, "INVESTIGATE", "CHASE"),
                ev(11.0, "pulled", zid=3, by=1, dist=5.0),
                ev(11.4, "irritated", zid=3, level=2, src="pulled"),
                st(12.0, 3, "SEARCH", "WANDER"),
                ev(13.0, "pulled", zid=4, by=3, dist=4.0)]
        s = ar.irritation_stats(attempt(sorted(rows, key=lambda e: e["t"])))
        self.assertEqual(s, {"irritated": 3, "to_chase": 1, "pulls": 2, "chain_max": 1})

    def test_chain_of_two_when_pulled_zombie_pulls_again(self) -> None:
        rows = [ev(1.0, "pulled", zid=2, by=1, dist=5.0), ev(3.0, "pulled", zid=3, by=2, dist=4.0)]
        self.assertEqual(ar.irritation_stats(attempt(rows))["chain_max"], 2)

    def test_markdown_shows_irritation_line(self) -> None:
        rows = [HEADER, ev(0, "attempt", quick=False), ev(2.0, "irritated", zid=1, level=2, src="player"),
                ev(3.0, "pulled", zid=2, by=1, dist=5.0), ev(4.0, "outcome", outcome="CAUGHT")]
        md = ar.render(ar.parse(rows), "podrazdeni")
        self.assertIn("Podráždění na úroveň 2: 1×, až do honu 0×; strhnutí 1×, nejdelší řetěz 1.", md)


class Render(unittest.TestCase):
    def test_markdown_has_findings_attempt_rows_and_notes(self) -> None:
        rows = [HEADER, ev(0, "attempt", quick=False), ev(0.5, "attempt", quick=True),
                sample(0.6, (0, 0), [zb(1, 2, 0, "CHASE", (0, 0))]), sample(0.7, (0, 0), [zb(1, 2, 0, "CHASE", (0, 0), sees=0)]),
                ev(1.0, "swing", pid=1, item="chair", zid=1), ev(1.0, "hit", zid=1, dmg=8.8),
                ev(1.0, "noise", x=0, z=0, r=6.8, src="hit"), ev(1.2, "note", text="zombie mě ztratila"),
                ev(2.0, "outcome", outcome="CAUGHT")]
        md = ar.render(ar.parse(rows), "2026-12-16_10-00-00")
        self.assertIn("# Záznam 2026-12-16_10-00-00", md)
        self.assertIn("ztráta zblízka", md)
        self.assertIn("| 1 | Shift+F4 | CAUGHT | 1.5 |", md)
        self.assertIn("zásah 6.8", md)
        self.assertIn("zombie mě ztratila", md)

    def test_passage_hearing_counts_unreachable_repeats(self) -> None:
        rows = [HEADER, ev(0, "attempt", quick=False),
                ev(0.5, "noise_via_passage", zid=1, id="b:0:d1", len=9.0, air=5.0),
                ev(0.9, "noise_via_passage", zid=2, id="b:0:d1", len=9.0, air=6.0),
                ev(1.5, "unreach_repeat", zid=1, x=3.0, z=4.0), ev(2.0, "outcome", outcome="ESCAPED")]
        run = ar.parse(rows)
        self.assertEqual(ar.hearing_stats(run.attempts[0]), {"via": 2, "unreach": 1})
        md = ar.render(run, "x")
        self.assertIn("Sluch po průchodech: slyšeno přes průchod 2×, opakované hledání nedosažitelného cíle 1× "
                      "(cíl 0).", md)
        quiet = ar.render(ar.parse([HEADER, ev(0, "attempt", quick=False), ev(1.0, "outcome", outcome="ESCAPED")]), "y")
        self.assertNotIn("Sluch po průchodech", quiet)

    def test_markdown_stays_short_for_long_session(self) -> None:
        rows = [HEADER]
        for k in range(100):
            t = 10.0 * k
            rows += [ev(t, "attempt", a=k + 1, quick=False), ev(t + 1, "note", a=k + 1, text=f"poznámka {k}")]
            rows += [ev(t + 2 + 0.01 * j, "zstate", a=k + 1, zid=1, to="WANDER", x=0, z=0, dist=1.0, **{"from": "SEARCH"})
                     for j in range(5)]
        md = ar.render(ar.parse(rows), "dlouhy")
        self.assertLessEqual(len(md.splitlines()), ar.MAX_LINES)
        self.assertIn("dalších", md)


    def test_body_falls_split_by_cause_view_and_fence(self) -> None:
        """Živý svět F34: pády celkem, ve výhledu, z plotu (climb s fell) a zakopnutí a odstrčení."""
        rows = [ev(1, "zombie_fell", zid=1, cause="wall", x=0, z=0, speed=4, turn=70, crowd=2, in_view=True),
                ev(2, "zombie_fell", zid=2, cause="trip", x=0, z=0, speed=3, turn=0, crowd=0, in_view=False),
                ev(3, "climb", zid=3, fell=True), ev(4, "climb", zid=3, fell=False),
                ev(5, "zombie_tripped", zid=4, over=1, fell=False, x=0, z=0),
                ev(6, "zombie_shoved", zid=5, by=6, x=0, z=0), ev(7, "zombie_shoved", zid=6, by=5, x=0, z=0)]
        b = ar.body_stats(attempt(rows))
        self.assertEqual(b, {"falls": 3, "wall": 1, "trip_falls": 1, "fence": 1, "in_view": 1,
                             "trips": 1, "shoves": 2})
        md = ar.render(ar.parse([HEADER, ev(0, "attempt", quick=False), *rows]), "telo")
        self.assertIn("Pády zombií: 3 (o zeď 1, zakopnutím 1, z plotu 1), ve výhledu 1", md)
        self.assertNotIn("Pády zombií", ar.render(ar.parse([HEADER, ev(0, "attempt", quick=False)]), "nic"))

    def test_surroundings_alarms_and_dog_series(self) -> None:
        """Živý svět D: souhrn spuštěných alarmů a sérií štěkání psa."""
        rows = [ev(1, "alarm_started", x=1, z=2), ev(2, "dog_barked", x=3, z=4, series=1),
                ev(3, "dog_barked", x=3, z=4, series=2)]
        self.assertEqual(ar.surroundings_stats(attempt(rows)), {"alarms": 1, "dog_series": 2})
        md = ar.render(ar.parse([HEADER, ev(0, "attempt", quick=False), *rows]), "okoli")
        self.assertIn("alarmy aut 1×, série štěkání psa 2×", md)
        self.assertNotIn("Levné okolí", ar.render(ar.parse([HEADER, ev(0, "attempt", quick=False)]), "nic"))


def bot_attempt(a: int, scenario: str, sid: str, start: float, rows: list[dict]) -> list[dict]:
    return [ev(start, "attempt", a=a, quick=True, scenario=scenario, sid=sid, seed=1000 + a, rep=a)] + \
        [{**r, "a": a, "t": round(start + r["t"], 2)} for r in rows]


class ByScenario(unittest.TestCase):
    def runs(self) -> list:
        caught = [sample(0.1, (0, 0), [zb(1, 3, 0, "CHASE", (0, 0))]), ev(0.2, "swing_start", pid=1, item="knife"),
                  ev(0.3, "swing", pid=1, item="knife", zid=1), ev(0.3, "hit", zid=1, dmg=5),
                  ev(0.5, "swing_start", pid=1, item="knife"), ev(0.6, "swing", pid=1, item="knife", zid=None),
                  ev(4.0, "grab", pid=1, zid=1, x=0, z=0), ev(4.0, "outcome", outcome="CAUGHT")]
        escaped = [sample(0.1, (0, 0), [zb(1, 3, 0, "CHASE", (0, 0))]),
                   sample(0.2, (0, 0), [zb(1, 3, 0, "CHASE", (0, 0), sees=0)]),
                   ev(3.0, "zstate", zid=1, to="SEARCH", x=0, z=0, dist=6.0, **{"from": "CHASE"}),
                   ev(5.0, "zstate", zid=1, to="CHASE", x=0, z=0, dist=4.0, **{"from": "SEARCH"}),
                   ev(9.0, "outcome", outcome="ESCAPED")]
        run1 = ar.parse([HEADER, ev(0, "attempt", quick=False),
                         *bot_attempt(1, "fight_knife", "O2", 1.0, caught),
                         *bot_attempt(2, "fight_knife", "O2", 10.0, caught[:-1] + [ev(8.0, "outcome", outcome="CAUGHT")]),
                         *bot_attempt(3, "fight_knife", "O2", 20.0, [ev(30.0, "bot_end", reason="timeout")])])
        run2 = ar.parse([HEADER, *bot_attempt(1, "hide_quiet", "S3", 0.5, escaped)])
        return [run1, run2]

    def test_groups_tagged_attempts_by_scenario(self) -> None:
        groups = ar.by_scenario(self.runs())
        self.assertEqual(list(groups), ["fight_knife", "hide_quiet"])
        self.assertEqual([a.index for a in groups["fight_knife"]], [1, 2, 3])

    def test_scenario_stats(self) -> None:
        groups = ar.by_scenario(self.runs())
        s = ar.scenario_stats(groups["fight_knife"])
        self.assertEqual(s["sid"], "O2")
        self.assertEqual(s["n"], 3)
        self.assertEqual(s["outcomes"], {"CAUGHT": 2, "ESCAPED": 0, "KILLED": 0, "UNNOTICED": 0, "TIMEOUT": 1})
        self.assertAlmostEqual(s["caught_median"], 6.0)
        self.assertEqual((s["swings"], s["hits"]), (4, 2))
        self.assertEqual(s["grabbed"], 2)
        h = ar.scenario_stats(groups["hide_quiet"])
        self.assertEqual(h["outcomes"]["ESCAPED"], 1)
        self.assertIsNone(h["caught_median"])
        self.assertEqual((h["searched"], h["found_in_search"], h["close_loss"]), (1, 1, 1))

    def test_stamina_modes_tired_run_share_and_exhausted_attempts(self) -> None:
        # Tělo a útěk, pravidlo 58: kolik pokusů skončilo ve vyčerpání a jaký podíl vzorků byl unavený běh / sprint.
        def modes(names: list[str]) -> list[dict]:
            return [ev(0.1 * (i + 1), "s", p=[pl(0, 0, m)], z=[], nb=[]) for i, m in enumerate(names)]
        run = ar.parse([HEADER, *bot_attempt(1, "street_loop", "U1", 0.0, modes(["sprint", "sprint", "tired_run", "run"])),
                        *bot_attempt(2, "street_loop", "U1", 10.0, modes(["run", "run", "walk", "run"]))])
        s = ar.stamina_stats(ar.by_scenario([run])["street_loop"])
        self.assertEqual(s["exhausted"], 1)
        self.assertAlmostEqual(s["tired_share"], 1 / 8)
        self.assertAlmostEqual(s["sprint_share"], 2 / 8)
        md = ar.render_scenarios(ar.by_scenario([run]), "x")
        self.assertIn("## Výdrž", md)
        self.assertIn("| U1 | street_loop | 1/2 | 12 % | 25 % |", md)

    def test_scenario_table_markdown(self) -> None:
        md = ar.render_scenarios(ar.by_scenario(self.runs()), "baseline", goals={"fight_knife": "zásahy ≥ 50 %"})
        self.assertIn("| O2 | fight_knife | 3 | 2/0/0/0/1 | 6.0 | 2/4 (50 %) |", md)
        self.assertIn("zásahy ≥ 50 %", md)
        self.assertIn("| S3 | hide_quiet | 1 | 0/1/0/0/0 | - | - |", md)

    def test_notice_distance_ignores_setup_at_attempt_start(self) -> None:
        # Časy relativně ke startu pokusu. Start: přesun zombie (CHASE → WANDER) a případný start honičky ve stejném čase se nepočítá.
        setup = [ev(0.0, "zstate", zid=1, to="WANDER", x=0, z=0, dist=11.0, **{"from": "CHASE"}),
                 ev(0.0, "zstate", zid=1, to="CHASE", x=0, z=0, dist=11.0, **{"from": "WANDER"}),
                 ev(0.0, "zstate", zid=1, to="WANDER", x=0, z=0, dist=11.0, **{"from": "CHASE"})]
        noticed = setup + [ev(2.0, "zstate", zid=1, to="INVESTIGATE", x=0, z=0, dist=5.5, **{"from": "WANDER"}),
                           ev(2.1, "zstate", zid=1, to="CHASE", x=0, z=0, dist=5.2, **{"from": "INVESTIGATE"})]
        run = ar.parse([HEADER, *bot_attempt(1, "sneak_behind", "P1", 1.0, noticed),
                        *bot_attempt(1, "sneak_behind", "P1", 20.0, [ev(0.0, "zstate", zid=1, to="WANDER", x=0, z=0,
                                                                        dist=9.0, **{"from": "CHASE"}),
                                                                     # Konec pokusu, pak už reset pro další pokus.
                                                                     ev(5.0, "bot_end", reason="timeout"),
                                                                     ev(5.0, "zstate", zid=1, to="CHASE", x=0, z=0,
                                                                        dist=7.0, **{"from": "WANDER"})])])
        s = ar.scenario_stats(ar.by_scenario([run])["sneak_behind"])
        self.assertEqual(s["noticed"], 1)
        self.assertAlmostEqual(s["notice_median"], 5.5)
        md = ar.render_scenarios(ar.by_scenario([run]), "x")
        self.assertIn("| 1/2 (5.5 m) |", md)


class FightStats(unittest.TestCase):
    """Měření sekce 12.8 obrany: reakce na zásah, odhoz, výpad před zabitím, chycení na pokus."""

    def runs(self) -> list:
        killed = [ev(0.3, "hit", zid=1, dmg=47, killed=False, reaction="stagger", knockback_applied=0.6),
                  ev(0.9, "hit", zid=1, dmg=47, killed=False, reaction="flinch", knockback_applied=0.0),
                  ev(1.2, "lunge", zid=1),
                  ev(1.5, "hit", zid=1, dmg=47, killed=True, reaction="none", knockback_applied=0.0),
                  ev(1.5, "kill", zid=1), ev(1.5, "outcome", outcome="KILLED")]
        killed_no_lunge = [ev(0.3, "hit", zid=1, dmg=47, killed=False, reaction="stagger", knockback_applied=0.7),
                           ev(0.5, "hit", zid=1, dmg=47, killed=False, reaction="none", knockback_applied=0.0),
                           ev(0.8, "hit", zid=1, dmg=47, killed=True, reaction="none"),
                           ev(0.8, "outcome", outcome="KILLED"), ev(0.9, "lunge", zid=1)]
        # Pokus pokračuje i po výsledku (end_on_outcome false): chycení se počítají do `bot_end`.
        held = [ev(1.0, "grab", pid=1, zid=1), ev(1.0, "outcome", outcome="CAUGHT"), ev(4.0, "grab", pid=1, zid=1),
                sample(1.05, (5.0, 5.0), []), sample(3.0, (5.04, 5.03), []), sample(19.0, (5.0, 5.01), []),
                ev(20.0, "bot_end", reason="timeout"), ev(20.1, "grab", pid=1, zid=1), sample(20.5, (9.0, 9.0), [])]
        return [ar.parse([HEADER, *bot_attempt(1, "fight_crowbar", "O1", 1.0, killed),
                          *bot_attempt(2, "fight_crowbar", "O1", 10.0, killed_no_lunge),
                          *bot_attempt(3, "fight_crowbar", "O1", 20.0, held)])]

    def test_fight_stats(self) -> None:
        s = ar.scenario_stats(ar.by_scenario(self.runs())["fight_crowbar"])
        self.assertEqual((s["reacted"], s["nonkill_hits"]), (3, 4))
        self.assertAlmostEqual(s["knockback_median"], 0.65)
        self.assertEqual(s["killed_with_lunge"], 1)
        self.assertEqual(s["grabs_max"], 2)
        # 12.5: posun hráče od prvního chycení do `bot_end` (vzorek po bot_end se nepočítá).
        self.assertAlmostEqual(s["held_drift_max"], 0.05)

    def test_old_records_without_reaction_use_stagger(self) -> None:
        old = [ev(0.3, "hit", zid=1, dmg=47, killed=False, stagger=0.9, kb=0.5),
               ev(0.9, "hit", zid=1, dmg=47, killed=False, stagger=0.0, kb=0.5)]
        run = ar.parse([HEADER, *bot_attempt(1, "fight_crowbar", "O1", 1.0, old)])
        s = ar.scenario_stats(ar.by_scenario([run])["fight_crowbar"])
        self.assertEqual((s["reacted"], s["nonkill_hits"]), (1, 2))
        self.assertAlmostEqual(s["knockback_median"], 0.5)

    def test_fight_table(self) -> None:
        md = ar.render_scenarios(ar.by_scenario(self.runs()), "x")
        self.assertIn("| O1 | fight_crowbar | 3/4 (75 %) | 0.65 | 1/2 | 2 | 0.05 |", md)


class ZoneStats(unittest.TestCase):
    """Obrana kolo 2B (pravidlo 73): zásahy podle zón, podražení / sražení, dorazení, útěk po kulhání."""

    def runs(self) -> list:
        killed = [ev(0.3, "hit", zid=1, dmg=17, killed=False, reaction="down", zone=0, down=True, was_down=False,
                     limp=0.75),
                  ev(0.9, "hit", zid=1, dmg=48, killed=False, reaction="none", zone=2, down=False, was_down=True,
                     limp=0.75),
                  ev(1.5, "hit", zid=1, dmg=48, killed=True, reaction="none", zone=2, was_down=True, limp=0.75),
                  ev(1.5, "outcome", outcome="KILLED")]
        escaped = [ev(0.3, "hit", zid=1, dmg=28, killed=False, reaction="down", zone=2, down=True, was_down=False,
                      limp=1.0),
                   ev(0.8, "hit", zid=1, dmg=17, killed=False, reaction="stagger", zone=0, down=False,
                      was_down=False, limp=0.8),
                   ev(3.0, "outcome", outcome="ESCAPED")]
        # Kopnutí (sekce 14), které zombii podrazilo, a útěk: útěk po podražení.
        kicked = [ev(0.4, "hit", zid=1, dmg=5, killed=False, reaction="down", zone=0, down=True, was_down=False,
                     limp=0.75, kick=True),
                  ev(4.0, "outcome", outcome="ESCAPED")]
        # Záznam před kolem 2B bez zóny: do zón se nepočítá.
        old = [ev(0.3, "hit", zid=1, dmg=47, killed=False, reaction="stagger"), ev(2.0, "outcome", outcome="ESCAPED")]
        return [ar.parse([HEADER, *bot_attempt(1, "fight_zones", "O1z", 1.0, killed),
                          *bot_attempt(2, "fight_zones", "O1z", 10.0, escaped),
                          *bot_attempt(3, "fight_zones", "O1z", 20.0, old),
                          *bot_attempt(4, "fight_zones", "O1z", 30.0, kicked)])]

    def test_zone_stats(self) -> None:
        s = ar.scenario_stats(ar.by_scenario(self.runs())["fight_zones"])
        self.assertEqual(s["zones"], [3, 0, 3])
        self.assertEqual((s["trips"], s["knockdowns"], s["finishers"]), (2, 1, 2))
        self.assertEqual(s["escaped_limping"], 2)
        self.assertEqual((s["kicks"], s["escaped_tripped"]), (1, 1))

    def test_zone_table(self) -> None:
        md = ar.render_scenarios(ar.by_scenario(self.runs()), "x")
        self.assertIn("| O1z | fight_zones | H3 T0 N3 | 1 | 2 / 1 | 2 | 2/3 | 1/3 |", md)


class PathStats(unittest.TestCase):
    """Sledování cesty (telo_a_utek.md, pravidlo 93): návraty k odškrtnutému rohu (`wp_return`, cíl 0)."""

    def runs(self) -> list:
        looped = [ev(1.0, "wp_return", zid=1, x=-1.5, z=-8.5), ev(2.0, "wp_return", zid=1, x=-2.5, z=-8.5),
                  ev(3.0, "outcome", outcome="CAUGHT")]
        clean = [ev(2.0, "outcome", outcome="CAUGHT")]
        return [ar.parse([HEADER, *bot_attempt(1, "pillar_walk", "H1", 1.0, looped),
                          *bot_attempt(2, "pillar_walk", "H1", 10.0, clean),
                          *bot_attempt(3, "fight_zones", "O1z", 20.0, clean)])]

    def test_path_stats(self) -> None:
        s = ar.scenario_stats(ar.by_scenario(self.runs())["pillar_walk"])
        self.assertEqual((s["wp_returns"], s["wp_return_runs"]), (2, 1))

    def test_path_table(self) -> None:
        md = ar.render_scenarios(ar.by_scenario(self.runs()), "x")
        self.assertIn("## Cesta (pravidlo 93)", md)
        self.assertIn("| H1 | pillar_walk | 2 | 1/2 | 0 |", md)
        self.assertNotIn("| O1z | fight_zones | 0 |", md)


class PeripheralStats(unittest.TestCase):
    """Měření periferie (periferni_videni.md, sekce 9 a 3F): zahlédnutí, CHASE, paprsek přes zeď, signál."""

    def runs(self) -> list:
        setup = [ev(0.0, "zstate", zid=1, to="WANDER", x=0, z=0, dist=6.0, **{"from": "CHASE"})]
        walk = setup + [ev(1.1, "glimpse", zid=1, pid=1, angle=72.0, dist=5.1, speed=1.8, mode="move", wall=False),
                        ev(1.1, "zstate", zid=1, to="INVESTIGATE", x=0, z=0, dist=5.1, **{"from": "WANDER"}),
                        ev(1.1, "alert", zid=1, src="glimpse", x=1, z=6),
                        ev(1.9, "zstate", zid=1, to="CHASE", x=0, z=0, dist=4.9, **{"from": "INVESTIGATE"})]
        walk2 = setup + [ev(0.9, "glimpse", zid=1, pid=1, angle=80.0, dist=4.9, speed=1.8, mode="move", wall=True),
                         ev(0.9, "zstate", zid=1, to="INVESTIGATE", x=0, z=0, dist=4.9, **{"from": "WANDER"}),
                         ev(2.5, "glimpse", zid=1, pid=1, angle=50.0, dist=3.0, speed=1.8, mode="move", wall=False),
                         ev(2.9, "zstate", zid=1, to="CHASE", x=0, z=0, dist=4.0, **{"from": "INVESTIGATE"}),
                         ev(3.5, "outcome", outcome="CAUGHT")]
        # Hluk dřív než zahlédnutí: první signál je „noise“.
        hearing = setup + [ev(0.4, "zstate", zid=1, to="INVESTIGATE", x=0, z=0, dist=5.0, **{"from": "WANDER"}),
                           ev(0.4, "alert", zid=1, src="noise", x=1, z=6)]
        still = setup + [ev(6.0, "bot_end", reason="timeout")]
        return [ar.parse([HEADER, *bot_attempt(1, "peri_walk", "P6d", 1.0, walk),
                          *bot_attempt(2, "peri_walk", "P6d", 10.0, walk2),
                          *bot_attempt(3, "peri_walk_hearing", "P6l", 20.0, hearing),
                          *bot_attempt(4, "peri_stand", "P6b", 30.0, still)])]

    def test_peripheral_stats(self) -> None:
        groups = ar.by_scenario(self.runs())
        s = ar.scenario_stats(groups["peri_walk"])
        self.assertEqual(s["glimpsed"], 2)
        self.assertEqual(s["glimpse_t"], [1.1, 0.9])
        self.assertEqual(s["chase_t"], [1.9, 2.9])
        self.assertAlmostEqual(s["glimpse_angle_median"], 76.0)
        self.assertAlmostEqual(s["glimpse_dist_median"], 5.0)
        self.assertEqual(s["wall_glimpses"], 1)
        # Signál u vstupu do INVESTIGATE: 1 ze 2 (druhý pokus bez `alert`).
        self.assertEqual((s["inv_alerted"], s["inv_total"]), (1, 2))
        self.assertEqual(s["first_alert"], {"glimpse": 1})
        # BUG-28: od prvního signálu do CHASE téže zombie (druhý pokus signál nemá).
        self.assertEqual(s["alert_chase_t"], [0.8])
        h = ar.scenario_stats(groups["peri_walk_hearing"])
        self.assertEqual(h["first_alert"], {"noise": 1})
        self.assertEqual((h["glimpsed"], h["inv_alerted"], h["inv_total"]), (0, 1, 1))
        self.assertEqual(h["alert_chase_t"], [])
        b = ar.scenario_stats(groups["peri_stand"])
        self.assertEqual((b["glimpsed"], b["chase_t"], b["wall_glimpses"]), (0, [], 0))

    def test_peripheral_table(self) -> None:
        md = ar.render_scenarios(ar.by_scenario(self.runs()), "x")
        self.assertIn("## Periferie", md)
        self.assertIn("| P6d | peri_walk | 2/2 | 1.0 (0.9–1.1) | 2/2, 2.4 (1.9–2.9) | 0.80 | 76 | 5.0 | 1 | 1/2 | glimpse 1 |", md)
        self.assertIn("| P6b | peri_stand | 0/1 | - | 0/1 | - | - | - | 0 | - | - |", md)

    def test_no_peripheral_table_without_p6_or_glimpses(self) -> None:
        md = ar.render_scenarios(ar.by_scenario(ByScenario().runs()), "x")
        self.assertNotIn("## Periferie", md)


class GrappleStats(unittest.TestCase):
    """Rvačka při chycení (0.0.3e+, pravidlo 28): výsledky rvaček, metoda, reakce, délka a druhá zombie."""

    @staticmethod
    def grapple(t: float, outcome: str, method: str, react: float | None, dur: float, second: bool = False,
                near0: float | None = None) -> dict:
        return ev(t, "grapple", pid=1, zid=1, t0=round(t - dur, 2), react=react, method=method, item="knife",
                  stamina=100.0, dur=dur, outcome=outcome, grip=0.0, hits=2, near0=near0, near1=None, second=second)

    def runs(self) -> list:
        freed = [self.grapple(2.0, "ESCAPED_GRAB", "lmb", 0.4, 1.0), ev(2.0, "bot_end", reason="ESCAPED_GRAB")]
        wounded = [self.grapple(2.0, "WOUNDED", "rmb", 0.7, 1.4), ev(2.0, "bot_end", reason="WOUNDED")]
        dead = [self.grapple(1.0, "ESCAPED_GRAB", "combo", 0.3, 0.4, near0=2.5),
                self.grapple(4.0, "DEAD", "none", None, 0.6, second=True), ev(4.0, "outcome", outcome="DEAD")]
        return [ar.parse([HEADER, *bot_attempt(1, "grapple_knife", "G1k", 0.5, freed),
                          *bot_attempt(2, "grapple_knife", "G1k", 10.0, freed),
                          *bot_attempt(3, "grapple_knife", "G1k", 20.0, wounded),
                          *bot_attempt(4, "grapple_two", "G2", 30.0, dead)])]

    def test_grapple_stats(self) -> None:
        groups = ar.by_scenario(self.runs())
        g = ar.grapple_stats(groups["grapple_knife"])
        self.assertEqual(g["n"], 3)
        self.assertEqual(g["grapples"], 3)
        self.assertEqual(g["results"], {"ESCAPED_GRAB": 2, "WOUNDED": 1, "DEAD": 0})
        self.assertEqual(g["methods"], {"lmb": 2, "rmb": 1})
        self.assertAlmostEqual(g["dur_median"], 1.0)
        self.assertAlmostEqual(g["react_median"], 0.4)
        two = ar.grapple_stats(groups["grapple_two"])
        self.assertEqual(two["results"], {"ESCAPED_GRAB": 1, "WOUNDED": 0, "DEAD": 1})
        self.assertEqual((two["second"], two["dead_attempts"]), (1, 1))
        self.assertEqual(two["dead_t"], [4.0])
        self.assertAlmostEqual(two["near0_median"], 2.5)
        self.assertEqual(ar.scenario_stats(groups["grapple_two"])["outcomes"]["TIMEOUT"], 0, "DEAD není TIMEOUT")

    def test_grapple_result_is_not_timeout(self) -> None:
        # Pravidlo 27: pokus, který bot ukončil po rvačce, má výsledek nejhorší rvačky, ne TIMEOUT.
        s = ar.scenario_stats(ar.by_scenario(self.runs())["grapple_knife"])
        self.assertEqual(s["outcomes"]["TIMEOUT"], 0)

    def test_grapple_table(self) -> None:
        md = ar.render_scenarios(ar.by_scenario(self.runs()), "x")
        self.assertIn("## Rvačka", md)
        self.assertIn("| G1k | grapple_knife | 3 | 2/1/0 | 0/3 | lmb 2, rmb 1 | 0.40 | 1.00 | - | 0 |", md)
        self.assertIn("| G2 | grapple_two | 2 | 1/0/1 | 1/1 (4.0 s) | combo 1, none 1 | 0.30 | 0.50 | 2.5 | 1 |", md)

    def test_no_grapple_table_without_grapples(self) -> None:
        run = ar.parse([HEADER, *bot_attempt(1, "car_walk", "H2", 0.5, [ev(5.0, "outcome", outcome="CAUGHT")])])
        self.assertNotIn("## Rvačka", ar.render_scenarios(ar.by_scenario([run]), "x"))


class Files(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        for name in ("2026-12-15_20-00-00", "2026-12-16_09-00-00", "2026-12-16_14-30-00"):
            (self.dir / f"{name}.jsonl").write_text(json.dumps(HEADER) + "\n", encoding="utf-8")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_select_latest_and_since(self) -> None:
        self.assertEqual([p.stem for p in ar.select(self.dir, latest=True)], ["2026-12-16_14-30-00"])
        self.assertEqual([p.stem for p in ar.select(self.dir, since="2026-12-16")],
                         ["2026-12-16_09-00-00", "2026-12-16_14-30-00"])

    def test_load_skips_unfinished_last_line(self) -> None:
        f = self.dir / "2026-12-16_14-30-00.jsonl"
        f.write_text(json.dumps(HEADER) + "\n" + json.dumps(ev(0, "attempt", quick=False)) + "\n{\"t\":0.1,\"a", encoding="utf-8")
        run = ar.load(f)
        self.assertEqual(len(run.attempts), 1)

    def test_write_summary_next_to_out_dir(self) -> None:
        f = self.dir / "2026-12-16_09-00-00.jsonl"
        rows = [HEADER, ev(0, "attempt", quick=False), sample(0.1, (0, 0), [zb(1, 3, 0, "CHASE", (0, 0))]),
                ev(0.2, "hit", zid=1, dmg=8.8, x=2, z=0)]
        f.write_text("\n".join(json.dumps(r) for r in rows) + "\n", encoding="utf-8")
        out = ar.write_summary(f, self.dir / "md", html_map=True)
        self.assertEqual(out.name, "2026-12-16_09-00-00.md")
        self.assertTrue(out.read_text(encoding="utf-8").startswith("# Záznam 2026-12-16_09-00-00"))
        self.assertIn("<svg", (self.dir / "md" / "2026-12-16_09-00-00.html").read_text(encoding="utf-8"))

    def test_write_scenario_table_from_files_and_goals(self) -> None:
        f = self.dir / "car_walk.jsonl"
        rows = [HEADER, *bot_attempt(1, "car_walk", "H2", 0.5, [ev(5.0, "outcome", outcome="CAUGHT")])]
        f.write_text("\n".join(json.dumps(r) for r in rows) + "\n", encoding="utf-8")
        goals_file = self.dir / "scenarios.json"
        goals_file.write_text(json.dumps({"scenarios": [{"name": "car_walk", "id": "H2", "goal": "chycen do 20 s"}]}),
                              encoding="utf-8")
        out = ar.write_scenarios([f], self.dir / "vysledky.md", "test", ar.scenario_goals(goals_file))
        md = out.read_text(encoding="utf-8")
        self.assertIn("| H2 | car_walk | 1 | 1/0/0/0/0 | 5.0 |", md)
        self.assertIn("chycen do 20 s", md)
        self.assertEqual(ar.scenario_goals(self.dir / "chybi.json"), {})


class Heatmap(unittest.TestCase):
    """Heatmapa města (docs/design/mesto.md pravidlo 42): vzorky hráče do buněk 2 m nad výřezem seedu."""

    def run_rows(self) -> list[dict]:
        rows = [dict(HEADER, scene="res://scenes/level/city.tscn")]
        rows.append(ev(0.0, "attempt", 1, mode="city", city="dobris", city_seed="CZ-7K3QX"))
        rows += [sample(0.1, (101.0, 201.0), []), sample(0.2, (101.5, 201.5), []), sample(0.3, (105.0, 201.0), [])]
        rows.append(ev(0.35, "grab", 1, pid=1, zid=1))
        rows.append(ev(0.4, "attempt", 2, mode="city", city="dobris", city_seed="CZ-AAAAA"))
        rows.append(sample(0.5, (101.0, 201.0), [], a=2))
        return rows

    def level(self) -> dict:
        return {"name": "seed_CZ-7K3QX", "generated": True, "seed": "CZ-7K3QX", "center": [100.0, 200.0],
                "size": [20, 10], "markers": [{"id": "domov", "at": [5, 0]}, {"id": "heat_old", "at": [0, 0]}],
                "overlays": [{"name": "otevřenost", "cell": 2, "origin": [-10, -5], "values": [[0]], "colors": {"0": "#000000"}},
                             {"name": "heatmapa", "cell": 2, "origin": [-10, -5], "values": [[9]], "gradient": ["#ffffff", "#000000"]}]}

    def test_vzorky_jen_ze_seedu_do_bunek_od_stredu_vyrezu(self):
        run = ar.parse(self.run_rows())
        heat = ar.heatmap([run], "CZ-7K3QX", [100.0, 200.0], [20, 10])
        self.assertEqual(heat["cell"], 2.0)
        self.assertEqual(heat["origin"], [-10, -5])
        self.assertEqual(len(heat["values"]), 5)
        self.assertEqual(len(heat["values"][0]), 10)
        # (101, 201) a (101.5, 201.5) leží v buňce (5, 3), (105, 201) v (7, 3); pokus 2 je jiný seed.
        self.assertEqual(heat["values"][3][5], 2)
        self.assertEqual(heat["values"][3][7], 1)
        self.assertEqual(sum(map(sum, heat["values"])), 3)
        self.assertEqual(heat["catches"], [[5.0, 1.0]])

    def test_zapis_nahradi_starou_heatmapu_a_znacky(self):
        level = ar.apply_heatmap(self.level(), ar.heatmap([ar.parse(self.run_rows())], "CZ-7K3QX", [100.0, 200.0], [20, 10]))
        names = [o["name"] for o in level["overlays"]]
        self.assertEqual(names, ["otevřenost", "heatmapa"])
        self.assertEqual(level["overlays"][1]["values"][3][5], 2)
        ids = [m["id"] for m in level["markers"]]
        self.assertEqual(ids, ["domov", "heat_catch1"])

    def test_soubor_seedu_se_prepise(self):
        with tempfile.TemporaryDirectory() as tmp:
            run_path = Path(tmp) / "run.jsonl"
            run_path.write_text("\n".join(json.dumps(r) for r in self.run_rows()), encoding="utf-8")
            level_path = Path(tmp) / "seed_CZ-7K3QX.json"
            level_path.write_text(json.dumps(self.level()), encoding="utf-8")
            self.assertEqual(ar.write_heatmap([run_path], level_path), 3)
            level = json.loads(level_path.read_text(encoding="utf-8"))
            self.assertEqual(level["overlays"][1]["values"][3][7], 1)


if __name__ == "__main__":
    unittest.main()
