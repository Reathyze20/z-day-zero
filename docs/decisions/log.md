# Deník rozhodnutí

Krátké záznamy (nejnovější dole). Velká architektonická rozhodnutí jsou v ADR `000x-*.md`,
sem patří každodenní: schválené specifikace, verdikty z playtestů a technické volby týmu.

Formát: `- YYYY-MM-DD [kdo] rozhodnutí – důvod`. Kdo = režisér | designér | programátor | artist | QA | producent.

- 2026-12-15 [režisér] Studio: AI tým (designér, programátor, tech artist, reviewer, QA) a režisér Tomáš; příkazy /status, /zadani, /postav, /verdikt – chce zadávat záměr, schvalovat a hrát, zbytek dělá tým.
- 2026-12-15 [producent] Presety laditelných hodnot v `game/presets/` (v gitu) – naladěné hodnoty se nesmí ztratit.
- 2026-12-15 [režisér] Nový vizuální cíl: kotva `00_style_anchor.png` (izometrická miniatura, tilt-shift, teplé nízké slunce), prostředí současné české městečko podle OSM / RÚIAN – ne minulý režim. Look-dev max 2 dny, pak zpět na 0.0.2.
- 2026-12-15 [producent] Auta v pilotu jen jako statická kulisa (GDD: žádná vozidla). Tilt-shift: nejdřív `CameraAttributesPractical` (DOF podle vzdálenosti, ohnisko navázané na vzdálenost hráče), post-process shader jen když to nestačí.
- 2026-12-15 [programátor] `TuningPanel.preset_name` je export, look-dev scéna má vlastní preset `lookdev.json`.
- 2026-12-15 [režisér] Schválen návrh `docs/design/budovy-a-interiery.md`: zamčené byty (4 s, hluk 15 m, prasknutí 22 m jako výchozí), v pilotu vybavený interiér jen panelák / rodinný dům / garáž+kůlna / jeden obchod či trafika (ostatní obecná šablona), zahrádky jen dekorace, rodinný dům (A1 + A2) se staví jako první nezávisle na 0.0.2 a 0.0.3.
- 2026-12-15 [programátor] Metadata exteriéru (dveře, výšky pater, jádro schodiště) jdou do `<asset>.meta.json` vedle `.glb`, ne do glTF extras – deterministické a testovatelné. Generátor je při buildu ověří (`validate_meta`).
- 2026-12-15 [artist] `Builder.part()` dělí výstup na samostatné objekty (`Floor_0…`, `Roof`); nová primitiva `Builder.convex()` (konvexní těleso s automatickou orientací ploch) pro střechy a štíty. Paleta beze změny, nové barvy nejsou potřeba.
- 2026-12-15 [producent] Typy budov pro město určuje automatika z RÚIAN + tvaru půdorysu (`tools/city_classify.py`, stahování `tools/prepare_city.py`), ne ruční označování. Ověřeno na Dobříši proti ortofotu ČÚZK (36 kandidátů): konstrukce 4 („panelová“) + bytový dům ≥ 8 bytů, ≥ 4 podlaží = jistý panelák (13 z 13 sedí); konstrukce „nezjištěno“ (10) = kandidát, který se ověřuje pohledem na střechu (plochá = panelák, sedlová z tašky = zděná bytovka). Duplicitní půdorysy (jeden dům pod více čp.) se slučují. Kódy RÚIAN jsou odvozené empiricky, oficiální číselník zatím nenačten.
- 2026-12-15 [producent] Dobříš má dva druhy paneláků: bodové věžáčky (6–8 pater) a lamelové bloky se sekcemi. Šablony P1–P3 pokrývají jen lamely; bodové domy potřebují vlastní šablonu nebo zatím obecnou extruzi.
- 2026-12-15 [režisér] Playtest 0.0.2: „vypadá to dobře“, pokračovat. Neověřeno zůstává: zápis poznámky ve F2 a uložení presetu ve F1 (nástroje studia, ne kritérium milníku).
- 2026-12-15 [producent] Vydána verze 0.0.2 (Hráč); milník splnil limit 1 týdne. `bump_version.py` doplněn o UTF-8 výstup (cp1250 konzole padala na ✔).
- 2026-12-15 [režisér] Ovládání jako v Path of Exile: pohyb na W/A/S/D, postava se otáčí k myši (ne ve směru chůze). [programátor] Cíl otočení = průsečík paprsku z kamery s rovinou země ve výšce hráče; nezávislé na otočení kamery Q/R. Ověřeno testy, v živé hře čeká na ruční ověření (MCP simulace myši nestačí).
- 2026-12-15 [režisér] Schválena specifikace `docs/design/infikovany.md` (0.0.3) s úpravami: zombie je realistická a agresivní, ale spravedlivá (hluk ji vede i bez zraku, ticho za rohem ji zmate, pozici hluku zná tím hůř, čím je dál); zeď hluk jen tlumí; plížení půlí dosah zraku; hráč je rychlejší, ale omezený staminou, zombie je vytrvalejší (burst 6,0 < sprint hráče 6,5); chycení = zombie zaútočí na blízko a může nakazit, začne se rvačka (animace a rvačka v budoucím milníku).
- 2026-12-15 [designér] V 0.0.3 je chycení zástupný stav: signál `Events.player_grabbed`, znehybnění hráče na `tune_grab_duration` (2 s), čítač chycení. Rvačka a nákaza hráče potřebují vlastní milník a specifikaci. Druhy zombií = jiná sada `tune_*`.
- 2026-12-15 [designér] Pohyb zombie přes `NavigationAgent3D` s předpečenou navmesh (technická volba; pro 0.0.4 se nahradí městem).
