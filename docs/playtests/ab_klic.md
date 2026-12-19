# Klíč A/B presetů (pravidlo 97)

**Neukazovat režisérovi před verdiktem.** Producent prozradí, co je co, až po verdiktu z hraní.

## Aktuální srovnání: kryt místností, Interiéry 0.0.5a (od 2026-12-17)

| Preset | Soubor | Obsah |
|---|---|---|
| P1 | `game/presets/interier_p1.json` | **HIDDEN**: skryté místnosti mají plný kryt (`Interiors.tune_room_peek` 0) |
| P2 | `game/presets/interier_p2.json` | **PEEK**: místnosti za otevřenými dveřmi jen přitlumené (`Interiors.tune_room_peek` 1, alfa `tune_room_peek_alpha` 0,4) |

Ostatní hodnoty jsou v obou stejné (výchozí). Platí souběžně se srovnáním 103 (jiné presety, jiná scéna).

## Aktuální srovnání: pohyb „dva převody“ (od 2026-12-18)

| Preset | Soubor | Obsah |
|---|---|---|
| P1 | `game/presets/feel_p1.json` | **současný pohyb** (výchozí): chůze 3,5, běh 4,5, sprint schéma A (stisk Shiftu = sprint, ťuk přepne běh), cena ohlédnutí 0,7, `tune_accel` 20 |
| P2 | `game/presets/feel_p2.json` | **dva převody**: `tune_walk_speed` 3,8, `tune_run_speed` 5,2, `tune_sprint_scheme` 2 (jen držený Shift = běh, bez sprintu; do 2026-12-18 14:10 schéma 1 s dvojím ťukem a běh 4,8, režisér: „moc komplexní ovládání“), `tune_look_back_factor` 0,85, `tune_accel` 30 |

Ostatní hodnoty jsou v obou stejné a výchozí (pravidla 102 a 103 zapnutá). Podklad: záznam
`runs/2026-12-18_13-09-05.jsonl` (běh 0 % času, couvání ~20 % času na 0,72–0,79 rychlosti,
chůze 3,5 pod honící zombie 4,5). Hrát na hřišti pohybu (F6) i ve městě.

## Aktuální srovnání: viditelnost, Živý svět 0.0.11 (od 2026-12-18, na playtest 0.1.0)

| Preset | Soubor | Obsah |
|---|---|---|
| P1 | `game/presets/viditelnost_p1.json` | **NORMÁLNÍ**: `Player.tune_view_mode` 1, zombie mimo zorné pole jako tmavá silueta (jas 0,2, alfa 0,6) |
| P2 | `game/presets/viditelnost_p2.json` | **ZORNÉ POLE**: `Player.tune_view_mode` 0, dnešní stav (zombie mimo pole skryté) |

Vlastní řádek tlačítek v F1, jde kombinovat s presety pocitu. Výchozí hodnota hry je do verdiktu 0.1.0 režim 0 (pravidlo 32).

## Ukončená srovnání

| Od | Preset | Obsah |
|---|---|---|
| 2026-12-17 | P1 | živý: výchozí hodnoty sekce G (`tune_vault_buffer` 0,3) |
| 2026-12-17 | P2 | pevný: všechna čtyři zrychlení 65, `tune_input_buffer` 0, `tune_vault_buffer` 0, `tune_lean_max` 0 |

| 2026-12-17 | P1 | bez 103: `Melee.tune_hit_ends_swing` 0 |
| 2026-12-17 | P2 | s 103: `Melee.tune_hit_ends_swing` 1 |

Verdikt ke 103 nepadl, srovnání 2026-12-18 nahradilo srovnání pohybu. Pravidlo 103 zůstává zapnuté
ve výchozích hodnotách (`tune_hit_ends_swing` 1).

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
