# Boti: 2026-12-16_15-42

Bot (tools/bot_runs.py), 5 opakování, semínka 1001…1005. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 5 | 5/0/0/0/0 | 2.2 | - | 0 | 0 | 0 | 5 | 0/5 | kroužení 1 | chycen do 10 s ve 4/5 |
| H2 | car_walk | 5 | 5/0/0/0/0 | 2.2 | - | 6 | 0 | 0 | 5 | 0/5 | ztráta zblízka 6 | chycen do 20 s ve 3/5 |
| H3 | pillar_sprint | 5 | 5/0/0/0/0 | 2.3 | - | 0 | 0 | 0 | 5 | 0/5 | - | chycen po vyčerpání staminy |
| H4 | sprint_escape | 5 | 5/0/0/0/0 | 1.9 | - | 0 | 0 | 0 | 5 | 0/5 | - | — (útěk jen s úkrytem) |
| S1 | break_los_stand | 5 | 5/0/0/0/0 | 7.0 | - | 0 | 0 | 0 | 5 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S2 | break_los_sneak | 5 | 5/0/0/0/0 | 7.4 | - | 0 | 0 | 0 | 5 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S3 | hide_quiet | 5 | 5/0/0/0/0 | 11.8 | - | 0 | 3 | 3 | 5 | 0/5 | - | najde ≤ 10 % (cíl 0) |
| S4 | stand_open | 5 | 5/0/0/0/0 | 5.7 | - | 0 | 0 | 0 | 5 | 0/5 | - | najde ≥ 80 % |
| P1 | sneak_behind | 5 | 5/0/0/0/0 | 3.4 | - | 0 | 3 | 3 | 5 | 5/5 (1.4 m) | - | neodhalí do 1 m |
| P2 | walk_behind | 5 | 5/0/0/0/0 | 1.6 | - | 0 | 0 | 0 | 5 | 5/5 (3.4 m) | - | odhalí dřív než plížení |
| P3 | sprint_near | 5 | 5/0/0/0/0 | 1.9 | - | 0 | 0 | 0 | 5 | 5/5 (9.9 m) | - | přitáhne zombii |
| O1 | fight_crowbar | 5 | 5/0/0/0/0 | 3.5 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 50 %, min 3 rány |
| O2 | fight_knife | 5 | 5/0/0/0/0 | 2.5 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 50 %, min 3 rány |
| O3 | fight_chair | 5 | 5/0/0/0/0 | 4.1 | 5/10 (50 %) | 0 | 0 | 0 | 5 | 0/5 | - | rozbije se, slabá |
| O4 | fight_bare | 5 | 5/0/0/0/0 | 3.1 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | nezabije |
| O5 | hit_and_run | 5 | 5/0/0/0/0 | 5.9 | 5/5 (100 %) | 5 | 0 | 0 | 5 | 0/5 | ztráta zblízka 5 | aspoň někdy uspěje |
| O7 | sneak_kill | 5 | 5/0/0/0/0 | 9.0 | 8/9 (89 %) | 0 | 0 | 0 | 5 | 5/5 (1.8 m) | - | ×2 poškození, nezabije jednou ranou |
| V1 | two_zombies_fight | 5 | 5/0/0/0/0 | 3.3 | 5/6 (83 %) | 0 | 0 | 0 | 5 | 5/5 (5.5 m) | víc zombie 5 | téměř vždy chycen |
| V2 | two_zombies_run | 5 | 5/0/0/0/0 | 5.8 | - | 0 | 0 | 0 | 5 | 0/5 | - | ESCAPED jen s úkrytem |
| R1 | wander_coverage | 5 | 3/0/0/0/2 | 23.8 | - | 0 | 0 | 0 | 3 | 4/5 (10.0 m) | - | zaseklá 0, 8 oktantů |

## Porovnání: základ (2026-12-16_15-26) a po zombie_honicka P1

Stejná semínka 1001…1005. Nové scénáře S8 a S9 běžely na obou verzích: `S8_S9_zaklad/` (kód
zombie z commitu 2449083, tedy před P1) a `S8_S9_po/` (po P1). Rozbor hledání po pokusech
(střed = `lk` při vstupu do SEARCH, body = cíle během SEARCH, viditelnost = 2D úsečka proti
`ZombieArena.WALLS` včetně aut) dělal programátor jednorázovým skriptem nad `.jsonl`.

| Kritérium (spec `zombie_honicka.md` §6) | Scénář | Základ | Po P1 | Splněno |
|---|---|---|---|---|
| 1. Sloup chůzí: chycen do 10 s ve ≥ 4/5 | H1 `pillar_walk` | 2/5 (2× limit 20 s, 1× únik, kroužení 3) | 5/5, nejdéle 6,2 s (kroužení 1) | ano |
| 1. Auto: chycen do 20 s ve ≥ 3/5 | H2 `car_walk` | 5/5, medián 2,8 s | 5/5, medián 2,2 s, ztráty zblízka 8 → 6 | ano (scénář slabý, viz pozn. 1) |
| 2. Únik za roh ≥ 10 m po cestě, pak klid: ESCAPED ve ≥ 4/5 | S9 `corner_escape` (nový) | 4/5 | 4/5 | ano |
| 2. Totéž za příčku přes průchod | S8 `gap_escape` (nový) | 5/5 | 4/5 | ano |
| 2. (původní) | S1 `break_los_stand`, S2 `break_los_sneak` | 0/5, 0/5 | 0/5, 0/5 | neměří (pozn. 2) |
| 3a. Neschovaný do 5 m od středu, vidět aspoň z 1 bodu: najde ve SEARCH ≥ 80 % | S3 `hide_quiet` (pokusy, které došly do SEARCH) | 2/5 (40 %) | 3/3 (100 %), další 2 chyceny už v CHASE | ano (malé n, pozn. 3) |
| 3a. (původní) | S4 `stand_open` | do SEARCH nedošlo | do SEARCH nedošlo | neměří (pozn. 2) |
| 3b. Mimo viditelnost ze všech bodů, stojí: najde ≤ 10 % | S9 (epizody SEARCH s hráčem mimo výhled) | 0/4 | 0/4 | ano (pozn. 4) |
| 3c. Hledání 15–20 s, 3–4 body | S8, S9, S3 | 6 s, 1 bod | 18 s; S8 4 body, S3 3–4 body před nálezem, S9 2–3 body | ano, u S9 méně bodů (pozn. 5) |

Poznámky:

1. H2 `car_walk`: bot chycen do 3 s před i po změně. Na kroužení kolem auta se nedostane, takže kritérium
   splní, ale o tanci kolem auta moc neříká. Lepší důkaz je H1: v základu zombie kroužila 3× a 2 pokusy
   skončily limitem, po P1 je kroužení 1 a chycení nejdéle za 6,2 s.
2. S1, S2 a S4 zombie neztratí: z trasy S1 je vidět, že zrak chybí vždy jen 0,1–0,4 s, zombie jde 2–3 m
   za hráčem (burst 6 m/s proti sprintu 6,5 m/s, náskok 11 m, hluk sprintu 18 m). Do SEARCH tak vůbec
   nedojde, neměří ani kritérium 2, ani 3a. Původní scénáře zůstaly beze změny. Nové S8 a S9 dávají
   náskok 15 m, aby hráč byl opravdu ≥ 10 m po cestě od místa ztráty, než zombie na místo dorazí.
   Zkušební verze S8 a S9 s náskokem 10 m skončily 5/5 CAUGHT ještě v CHASE: zombie dorazila na místo
   ztráty, když byl hráč 6–7 m daleko a na dohled. Takový pokus podmínku kritéria nesplňuje.
3. S3 nesplňuje definici 3b („mimo přímou viditelnost ze všech bodů“). Úkryt (−5,6; 8,4) je uvnitř
   místnosti hned u otvoru, střed hledání vychází 1,1–1,8 m od hráče a hráče je vidět z bodů uvnitř
   místnosti (rozbor: ve všech třech epizodách ho vidí 2 z navštívených bodů). Podle definice jsou to pokusy 3a. V základu zombie
   po 6 s bez hledání odešla (3× ESCAPED), teď jde body směrem útěku do místnosti a vidí ho. Nález jde
   vysvětlit kuželem. Scénář na 3b na této aréně bez dalších úprav nepostavím: každé místo do ~8 m
   cesty od středu je vidět z některého bodu. 3b proto ověří simulační test úkrytů v P2 (spec §9).
4. S9: střed (−14,3; 1,9) je u ústí uličky za místností, hráč stojí za místností 15 m daleko,
   z žádného bodu ho není vidět. 4/4 epizody skončily WANDER. Pátý pokus (seed 1001) skončil v CHASE
   ještě před SEARCH, před i po změně. S8 seed 1001: zombie hráče našla ve SEARCH na 12,4 m z bodu
   (−0,7; −9,8) při rozhlížení. Hráč stál s Ctrl v rohu na volné ploše, stání s Ctrl nezkracuje dosah
   zraku (14 m, jen blízký smysl), takže nález jde vysvětlit kuželem. Není to 3b, z bodu na něj zeď nebyla.
5. S9: střed leží v rohu u obvodové zdi a místnosti, dosažitelných kandidátů do 5 m a cesty 8 m je
   málo, proto 2–3 body. Spec to dovoluje (body jen dosažitelné). Zombie po ztrátě jen sluchem
   nemá `last_dir`, směr hledání je směr jejího příchodu (pravidlo 13), proto prohledala pás před
   místností, ne uličku, kam hráč utekl.

Sluch při naslouchání a nálezy mimo tuto funkci:

- P1 `sneak_behind` (BUG-16): beze změny, odhalen na 1,4 m v 5/5 (základ 1,4 m). Zesílení sluchu ×1,5 platí
  jen v podstavu POSLOUCHÁ v SEARCH. P1 začíná ve WANDER, takže ho změna neovlivní.
- O7 `sneak_kill`: odhalení na 1,8 m beze změny (základ 1,8 m). Údery 8/9 zásahů proti 10/10 v základu:
  jeden úder minul. Pravděpodobná příčina: zombie v CHASE se teď otáčí za hráčem rychleji
  (`tune_chase_turn_speed` 14 rad/s). Ověřené to není.
  Ve SEARCH při naslouchání by plížení bylo slyšet až na 2 × 1,5 = 3 m (za zdí 1,5 m), takže útok
  zezadu na hledající zombii, která zrovna naslouchá, je těžší než na potulující. To je záměr pravidla 17.
- O5 `hit_and_run`: ztráty zblízka 10 → 5, chycen dřív (6,5 → 5,9 s). V2: zaseklá 2 → 0.

Nesplněná kritéria: žádné. Úprava výchozích `tune_*` není potřeba. Kdyby režisér chtěl u S9 víc
bodů v rozích, stačí `tune_search_path_max` 8 → 10 (v rozsahu 5–15).

## Po zombie_honicka P2 (finta, předpověď z kroků, hystereze stavů)

Stejná semínka 1001…1005, složka `po_P2/` (kód po commitu 38da030: P2 + oprava kmitání SEARCH ↔
INVESTIGATE a CHASE hned po zásahu z playtestu 15:55).

| Kritérium (spec §6) | Scénář | Po P1 | Po P2 | Splněno |
|---|---|---|---|---|
| 1. Sloup chůzí: chycen do 10 s ve ≥ 4/5 | H1 `pillar_walk` | 5/5, nejdéle 6,2 s | 5/5, nejdéle 3,2 s | ano |
| 1. Auto: chycen do 20 s ve ≥ 3/5 | H2 `car_walk` | 5/5, medián 2,2 s | 5/5, medián 2,2 s, ztráty zblízka 6 | ano (scénář slabý, pozn. 1) |
| 2. Únik za roh, pak klid: ESCAPED ve ≥ 4/5 | S9 `corner_escape` | 4/5 | 4/5 (stejné pokusy) | ano |
| 2. Totéž za příčku přes průchod | S8 `gap_escape` | 4/5 | 4/5 (stejné pokusy) | ano |
| 3a. Neschovaný, vidět aspoň z 1 bodu: najde ve SEARCH ≥ 80 % | S3 `hide_quiet` | 3/3 v SEARCH, 2 chyceny v CHASE | 1/1 v SEARCH, 4 chyceny v CHASE za 3,0 s | ano (n = 1, pozn. 6) |
| 3b. Mimo viditelnost ze všech bodů, stojí: najde ≤ 10 % | S9 + simulační test úkrytů | 0/4 | S9 0/4; simulace 0 z 1350 kontrol (9 úkrytů × 3 směry × 10 semínek) | ano (pozn. 7) |
| 3c. Hledání 15–20 s, 3–4 body | S8, S9 | 18 s | 18 s (SEARCH → WANDER za 18,0 s po vstupu) | ano |

Vedlejší (sluch, beze změny pravidel): P1 `sneak_behind` odhalí 5/5 na 1,4 m (jako po P1). O7 `sneak_kill`
odhalí 5/5 na 1,8 m, zásahy 6/8 (po P1 8/9). O5 ztráty zblízka 5 (jako po P1).

6. S3 po P2: v 4 z 5 pokusů zombie hráče chytí ještě v CHASE. Hráč doběhne sprintem do místnosti a zastaví
   1 m za posledním krokem. Předpověď z kroků (pravidlo 10) posune cíl o `v × 0,5 × 0,6` ≈ 1,5 m za
   poslední hluk, tedy do úkrytu, a zombie hráče vidí z 1,5 m (trasa semínka 1002: cíl (−5,97; 7,08) →
   (−5,75; 8,18), hráč (−5,5; 8,4)). Jde to vysvětlit sluchem: hráč sprintoval (hluk 18 m) až do úkrytu.
   Do SEARCH tak došel jen 1 pokus, kritérium 3a má na S3 malé n.
7. Simulační test (`test_zombie_hunt.gd::test_search_never_sees_good_hiding_spots`) hledá body stejnými
   funkcemi jako hra (`search_candidates`, `pick_search_points`, výchozí `tune_*` ze scény zombie)
   a délky cest počítá po mřížce kolem zdí. Úkryty za příčkou, za autem a v koutě místnosti za východní
   stěnou z žádného bodu vidět nejsou. Tím se opravuje pozn. 3: dobré úkryty na aréně jsou, jen ne
   u otvoru. Kout z S3 (−5,6; 8,4) dobrý úkryt není, je vidět otvorem z bodu u vnější stěny (−4,3; 3,7).
8. Finta (pravidlo 9) se v botech neprojevila: H1 i H2 končí chycením do 3,2 s, dřív než zombie obíhá
   překážku `tune_circle_time` = 3 s. Ověřit ji musí QA ve hře (F3 ukazuje „FINTA“).
