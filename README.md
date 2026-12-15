# Z Day Zero

Open-world zombie survival z pohledu shora. Začínáš v den, kdy apokalypsa vypukne,
a sleduješ, jak se nákaza šíří malým českým městem. Sháníš zásoby, přežíváš
a barikáduješ se proti rychlým, agresivním infikovaným.

**Verze:** viz soubor [`VERSION`](VERSION) · **Změny:** [`CHANGELOG.md`](CHANGELOG.md)

## Struktura

```
z-day-zero/
├── game/                 Godot 4 projekt (tohle otevíráš v Godotu)
│   ├── scenes/           scény (main, player, level…)
│   ├── scripts/          sdílené skripty a autoloady
│   ├── assets/models/    VYGENEROVANÉ modely (.glb) – needituj ručně
│   └── tests/            testy (vlastní mini runner, bez pluginů)
├── art/
│   ├── palette/          paleta barev (palette.json → palette.png)
│   ├── blender/lib/      sdílená knihovna pro generátory
│   ├── blender/generators/  generátory modelů (Python pro Blender)
│   ├── source/           ručně dělané .blend soubory
│   └── assets.toml       seznam assetů + parametry → co se má vygenerovat
├── tools/                build_assets.py, make_palette.py, bump_version.py, run_tests.py
├── docs/                 GDD, roadmapa, art style, rozhodnutí (ADR)
├── .claude/commands/     příkazy pro Claude Code (/feature, /asset, /playtest, /release)
├── .vscode/              tasks, launch, doporučená rozšíření
└── .github/workflows/    CI (kontrola skriptů, import projektu, testy)
```

## Co potřebuješ

| Nástroj | Proč |
|---|---|
| **Godot 4.5+** (standard, ne .NET) | engine |
| **Blender 4.2+** | generování a úpravy modelů |
| **Python 3.11+** | nástroje v `tools/` |
| **Git + Git LFS** | verzování, velké binární soubory (.blend, .glb, .png) |
| **VS Code** | rozšíření se nabídnou sama (`.vscode/extensions.json`) |

Cesty k Godotu a Blenderu nastav v `.vscode/settings.json`
(`zdz.godotPath`, `zdz.blenderPath`), nebo je měj v PATH.

## Každodenní práce (VS Code → Terminal → Run Task…)

| Task | Co dělá |
|---|---|
| `ZDZ: Build palette` | z `art/palette/palette.json` vyrobí `palette.png` |
| `ZDZ: Build all assets` | spustí Blender na pozadí pro každý asset z `art/assets.toml` → `game/assets/models/*.glb` |
| `ZDZ: Build one asset` | to samé pro jeden asset (zeptá se na jméno) |
| `ZDZ: Run game` | spustí hru |
| `ZDZ: Open editor` | otevře projekt v Godot editoru |
| `ZDZ: Run tests` | headless testy (`game/tests/test_*.gd`) |
| `ZDZ: Bump version` | zvedne verzi ve `VERSION`, `project.godot` a `CHANGELOG.md` |

Z příkazové řádky totéž:

```bash
python tools/make_palette.py
python tools/build_assets.py              # všechno
python tools/build_assets.py panelak_8p   # jeden asset
python tools/run_tests.py
python tools/bump_version.py patch        # 0.0.1 → 0.0.2
```

## Verzování

[SemVer](https://semver.org/lang/cs/). Před 1.0 platí:

- `0.0.x` – pilot / prototyp (ověřujeme, jestli je to zábavné)
- `0.x.0` – vertical slice, demo, early access
- `1.0.0` – vydání

Jediný zdroj pravdy je soubor `VERSION`; `bump_version.py` ho propíše do
`game/project.godot` a založí sekci v `CHANGELOG.md`. Každá verze = git tag `vX.Y.Z`.

## První spuštění

```bash
git init
git lfs install
git add .
git commit -m "chore: project skeleton v0.0.1"
git tag v0.0.1
```

Pak v Godotu *Import* → `game/project.godot` → Run (F5).
WASD pohyb, Shift sprint, kolečko myši zoom.
