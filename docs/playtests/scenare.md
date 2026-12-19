# Katalog testovacích scénářů (bot + člověk)

Co všechno jde ověřit automaticky botem (`tools/bot_runs.py`, záznamy `RunRecorder`) a co
musí posoudit Tomáš při hraní. Bot měří **mechaniku** (časy, úspěšnost, nálezy), člověk
**pocit** (napětí, frustrace, čitelnost). Čísla bota porovnáváme hlavně mezi verzemi
(před / po změně), ne s člověkem.

Stav: **B** = baseline (jde už teď), **H** = po `zombie_honicka`, **Z** = po obraně kolo 2B
(zóny), **M** = až v pozdějším milníku (číslo verze).

Cíle jsou ze specifikací (`docs/design/`). Kde cíl ještě není, je „—“ a doplní ho spec.

**Bot umí (2026-12-17):** H1–H4, H7, S1–S4, S4g, S8, S9, P1–P3, P6a–P6l, O1–O5, O1e, O1z, O1l, O1v, O1vk, O2e, K1, O4h, O7, V1, V1z, V2, R1, G1, G1k, G1b, G1b7, G1t, G2, O1zg, O2g, O2eg
(40 scénářů v `game/tests/bot_scenarios.json`). R1 zatím neměří pokrytí oktantů. Rodinu variant pustí
`python tools/bot_runs.py --scenario P6`. Baseline před chytřejší honičkou:
`docs/playtests/runs/bots/2026-12-16_15-26/vysledky.md`. Spuštění: `python tools/bot_runs.py`.

S1, S2 a S4 zombii zrak neztratí na dost dlouho (drží se 2–3 m za hráčem), do SEARCH se nedostanou,
takže kritéria 2 a 3a neměří. Na kritérium 2 jsou S8 a S9 (náskok 15 m, aby hráč byl opravdu ≥ 10 m po
cestě od místa ztráty). S3 neměří 3b: úkryt u otvoru je vidět z bodů uvnitř místnosti, podle definice
jsou to pokusy 3a. Rozbor po zombie_honicka P1: `docs/playtests/runs/bots/2026-12-16_15-42/vysledky.md`.

## 1. Honička (pilíř 2: útěk má smysl, ale nejde obehrát triviálně)

| # | Scénář | Bot dělá | Měříme | Cíl | Stav |
|---|---|---|---|---|---|
| H1 | `pillar_walk` | krouží chůzí kolem sloupu | čas do chycení, kroužení, ztráty zraku zblízka | chycen do 10 s ve 4/5 | B, H |
| H2 | `car_walk` | krouží kolem auta | totéž | chycen do 20 s ve 3/5 | B, H |
| H3 | `pillar_sprint` | krouží sprintem, dokud má staminu | kdy dojde stamina, chycení | chycen po vyčerpání staminy | B, H |
| H4 | `sprint_escape` | sprint rovně pryč | vzdálenost při vyčerpání, ESCAPED/CAUGHT | — (útěk jen s úkrytem) | B, H |
| H5 | `zigzag` | kličkuje na volné ploše | jestli kličkování zdrží zombii | nesmí být spolehlivý únik | H |
| H6 | `door_slam` | proběhne dveřmi a zavře je | zda zombie ztratí stopu | únik ve většině | M 0.0.5 |
| H7 | `house_corner` | běží podél místnosti a za rohem domu zahne o 90° | přeběhnutí v rohu, návrat k odškrtnutému rohu (pravidlo 93) | přeběhne, návrat 0 | B |

## 2. Ztráta zraku a hledání

| # | Scénář | Bot dělá | Měříme | Cíl | Stav |
|---|---|---|---|---|---|
| S1 | `break_los_stand` | za roh, ~10 m po cestě, pak stojí | ESCAPED/CAUGHT, body hledání | únik 4/5 | B, H |
| S2 | `break_los_sneak` | za roh, pak se plíží pryč | totéž | únik 4/5 | B, H |
| S3 | `hide_quiet` | schová se za zeď a stojí | jestli ho hledání najde | najde ≤ 10 % (cíl 0) | B, H |
| S4 | `stand_open` | stojí volně ~4 m od místa ztráty | jestli ho hledání najde | najde ≥ 80 % | B, H |
| S4g | `stand_after_grab` | nechá se chytit u sloupu a stojí (chycení z 0.0.3, `grab_ends_attempt: false`) | hledání bez směru útěku najde stojícího u středu (BUG-23) | najde ≥ 80 % | B, H |
| S5 | `hide_then_move` | schová se, během hledání vyběhne | jestli ho prozradí kroky | — (pohyb = riziko) | H |
| S6 | `listen_trap` | plíží se za zdí kolem poslouchající zombie | prozrazení do 1,5 m | jen do 1,5 m | H |
| S7 | `linger_return` | uteče, po 20 s se vrátí na místo | potkání při potulování | — (riziko nezmizí hned) | H |
| S8 | `gap_escape` | s náskokem 15 m proběhne průchodem v příčce, sprintem ≥ 10 m za ni, pak se plíží do rohu a stojí s Ctrl | ESCAPED/CAUGHT, body a délka hledání | únik 4/5 (kritérium 2, „za příčku“) | B, H |
| S9 | `corner_escape` | s náskokem 15 m zaběhne za místnost, uličkou ≥ 10 m za roh, pak se plíží pryč a stojí s Ctrl | totéž | únik 4/5 (kritérium 2) | B, H |

## 3. Smysly (sluch, zrak, plížení)

| # | Scénář | Bot dělá | Měříme | Cíl | Stav |
|---|---|---|---|---|---|
| P1 | `sneak_behind` | plíží se k zombii zezadu | odhalení, vzdálenost | odhalen nejdál na `tune_sneak_step_noise` (2 m), ne dál; BUG-25: krok plížení uvnitř 2 m je zamýšlené riziko, cíl „neodhalen do 1 m“ (BUG-16) mu odporoval | B |
| P2 | `walk_behind` | jde k zombii zezadu chůzí | vzdálenost odhalení | odhalen dřív než při plížení | B |
| P3 | `sprint_near` | sprintuje 8–12 m od zombie | zda ji hluk přiláká | přiláká | B |
| P4 | `noise_lure` | rozbije / upustí předmět dál od sebe | zda zombie jde k hluku, ne k hráči | jde k hluku | B (hody M) |
| P5 | `wall_muffle` | hlučí za zdí | dosah slyšení přes zeď | tlumený podle `tune_wall_muffle` | B |
| P6 | `view_cone` (P6a–P6l) | zombie stojí (`hold`), bot stojí, točí se, chodí nebo se plíží ve středu, v periferii, za zády a za autem; P6j/P6k krok–stát; P6l zombie slyší | čas prvního `glimpse` a CHASE, úhel, vzdálenost, `glimpse` přes zeď, `alert` u INVESTIGATE (`periferni_videni.md`, sekce 9) | nehybnost a pohyb za zdí nikdy; chůze 5 m / plížení 2,5 m z boku zahlédnutí 0,9–1,3 s a CHASE do 2,2 s; 0,6/0,4 prozradí do 6 s, 0,3/0,7 ne do 10 s. Rozbor: `docs/playtests/runs/bots/2026-12-16_periferie/vysledky.md` | B |

## 4. Obrana (pilíř 2: obrana je nouzová)

| # | Scénář | Bot dělá | Měříme | Cíl | Stav |
|---|---|---|---|---|---|
| O1 | `fight_crowbar` | bojuje páčidlem | zásahy %, rány do zabití, KILLED/CAUGHT | zásahy ≥ 50 %, min 3 rány | B |
| O2 | `fight_knife` | nožem | totéž | totéž | B |
| O3 | `fight_chair` | židlí | totéž + rozbití | rozbije se, slabá | B |
| O4 | `fight_bare` | holé ruce | odstrčení, útěk | nezabije | B |
| O1e | `fight_crowbar_early` | páčidlo, klikne už na 1,3–2,9 m (`click_dist`, jako člověk v playtestu 3) | zásahy %, čekání na úder | zásahy ≥ 60 % (playtest 3: 43 %) | B (obrana 12.3) |
| O2e | `fight_knife_early` | nůž, klikání jako O1e | totéž | totéž | B (obrana 12.3) |
| O1v | `lunge_click` | nůž, bot stojí a na začátek výpadu klikne | výpad přerušen (combat_flow_metrics) | přeruší ≥ 80 % (boj jako volba 114) | B |
| O1vk | `lunge_kick` | totéž, bot kopne | výpad přerušen, chycení | nepřeruší, chycen ≥ 80 % (boj jako volba 114) | B |
| O1l | `fight_lath` | lať, jen trup, jedna zombie | chycení, zásahy %, mezery mezi zásahy, dokročení | chycen aspoň v 5/20 (boj jako volba, kritérium 3) | B |
| O4h | `fight_bare_hold` | holé ruce, pokus nekončí chycením (limit 20 s) | chycení na pokus, pohyb hráče po chycení | 1 chycení, hráč se nehýbe | B (obrana 12.5) |
| O5 | `hit_and_run` | 1–2 rány, pak útěk | ESCAPED po zásahu | aspoň někdy uspěje | B |
| O6 | `lunge_counter` | trefuje výpad (13a) | zrušení výpadu zásahem | jen rychlá rána | B |
| O7 | `sneak_kill` | plíží se a bije zezadu (Ctrl drží i ve stoje a při úderu) | ×2 poškození, nezabije jednou ranou | pilíř 2; první zásah nic netušící zombie aspoň v 1/4 pokusů (BUG-25) | B |
| O1z | `fight_crowbar_heavy` | páčidlo, `"aim": "heavy"`: nabíjí nápřah do hlavy, plně nabitý pustí, když zombie dojde dřív na dosah kopnutí, kopne; ležící zombii dorazí ranou (hlava); puštění s chybou σ 0,06 s | KILLED, zóny H/T/N, podražení, sražení, dorazení | KILLED 40–60 % (obrana 111) | B (sekce 14) |
| K1 | `kick_and_run` | prázdné ruce, `"aim": "kick"`: kope, dokud zombie neleží (`until_down`), pak sprint za zeď (mezera u x = 3), plíživě do místnosti S3 a stojí plíživě | KILLED, ESCAPED po podražení | KILLED 0 %, ESCAPED po podražení ≥ 1/4 (obrana 111) | B (sekce 14) |
| O8 | `headshot_fight` | míří na hlavu | rány do zabití | hlava 3, trup 4–5 | Z |
| O9 | `trip_and_finish` | nohy → pád → hlava | čas zabití | ≥ 2 s | Z |
| O10 | `limp_escape` | rozkulhá zombii a uteče | ESCAPED | aspoň jednou | Z |

### Rvačka při chycení (`rvacka_pri_chyceni.md`, sekce 7; scénáře mají `"grab_mode": 1`, ostatní 0)

| # | Scénář | Bot dělá | Měříme | Cíl | Stav |
|---|---|---|---|---|---|
| G1 | `grapple_rmb` | sám na sám, plná výdrž, nechá se chytit, RMB s reakcí 0,4 s | výsledek a délka rvačky | ESCAPED_GRAB ≥ 90 % | B |
| G1k | `grapple_knife` | nůž, jen LMB, reakce 0,4 s | totéž | ESCAPED_GRAB ≥ 90 %, rvačka kratší než G1 | B |
| G1b | `grapple_crowbar` | páčidlo, jen LMB, reakce 0,4 s | totéž | ESCAPED_GRAB ≥ 80 % | B |
| G1b7 | `grapple_crowbar_slow` | páčidlo, jen LMB, reakce 0,7 s | totéž | WOUNDED ≥ 80 % | B |
| G1t | `grapple_tired` | výdrž 0 při chycení, prázdné ruce, RMB | totéž | WOUNDED 100 % | B |
| G2 | `grapple_two` | dvě zombie, nůž, rvačka LMB + RMB, pak sprint pryč | DEAD, druhá zombie | DEAD ≥ 90 % do 20 s | B |
| O1zg | `fight_crowbar_heavy_grapple` | jako O1z, ale chycení = rvačka (bot v ní dál bojuje svou taktikou) | KILLED, výsledky rvaček | měření pro ladění minutí těžkých zbraní (log 2026-12-17) | B |
| O2g | `fight_knife_grapple` | jako O2, chycení = rvačka (bot dál kliká, tedy bodá) | totéž | měření | B |
| O2eg | `fight_knife_early_grapple` | jako O2e, chycení = rvačka | totéž | měření | B |

## 5. Víc zombií (pilíř 2: víc než jedna = sebevražda)

| # | Scénář | Bot dělá | Měříme | Cíl | Stav |
|---|---|---|---|---|---|
| V1 | `two_zombies_fight` | bojuje se dvěma | CAUGHT | téměř vždy chycen | B |
| V1z | `two_zombies_fight_heavy` | dvě zombie, taktika jako O1z | CAUGHT | CAUGHT ≥ 90 % (obrana 111) | B (sekce 14) |
| V2 | `two_zombies_run` | utíká před dvěma | ESCAPED | jen s úkrytem | B |
| V3 | `noise_pulls_second` | bojuje hlučně, druhá dál | kdy přijde druhá | hluk ji přivolá | B |
| V4 | `chokepoint_hold` | drží úzký průchod | počet zvládnutých | kosení jen v úzkém místě | M 0.0.7 |

## 6. Procházení a proměna (regrese 0.0.3b a 0.0.3c)

| # | Scénář | Bot dělá | Měříme | Cíl | Stav |
|---|---|---|---|---|---|
| R1 | `wander_coverage` | nic, 180 s | zaseknutí, pokrytí arény | stuck 0, 8 oktantů | B |
| R2 | `turn_watch` | sleduje proměnu souseda (F4) | fáze, čas do CHASE | podle `promena_a_utek.md` | B |
| R3 | `turn_flee_early` | uteče hned po kousnutí | ESCAPED/UNNOTICED | únik možný | B |
| R4 | `turn_hide` | schová se během proměny | UNNOTICED | — | B |

## 7. Technika a invarianty (vždy, každý běh)

- Zombie nikdy nevidí skrz zeď (žádné zpozorování, když paprsek protíná zeď).
- Zombie se nezasekne (nález „zaseknutí“ = 0).
- Žádná rána nezabije zombii s plným zdravím (pilíř 2).
- Žádný `SCRIPT ERROR` / `WARNING` v logu běhu.
- Výkon: FPS headless běhu, velikost záznamu (~100 kB/min), délka běhu.

## 8. Jen člověk (bot to nezměří)

- Napětí v úkrytu: „najde mě, nebo ne?“
- Chycení působí fér: „slyšela mě“, ne „věděla“.
- Pocit zásahu (hit-stop, záblesk, otřes, zvuk) – není moc, není otravný.
- Čitelnost: je vidět, co zombie dělá a proč (hledá, poslouchá, honí).
- Chuť to zkusit znovu po prohře.
- Míření ukazatelem výšky (Z): je to zábava, nebo minihra navíc?

## 9. Později (M)

| Milník | Co testovat |
|---|---|
| 0.0.4 město | procházení ulic, zaseknutí na OSM geometrii, výkon s více zombiemi |
| 0.0.5 interiéry | dveře, schody, patra, úkryt v bytě, honička po schodech |
| 0.0.6 loot | čas lootování vs. riziko, hluk při hledání, hlad/žízeň |
| 0.0.7 domov | výdrž barikády, vlna v úzkém místě, kosení |
| 0.0.8 den/noc | zrak v noci, aktivita, úspěšnost útěku ve tmě |
| 0.0.9 šíření | počet zombií v zóně, dostupnost lootu, délka přežití |
