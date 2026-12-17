# Klíč A/B presetů (pravidlo 97)

**Neukazovat režisérovi před verdiktem.** Producent prozradí, co je co, až po verdiktu z hraní.

| Preset | Soubor | Obsah |
|---|---|---|
| P1 | `game/presets/feel_p1.json` | živý: výchozí hodnoty sekce G (`tune_vault_buffer` 0,3) |
| P2 | `game/presets/feel_p2.json` | pevný: všechna čtyři zrychlení 65, `tune_input_buffer` 0, `tune_vault_buffer` 0, `tune_lean_max` 0 |

Přepnutí: `preset_name` ladicího panelu (`feel_p1.json` / `feel_p2.json`). Přidělení P1/P2 je pevné od
2026-12-17 (přejmenování z `feel_zivy.json` / `feel_pevny.json`). Nové srovnání složitější a jednodušší
verze (AI, boj) dostane další řádek se stejným pravidlem.
