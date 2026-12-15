# Changelog

Formát podle [Keep a Changelog](https://keepachangelog.com/cs/1.1.0/),
verzování podle [SemVer](https://semver.org/lang/cs/).

## [Unreleased]

### Změněno
- Roadmapa přepsána: zombie (0.0.3) před procedurálním městem (0.0.4) a interiéry
  (0.0.5), ostatní milníky přečíslovány. 0.0.1 je jen kostra.
- GDD: seed a mapa z reálných dat OSM, vstup do všech budov, otáčení kamery,
  výřez zdí, zóny 2 × 2, upravené „Co NEDĚLÁME“.
- `CLAUDE.md`: pluginy povolené po zápisu do ADR.

### Přidáno
- ADR 0003 (procedurální město z OSM) a ADR 0004 (generování interiérů).
- ADR 0006 (co-op ve verzi 0.2.0), GDD: pravidla staminy, hluku, kamery a co-opu,
  roadmapa: kritéria 0.0.2 a milník 0.2.0.
- Plugin Godot AI 3.2.4 v `game/addons/godot_ai/` (MCP pro editor), viz ADR 0005.

### Opraveno
- `tools/zdz_paths.py` najde Blender i v `C:\Program Files\Blender Foundation\`
  bez nastavené proměnné `ZDZ_BLENDER`.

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
