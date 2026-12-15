# Changelog

Formát podle [Keep a Changelog](https://keepachangelog.com/cs/1.1.0/),
verzování podle [SemVer](https://semver.org/lang/cs/).

## [Unreleased]

### Grafika
- Náhled assetu (`--preview`) je teď jeden PNG 2×2: zepředu, zezadu, shora, izometricky
  (CPU Cycles, 24 samplů, dlaždice 640×480).
- Kontrola kvality: subagent `.claude/agents/asset-reviewer.md` (jen čtení) vrací verdikt
  OK / PŘEPRACOVAT a max 5 úprav; `/asset` ho volá ve smyčce max 3 kola.
- `docs/references/` s README (pojmenování `<asset nebo kategorie>_<popis>.jpg`, jen interní podklad).

### Přidáno (0.0.2 Hráč, čeká na ruční playtest)
- Stamina (`scripts/player/stamina.gd`): sprint ubírá 25/s, plížení 3/s, obnova 15/s
  po prodlevě 1 s, zámek po vyčerpání do 30. 5 testů.
- Hluk po krocích (`scripts/player/footsteps.gd`): poloměry 0 / 2 / 8 / 18 m,
  intervaly 0,8 / 0,55 / 0,32 s, hráč vysílá `Events.noise_emitted`. 5 testů.
- Otáčení kamery po 90° na Q / R s plynulým přechodem (`CameraRig.next_yaw`). 2 testy.
- F3 debug overlay: prstenec hluku, pruh staminy a režim pohybu.
- ADR 0003 (procedurální město z OSM) a ADR 0004 (generování interiérů).
- ADR 0006 (co-op ve verzi 0.2.0), GDD: pravidla staminy, hluku, kamery a co-opu,
  roadmapa: kritéria 0.0.2 a milník 0.2.0.
- Plugin Godot AI 3.2.4 v `game/addons/godot_ai/` (MCP pro editor), viz ADR 0005.

### Opraveno
- Testovací runner už nepřeskakuje soubor, který se nepodařilo načíst (parse error
  se dřív tvářil jako zelený výsledek).
- `tools/zdz_paths.py` najde Blender i v `C:\Program Files\Blender Foundation\`
  bez nastavené proměnné `ZDZ_BLENDER`.

### Změněno
- Roadmapa přepsána: zombie (0.0.3) před procedurálním městem (0.0.4) a interiéry
  (0.0.5), ostatní milníky přečíslovány. 0.0.1 je jen kostra.
- GDD: seed a mapa z reálných dat OSM, vstup do všech budov, otáčení kamery,
  výřez zdí, zóny 2 × 2, upravené „Co NEDĚLÁME“.
- `CLAUDE.md`: pluginy povolené po zápisu do ADR.

## [0.0.1] - 2026-12-15

### Přidáno
- Kostra projektu: Godot projekt v `game/`, struktura `art/`, `tools/`, `docs/`.
- Greybox scéna: rovina, pár budov z kvádrů, hráč s izometrickou kamerou (WASD, sprint, zoom).
- Asset pipeline Blender → Godot (`tools/build_assets.py`, `art/assets.toml`).
- Sdílená paleta barev (`art/palette/palette.json` → `palette.png`).
- První generátor modelu: panelák (`art/blender/generators/panelak.py`).
- Mini testovací runner (`game/tests/`), VS Code tasks, CI workflow.
- Dokumentace: GDD, roadmapa, art style, ADR.
- Workflow pro Claude Code (`CLAUDE.md`, `.claude/commands/`).
