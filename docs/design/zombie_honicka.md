# Zombie: chytřejší honička a hledání (`zombie_honicka`)

> Zadání schválil režisér 2026-12-16 (log, verdikt kola 2A obrany, 10 bodů). Jde o úpravu
> 0.0.3 / 0.0.3b na aréně a patří do milníku 0.0.3d (před 0.0.4).
> **Přepisuje:** `infikovany.md` pravidla 7 (doplněno), 10, 10a, 21 (otáčení v CHASE), sekci 2
> „Realismus“ (krátká stopa na blízko), výchozí `tune_search_time` 6 → 18 a `tune_search_extrapolate`
> 3 → 4; `zombie_prochazeni.md` pravidla 10 (domov po SEARCH) a 28 („SEARCH se nemění“).
> Obrana (`obrana.md`) se nemění: výpad 13a, zapotácení, hit-stop a blízký smysl 0,8 m platí dál.

## Konflikty

Nic nebrání psaní. Pilíř 2 („ticho a úkryt mají smysl“) hlídají pravidla 23–26 a testy.
Jediné napětí je mezi bodem 1 zadání (zombie ví, kde hráč je) a větou z `infikovany.md`, že ticho
za rohem ji zmate. Řešení: vědění platí jen do 1,5 s po ztrátě zraku a jen do 5 m **po navmesh**,
tedy kolem sloupu nebo auta ano, za zdí s dlouhou obchůzkou ne. Ticho za rohem dál funguje, jen ne
na dosah ruky.

## 1. Záměr

„Jde mi o to, aby nešlo outplayovat tím, že běháš okolo sloupu… zombie musí být trochu chytřejší“
a „zkoušet v oblasti posledního zvuku, ohlížet se, procházet okolí.“ (Tomáš)

## 2. Cíl pro hráče

- Kroužení kolem sloupu nebo auta není strategie. Kdo nechá zombii dojít na pár metrů, musí
  utéct pořádně (sprint, roh, ticho) nebo se bránit.
- Zmizet z dohledu nestačí. Hráč musí být **dál a potichu**. Zombie přijde na místo posledního
  zvuku, obejde okolí, zastaví se, zaposlouchá a rozhlédne. Hráč v úkrytu cítí „je kousek ode mě“.
- Když se hráč opravdu schová a je zticha, zombie ho nenajde. Odejde, ale ještě chvíli se
  potuluje poblíž. Chycení je vždy vysvětlitelné smysly: slyšela mě, viděla mě, byl jsem moc blízko.

## Diagnóza: proč dnes funguje tanec kolem sloupu

Zombie honí 4,5 m/s, hráč chodí 3,5 m/s, a přesto ji kroužení kolem sloupu 1 × 1 m (6, 4)
nebo (−2, −9) udrží. Smyčka po navmesh kolem sloupu (agent 0,5 m) má asi 7 m, kolo chůzí trvá ~2 s.
Příčiny podle kódu, seřazené podle váhy:

1. **Zombie míří na minulost, ne na hráče.** Bez zraku je cílem CHASE `last_known`, a to je poslední
   viděná pozice nebo poslední slyšený krok (`zombie.gd` `_update_last_known`). Krok chůze přijde
   jen každých 0,55 s a sloup ho tlumí z 8 na 4 m (`tune_wall_muffle`). Cíl je tedy 0–0,55 s starý
   (hráč je mezitím o 0–1,9 m dál) a má chybu ±0,15 m na metr. Žádná předpověď neexistuje.
2. **Na dosaženém cíli zastaví.** V CHASE platí `if _has_target and _arrived() and target == null:
   speed = 0.0` (~ř. 558). Zombie dojde na 1,0 m (`tune_arrive_distance`) ke starému bodu
   a stojí, dokud neuslyší další krok. Výhoda 1 m/s se ztratí ve stání.
3. **Při stání se neotáčí a v honičce se nedívá na hráče.** V CHASE se tělo natáčí jen ve směru
   pohybu (`_turn_towards(move_dir)`), cíl pohledu má jen ATTACK a reakční doba mimo CHASE. Když stojí,
   `move_dir` je nulový a kužel ±45° zůstane mířit tam, kam běžela. Otáčení 6 rad/s
   (`tune_turn_speed`) navíc za zatáčkou cesty zpožďuje kužel o ~0,26 s na 90°. Blízký smysl
   (1,5 m) přes sloup nefunguje, protože sloup je ve vrstvě zdí.
4. **Strana u překážky přeskakuje.** Cesta se přepočítá při každém slyšeném kroku (a za viditelným
   hráčem v každém snímku, `_set_target` → `_ensure_path`). Je to vždy nejkratší cesta k bodu za
   sloupem a bez hystereze. Když je hráč naproti, jsou obě strany skoro stejné a zombie může
   při dalším kroku otočit.
5. **Výpad se ruší ztrátou zraku.** `lunge_step` chytí jen viditelného hráče (vzdálenost INF bez
   zraku). Kdo za 0,4 s nápřahu zapadne za roh sloupu, výpad zruší. To je správně (pilíř 2), ale
   kvůli bodům 1–3 se zombie do pozice „těsně za zády s výhledem“ dostane jen zřídka.
6. **Burst nepomůže.** Spouští se jen při vstupu do CHASE (log 2026-12-15) s cooldownem 6 s.
   Tanec drží zombii v CHASE (každý slyšený krok nuluje `_lost_time`), takže po prvních 3 s běží
   jen 4,5 m/s. Nejde o chybu, jen to vysvětluje, že honička nemá žádné zrychlení.
7. **Hledání je formalita.** SEARCH dojde na `last_known` a první třetinu z 6 s jde 3 m ve směru
   `last_dir` (`search_target`), pak se točí na místě rychlostí 1,2 rad/s (`LOOK_AROUND_FACTOR`).
   `last_dir` se počítá jen ze zraku, ne z hluku. Pak WANDER s domovem na místě.

**Výdrž (bod 4 zadání), ověřeno:** sprint hráče stojí 25 staminy/s (100 = 4 s), obnova je 15/s
po 1 s prodlevě a po vyčerpání se sprint zamkne do 30 (`stamina.gd`). Plížení ubírá 3/s. Zombie
staminu nemá a `tune_chase_speed` drží neomezeně. Nic se nemění.

## 3. Pravidla

**P1** = základ (2–3 dny), **P2** = doplněk, když zbyde čas. Čísla v závorce jsou výchozí `tune_*`.

### A. Honička (CHASE)

1. (P1) V CHASE a ATTACK se tělo otáčí rychlostí `tune_chase_turn_speed` (14 rad/s). Jinde platí `tune_turn_speed` (6) beze změny.
2. (P1) V CHASE míří tělo, a tím i kužel vidění, na hráče, když ho zombie vidí nebo sleduje stopou (pravidlo 4). Jinak míří ve směru pohybu.
3. (P1) **Předpověď.** Když zombie hráče vidí nebo sleduje stopou, cílem cesty je bod `P + v × t`. P je pozice hráče, v jeho vodorovná rychlost a `t = min(tune_lead_time, vzdálenost / vlastní rychlost)` (0,5 s). Stojící hráč dává bod P. Bod nesmí ležet za zdí od hráče (zkrátí se před ni) a přichytí se na navmesh.
4. (P1) **Krátká stopa.** Když zombie v CHASE hráče přestane vidět a vzdálenost **po navmesh** k němu je ≤ `tune_track_radius` (5 m), zná ještě `tune_track_time` s (1,5 s) jeho skutečnou pozici a rychlost. Odůvodnění smysly: zblízka slyší kroky a dech. Stopa platí jen pro hráče, kterého ztratila (co-op).
5. (P1) Stopa končí hned, když nastane cokoli z tohoto:
   - uplyne `tune_track_time`,
   - vzdálenost po navmesh přesáhne `tune_track_radius`,
   - cesta k hráči neexistuje,
   - zombie je omámená po chycení,
   - zombie hráče znovu uvidí. Po další ztrátě zraku začne nová stopa.

   Hluk stopu neprodlužuje a bez nového zrakového kontaktu se neobnoví.
6. (P1) Během stopy se časovač ztráty (`tune_lose_sight_time`) nuluje jako při slyšeném hluku. `last_known` a `last_dir` se berou ze skutečné pozice a rychlosti hráče.
7. (P1) Bez zraku a bez stopy platí pravidlo 7 z 0.0.3 (hluk přepíše `last_known` s chybou `tune_hearing_error`). Na dosaženém cíli zombie **nestojí**. Doběhne ještě `tune_chase_overrun` m (2 m) ve směru `last_dir`, teprve tam zastaví a otočí se tím směrem. Nový hluk nebo zrak cíl hned přepíše.
8. (P1) **Strana u překážky.** Cesta vede nejkratší stranou (navmesh). Novou cestu, jejíž první úsek míří o víc než 90° jinam než první úsek dosavadní cesty (přehození strany), zombie přijme nejdřív `tune_side_commit` s (0,8 s) po posledním přehození. Do té doby drží dosavadní cestu. Směr tedy mění, když hráč otočí a druhá strana je kratší, ale nepřeskakuje sem a tam.
9. (P2) **Finta.** Zombie obíhá jednu překážku za hráčem déle než `tune_circle_time` s (3 s). To znamená, že cesta k cíli je o víc než 30 % delší než vzdušná vzdálenost a vzdálenost k hráči za tu dobu neklesla o 1 m. Pak s pravděpodobností `tune_feint_chance` (0,4) poběží druhou stranou: cíl dostane mezibod, který je první zatáčkou cesty zrcadlenou přes spojnici zombie a hráče. Finta platí `2 × tune_side_commit` s, další je možná až po dalších `tune_circle_time` s.
10. (P2) **Předpověď z kroků.** Bez zraku a bez stopy zombie odhadne rychlost hráče ze dvou posledních slyšených kroků (s odstupem ≤ 1 s, nejvýš 7 m/s). Míří pak na bod `hluk + v × tune_lead_time × tune_noise_lead_factor`.
11. (P1) Beze změny zůstává:
    - burst a cooldown (pravidlo 8 z 0.0.3),
    - výpad (obrana 13a): chytí jen **viditelného** hráče, stopa ani předpověď výpad nespouští ani nedokončí,
    - zapotácení a odhoz (obrana 19–21, 50–60),
    - hit-stop (63): zastaví i časovač stopy,
    - omámení po chycení (`tune_post_grab_daze`).
12. (P1) Výdrž: sprint hráče stojí staminu, zombie se neunaví (ověřeno, viz Diagnóza). Beze změny.

### B. Hledání (SEARCH)

13. (P1) Střed hledání je `last_known` při vstupu do SEARCH, tedy poslední viděné, sledované nebo slyšené místo. Směr útěku je `last_dir`. Když chybí (zombie jen slyšela), bere se směr od zombie ke středu. Když chybí i ten (zombie stojí ve středu, třeba po chycení), směr není.
14. (P1) Po příchodu do středu zombie vybere `tune_search_points` (4) bodů hledání. Každý bod:
    - leží do `tune_search_radius` (5 m) od středu,
    - leží na navmesh,
    - má cestu od středu ≤ `tune_search_path_max` (8 m), takže body za zdí s dlouhou obchůzkou vypadnou,
    - je od ostatních bodů aspoň 2 m.
15. (P1) **Přednost směru útěku.**
    - První bod leží `tune_search_extrapolate` m (4 m) za středem ve směru útěku. Když tam navmesh není, bere se nejbližší dosažitelný bod do ±`tune_search_cone` (60°).
    - Aspoň polovina bodů leží do ±`tune_search_cone` od směru útěku, pokud jsou dosažitelné. Zbytek pokryje okolí.
    - Bez směru útěku jsou body rozmístěné rovnoměrně kolem středu.
    - Pořadí návštěv: první bod, pak vždy nejbližší nenavštívený.
16. (P1) Mezi body chodí zombie rychlostí `tune_investigate_speed`. Na každém bodě se zastaví na `tune_listen_time` s (1,5 s): **naslouchá** a 1–2× se rozhlédne (pohledy jako pravidlo 17 procházení, `tune_look_angle`). První pohled míří ve směru útěku.
16a. (P1, BUG-23) Když hledání nemá směr útěku (pravidlo 13), přidá zombie na každém bodě i při rozhlížení po posledním bodu na konec ještě jeden pohled zpět ke středu hledání. Ve středu samém se otočí za záda. Pohled míří jen ke středu (`last_known`), ne na hráče, takže pravidlo 20 a pilíř 2 platí dál. Hráč stojící volně u středu tak bývá vidět aspoň jednou za bod.
17. (P1) Během naslouchání se poloměr slyšení násobí `tune_listen_hearing` (1,5). Pravidla 14–17 z 0.0.3, včetně tlumení zdí, jinak platí beze změny. Hluk s poloměrem 0 (stání) neslyší nikdy. Během omámení po chycení se zesílení nepoužije.
18. (P1) Hledání trvá `tune_search_time` s (18 s) od příchodu do středu. Když zombie obejde všechny body dřív, rozhlíží se na posledním až do konce času. Když čas vyprší dřív, zbylé body se zahodí.
19. (P1) Během hledání platí zrak (po reakční době → CHASE) i sluch (→ INVESTIGATE). Po příchodu k hluku začne nová SEARCH s novým středem a plným časem.
20. (P1) Body hledání nikdy nezávisí na poloze hráče, jen na středu, směru útěku, navmesh a náhodě.

### C. Dohledávání

21. (P1) Po hledání přejde zombie do WANDER s domovem **ve středu hledání** (mění pravidlo 10 procházení, dřív to byla aktuální pozice). Prvních `tune_linger_time` s (30 s) má domácí oblast poloměr `tune_linger_radius` (10 m) místo `tune_wander_radius`. Potom se vrátí `tune_wander_radius` a domov zůstane. První úsek vede k nejbližšímu POI (pravidlo 10 procházení).
22. (P1) Dohledávání je běžné procházení: pasivní, trasa nezávisí na hráči (pravidlo 8 procházení), vzdálený hluk a rozhlížení beze změny.

### D. Pilíř 2 (tvrdá pravidla, hlídají testy)

23. (P1) Zombie nikdy nevidí přes zeď (`can_see` beze změny). Stopa ani hledání jí zrak nedávají.
24. (P1) Stopa vzniká jen ztrátou zraku a jen do `tune_track_radius` po navmesh. Hráč za zdí, ke kterému vede delší cesta, sledovaný není.
25. (P1) Stojícího hráče (hluk 0), kterého zombie nevidí a nesleduje stopou, najde jen tak, že se dostane do jejího kužele nebo blízkého smyslu bez zdi mezi nimi. Plížení za zdí uslyší při naslouchání nejvýš na 2 × 1,5 × 0,5 = 1,5 m.
26. (P1) Skutečnou pozici neviditelného hráče zombie zná nejvýš `tune_track_time` s po každé ztrátě zraku, jinak nikdy.

### E. Debug, měření, co-op

27. (P1) F3 ukáže:
    - **CHASE:** „STOPA 1,2 s“ s odpočtem, fialovou čáru a kouli k předpovězenému cíli a počet přehození strany.
    - **SEARCH:** číslované koule bodů hledání (další oranžová, navštívené šedé), spojnice v pořadí návštěv, křížek ve středu a text „HLEDÁ 2/4 · 11,4 s“. Při naslouchání „POSLOUCHÁ 0,8 s · sluch ×1,5“.
    - **WANDER po hledání:** „DOHLEDÁVÁ 22 s“ a kruh `tune_linger_radius` kolem domova.
28. (P2) Strojový řádek pokusu (`[auto]`, F2) se doplní o „hledání N, nalezen při hledání M, stop K, chycení ve stopě L“. Kritéria 3 a 1 se pak dají spočítat z poznámek.
29. (P1) Jen skupina `player` a `Events.noise_emitted`. Stopa drží odkaz na ztraceného hráče, žádné `get_node("../...")`.

## 4. Laditelná čísla

Všechno jsou `@export var tune_*` na uzlu **`Zombie`** (skupina `tunable`, panel F1). Presety
v `game/presets/` dnes žádné `Zombie.*` nemají, takže nové výchozí hodnoty platí hned.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším | P |
|---|---|---|---|---|---|
| `tune_chase_turn_speed` | 14 | rad/s | 6–25 | Kužel drží hráče i v ostrých zatáčkách, kolem rohu se hůř ztrácí. | P1 |
| `tune_lead_time` | 0,5 | s | 0–1 | Zombie víc nadbíhá. Nad ~0,8 s při kličkování míří vedle. | P1 |
| `tune_track_time` | 1,5 | s | 0–3 | Krátká stopa trvá déle, schovat se zblízka je těžší. 0 = chování jako dnes. | P1 |
| `tune_track_radius` | 5 | m (po navmesh) | 2–10 | Zombie „slyší dech“ z větší dálky, únik za roh musí být delší. | P1 |
| `tune_chase_overrun` | 2 | m | 0–4 | Bez stopy doběhne dál ve směru útěku, víc trefuje, kam hráč zmizel. | P1 |
| `tune_side_commit` | 0,8 | s | 0–2 | Stranu u překážky drží déle: méně cuká, ale pomaleji reaguje na otočení hráče. | P1 |
| `tune_search_time` (existuje) | **18** (dřív 6) | s | 6–30 | Hledá déle, úkryt musí vydržet déle. | P1 |
| `tune_search_points` | 4 | počet | 2–6 | Prohledá víc míst kolem středu. | P1 |
| `tune_search_radius` | 5 | m | 3–8 | Body hledání jsou dál od posledního zvuku, pokryje větší okolí. | P1 |
| `tune_search_path_max` | 8 | m | 5–15 | Hledá i v místech za rohem s delší obchůzkou (dál za zeď). | P1 |
| `tune_search_cone` | 60 | stupně (poloviční úhel) | 20–180 | Body jsou rozprostřenější, méně se drží směru útěku. | P1 |
| `tune_search_extrapolate` (existuje) | **4** (dřív 3) | m | 0–8 | První bod je dál ve směru útěku. | P1 |
| `tune_listen_time` | 1,5 | s | 0,5–3 | Na každém bodě stojí a poslouchá déle, plížení v blízkosti je riskantnější. | P1 |
| `tune_listen_hearing` | 1,5 | × | 1–2,5 | Při naslouchání slyší dál. Nad 2 slyší plížení za zdí přes 2 m. | P1 |
| `tune_linger_time` | 30 | s | 0–90 | Po hledání se déle drží v okolí. | P1 |
| `tune_linger_radius` | 10 | m | 5–20 | Dohledávání pokryje větší okolí, je méně „nalepené“ na místo. | P1 |
| `tune_circle_time` | 3 | s | 1–8 | Finta přijde později (méně často). | P2 |
| `tune_feint_chance` | 0,4 | podíl | 0–1 | Zombie častěji zkusí obrátit směr u překážky. | P2 |
| `tune_noise_lead_factor` | 0,6 | × | 0–1 | Podle kroků nadbíhá víc (a víc chybuje při kličkování). | P2 |

Kontrola časů: 4 body × (~3 m chůze při 2,2 m/s ≈ 1,4 s + naslouchání 1,5 s + pohledy ~1 s)
≈ 15–16 s, zbytek do 18 s je rozhlížení na posledním bodě. Pořadí rychlostí z 0.0.3 se nemění.

## 5. Mimo rozsah

- **Koordinace víc zombií**, sdílení stopy nebo křik k ostatním (0.0.9 Šíření, `infikovany.md` sekce 5). Každá zombie má svou stopu a své hledání.
- Nový stav automatu `next_state`. Body hledání a naslouchání jsou podstavy uvnitř SEARCH, jako podstavy procházení.
- Změna výpadu, chycení, zdraví a smrti hráče, rvačky, burstu a rychlostí.
- Zombie neotevírá dveře a nehledá v interiérech (0.0.5, 0.0.7). Kritérium „za zavřené dveře“ se ověří až tam, na aréně ho zastupuje příčka s průchodem.
- Noc, horší výhled a aktivnější zombie (0.0.8).
- Zvuky zombie (supění při hledání), nové animace a grafika (pravidlo „nejdřív zábava“). Naslouchání je jen stání s pohledy.
- Nic z „Co NEDĚLÁME“ v GDD se nedotýká.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií a schovávat se?“ Tady konkrétně: mají
úkryt a ticho smysl, a přitom zombii nejde obehrát triviálně? Měří QA (řízený pohyb hráče
v běžící hře přes MCP) a pak Tomáš na playtestu. Arénu nechávám beze změny.

1. **Tanec kolem sloupu končí chycením.** Hráč chůzí (bez sprintu) obíhá sloup (6, 4) nebo (−2, −9) se zombií v CHASE. Chycen je do 10 s v ≥ 4 z 5 pokusů. Kolem auta (9, 8) do 20 s v ≥ 3 z 5.
2. **Únik funguje.** Hráč přeruší zrak, dostane se ≥ 10 m po cestě od místa ztráty a pak stojí nebo se plíží. Unikne (SEARCH → WANDER bez chycení) v ≥ 4 z 5 pokusů. Totéž platí, když zmizí za příčku přes průchod.
3. **Hledání je hrozba, ne zázrak.**
   - Neschovaný hráč stojí volně do 5 m od středu hledání a aspoň z jednoho bodu na něj není zeď. Během SEARCH ho zombie najde v ≥ 80 % pokusů.
   - Schovaný tichý hráč je mimo přímou viditelnost ze všech bodů a stojí (i s Ctrl). Najde ho v ≤ 10 % (cíl 0 %) a každé takové nalezení jde z F3 vysvětlit smyslem: hluk, kužel nebo blízký smysl.
   - Hledání trvá 15–20 s a navštíví 3–4 body.
4. **Pocit (Tomáš).**
   - Aspoň jednou zůstane v úkrytu, zatímco zombie poblíž naslouchá a prochází body, a popíše napětí („byla kousek ode mě“).
   - Po chycení řekne „slyšela / viděla mě“, ne „věděla, kde jsem“.
   - Pojistka: chycení za 5 minut zůstává 1–6 (kritérium 5 z `infikovany.md`).

## 7. Otevřené otázky pro režiséra

Žádné. Zadání má 10 jasných bodů a čísla z něj jsou výchozí hodnoty (1,5 s, 0,5 s, 3–4 body,
~5 m, 15–20 s). Případné doladění pocitu jde přes F1 po prvním hraní.

## 8. Rozsah (max 1 týden, cíl 2–3 dny)

**P1 (2–3 dny):**
- **Den 1:** čistá logika `hunt_logic.gd` a testy (sekce 9). V CHASE otáčení, pohled na hráče, předpověď, krátká stopa, doběh místo stání a hystereze strany (pravidla 1–8).
- **Den 2:** SEARCH s body, chůze mezi nimi, naslouchání se zesíleným sluchem, 18 s a pohledy (13–20). Dohledávání (21–22). Reset nových proměnných v `_reset_brain()`.
- **Den 3 (půl):** F3 (27), ladění na aréně, QA měří kritéria 1–3, zápis do `CHANGELOG.md`.

**P2 (+0,5–1 den):** finta (9), předpověď z kroků (10), strojový řádek (28) a simulační test úkrytů (sekce 9).

**Co vynechat, když se nestíhá:** nejdřív P2. Pak hysterezi strany (8), pokud se cukání na aréně
neukáže. Pak dohledávání (21), domov zůstane podle dnešního pravidla 10. Nikdy se nevynechá
krátká stopa, předpověď, doběh místo stání, body hledání s nasloucháním a testy pilíře 2.

## 9. Testovatelná čistá logika

Nový soubor `game/scripts/zombie/hunt_logic.gd` (`extends RefCounted`, jen `static func`) a test
`game/tests/test_zombie_hunt.gd`. `ZombieBrain.next_state` se nemění. Generátor náhody se předává
parametrem, takže se stejným semínkem je výsledek pokaždé stejný.

- `predict_target(target_pos, target_vel, from_pos, own_speed, max_lead) -> Vector3`. Stojící cíl vrátí P, zblízka se předstih zkrátí (`t = min(max_lead, d / speed)`) a nikdy nepřesáhne `max_lead`.
- `can_track(time_since_lost, path_distance, track_time, track_radius, dazed) -> bool`. Vrátí false po čase, nad poloměrem, při INF (cesta neexistuje) a při omámení. **Test pilíře:** cesta 12 m za zdí při vzdušné vzdálenosti 1 m nesleduje.
- `side_flipped(old_first_dir, new_first_dir) -> bool` (víc než 90°) a `accept_path(flipped, since_last_flip, commit) -> bool`.
- `search_dir(last_dir, zombie_pos, center) -> Vector3`. Bez `last_dir` vrátí směr od zombie ke středu, ve středu nulový vektor.
- `search_candidates(center, dir, radius, first_dist, rng) -> Array[Vector3]` (8 směrů kolem `dir`, první ve směru) a `pick_search_points(candidates, path_lengths, path_max, count, dir, cone_deg) -> Array[int]`. Testy: všechny body jsou do poloměru, nedosažitelné nebo s cestou nad `path_max` vypadnou, mezi body je ≥ 2 m, první bod leží ve směru, aspoň polovina do ±cone, bez směru rovnoměrně, pořadí je nejbližší další.
- `hearing_factor(base, listening, listen_mult, dazed) -> float`. **Testy pilíře:** stání (poloměr 0) se neuslyší ani při naslouchání; plížení za zdí se uslyší do 1,5 m a z 1,6 m už ne (výchozí hodnoty, přes `can_hear`).
- `home_radius(linger_left, linger_radius, base_radius) -> float`.
- Beze změny se znovu použijí `Brain.search_target` (první bod a doběh v pravidle 7) a `Brain.update_lose_timer` (volá se s `heard or tracked`).
- P2: `noise_velocity(prev_pos, prev_t, pos, t, max_gap, cap) -> Vector3` a `mirror_waypoint(zombie, player, corner) -> Vector3`.
- P2 simulační test úkrytů: geometrie z `ZombieArena.WALLS` (2D obdélníky) a délky cest přes `AStarGrid2D` (vzor z logu, simulace pokrytí). Pro 3 středy a 3 úkryty ověří, že z žádného bodu hledání nevede přímá viditelnost na úkryt, a tedy že stojící hráč není nalezen.
- Existující testy pilíře 2 (`can_see` přes zeď, blízký smysl při plížení, výpad) a testy obrany musí projít beze změny.

## 10. Technické poznámky (rozhodnuto týmem, po schválení zapsat do `docs/decisions/log.md`)

- **SEARCH** dostane v `zombie.gd` podstavy `SearchSub { TO_CENTER, GO, LISTEN, LOOK }`, stejně jako `WanderSub`. Zruší se `_search_extra_target`, rozdělení „první třetina“ a točení s `LOOK_AROUND_FACTOR`. Pohledy na bodech jdou přes `Wander.look_sequence` a hlava přes existující `_update_head` (rozšíří se o SEARCH).
- **Cesty bodů hledání:** 8 dotazů `NavigationServer3D.map_get_path` ze středu jednou při příchodu do středu, délka přes `Wander.path_length`.
- **Vzdálenost pro stopu** je délka `map_get_path` od zombie k hráči. Počítá se 10× za sekundu (konstanta `TRACK_SAMPLE` 0,1 s, ne `tune_*`) a jen v CHASE bez zraku. Při 0.0.9 s víc zombiemi to šetří fyziku.
- **Rychlost hráče** je `CharacterBody3D.velocity` vodorovně (v co-opu ji hostitel zná).
- **Ořez předpovědi** je jeden paprsek na `WALL_MASK` z hráče (výška 1 m) k bodu. Při zásahu se bod posune 0,3 m před zeď a pak se přichytí `map_get_closest_point`.
- **Přehození strany** se pozná podle směru prvního bodu cesty dál než 0,35 m od zombie (stejný práh jako `_advance_path`).
- **Pohled v CHASE:** cíl pohledu je hráč nebo stopa, pohyb jde dál po cestě. Tělo může krátce běžet bokem, pro greybox i modely z 0.0.3a to stačí. Hlava v CHASE zůstává 0.
- **Sluch:** `_on_noise` předá do `can_hear` faktor z `hearing_factor`. GLANCE se týká jen WANDER, zesílení naslouchání ho neovlivní. `min_post_grab_daze` (BUG-4) platí dál, protože zesílení je během omámení vypnuté.
- **Kompatibilita s 0.0.3c:** `start_chase`, `start_investigate`, `activate` a `rise_reaction` se nemění. `_reset_brain()` musí vynulovat stopu, body hledání, naslouchání, hysterezi strany a dohledávání (log 2026-12-16, poznámka pro `_reset_brain`). Rychlý reset Shift+F4 tím funguje beze změny.
- **Měření pokusu:** ESCAPED se dál vyhodnotí při návratu do WANDER po CHASE (`evaluate_attempt` se nemění). Kvůli 18 s hledání přijde asi o 12 s později. Zapsat do logu, ať se staré a nové časy nesrovnávají.
- **Obrana kolo 2B (kulhání):** až vznikne, předpověď (3) a stopa počítají se skutečnou rychlostí zombie včetně násobiče kulhání.
- **Zápis do logu po schválení:** nový soubor `hunt_logic.gd` (ne `zombie_brain.gd` ani `wander_logic.gd`, stejně jako u 0.0.3b), změny výchozích `tune_search_time` 18 a `tune_search_extrapolate` 4, domov po SEARCH = střed hledání a přepsaná pravidla `infikovany.md` a `zombie_prochazeni.md` (hlavička této spec).
