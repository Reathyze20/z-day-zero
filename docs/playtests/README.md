# Playtesty

- `<datum>-v<verze>-poznamky.md`: poznámky F2 ze hry (`python tools/export_playtest_notes.py`).
- `runs/`: záznamy pokusů z debug buildu. Hra je píše sama do `user://runs/` (`RunRecorder` v aréně, jeden soubor na spuštění).
- Po hraní: `python tools/export_runs.py --analyze` (kopie + souhrn), nebo `python tools/analyze_runs.py [soubor | --latest | --since 2026-12-16] [--html]`.
- Souhrn `runs/<datum_čas>.md` má nálezy (kroužení, ztráta zblízka, konec hledání u hráče, zaseklá zombie, víc zombie) a tabulku pokusů; `--html` přidá mapu shora.
- Do gitu jdou jen `.md`; surová `.jsonl` a `.html` jsou v `.gitignore`. Prahy nálezů: konstanty nahoře v `tools/analyze_runs.py`.

## Boti (automatické scénáře)

- `python tools/bot_runs.py` odehraje všechny scénáře z `game/tests/bot_scenarios.json` (5 opakování, jiné semínko
  zombie), `--scenario car_walk` nebo `--scenario H1,S3` jen vybrané, `--repeat N`, `--out DIR`. Celá sada ~30 s.
- Výstup `runs/bots/<datum_čas>/`: `vysledky.md` (tabulka po scénářích s ID z `scenare.md` a cílem, do gitu)
  a `<scénář>.jsonl` (gitignore). Tabulka jde udělat i znovu: `python tools/analyze_runs.py --by-scenario DIR/*.jsonl --out DIR`.
- Baseline dnešní zombie (před chytřejší honičkou): `runs/bots/2026-12-16_15-26/vysledky.md`.
- Nový scénář = záznam v `bot_scenarios.json` (start hráče a zombie, limit, kroky `goto`, `dance`, `stand`,
  `pickup`, `fight`, `approach`, `spawn_second`; popis v `_doc` na začátku souboru). Test `test_bot_plan.gd` hlídá,
  že je platný. Bot hraje jen přes vstupy hráče a ladicí příkazy arény (Shift+F4, F5), běží headless
  (`game/tests/bot_runner.gd`), do F2 poznámek nepíše.
