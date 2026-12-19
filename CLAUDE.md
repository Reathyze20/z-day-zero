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
- `tools/` – build_assets, make_palette, run_tests, run_godot, bump_version, export_playtest_notes,
  level_plan, review_board, capture.
- `docs/design/` specifikace funkcí, `docs/bugs.md`, `docs/decisions/log.md`, `docs/playtests/`.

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
- Architektura (mapa systémů, pravidla, pořadí úklidu dluhu) je v `docs/architektura.md`; strojově
  ji hlídá `[zdz-arch]` v `run_tests.py` (dluh smí jen klesat, výjimka `# arch-ok: <důvod>`).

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
5. Generativní AI na viditelné assety nepoužívej (ADR 0002). Výjimky: placeholder `tmp_*` a postavy
   a zombie se základem z Tripa z našich konceptů (`art/source/tripo/`), vždy s úpravou týmem.

## Studio: kdo je kdo

Tomáš je **režisér**: zadává záměr, schvaluje, hraje a říká verdikt. Hlavní session je
**producent** a koordinuje tým v `.claude/agents/`: `game-designer` (specifikace),
`gameplay-programmer` (kód + testy), `tech-artist` (generátory), `asset-reviewer`
(verdikt k náhledu, nic neupravuje), `qa-tester` (testy, hra přes MCP, `docs/bugs.md`).

Tok: `/zadani <záměr>` → Tomáš schválí specifikaci v `docs/design/` → `/postav <funkce>`
→ Tomáš hraje (F1 ladění, F2 poznámky, F3 overlay, F12 screenshot) → `/verdikt <poznámky>`.
Navíc `/status` (stav na max 15 řádků), `/asset` (model), `/release` (vydání).
`/vize <téma>` je diskuze o představě hry: producent oponuje z pohledu realismu, techniky,
zábavy a scope, závěry po schválení zapíše do GDD, logu, roadmapy a `docs/napady.md`.

## Pravidla týmu

- **Hra je po každém kroku spustitelná** a `python tools/run_tests.py` prochází.
- **Milník trvá max 1 týden.** Když se to nestíhá, zmenši rozsah (neprodlužuj).
- **Rozhodnutí se zapisují** do `docs/decisions/log.md` (krátce, s datem a důvodem);
  velká architektonická jdou do ADR.
- **Tým se Tomáše ptá jen na jeho roli**: záměr, schválení, verdikt (pocit z hraní,
  priority). Technické volby (struktura, názvy, seamy testů, knihovny v rámci ADR)
  dělá tým sám a zapíše je do logu.
- Laditelné hodnoty jsou `@export var tune_*` na uzlech ve skupině `tunable` (panel F1);
  naladěný preset je v `game/presets/` a patří do gitu. F1 a F2 jsou jen v debug buildu.

## Autonomní režim (režisér 2026-12-17)

Tým staví pilot do 0.1.0 sám, Tomáš pak pilot hraje a ladí společně s týmem.

- **Specifikace schvaluje producent**, když sedí na `docs/roadmap.md`, `docs/GDD.md` a ADR
  (zapíše `[producent]` do logu). Tomáš dostane krátký přehled a může vetovat. Na Tomáše
  jdou jen skutečné záměry: tón, gore, nový scope, rozpor s pilíři, změna pořadí milníků.
- **Nic proti knihám:** každá specifikace končí sekcí „Soulad s knihami“ (princip / doporučení
  → jak ho plní, nebo proč se vědomě odchyluje). Producent ji před schválením porovná
  s `docs/knowledge/principy.md` a `docs/plan-z-knih.md` (mapa doporučení → milník → stav).
  Odchylka bez důvodu = specifikace se vrací designérovi.
- **Nejvýš 2 souběžné proudy** (režisér 2026-12-19): hra (aktuální milník) a postavy / animace.
  Každý proud má vlastní worktree a větev `exp/<téma>`, producent je slučuje a řeší konflikty.
  Hotový proud se sloučí do `main` a jeho worktree se smaže dřív, než začne další.
  Nápad mimo oba proudy jde do `docs/napady.md`, ne do nového worktree.
- **Souběh headless Godotu** (režisér 2026-12-17): testy a boti až 3 najednou, každý worktree
  s vlastní uživatelskou složkou (`export APPDATA="C:/Users/reath/zdz_tmp/userdata/<worktree>"`
  ve stejném shellu před `run_tests.py`, `bot_runs.py`, `export_runs.py`). Před spuštěním
  `tasklist | grep -c Godot_v4`; při ≥ 3 nebo existujícím `C:/Users/reath/zdz_tmp/godot_exclusive.lock`
  počkat. Import projektu a měření FPS jsou výhradní: počkat na 0 jiných běhů a držet ten zámek.
  Když režisér hraje, neběží nic. Jeho hraní používá standardní `%APPDATA%`.
- **Model podle náročnosti** (parametr `model` u Agent; agenti nemají model ve frontmatter):
  - `haiku`: mechanika – čtení záznamů a logů, souhrny botů, zápis bugů z hotového rozboru,
    drobné úpravy dokumentů, kontrola kódu proti jednoduchému pravidlu,
  - `sonnet`: většina práce – implementace podle hotové specifikace, QA, specifikace
    přímočarých milníků, tech-artist,
  - `opus`: těžké volby – specifikace s ostrými kompromisy (boj, šíření a fronta),
    architektura (město, interiéry, výkon), záludné ladění, které `sonnet` nevyřešil.
  Dražší model než `opus` jen na pokyn Tomáše.
- Větve `exp/*` se průběžně pushují (záloha); `main` až po verdiktu Tomáše.

## Jedna session = jedno téma (režisér 2026-12-19)

- Session se drží jednoho tématu (milník, postava, verdikt). Jiné téma, které se objeví
  uprostřed, se zapíše do `docs/napady.md` a pokračuje se v původním.
- Konec tématu: commit + push, stav zapsat do `docs/roadmap.md` / `docs/decisions/log.md`
  a doporučit Tomášovi `/clear`. Na compact se nespoléhá: co není v gitu ani v `docs/`, ztratí se.
- Otázky na Tomáše chodí v jednom bloku na konci kroku, ne po jedné.
- Hraní spouští `/hraj` (aktuální build z `main` + co zkusit), ne opakované „zapni hru“.

## Workflow změny

1. Záměr → specifikace (`/zadani`) → schválení. U velké změny krátký plán a OK.
2. Implementace v malých krocích, testy (po jednom: červený → zelený). Milník se staví
   po **kouscích, které Tomáš hraje hned** (ne celý milník najednou).
3. `python tools/run_tests.py` + spustit hru / MCP screenshot. Před předáním ke hře
   **boti ověří čísla** proti cílům specifikace a producent připraví
   `docs/playtests/co_zkusit.md` (F8 ve hře, `python tools/hraj.py`). Detail: `/postav`.
4. Zápis do `CHANGELOG.md` pod `[Unreleased]`.
5. Commit ve stylu Conventional Commits: `feat:`, `fix:`, `art:`, `docs:`, `chore:`, `test:`.
6. **Commit po každém dokončeném kroku** (ne až na konci dne), a po commitu `git push`.
   Díky tomu jde kdykoli vrátit cokoli zpět.
7. **Před riskantní změnou nová větev** (`git switch -c exp/<téma>`): velký refaktor,
   změna generátoru používaného víc assety, úprava pipeline, pokusy, které mohou
   rozbít hru. Hotové se mergne do `main`, nepovedené se zahodí.

## Devlog

`/devlog` z CHANGELOGu, commitů, rozhodnutí a screenshotů od posledního záznamu připraví do
`docs/devlog/` **návrh** (X česky + anglicky, delší příspěvek, osnova videa). Příběh: tester, který
s AI týmem staví zombie hru z českého městečka. **Nic nepublikuj**, jen připrav ke schválení Tomáše.
Média: ve hře **F12** = screenshot, **Shift+F12** = záznam snímků; `python tools/capture.py gif`
je převede na GIF. Vše jde do `docs/devlog/media/`. Detail: `docs/devlog/README.md`.

## Review board (kontrola obrázky)

`python tools/review_board.py` (VS Code task „ZDZ: Review board“) vyrobí `docs/review/index.html`:
náhledy assetů z `art/previews/`, screenshoty ze hry (`docs/review/screenshots/`, `docs/devlog/media/`)
a reference z `docs/references/` vedle sebe. Tomáš u každé položky dá Schválit / Přepracovat
a poznámku, ukládá se do `docs/review/verdicts.json`. **Tým si verdikty přečte**
(`python tools/review_board.py --summary`) před další prací na assetu a nepracuje proti nim.
Nejdřív `python tools/build_assets.py --preview`, ať jsou náhledy aktuální.

## Úrovně nejdřív ve 2D

Úroveň se nestaví rovnou ve 3D. `/level <jméno a záměr>`: AI napíše `docs/levels/<jméno>.json`
(zóny šíření, průchody, budovy otevřené / zamčené, loot, start hráče, místa první proměny),
`python tools/level_plan.py <jméno>` z něj vyrobí `docs/levels/<jméno>.html`. Tomáš připomínkuje,
až po schválení plánu vznikne 3D greybox v Godotu. Podklad z OSM/RÚIAN: `base_map` v plánu
ukazuje na výstup `tools/prepare_city.py` (stejné souřadnice v metrech).

## Nejdřív zábava, grafika až potom

Dokud milník **0.1.0** nepotvrdí, že je hra zábavná, **nevzniká žádná nová finální grafika
ani koncepty**. Nové věci jsou jen greybox (kvádry, kapsle, barevné plochy). Výjimky platí
jen pro to, co už existuje: look-dev scéna a postavy z 0.0.3a (jen opravy, žádné rozšiřování).
Další výjimku smí udělat jen režisér a zapíše se do `docs/decisions/log.md`. Výjimka 2026-12-18:
finální postavy a zombie vznikají souběžně s hrou (nesmějí brzdit milníky).
Detail a pořadí milníků: `docs/roadmap.md`.

## Nedělej

- Neměň `game/assets/models/` ručně.
- Pluginy/addony přidávej **jen se schválením Tomáše**, a každý zapiš do ADR
  a do `CHANGELOG.md` (proč, verze, licence). Godot AI (ADR 0005) je schválený.
  GUT zatím ne, stačí vlastní runner.
- Nerozšiřuj scope pilotu (viz „Co NEDĚLÁME“ v GDD) bez domluvy.
