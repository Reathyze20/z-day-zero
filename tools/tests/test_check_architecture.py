"""Testy tools/check_architecture.py (strážce architektury, ráčna). Spuštění: python tools/run_tests.py"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import check_architecture as arch  # noqa: E402


def rules_of(text: str, path: str = "scenes/x/x.gd") -> dict[str, list[int]]:
    """Pravidlo → čísla řádků porušení v jednom souboru."""
    report = arch.analyze_source(path, text)
    return {rule: [line for line, _ in hits] for rule, hits in report.violations.items() if hits}


class Untyped(unittest.TestCase):
    def test_netypovana_promenna(self):
        self.assertEqual(rules_of("var speed = 3.0\nvar ok: float = 1.0\nvar inferred := 2\n"), {"untyped": [1]})

    def test_export_onready_a_static(self):
        src = "@export var a = 1\n@onready var b: Node = $B\nstatic var c = 2\n@export_range(0, 1) var d := 0.5\n"
        self.assertEqual(rules_of(src), {"untyped": [1, 3]})

    def test_funkce_parametry_a_navratovy_typ(self):
        src = (
            "func ok(a: int, b := 2) -> void:\n"   # 1 ok
            "\tpass\n"
            "func no_ret(a: int):\n"                # 3 chybí ->
            "\tpass\n"
            "func bad_param(a, b: int) -> void:\n"  # 5 netypovaný a
            "\tpass\n"
            "func multi(\n"                         # 7 víceřádkový, ok
            "\t\ta: int,\n"
            "\t\tb: float) -> int:\n"
            "\treturn 1\n"
            "func multi_bad(\n"                     # 11 víceřádkový bez ->
            "\t\ta: int):\n"
            "\tpass\n"
            "static func s(x: Vector3) -> Vector3:\n"  # 14 ok
            "\treturn x\n"
            "func _init():\n"                       # 16 _init bez -> je v pořádku
            "\tpass\n"
        )
        self.assertEqual(rules_of(src), {"untyped": [3, 5, 11]})

    def test_lambda_bez_navratoveho_typu(self):
        src = (
            "func f() -> void:\n"
            "\tvar ok := func(a: int) -> bool: return a > 0\n"
            "\tvar bad := func(a): return a\n"
            "\tarr.sort_custom(func(a: int, b: int) -> bool: return a < b)\n"
            "\tbtn.pressed.connect(func() -> void: pass)\n"
            "\tbtn.pressed.connect(func(): pass)\n"
        )
        self.assertEqual(rules_of(src), {"untyped": [3, 6]})

    def test_komentare_a_retezce_neplati(self):
        src = (
            "# var x = 1\n"
            "var s: String = \"var y = 2\"\n"
            "var t: String = \"\"\"\n"
            "func g(a):\n"
            "\"\"\"\n"
            "var u: int = 1 # func h(a):\n"
        )
        self.assertEqual(rules_of(src), {})


class Coupling(unittest.TestCase):
    def test_cesta_nahoru_stromem(self):
        src = (
            "func f() -> void:\n"
            "\tvar a := get_node(\"../../Player\")\n"   # 2
            "\tvar b := $\"../Sun\"\n"                   # 3
            "\tvar c := get_parent().get_parent()\n"    # 4
            "\tvar d := get_node_or_null(^\"../X\")\n"  # 5
            "\tvar e := get_parent()\n"                 # 6 jeden krok k rodiči je v pořádku
            "\tvar f := get_node(\"Child/Leaf\")\n"     # 7 dolů je v pořádku
            "\t# get_node(\"../../x\")\n"               # 8 komentář
        )
        self.assertEqual(rules_of(src), {"parent-path": [2, 3, 4, 5]})

    def test_testy_smi_lezt_stromem(self):
        src = "func f() -> void:\n\tvar a := get_node(\"../../Player\")\n"
        self.assertEqual(rules_of(src, path="tests/test_x.gd"), {})

    def test_vstup_jen_ve_vstupni_vrstve(self):
        src = (
            "func _process(_d: float) -> void:\n"
            "\tif Input.is_action_pressed(&\"use\"):\n"          # 2
            "\t\tpass\n"
            "\tvar s: String = \"Input.is_action_pressed\"\n"     # 4 jen text
            "\tvar v := MyInput.get_vector()\n"                  # 5 jiná třída
            "\tvar w := Input.get_vector(&\"a\", &\"b\", &\"c\", &\"d\")\n"  # 6
        )
        self.assertEqual(rules_of(src), {"input-outside-layer": [2, 6]})
        self.assertEqual(rules_of(src, path="scripts/autoload/input_actions.gd"), {})
        self.assertEqual(rules_of(src, path="scenes/player/player_input.gd"), {})

    def test_dotaz_na_skupinu_zombie_a_player(self):
        src = (
            "func f() -> void:\n"
            "\tvar z := get_tree().get_nodes_in_group(\"zombie\")\n"        # 1. řádek s porušením (2)
            "\tvar p := get_tree().get_first_node_in_group(&\"player\")\n"  # 3
            "\tget_tree().call_group(\"zombie\", \"wake\")\n"              # 4
            "\tvar i := get_tree().get_nodes_in_group(\"item\")\n"         # 5 jiné skupiny nehlídáme
            "\tvar t := get_tree().get_nodes_in_group(\"tunable\")\n"      # 6
            "\tadd_to_group(\"zombie\")\n"                                 # 7 přihlášení do skupiny je v pořádku
        )
        self.assertEqual(rules_of(src), {"group-query": [2, 3, 4]})

    def test_dotazy_na_skupiny_jen_v_actors(self):
        src = (
            "func f() -> void:\n"
            "\tvar p := get_tree().get_nodes_in_group(\"player\")\n"            # 2
            "\tvar z := get_tree().get_nodes_in_group(Actors.ZOMBIE_GROUP)\n"    # 3 obejití konstantou
            "\tvar q := Actors.players(get_tree())\n"                           # 4 správně
        )
        self.assertEqual(rules_of(src), {"group-query": [2, 3]})
        self.assertEqual(rules_of(src, path="scripts/level/actors.gd"), {})

    def test_dynamicke_volani_metody_textem(self):
        src = (
            "func f(n: Node) -> void:\n"
            "\tn.call(\"take_hit\", 3)\n"           # 2
            "\tif n.has_method(&\"open\"):\n"       # 3
            "\t\tn.callv(\"open\", [])\n"           # 4
            "\tvar cb := Callable(n, \"x\")\n"      # 5 Callable nehlídáme
            "\tvar h: Variant = n.get(\"hp\")\n"     # 6 .get() nehlídáme (slovníky)
            "\tcb.call()\n"                         # 7 volání Callable je v pořádku
        )
        self.assertEqual(rules_of(src), {"dynamic-call": [2, 3, 4]})


class Exemptions(unittest.TestCase):
    def test_arch_ok_s_duvodem_na_radku_i_nad_nim(self):
        src = (
            "func f(n: Node) -> void:\n"
            "\tn.call(\"a\")  # arch-ok: metodu dodává scéna z editoru\n"   # 2 výjimka na řádku
            "\t# arch-ok: debug nástroj čte všechny zombie\n"              # 3
            "\tvar z := get_tree().get_nodes_in_group(\"zombie\")\n"       # 4 výjimka nad řádkem
            "\tn.call(\"b\")\n"                                            # 5 porušení
        )
        report = arch.analyze_source("scenes/x/x.gd", src)
        self.assertEqual({r: [n for n, _ in h] for r, h in report.violations.items() if h}, {"dynamic-call": [5]})
        self.assertEqual([n for n, _ in report.exemptions], [2, 4])
        self.assertEqual(report.bad_exemptions, [])

    def test_arch_ok_bez_duvodu_je_chyba(self):
        src = "func f(n: Node) -> void:\n\tn.call(\"a\")  # arch-ok\n\tn.call(\"b\")  # arch-ok:   \n"
        report = arch.analyze_source("scenes/x/x.gd", src)
        self.assertEqual(report.bad_exemptions, [2, 3])
        self.assertEqual({r: [n for n, _ in h] for r, h in report.violations.items() if h}, {"dynamic-call": [2, 3]})


def snap(files: dict[str, str], autoloads: list[str] | None = None,
         never_emitted: list[str] | None = None) -> "arch.Snapshot":
    reports = [arch.analyze_source(path, text) for path, text in files.items()]
    return arch.build_snapshot(reports, autoloads or [], never_emitted or [])


CALL = "func f(n: Node) -> void:\n\tn.call(\"a\")\n"
CALL2 = CALL + "\tn.call(\"b\")\n"


class Ratchet(unittest.TestCase):
    def test_stary_dluh_neshodi_rust_ano(self):
        baseline = snap({"scenes/z/z.gd": CALL}).to_baseline()
        self.assertEqual(arch.compare(snap({"scenes/z/z.gd": CALL}), baseline).errors, [])
        errors = arch.compare(snap({"scenes/z/z.gd": CALL2}), baseline).errors
        self.assertEqual(len(errors), 1)
        self.assertIn("dynamic-call", errors[0])
        self.assertIn("scenes/z/z.gd:3", errors[0])
        self.assertIn("1 → 2", errors[0])

    def test_novy_soubor_musi_byt_cisty(self):
        baseline = snap({}).to_baseline()
        errors = arch.compare(snap({"scenes/new/new.gd": CALL}), baseline).errors
        self.assertEqual(len(errors), 1)
        self.assertIn("scenes/new/new.gd:2", errors[0])

    def test_zlepseni_se_oznami(self):
        baseline = snap({"scenes/z/z.gd": CALL2}).to_baseline()
        result = arch.compare(snap({"scenes/z/z.gd": CALL}), baseline)
        self.assertEqual(result.errors, [])
        self.assertEqual(len(result.improvements), 1)
        self.assertIn("2 → 1", result.improvements[0])

    def test_velikost_souboru_s_rezervou_na_opravy(self):
        def body(n: int) -> str:
            return "extends Node\n" + "var a: int = 1\n" * (n - 1)
        limit = arch.FILE_LIMIT
        baseline = snap({"scenes/big.gd": body(limit + 100)}).to_baseline()
        self.assertEqual(baseline["file_lines"], {"scenes/big.gd": limit + 100})
        ok = snap({"scenes/big.gd": body(limit + 100 + arch.FILE_GROWTH_SLACK)})
        self.assertEqual(arch.compare(ok, baseline).errors, [])
        too_big = snap({"scenes/big.gd": body(limit + 101 + arch.FILE_GROWTH_SLACK)})
        self.assertEqual(len(arch.compare(too_big, baseline).errors), 1)
        new_big = snap({"scenes/big.gd": body(limit + 100), "scenes/new.gd": body(limit + 1)})
        errors = arch.compare(new_big, baseline).errors
        self.assertEqual(len(errors), 1)
        self.assertIn("scenes/new.gd", errors[0])

    def test_signaly_a_autoloady(self):
        baseline = snap({}, autoloads=["Events"], never_emitted=["finale_caption"]).to_baseline()
        same = snap({}, autoloads=["Events"], never_emitted=["finale_caption"])
        self.assertEqual(arch.compare(same, baseline).errors, [])
        worse = snap({}, autoloads=["Events", "Globals"], never_emitted=["finale_caption", "door_opened"])
        errors = arch.compare(worse, baseline).errors
        self.assertEqual(len(errors), 2)
        self.assertTrue(any("Globals" in e for e in errors))
        self.assertTrue(any("door_opened" in e for e in errors))

    def test_arch_ok_bez_duvodu_shodi_kontrolu(self):
        baseline = snap({}).to_baseline()
        errors = arch.compare(snap({"scenes/x.gd": "var a: int = 1  # arch-ok\n"}), baseline).errors
        self.assertEqual(len(errors), 1)
        self.assertIn("scenes/x.gd:1", errors[0])

    def test_utazeni_baseline_jen_dolu(self):
        baseline = snap({"scenes/a.gd": CALL2, "scenes/b.gd": CALL}, never_emitted=["x", "y"]).to_baseline()
        now = snap({"scenes/a.gd": CALL, "scenes/c.gd": CALL2}, never_emitted=["x", "z"])
        new = arch.tighten(now, baseline)
        # a: 2 → 1; b: zmizelo; c: nový dluh se do baseline NEdostane (zůstane chybou)
        self.assertEqual(new["violations"], {"dynamic-call": {"scenes/a.gd": 1}})
        self.assertEqual(new["signals_never_emitted"], ["x"])
        self.assertEqual(len(arch.compare(now, new).errors), 2)  # c.gd a signál z


class Project(unittest.TestCase):
    def test_signaly_bez_emitenta(self):
        events = (
            "extends Node\n"
            "signal noise_emitted(pos: Vector3, loud: float)\n"
            "signal door_opened\n"
            "signal finale_caption(text: String)\n"
            "## signal commented_out\n"
            "signal by_name\n"
        )
        sources = {
            "scenes/a.gd": "func f() -> void:\n\tEvents.noise_emitted.emit(Vector3.ZERO, 1.0)\n",
            "scenes/b.gd": "func g() -> void:\n\tEvents.emit_signal(&\"by_name\")\n",
            "scenes/c.gd": "func h() -> void:\n\tEvents.finale_caption.connect(_on)\n\t# Events.door_opened.emit()\n",
            "tests/t.gd": "func t() -> void:\n\tEvents.door_opened.emit()\n",  # test se nepočítá
        }
        self.assertEqual(arch.find_never_emitted(events, sources), ["door_opened", "finale_caption"])

    def test_autoloady_z_project_godot(self):
        text = (
            "[application]\nconfig/name=\"Z\"\n\n[autoload]\n\n"
            "InputActions=\"*res://scripts/autoload/input_actions.gd\"\n"
            "Events=\"*res://scripts/autoload/events.gd\"\n\n[display]\nwindow/size=1\n"
        )
        self.assertEqual(arch.parse_autoloads(text), ["Events", "InputActions"])


class Main(unittest.TestCase):
    def setUp(self):
        import tempfile
        self.tmp = Path(tempfile.mkdtemp())
        self.game = self.tmp / "game"
        (self.game / "scripts" / "autoload").mkdir(parents=True)
        (self.game / "addons" / "x").mkdir(parents=True)
        (self.game / "project.godot").write_text("[autoload]\nEvents=\"*res://scripts/autoload/events.gd\"\n")
        (self.game / "scripts" / "autoload" / "events.gd").write_text("extends Node\nsignal used\n")
        (self.game / "scripts" / "a.gd").write_text(CALL2 + "\tEvents.used.emit()\n")
        (self.game / "addons" / "x" / "plugin.gd").write_text("var untyped = 1\n")  # addony se nekontrolují
        self.baseline = self.tmp / "baseline.json"

    def tearDown(self):
        import shutil
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_main(self, *args: str) -> tuple[int, str]:
        import contextlib
        import io
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = arch.main([*args, "--game", str(self.game), "--baseline", str(self.baseline)])
        return code, out.getvalue()

    def test_bez_baseline_poradi_init_a_potom_ratchet(self):
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("--init-baseline", out)
        self.assertEqual(self.run_main("--init-baseline")[0], 0)
        self.assertEqual(self.run_main("--init-baseline")[0], 1)  # existující baseline init nepřepíše
        code, out = self.run_main()
        self.assertEqual(code, 0)
        self.assertIn("[zdz-arch] ok", out)

        (self.game / "scripts" / "a.gd").write_text(CALL + "\tEvents.used.emit()\n")
        code, out = self.run_main()
        self.assertEqual(code, 0)
        self.assertIn("--update-baseline", out)
        self.assertEqual(self.run_main("--update-baseline")[0], 0)
        self.assertIn('"scripts/a.gd": 1', self.baseline.read_text(encoding="utf-8"))

        (self.game / "scripts" / "a.gd").write_text(CALL2 + "\tEvents.used.emit()\n")
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("[zdz-arch] CHYBA", out)
        self.assertEqual(self.run_main("--update-baseline")[0], 1)  # zvýšit dluh nejde


if __name__ == "__main__":
    unittest.main()
