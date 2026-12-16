# Playtesty

- `<datum>-v<verze>-poznamky.md`: poznámky F2 ze hry (`python tools/export_playtest_notes.py`).
- `runs/`: záznamy pokusů z debug buildu. Hra je píše sama do `user://runs/` (`RunRecorder` v aréně, jeden soubor na spuštění).
- Po hraní: `python tools/export_runs.py --analyze` (kopie + souhrn), nebo `python tools/analyze_runs.py [soubor | --latest | --since 2026-12-16] [--html]`.
- Souhrn `runs/<datum_čas>.md` má nálezy (kroužení, ztráta zblízka, konec hledání u hráče, zaseklá zombie, víc zombie) a tabulku pokusů; `--html` přidá mapu shora.
- Do gitu jdou jen `.md`; surová `.jsonl` a `.html` jsou v `.gitignore`. Prahy nálezů: konstanty nahoře v `tools/analyze_runs.py`.
