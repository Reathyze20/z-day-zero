# ADR 0005: Plugin Godot AI v projektu

- **Stav:** přijato
- **Datum:** 2026-12-15

## Kontext

`CLAUDE.md` počítá s godot-ai MCP (scény, uzly, screenshot, spuštění hry, logy),
ale projekt neměl nainstalovaný editorový plugin, takže se MCP nemělo k čemu
připojit.

## Rozhodnutí

- Do `game/addons/godot_ai/` jsem zkopíroval plugin **Godot AI verze 3.2.4**
  (stejná verze, jakou už používají jiné projekty na tomhle počítači) a zapnul ho
  v `game/project.godot` (`[editor_plugins]`).
- Plugin je jen vývojářský nástroj. Do vydané hry se nedostává, pokud ho při exportu
  vynecháme z export presetu.
- Licence je v `game/addons/godot_ai/LICENSE`.

## Důsledky

- Ve složce pluginu se ručně nic needituje. Aktualizace viz níže (pro v4 neplatí
  původní „složka se nahradí celá“).
- Plugin při běhu hry přidává pomocný autoload pro snímky obrazovky a logy.
  Před exportem pro Steam ověřit, že se do buildu nedostane (milník vertical slice).

## Aktualizace na v4 (zjištění 2026-12-16, zatím neprovedeno)

Na GitHubu (`hi-godot/godot-ai`) je v4.6.2 z 2026-12-15. Podle poznámek k vydání 4.0.0
a `docs/v4-migration.md` (stav k tagu v4.6.2):

- v4 je lámající vydání. **Soubory z vydání se nesmí rozbalit přes `addons/godot_ai/`.**
  Jediná podporovaná cesta je tlačítko **Update** v docku Godot AI v otevřeném editoru
  (poslední v3 je 3.2.5, my máme 3.2.4; editor se jednou restartuje).
- Migrace nemění jen složku v gitu. Odstraní z `project.godot` autoload
  `_mcp_game_helper` a **přepíše záznam klienta Claude Code**. Ten je na úrovni
  uživatele (`~/.claude.json`, `godot-ai==3.2.4 … attach --port 8000 --ws-port 9500`)
  a sdílí ho všechny pracovní kopie i ostatní projekty na počítači.
- Server a plugin v3 a v4 spolu nemluví (spojení se odmítne). Po migraci jedné kopie
  přijdou o MCP všechny kopie a projekty, které mají ještě plugin 3.2.4.
- Požadavky splňujeme: Godot 4.7.1, uv 0.12.7 (min. 0.9.25), Python 3.11–3.14 přes uv.
- Předchozí verzi si updater nechá v `game/addons/.godot_ai_update/backup/`
  (přidat do `.gitignore`).

Proto se aktualizace **nedá vyzkoušet na vlastní větvi**: zahozením větve se nastavení
klienta nevrátí a ostatní pracovní kopie mezitím nefungují.

Co by přinesla: ověřené spojení mezi klientem, serverem a editorem (v3 poslouchá na
`127.0.0.1:8000` bez ověření), bezpečnostní opravy závislostí serveru (4.3.1), profilování
běžící hry a krokování po snímcích přes `game_manage`, `test_run` v podsložkách,
dotazy na navigaci. Pro milníky 0.0.3b–0.0.3d nic z toho nepotřebujeme.

### Bezpečnostní upozornění (zjištění 2026-12-16)

Na `hi-godot/godot-ai` vyšla 24. 10. čtyři upozornění (balíček `godot-ai`, pip). Verze 3.2.4
se týkají dvě:

- **GHSA-p5x8-v25q-qw69** (High, opraveno v 3.2.5): většina příkazů obchází `McpPathValidator`,
  takže přes MCP jde zapisovat mimo projekt (`../`), načítat neověřené soubory a přepsat
  `project.godot`.
- **GHSA-57gf-8755-xc98** (Moderate, opraveno v 4.3.1): na Windows jde zákaz zápisu
  (`project.godot`, `override.cfg`, `.godot/`) obejít jiným zápisem cesty.
- GHSA-gw6h-44vw-g5rc a GHSA-pp3p-fhg5-f429 se nás netýkají (opraveno už v 2.7.0).

Reálné riziko je nízké: MCP běží jen lokálně a zneužít ho jde jen přes agenta, kterého
navede škodlivý text (prompt injection). Aktualizace na v4 je tím ale **potřebná, ne jen
užitečná**. Režisér 2026-12-16 rozhodl: provést ji, až bude `exp/boj` sloučený do `main`
a vedlejší pracovní kopie (`zdz-0.0.3b`, `zdz-0.0.3d`, `zdz-boj`) uklizené. Po migraci
přijdou o MCP i ostatní projekty na počítači s pluginem 3.2.4 (`project_monster_fighter`,
`monster-clash`, `TD Project`, `td-path`), dokud v nich někdo neklikne na Update.

Postup, až na ni dojde: (1) větve milníků jsou sloučené v `main` a běží jen jedna pracovní
kopie, (2) commit, zavřené ostatní session Claude Code, (3) Tomáš klikne na **Update**
v docku, (4) ověřit `editor_state`, spuštění hry, logy a screenshot, upravit názvy
nástrojů v `.claude/agents/`, kdyby se změnily, (5) zapsat verzi sem a do `CHANGELOG.md`.
Nebrat vydání mladší než pár dní.
