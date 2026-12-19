# Boti: 2026-12-16_15-26

Bot (tools/bot_runs.py), 5 opakování, semínka 1001…1005. Scénáře: game/tests/bot_scenarios.json, katalog docs/playtests/scenare.md.

Výsledky C/E/K/U/T = CAUGHT / ESCAPED / KILLED / UNNOTICED / TIMEOUT (bot pokus ukončil limitem). Čas do chycení od startu pokusu. Údery = zahájené (jako F3). SEARCH = pokusy, kdy zombie hledala; nalezen = SEARCH → CHASE. Chycen = `grab` kteroukoli zombií. Všimla si = WANDER → INVESTIGATE/CHASE po startu (vzdálenost = medián v tu chvíli). Prahy nálezů: tools/analyze_runs.py.

| ID | scénář | n | C/E/K/U/T | medián do chycení s | zásahy/údery | ztráty zblízka | SEARCH | nalezen v SEARCH | chycen | všimla si (vzdál.) | nálezy | cíl |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| H1 | pillar_walk | 5 | 2/1/0/0/2 | 2.0 | - | 0 | 1 | 0 | 2 | 0/5 | kroužení 3, konec hledání u hráče 1 | chycen do 10 s ve 4/5 |
| H2 | car_walk | 5 | 5/0/0/0/0 | 2.8 | - | 8 | 0 | 0 | 5 | 0/5 | ztráta zblízka 8 | chycen do 20 s ve 3/5 |
| H3 | pillar_sprint | 5 | 5/0/0/0/0 | 2.6 | - | 2 | 0 | 0 | 5 | 0/5 | ztráta zblízka 2 | chycen po vyčerpání staminy |
| H4 | sprint_escape | 5 | 5/0/0/0/0 | 6.2 | - | 0 | 0 | 0 | 5 | 0/5 | - | — (útěk jen s úkrytem) |
| S1 | break_los_stand | 5 | 5/0/0/0/0 | 7.0 | - | 0 | 0 | 0 | 5 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S2 | break_los_sneak | 5 | 5/0/0/0/0 | 7.5 | - | 0 | 0 | 0 | 5 | 0/5 | - | únik (ESCAPED) ve 4/5 |
| S3 | hide_quiet | 5 | 2/3/0/0/0 | 5.1 | - | 0 | 5 | 2 | 2 | 0/5 | konec hledání u hráče 3 | najde ≤ 10 % (cíl 0) |
| S4 | stand_open | 5 | 5/0/0/0/0 | 5.7 | - | 0 | 0 | 0 | 5 | 0/5 | - | najde ≥ 80 % |
| P1 | sneak_behind | 5 | 5/0/0/0/0 | 3.5 | - | 0 | 3 | 3 | 5 | 5/5 (1.4 m) | - | neodhalí do 1 m |
| P2 | walk_behind | 5 | 5/0/0/0/0 | 1.6 | - | 0 | 0 | 0 | 5 | 5/5 (3.4 m) | - | odhalí dřív než plížení |
| P3 | sprint_near | 5 | 5/0/0/0/0 | 1.8 | - | 0 | 0 | 0 | 5 | 5/5 (9.9 m) | - | přitáhne zombii |
| O1 | fight_crowbar | 5 | 5/0/0/0/0 | 3.5 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 50 %, min 3 rány |
| O2 | fight_knife | 5 | 5/0/0/0/0 | 2.5 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | zásahy ≥ 50 %, min 3 rány |
| O3 | fight_chair | 5 | 5/0/0/0/0 | 4.1 | 5/10 (50 %) | 0 | 0 | 0 | 5 | 0/5 | - | rozbije se, slabá |
| O4 | fight_bare | 5 | 5/0/0/0/0 | 3.1 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 0/5 | - | nezabije |
| O5 | hit_and_run | 5 | 5/0/0/0/0 | 6.5 | 5/5 (100 %) | 10 | 0 | 0 | 5 | 0/5 | ztráta zblízka 10 | aspoň někdy uspěje |
| O7 | sneak_kill | 5 | 5/0/0/0/0 | 9.0 | 10/10 (100 %) | 0 | 0 | 0 | 5 | 5/5 (1.8 m) | - | ×2 poškození, nezabije jednou ranou |
| V1 | two_zombies_fight | 5 | 5/0/0/0/0 | 3.3 | 5/6 (83 %) | 0 | 0 | 0 | 5 | 5/5 (5.5 m) | víc zombie 5 | téměř vždy chycen |
| V2 | two_zombies_run | 5 | 3/0/0/0/2 | 5.9 | - | 0 | 2 | 2 | 5 | 0/5 | zaseklá 2 | ESCAPED jen s úkrytem |
| R1 | wander_coverage | 5 | 3/0/0/0/2 | 23.8 | - | 0 | 0 | 0 | 3 | 4/5 (10.0 m) | - | zaseklá 0, 8 oktantů |

## Poznámky k baseline (dnešní zombie, před chytřejší honičkou)

Baseline z větve `exp/obrana`, chování zombie z 0.0.3d. Čte se vedle cílů z `docs/playtests/scenare.md`;
cíle platí pro chytřejší honičku, tady je výchozí stav.

- **Zombie hráče neztratí.** S1, S2 i S4 (za roh, pak stát / plížit / stát volně) končí 5/5 CAUGHT bez SEARCH:
  zombie za rohem ztratí zrak na ~1 s, `tune_lose_sight_time` 2,5 s nevyprší a dojde k poslední známé pozici,
  odkud hráče zase vidí. Ani náskok 14 m (zkouška mimo tabulku) nic nezměnil. S4 tedy zatím neměří „najde
  při hledání“, jen „nehledá“.
- **S3 (schovat se v místnosti a stát):** jediný scénář, kde zombie hledá (5/5 SEARCH); 2/5 hráče v hledání
  najde, 3/5 ESCAPED, nález „konec hledání u hráče“ 3×. Cíl ≤ 10 % zatím ne.
- **Honička kolem překážky:** chůze kolem sloupu (H1) 3/5 nekonečné kroužení (nález kroužení), auto (H2) 5/5
  chycen do 3 s se ztrátami zraku zblízka. Sprint kolem sloupu (H3) chycen do 3 s se zbytkem staminy –
  částečně artefakt bota (sprintem ujíždí na větší poloměr, zombie řeže vnitřní dráhu).
- **Boj:** bot trefuje skoro vždy (stojí a mávne s předstihem), přesto 5/5 CAUGHT po 2 ranách: páčidlo
  2 × 47 = 94 < 100 HP, cyklus úderu ~1,1 s a druhá rána kvůli odolnosti 0,8 s nezapotácí. Nůž 2 rány,
  židle 1–2 rány a chycen; holé ruce (O4) nezabijí (cíl splněn).
- **Plížení:** zombie si hráče všimne plížícího zezadu na 1,4 m (P1), chůze 3,4 m (P2), sprint 9,9 m (P3).
  O7 (útok zezadu plížením): zombie si všimne na ~1,7 m (krok plížení slyšet do 2 m), dosah páčidla ~1,2 m,
  takže všechny zásahy jsou „aware“ a ×2 se neuplatní.
- **Dvě zombie:** V1 5/5 chycen do 3,3 s; V2 2/5 limit (druhá zombie z F5 zaseklá 2×).
- **R1** měří jen zaseknutí (0) a chycení při potulování; pokrytí oktantů tabulka nepočítá.
- Opakování se liší málo: honička je deterministická, náhoda zombie (`_rng`) mění jen potulování a hledání,
  start hráče se posouvá o ±0,3 m.
