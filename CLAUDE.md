# Z Day Zero – instrukce pro Claude

Zombie survival z pohledu shora, Godot 4.7, GDScript, low-poly grafika z vlastní
pipeline. Sólo vývojář (Tomáš), komunikace česky, kód a identifikátory anglicky,
komentáře a dokumentace česky.

## Než začneš cokoli dělat

1. Přečti `docs/roadmap.md` – na jaké verzi jsme a co je cílem milníku.
2. U herních mechanik zkontroluj `docs/GDD.md` (pilíře + „Co NEDĚLÁME“).
   Když požadavek odporuje pilířům nebo scope, řekni to dřív, než začneš.
3. U grafiky dodržuj `docs/art-style.md`.

## Struktura

- `game/` – Godot projekt (`res://`). Scény v `scenes/<oblast>/`, skript leží vedle scény.
- `game/scripts/autoload/` – `InputActions` (vstupy v kódu), `Events` (sběrnice signálů).
- `game/assets/models/` – **generované** .glb. Nikdy needituj ručně, měň generátor.
- `art/blender/generators/*.py` – generátory modelů, `art/blender/lib/zdz_common.py` – `Builder`.
- `art/assets.toml` – co se generuje a s jakými parametry.
- `tools/` – build_assets, make_palette, run_tests, run_godot, bump_version.

## Příkazy

```bash
python tools/run_tests.py                       # testy (musí projít před commitem)
python tools/build_assets.py [jméno] --preview  # modely + PNG náhledy v art/previews/
python tools/build_assets.py --bpy              # bez Blenderu, přes pip balíček bpy
python tools/run_godot.py [--editor]            # spustit hru / editor
python tools/bump_version.py patch              # nová verze
```

Když je otevřený Godot editor, je k dispozici **godot-ai MCP** (scény, uzly,
skripty, screenshot editoru, spuštění hry, logy). Používej ho na ověření, že
scéna vypadá a běží, jak má.

## Konvence GDScriptu

- Statické typování všude (`var speed: float`, `func f(x: int) -> void`).
- Soubory `snake_case.gd`, `class_name` v `PascalCase` jen u tříd, které se
  používají odjinud.
- Logiku, kterou jde testovat bez scény, dávej do `static func` a napiš na ni test.
- Komunikace mezi systémy přes signály (`Events`), ne přes `get_node("../../..")`.
- Nové vstupy přidávej do `InputActions.ACTIONS`, ne do project.godot.
- Tunable hodnoty jako `@export`, ať jdou ladit v inspektoru.

## Testy

- Soubor `game/tests/test_<oblast>.gd`, `extends "res://tests/test_case.gd"`,
  metody `test_*()`. Asserty: `assert_true`, `assert_eq`, `assert_almost_eq`,
  `assert_vec_almost_eq`.
- Každá nová čistá logika (výpočty, stavové automaty, šíření nákazy) = test.

## Asset pipeline

1. Nový typ modelu = nový generátor v `art/blender/generators/` (kopíruj strukturu
   `panelak.py`: `DEFAULTS`, `build(p, b)`, `run_generator(...)`).
2. Barvy jen jménem z `art/palette/palette.json`. Novou barvu přidej NA KONEC.
3. Zapiš asset do `art/assets.toml`, spusť build s `--preview` a **podívej se na
   náhled** v `art/previews/<jméno>.png`, než prohlásíš hotovo.
4. Hlídej rozpočet trojúhelníků (build ho vypisuje) podle `art-style.md`.
5. Generativní AI na viditelné assety nepoužívej (ADR 0002). Výjimka: placeholder `tmp_*`.

## Workflow změny

1. Krátký plán (co, kde, jak to ověřím) → u větší změny ho ukaž a počkej na OK.
2. Implementace v malých krocích, testy.
3. `python tools/run_tests.py` + spustit hru / MCP screenshot.
4. Zápis do `CHANGELOG.md` pod `[Unreleased]`.
5. Commit ve stylu Conventional Commits: `feat:`, `fix:`, `art:`, `docs:`, `chore:`, `test:`.

## Nedělej

- Neměň `game/assets/models/` ručně.
- Pluginy/addony smíš přidat, když dávají smysl, ale každý zapiš do ADR
  a do `CHANGELOG.md` (proč, verze, licence). GUT zatím ne, stačí vlastní runner.
- Nerozšiřuj scope pilotu (viz „Co NEDĚLÁME“ v GDD) bez domluvy.
