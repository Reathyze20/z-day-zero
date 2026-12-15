# Deník rozhodnutí

Krátké záznamy (nejnovější dole). Velká architektonická rozhodnutí jsou v ADR `000x-*.md`,
sem patří každodenní: schválené specifikace, verdikty z playtestů a technické volby týmu.

Formát: `- YYYY-MM-DD [kdo] rozhodnutí – důvod`. Kdo = režisér | designér | programátor | artist | QA | producent.

- 2026-12-15 [režisér] Studio: AI tým (designér, programátor, tech artist, reviewer, QA) a režisér Tomáš; příkazy /status, /zadani, /postav, /verdikt – chce zadávat záměr, schvalovat a hrát, zbytek dělá tým.
- 2026-12-15 [producent] Presety laditelných hodnot v `game/presets/` (v gitu) – naladěné hodnoty se nesmí ztratit.
- 2026-12-15 [režisér] Nový vizuální cíl: kotva `00_style_anchor.png` (izometrická miniatura, tilt-shift, teplé nízké slunce), prostředí současné české městečko podle OSM / RÚIAN – ne minulý režim. Look-dev max 2 dny, pak zpět na 0.0.2.
- 2026-12-15 [producent] Auta v pilotu jen jako statická kulisa (GDD: žádná vozidla). Tilt-shift: nejdřív `CameraAttributesPractical` (DOF podle vzdálenosti, ohnisko navázané na vzdálenost hráče), post-process shader jen když to nestačí.
- 2026-12-15 [programátor] `TuningPanel.preset_name` je export, look-dev scéna má vlastní preset `lookdev.json`.
