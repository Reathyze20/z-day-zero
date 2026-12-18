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
