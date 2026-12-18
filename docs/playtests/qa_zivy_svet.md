# QA integrace 0.0.11 Živý svět (exp/zivy-svet, 5707e81)

Naměřeno headless boty (`tools/bot_runs.py`, 5 opakování, semínka 1001–1005) na `zdz-zivy` a základu `zdz-pilot` (`exp/pilot`, 93d22dc). Plné testy neběžely znovu (zadání: prošly 919/0).

## Srovnání s exp/pilot (naměřeno)
12 scénářů: H2 car_walk, H4 sprint_escape, S4 stand_open, S8 gap_escape, P2 walk_behind, V2 two_zombies_run, R1 wander_coverage, V1z two_zombies_fight_heavy, P6d peri_walk, P6l peri_walk_hearing, H7 house_corner, S2 break_los_sneak.
Výsledek: tabulky `vysledky.md` (C/E/K/U/T, medián do chycení, čas do CHASE, SEARCH, nálezy) jsou u všech 12 scénářů shodné číslo po čísle. Žádné zhoršení obtížnosti. Příklady: P2 chycení 5/5 po 1,6 s, CHASE za 1,1 s (obě větve); H4 5/5 chyceno po 20,3 s; S8 ESCAPED 3/5 (obě); H2 1/0/0/0/4 (obě).
Podráždění: zivy má v těchto scénářích jen 5 událostí `irritated` (P2, úroveň 1) a 5 `pulled` (V1z, jedno na pokus, vždy zombie 1); úroveň 2 jen po strhnutí. Rozhození krokem do 6 m v bot scénářích nezměnilo čas do CHASE (P6d 4,4 s, P6l 2,8 s v obou větvích).
Omezení: arény botů jsou bez budov s rohy a s jednou až dvěma zombiemi, takže `zombie_fell`, `zombie_tripped` a `zombie_shoved` tam nevznikají. Hluk jdoucího hráče na dlouhé trase (opakované kroky) bot scénáře nepokrývají (krátké, do 6 až 45 s).

## Pády, řetěz, Živý roh (naměřeno vlastním headless během)
Bot scénáře Živý roh nepodporují (`bot_runner.gd` má pevnou scénu `zombie_arena`). Vlastní jednorázový skript mimo repozitář (`C:/Users/reath/zdz_tmp/qa_zivy/tmp/roh_runner.gd`) načetl `zivy_roh.tscn`, hráč sprintem 3x60 s obíhal budovu:
- Všech 6 zombií v CHASE za 0,9–1,2 s od startu (hráč sprintuje, hluk i zrak), CHASE_max 6 v každém pokusu.
- Pády: pokus 1 = 1 pád o zeď (t 3,4 s, crowd 4–5, rychlost 5,6 m/s, otočka 23 °), pokus 2 = 0, pokus 3 = 1. K tomu 3 zakopnutí o ležící (nikdo další nespadl), 0 odstrčení. Žádná lavina, spodní hranice spec §6 (1–3 pády za běh) se dosahuje jen občas (0–1).
- Řetěz strhnutí: strhávají jen zombie ve stavu CHASE (2) a žádná zombie, která byla strhnuta, nestrhla další v dalších 60 s. Všechna `pulled` až po 15 s, CHASE nevznikl z pádu ani z hluku okolí (všech 6 už honilo).
- Scéna se načte bez chyb, 6 zombií, `CarSpot` a `DogSpot` prázdné (z kódu a `.tscn`), F4 = `reload_current_scene` (ověřeno kódem, ale viz BUG-45).

## Ostatní
- Sluch po průchodech: v arénách botů `noise_via_passage` ani `unreach_repeat` nevznikají (bez průchodů). Neověřeno, potřebuje bot ve městě.
- Viditelnost: presety `viditelnost_p1.json` (`tune_view_mode` 1) a `viditelnost_p2.json` (0) mají platné klíče, `test_tuning.gd` je zahrnuje. Vizuál siluet neověřen (jen člověk).
- Logy bot běhů (12 scénářů x 5) bez SCRIPT ERROR. Chyby jen při opakovaném načtení scény (BUG-45).
- Nevyzkoušeno: alarm a pes (D), pocit z pádů a siluet (člověk).

## Kolo 2: okolí (D) a BUG-45
Větev `exp/zivy-okoli` (39689f7), headless Godot 4.7.1 (time_scale 3 až 4, vlastní APPDATA), runnery mimo repo. Logy všech 7 běhů bez SCRIPT ERROR.

- Živý roh, rozmístění: `AlarmCar1` (1,3; -3,4), otočené -90° (délka podél osy z, tedy podél východní zdi), `DogSpot1` (10,5; -10). Výchozí ladění 1,5 m / 25 s / 2 s pulz, pes 8 m / 3 série / cooldown 20 s. ✔
- Alarm, spouštěč: `zombie_fell` 2,6 m od karoserie nespustí, 1,4 m spustí; pád 1,5 m přesně na hraně nespustil (hranice je ostrá, v pořádku). ✔
- Alarm, průběh: 13 pulzů hluku WORLD (zdroj null) od 1,1 s do 25,1 s po startu, pak ticho, `phase` DONE, další pád ho nespustí. ✔
- Alarm a zombie: všech 6 zombií přešlo do INVESTIGATE (stav 1), došlo k autu na 1,4 až 1,6 m od středu, pak SEARCH; za 20 s 0 ticků CHASE (pravidlo 15) i v kontrole bez alarmu 0. ✔
- Záznam: `alarm_started` (x 1,3, z -3,4) a `dog_barked` (série 1 až 3) jsou v `user://runs/*.jsonl`. ✔
- Auto a navmesh: 6 zombií v honu na hráče za autem (o stranu vedle) dorazilo za 2,2 až 3,4 s, 0 zaseknutí (rychlost < 0,1 v CHASE), 0 průniků do kvádru auta. ✔
- Pes, hráč: plížení (rychlost 1,13 m/s) do 6 m neodstartovalo nic (0 sérií za 6 s); chůze odstartovala hned (série 1 po 0,2 s). ✔
- Pes, zombie: zombie přenesená k plotu spustila sérii (vstup 30,2 s). ✔
- Pes, série: 3 série po 25 s (5 s štěkání plus cooldown 20 s), po třetí zaleze (HIDDEN) a mlčí. ✔
- Pilotní město, auta: 17 seedů, auta se postavila v 15 (0 až 2 na seed, CZ-12345 a CZ-00003 bez), žádné v budově, nejbližší 59 m od startu (minimum 25). ✔
- Pilotní město, pes: ✘ 0 psů ve 17 seedech (BUG-46): plány mají 2 až 4 ploty a žádný u trasy.
- BUG-45: 3 načtení `zivy_roh` po sobě, v každém strhnutí, pád, podráždění, odstrčení (celkem 24 strhnutí, 8 pádů): 0 chyb `zombie_id` a `Lambda capture`. Ověřeno, opravený. ✔
- Poznámka: hlavní scéna projektu je `playground.tscn`, ne město; město s okolím se spouští přes menu F6. Neřešeno.
- Jen člověk: zvuk alarmu a štěkotu (hlasitost, protivnost, směr), blikání oranžové plochy, zda zombie u auta čtou jako „zvědavost“, pocit z hluku ve hře.
