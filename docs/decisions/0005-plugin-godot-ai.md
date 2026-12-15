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

- Při aktualizaci pluginu se složka nahrazuje celá, ručně se v ní nic needituje.
- Plugin při běhu hry přidává pomocný autoload pro snímky obrazovky a logy.
  Před exportem pro Steam ověřit, že se do buildu nedostane (milník vertical slice).
