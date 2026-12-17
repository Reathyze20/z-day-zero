# Klíč A/B presetů (pravidlo 97)

**Neukazovat režisérovi před verdiktem.** Producent prozradí, co je co, až po verdiktu z hraní.

## Aktuální srovnání: kryt místností, Interiéry 0.0.5a (od 2026-12-17)

| Preset | Soubor | Obsah |
|---|---|---|
| P1 | `game/presets/interier_p1.json` | **HIDDEN**: skryté místnosti mají plný kryt (`Interiors.tune_room_peek` 0) |
| P2 | `game/presets/interier_p2.json` | **PEEK**: místnosti za otevřenými dveřmi jen přitlumené (`Interiors.tune_room_peek` 1, alfa `tune_room_peek_alpha` 0,4) |

Ostatní hodnoty jsou v obou stejné (výchozí). Platí souběžně se srovnáním 103 (jiné presety, jiná scéna).

## Aktuální srovnání: pravidlo 103 (od 2026-12-17)

| Preset | Soubor | Obsah |
|---|---|---|
| P1 | `game/presets/feel_p1.json` | **bez 103** (stav po 102): `Melee.tune_hit_ends_swing` 0 |
| P2 | `game/presets/feel_p2.json` | **s 103**: `Melee.tune_hit_ends_swing` 1 (zásah ukončí švih, odraz, rychlý nápřah, rearm) |

Ostatní hodnoty jsou v obou stejné (pravidlo 102 zapnuté, pohyb výchozí). Rozhoduje jediný přepínač.

## Ukončená srovnání

| Od | Preset | Obsah |
|---|---|---|
| 2026-12-17 | P1 | živý: výchozí hodnoty sekce G (`tune_vault_buffer` 0,3) |
| 2026-12-17 | P2 | pevný: všechna čtyři zrychlení 65, `tune_input_buffer` 0, `tune_vault_buffer` 0, `tune_lean_max` 0 |

Verdikt k živý / pevný nepadl (režisér přepnul jen na pár sekund), srovnání nahradilo pravidlo 102.

Přepnutí: `preset_name` ladicího panelu (`feel_p1.json` / `feel_p2.json`). Nové srovnání složitější
a jednodušší verze dostane novou sekci se stejným pravidlem.

## Pravidlo 102 (od 2026-12-17, nahrazeno 103)

Pořadí je proti specifikaci (`telo_a_utek.md`: „P1 = stav po 101, P2 = P1 + 102“) záměrně **prohozené**,
aby ho nešlo uhodnout ze specifikace.

| Preset | Soubor | Obsah |
|---|---|---|
| P1 | `game/presets/feel_p1.json` | **s pravidlem 102**: `Melee.tune_light_hits` 3 (nůž a láhev 6 ran, lať 3), `tune_followup_window` 0,5 s, `tune_followup_step` 0,45 m |
| P2 | `game/presets/feel_p2.json` | **stav po 101**: `tune_light_hits` 0 (nůž 9 ran, lať 14, láhev 21), `tune_followup_window` 0 (bez dokročení) |

Pohyb hráče je v obou stejný (výchozí hodnoty sekce G, „živý“). V záznamu pokusu nese `tune` i klíče
`Melee.tune_*`, takže `feel_curves.py` a `export_runs --analyze` presety rozliší.
