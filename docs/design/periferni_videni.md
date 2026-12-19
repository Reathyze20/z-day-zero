# Zombie: periferní vidění (`periferni_videni`)

> Zadání schválil režisér 2026-12-16 (log, „Schváleno periferní vidění zombie“). Úprava 0.0.3d na
> aréně. Stavba po úpravách boje z playtestu 3, ověření bot scénářem P6. Rozsah **nejvýš půl dne**.
> **Přepisuje:** `infikovany.md` pravidlo 18 (označeno na místě). Navíc doplňuje, ale textově nemění:
> `infikovany.md` pravidlo 3 (nový podnět pro INVESTIGATE) a 27 (F3). `zombie_honicka.md` a ostatní
> specifikace platí beze změny. Pravidla 23 a 25 honičky (pilíř 2) dál platí doslova.

## Konflikty

Žádný. Podporuje pilíř 2 (nehybnost je nový nástroj vedle ticha a úkrytu), nedotýká se „Co NEDĚLÁME“
ani ADR. **Jedno upozornění k pocitu (otázka 1):** chůze dělá hluk 8 m, takže zombie hráče, který jde
do 7 m, dnes stejně uslyší dřív (první krok, 0,55 s), než ho periferie zahlédne (1 s). Periferie proto
v praxi mění hlavně **plížení ve 2–3 m** (krok plížení 2 m už do 2,5 m neslyší) a **míjení stojícího
hráče**. Rozhodnutí „zmrzni“ tedy patří hlavně k plížení kolem zombie. Na hluk chůze tato specifikace
nesahá.

## 1. Záměr

„Periferně vidíš člověka skoro vedle sebe.“ (Tomáš) Střed ±45° / 14 m / 0,35 s beze změny, nové pásmo
±45° až ±100° s dosahem ~7 m (plížení ~3 m) a reakcí ~1 s. Vidí jen pohyb, za zády dál slepá.

## 2. Cíl pro hráče

- Plížit se těsně kolem zombie z boku už není zadarmo. Když je moc blízko, musí **zastavit a nehnout se**,
  dokud se zombie neotočí jinam nebo neodejde.
- Hráč pozná, že ho zahlédla: zombie se zastaví a **ohlédne se** jeho směrem. Ještě má zlomek vteřiny
  zmizet za zeď. Když zůstane na očích, ohlédnutí ho prozradí.
- Stát bez hnutí je bezpečné všude mimo střední kužel. Za zády je zombie slepá jako dřív.
- Pocit: „viděla mě, protože jsem se hnul“, nikdy „viděla mě zády“.

## 3. Pravidla

### A. Pásmo

1. Periferie je pásmo, kde úhel mezi směrem pohledu (`view_yaw`, tělo + hlava) a hráčem je větší než
   `tune_sight_half_angle` (45°) a nejvýš `tune_peripheral_half_angle` (100°), na obě strany. Nad 100°
   je zombie slepá (160° za zády).
2. Dosah periferie je `tune_peripheral_range` (7 m), vodorovně. U hráče v režimu plížení (`current_mode`
   SNEAK) je `min(tune_peripheral_sneak_range, tune_peripheral_range)` (3 m).
3. Periferie vidí jen pohyb. Hráč se počítá, jen když jeho vodorovná rychlost je aspoň
   `tune_peripheral_min_speed` (0,5 m/s). Stání, stání s Ctrl i otáčení k myši na místě mají rychlost 0
   a v periferii jsou neviditelné. Úder ve stoje se jako pohyb nepočítá (hluk úderu řeší sluch).
4. Nikdy přes zeď. Platí stejný paprsek ve vrstvě zdí (oči ve výšce 1 m) jako u středního kužele. Zeď,
   sloup i auto zahlédnutí zakazují.
5. Střední kužel, reakční doba 0,35 s (pravidla 6, 18 a 19 `infikovany.md`) a blízký smysl (1,5 m,
   při plížení 0,8 m) se nemění. Hráče ve středním kuželu nebo v blízkém smyslu periferie nepočítá.

### B. Zahlédnutí a ohlédnutí

6. Zombie má pro každého hráče **měřič zahlédnutí** (v sekundách). Roste o `delta`, když hráče periferie
   vidí (pravidla 1–4). Jinak klesá o `delta × tune_peripheral_decay` (1,0), nejníž na 0. Krátké
   zastavení tedy měřič nevynuluje. Kdo se hýbal 0,6 s, musí stát aspoň 0,6 s.
7. Když měřič dosáhne `tune_peripheral_notice_time` (1,0 s), zombie hráče **zahlédla**. Zapamatuje si
   místo, kde hráč v tu chvíli stojí (přesně, bez chyby sluchu), a vynuluje všechny své měřiče.
8. Zahlédnutí **nevede rovnou do CHASE**. Je to podnět jako slyšený hluk: přechody podle pravidla 3
   `infikovany.md` (WANDER / INVESTIGATE / SEARCH → INVESTIGATE, cíl = zapamatované místo).
9. INVESTIGATE po zahlédnutí začíná **ohlédnutím**. Zombie zastaví, otočí tělo k místu rychlostí
   `tune_turn_speed` (6 rad/s, 100° ≈ 0,3 s) a dívá se tam `tune_peripheral_look_time` (0,6 s). Teprve
   potom k místu jde rychlostí `tune_investigate_speed`.
10. Během ohlédnutí i potom platí střední kužel normálně. Když hráče uvidí nepřetržitě `tune_notice_time`,
    jde do CHASE (pravidlo 6 `infikovany.md`). Ztuhlý hráč, který zůstal na očích, je tak při ohlédnutí
    zpozorován vždy. Proto musí platit `tune_peripheral_look_time ≥ tune_notice_time` (test).
11. Když hráč během ohlédnutí zmizí za zeď, zombie dojde k místu a pokračuje podle pravidel 4–5
    `infikovany.md` a 13–20 `zombie_honicka.md` (hledání se středem v zapamatovaném místě).

**Proč ohlédnutí, ne rovnou CHASE:** periferie zachytí pohyb, ne detail. Zombie neví, že jde o člověka,
musí se podívat. Je to realistické a fér: ohlédnutí je čitelné varování a hráč má od prvního pohybu
v pásmu do CHASE asi 1 + 0,3 + 0,35 ≈ 1,65 s (ve středu 0,35 s). Kdo v té chvíli zaleze za zeď, dostane
hledání, ne honičku. Kdo zůstane na očích, je chycen tak jako tak.

### C. Stavy a souhra

12. WANDER (chůze, pauza, rozhlížení, GLANCE): periferie platí. Zahlédnutí přeruší pauzu i GLANCE.
    Při výrazném rozhlížení (0.0.3b) pásmo obchází s hlavou, takže pohyb poblíž stojící zombie je
    riskantnější než u jdoucí.
13. INVESTIGATE: periferie platí. Nové zahlédnutí přepíše cíl podle pravidla 4 `infikovany.md` (blíž,
    nebo je dosavadní cíl dosažen) a znovu začne ohlédnutím. Během ohlédnutí měřiče nerostou.
14. SEARCH: periferie platí při chůzi mezi body i při naslouchání a pohledech. Hystereze
    `Hunt.settle_inputs` (`tune_state_min_time`) platí pro zahlédnutí stejně jako pro hluk. Stojící hráč
    v úkrytu je dál nenalezitelný (pravidlo 25 `zombie_honicka.md`).
15. CHASE a ATTACK: periferie se nepočítá, měřiče jsou 0. Honička má vlastní otáčení 14 rad/s, stopu
    a sluch, a periferie nesmí měnit její vyvážení (časovač ztráty, stopa, výpad).
16. Omámení po chycení, neaktivní a vstávající zombie (0.0.3c): periferie vypnutá, měřiče 0. Hit-stop
    (`freeze`) měřič zastaví. Zapotácená zombie je v CHASE, takže viz pravidlo 15.
17. **Víc zombií:** každá má své měřiče a své ohlédnutí. Nic se nesdílí (koordinace patří do 0.0.9).
    Dvě zombie pokrývají víc úhlů, takže plížení kolem dvojice je těžší (pilíř 2).
18. **Co-op:** měřič je zvlášť pro každého hráče ve skupině `player`. Když práh překročí víc hráčů
    v jednom snímku, rozhoduje nejvyšší měřič, při shodě nejbližší hráč.

### D. Pilíř 2 (tvrdá pravidla, hlídají testy)

19. Stojícího hráče (rychlost pod `tune_peripheral_min_speed`) mimo střední kužel a mimo blízký smysl
    zombie nezahlédne nikdy, v žádném stavu.
20. Přes zeď nikdy, ani střed, ani periferie.
21. Za zády (úhel nad `tune_peripheral_half_angle`) nikdy, kromě blízkého smyslu.
22. Samotné zahlédnutí nikdy nespustí CHASE ani výpad. Do CHASE vede jen střední kužel nebo blízký
    smysl s reakční dobou.

### E. Debug a měření

23. F3 kreslí **druhý, světlejší kužel**: dvě výseče od ±45° do ±`tune_peripheral_half_angle` s poloměrem
    `tune_peripheral_range`, v barvě stavu s alfou 0,07 (střed má 0,16). Na `tune_peripheral_sneak_range`
    je tenký oblouk (dosah na plížení). Kužel se přestaví jen při změně příslušných `tune_*`, jako dnes.
24. F3 text nad zombií: „ZAHLÉDÁ 0,6/1,0 s“ s nejvyšším měřičem (jen když je nad 0), při ohlédnutí
    „OHLÉDNUTÍ“ a na 1 s čára ke zapamatovanému místu.
25. `RunRecorder` zapíše událost `glimpse` (čas, zombie, hráč, úhel ve stupních, vzdálenost, rychlost
    hráče, režim). Z ní se počítá čas zpozorování v P6 a invariant „nikdy přes zeď“.

### F. Signál pozornosti (režisér 2026-12-16, otázka 2)

Zombie dá najevo, že něco **zaslechla nebo zahlédla**, stejně pro oba smysly, ať se hráč učí jeden
signál. Bez nové grafiky a animací (jen procedurálně na existující kostře a zvuk ze `synth.gd`).

26. **Spouštěč:** přechod do INVESTIGATE (hluk i zahlédnutí) a otočení za zvukem ve WANDER (GLANCE).
    V CHASE, ATTACK, při omámení a u neaktivní zombie se signál nehraje. Mezi dvěma signály téže
    zombie je aspoň `tune_alert_cooldown`.
27. **Zaražení:** zombie se na `tune_alert_freeze` zastaví na místě (rychlost 0), i uprostřed kroku.
    Doba se připočítá na začátek ohlédnutí / cesty k hluku, nezkracuje reakci hráče.
28. **Škubnutí hlavou:** hlava (`head_yaw`, max `tune_head_turn_max`) se během zaražení otočí ke
    zdroji rychlostí `tune_alert_head_speed` (rychleji než běžné `HEAD_TURN_SPEED`), tělo se otáčí
    až po zaražení. Bez kosti hlavy (kapsle) se celá kapsle na zaražení nakloní o 0,1 rad ke zdroji.
29. **Zvuk:** krátké zachrčení / výdech ze `synth.gd`, 3D, slyšitelné do `tune_alert_sound_range`
    (zvuk sám **není** hluk pro jiné zombie, `Events.noise_emitted` se nevysílá).
30. **Žádná ikona** nad hlavou ve hře. F3 vypíše „POZOR“ po dobu zaražení. `RunRecorder` zapíše
    událost `alert` (zombie, zdroj `noise|glimpse|glance`, x, z).

| Hodnota | Výchozí | Rozmezí | Co změna udělá |
|---|---|---|---|
| `tune_alert_freeze` | 0,2 s | 0–0,6 | Delší = čitelnější, víc času na zmrznutí. |
| `tune_alert_head_speed` | 12 rad/s | 4–25 | Rychlejší škubnutí. |
| `tune_alert_sound_range` | 8 m | 0–20 | 0 = bez zvuku. |
| `tune_alert_cooldown` | 2 s | 0–6 | Míň opakovaných zachrčení. |

Testy: zaražení se nehraje v CHASE/ATTACK/omámení; cooldown; signál nevysílá `noise_emitted`;
zaražení + ohlédnutí ≥ `tune_notice_time` (pilíř: signál nezrychlí CHASE).
Bot: událost `alert` předchází `glimpse` i INVESTIGATE z hluku v 100 % (P6d, P6f, P6l).

## 4. Laditelná čísla

Všechno jsou `@export var tune_*` na uzlu `Zombie` (skupina `tunable`, F1). Presety dnes `Zombie.*`
nemají, výchozí hodnoty platí hned. `tune_peripheral_range` 0 periferii vypne (chování před změnou,
pro srovnání A/B).

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_peripheral_half_angle` | 100 | stupně (poloviční úhel) | 60–150 | Slepé místo za zády se zúží, obejít zombii bokem je těžší. Hodnota ≤ `tune_sight_half_angle` periferii vypne. |
| `tune_peripheral_range` | 7 | m | 0–12 | Zahlédne pohyb z větší dálky. Nad ~8 m přebíjí sluch chůze, víc „zmrzni“ i při chůzi. Nejvýš `tune_sight_range`. |
| `tune_peripheral_sneak_range` | 3 | m | 0–5 | Plížení kolem zombie z boku je riskantnější. Pod 2 m (dosah kroku plížení) periferie u plížení nic nepřidá. |
| `tune_peripheral_notice_time` | 1,0 | s | 0,4–2,5 | Hráč má déle na zastavení. Kolem 0,4 s se periferie blíží střednímu kuželu a „zmrzni“ ztrácí smysl. |
| `tune_peripheral_decay` | 1,0 | × (rychlost poklesu) | 0,25–4 | Zombie zahlédnutý pohyb rychleji „zapomene“, přerušovaný pohyb (krok–stát) je bezpečnější. |
| `tune_peripheral_min_speed` | 0,5 | m/s | 0,2–1,5 | Pomalejší pohyb zůstane nepovšimnutý. Nad 1,6 m/s (rychlost plížení) je plížení v periferii neviditelné. |
| `tune_peripheral_look_time` | 0,6 | s | 0,35–2 | Ohlédnutí trvá déle: víc času zmizet za zeď, ale zombie déle stojí a kouká (čitelnější). Nejméně `tune_notice_time`. |

Kontrola vztahů (výchozí): `45 < 100`, `3 ≤ 7 ≤ 14`, `0,5 < 1,6` (plížení je pohyb), `0,6 ≥ 0,35`.
Test hlídá všechny čtyři nad výchozími hodnotami ze scény zombie. Otáčení při ohlédnutí používá
existující `tune_turn_speed`.

## 5. Mimo rozsah

- Periferie v CHASE a ATTACK (pravidlo 15).
- Sdílení zahlédnutí mezi zombiemi, křik a koordinace (0.0.9, `infikovany.md` sekce 5).
- Změna sluchu a hluku kroků (otázka 1 jen pojmenovává překryv).
- Noc a horší výhled (0.0.8). Dosahy vstupují do funkcí parametrem, noc jen předá menší hodnoty.
- Viditelné varování před zahlédnutím (cuknutí hlavy, zvuk). V P1 je varováním až ohlédnutí (otázka 2).
- Nový stav automatu. `ZombieBrain.next_state` a `can_see` se nemění, ohlédnutí je podstav INVESTIGATE.
- Nová grafika a animace (pravidlo „nejdřív zábava“). Nic z „Co NEDĚLÁME“ se nedotýká.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií a schovávat se?“ Tady: přidá nehybnost novou
volbu, aniž by zombie působila vševědoucí?

**Bot (P6, 5 opakování na variantu, sekce 9):**

1. **Nehybnost chrání.** Stání, otáčení na místě, pohyb za zády a pohyb za zdí v pásmu (P6b, c, h, i):
   0 zahlédnutí a 0 CHASE ve všech opakováních. Invariant: žádná událost `glimpse` s pravdivým
   paprskem zdi v žádném běhu.
2. **Pohyb blízko z boku prozradí.** Chůze v 5 m a plížení v 2,5 m v pásmu (P6d, f): zahlédnutí 5/5,
   čas zahlédnutí 0,9–1,3 s, CHASE do 2,2 s od startu. Za hranicí dosahu (P6e, g): 0/5.
3. **„Zmrzni“ je dovednost, ne trik.** Krok 0,6 s / stát 0,4 s (P6j) prozradí do 6 s v 5/5. Krok 0,3 s
   / stát 0,7 s (P6k) neprozradí do 10 s v 5/5.
4. **Regrese.** Střed beze změny (P6a: CHASE do 0,5 s 5/5). S3, S8, S9 a H1–H4 v mezích předchozího
   běhu (úspěšnost útěku se nezhorší o víc než 1/5). P1 `sneak_behind` může klesnout, protože rozhlížení
   otočí pásmo k plížícímu se hráči. Pod 3/5 neodhalení se ladí `tune_peripheral_half_angle` nebo
   `tune_peripheral_sneak_range`.

**Režisér (playtest):**

5. Aspoň jednou se vědomě zastaví, když ho zombie míjí bokem, a zombie projde dál. Je to napětí, nebo
   otrava?
6. Po zahlédnutí z boku řekne „hnul jsem se“, ne „viděla mě zády“. Je ohlédnutí čitelné jako varování
   a je 1 s fér?
7. Pojistka: chycení za 5 minut zůstává 1–6 (kritérium 5 `infikovany.md`).

## 7. Otevřené otázky pro režiséra

**Rozhodnuto 2026-12-16:** 1 ano, 2 ano – signál pozornosti (sekce 3F), 3 ano.

1. **Kde má „zmrzni“ platit?** Chůze je do 8 m slyšet, takže při chůzi rozhoduje sluch a periferie
   prakticky mění jen plížení kolem zombie (2–3 m) a míjení stojícího hráče. Doporučuji nechat to tak
   a hluk kroků neměnit. Pokud chceš „zmrzni“ i při chůzi, je to samostatné rozhodnutí o tišší chůzi
   (mění pilíř hluku a další scénáře).
2. **Varování před zahlédnutím?** Doporučuji v P1 žádné (varováním je až ohlédnutí) a rozhodnout po
   hraní. Alternativa: hlava se při půlce měřiče lehce pootočí. To je čitelnější, ale přísnější, protože
   pootočení může dostat hráče do středního kužele.
3. **Potvrď ohlédnutí místo rovnou CHASE** (sekce 3B, odůvodnění tamtéž). Doporučuji ohlédnutí.

## 8. Testovatelná čistá logika

Nový soubor `game/scripts/zombie/peripheral_logic.gd` (`extends RefCounted`, jen `static func`, preload
`Peripheral` jako `Hunt` a `Wander`) a test `game/tests/test_zombie_peripheral.gd`. `Brain.can_see` se
**nemění**. Testy pilíře 2 nad ním musí projít beze změny.

- `in_band(eye_pos, view_yaw, target_pos, center_half_rad, peri_half_rad) -> bool`
- `peripheral_range(base, sneak_range, sneaking) -> float` (plížení nikdy nezvětší)
- `can_glimpse(eye_pos, view_yaw, target_pos, target_speed, center_half_rad, peri_half_rad, range_m, min_speed, wall_between) -> bool`
- `step_meter(meter, glimpsing, delta, decay) -> float`
- `pick_glimpsed(meters: Array, distances: Array, notice_time) -> int` (−1 = nikdo)
- `active_in(state, dazed, active) -> bool` (false v CHASE, ATTACK, při omámení a u neaktivní zombie)

Testy (výchozí hodnoty: střed 45°, pásmo 100°, 7 m, plížení 3 m, 0,5 m/s, 1,0 s):

1. Pohyb 3,5 m/s, 5 m, 70° → zahlédne. Totéž na 30° → ne (střed řeší `can_see`, pásmo se nepřekrývá).
2. Hranice úhlu: 99° ano, 101° ne. Na 180° ani 120° ne.
3. Dosah: chůze 6,9 m ano, 7,1 m ne. Plížení 2,9 m ano, 3,1 m ne. `peripheral_range` při plížení nevrátí víc než bez něj.
4. Rychlost: 0 (stání, otáčení na místě) ne, 0,4 ne, 0,5 ano, 1,6 (plížení) ano.
5. Zeď: v pásmu, v dosahu, v pohybu, ale `wall_between` → ne.
6. Měřič: 1,0 s pohybu v pásmu dosáhne prahu. 0,9 s ne. Po 0,6 s pohybu a 0,6 s stání je měřič 0.
   Nikdy záporný.
7. Přerušovaný pohyb: cyklus 0,6/0,4 s dosáhne prahu do 6 s. Cyklus 0,3/0,7 s nedosáhne prahu
   za 20 s (`decay` 1).
8. `pick_glimpsed`: nikdo pod prahem → −1. Dva nad prahem → vyšší měřič, při shodě bližší.
9. `active_in`: CHASE a ATTACK false, omámení false, neaktivní false, WANDER/INVESTIGATE/SEARCH true.
10. **Pilíř 2:** pro úhly 46–180° po 1°, vzdálenosti 1,6–7 m a rychlost 0 není zahlédnutí nikdy.
11. Vztahy výchozích hodnot ze scény zombie (sekce 4), hlavně `look_time ≥ notice_time` a
    `min_speed < tune_sneak_speed` hráče.

## 9. Bot scénář P6 `view_cone`

Scénáře jsou data v `game/tests/bot_scenarios.json` jako rodina P6a–P6l. Nepotřebují novou geometrii,
stačí volné místo u aut na aréně.

**Nastavení všech variant:** zombie na [5,0; 8,0], natočená na −Z (yaw 0°), **stojí** (nové
`zombie_state: "hold"`: WANDER bez chůze, pauz, pohledů a GLANCE; reakce na podněty běží normálně
a hold končí odchodem z WANDER). Kromě P6l je **hluchá** (`zombie_deaf: true`), aby se měřil jen zrak.
Hráč začíná na prvním bodě cesty. Limit 6 s (P6k 10 s), 5 opakování, `jitter` 0,3 m. Všechny body leží
dál než 12 m od domova souseda [−9; −9].

| ID | Jméno | Bot dělá | Geometrie (úhel, vzdálenost) | Cíl |
|---|---|---|---|---|
| P6a | `cone_center_stand` | stojí | [4,0; 2,0], ~10°, 6 m | CHASE do 0,5 s, 5/5 |
| P6b | `peri_stand` | stojí | [0,3; 6,3], 70°, 5 m | nic, 5/5 |
| P6c | `peri_spin` | stojí a otáčí se na místě (2 ot./s) | totéž | nic, 5/5 |
| P6d | `peri_walk` | chodí tam a zpět | [0,67; 5,5] ↔ [0,02; 7,56], 60–85°, ~5 m | zahlédnutí 0,9–1,3 s, CHASE do 2,2 s, 5/5 |
| P6e | `peri_walk_far` | chodí tam a zpět | [−2,36; 3,75] ↔ [−3,47; 7,26], 60–85°, 8,5 m | nic, 5/5 |
| P6f | `peri_sneak_near` | plíží se tam a zpět | [2,83; 6,75] ↔ [2,51; 7,78], 60–85°, 2,5 m | jako P6d |
| P6g | `peri_sneak_far` | plíží se tam a zpět | [1,54; 6,0] ↔ [1,02; 7,65], 60–85°, 4 m | nic, 5/5 |
| P6h | `behind_walk` | chodí za zády | [4,0; 12,0] ↔ [6,0; 12,0], ~165°, 4 m | nic, 5/5 |
| P6i | `peri_wall` | chodí za autem | [11,5; 6,5] ↔ [11,5; 8,5], 77–94°, ~6,6 m, auto mezi | nic, 5/5, žádný `glimpse` |
| P6j | `peri_stutter` | chůze jako P6d: 0,6 s jde, 0,4 s stojí, dokola | jako P6d | zahlédnutí do 6 s, 5/5 |
| P6k | `peri_freeze` | jako P6j, ale 0,3 s jde, 0,7 s stojí | jako P6d | nic do 10 s, 5/5 |
| P6l | `peri_walk_hearing` | jako P6d, zombie slyší | jako P6d | informativní: co přišlo první (hluk, nebo `glimpse`), čas do CHASE |

**Měří se** (`analyze_runs --by-scenario`): čas první události `glimpse` od startu, čas vstupu do CHASE,
úhel a vzdálenost při zahlédnutí, počet `glimpse` s paprskem přes zeď (musí být 0). P6l odpovídá
na otázku 1 čísly.

**Co přibude v řidiči bota** (technické, rozhoduje programátor podle stávajících vzorů):
- start `zombie_state: "hold"`, `zombie_yaw` (stupně, 0 = −Z) a `zombie_deaf`. Na zombii to jsou běžné
  proměnné `debug_hold` / `debug_deaf`, ne `tune_*`, mimo F1, nastavuje je jen řidič,
- krok `stand` s `spin` (rad/s, otáčení přes `Player.face_now`),
- opakování kroků pro P6j a P6k (`repeat` nad seznamem kroků, nebo rozepsané kroky).

Řádek P6 v `docs/playtests/scenare.md` doplní programátor při stavbě (rodina P6a–P6l, stav B).

## 10. Rozsah a technické poznámky

**Půl dne:** logika a testy (1,5 h), napojení v `zombie.gd` (1,5 h), F3 (0,5 h), bot P6 a jeden běh
s porovnáním (1 h). Když se nestíhá: vynech text F3 (24) a P6l. Logika, testy pilíře 2, F3 kužel
a P6a–P6i se nevynechávají.

Rozhodnuto týmem (zapsat do `docs/decisions/log.md` při stavbě):
- Výpočet patří do `_sense_players`: stejná smyčka přes hráče. Paprsek zdi se pouští jen pro kandidáta,
  který prošel úhlem, dosahem a rychlostí (stejně jako u středu).
- Rychlost hráče = vodorovná `CharacterBody3D.velocity` (jako předpověď v honičce). Plížení pro dosah
  = `current_mode == SNEAK` (stojící s Ctrl je stejně pod prahem rychlosti).
- Měřiče jsou slovník podle `instance_id` hráče. `_reset_brain()` je vynuluje i s ohlédnutím, takže
  F4 a Shift+F4 fungují beze změny.
- Zahlédnutí jde do automatu přes stávající vstup `heard_noise`, sloučené **před** `Hunt.settle_inputs`.
  `_pending_noise` = zapamatované místo bez `noisy_target`. `last_noise_pos` (prstenec hluku v F3) se
  nemění. `ZombieBrain.next_state` zůstává beze změny.
- Ohlédnutí je podstav INVESTIGATE (příznak a odpočet na zombii, ne nový stav). Během něj
  `_move` nejde po cestě, jen otáčí tělo `_turn_to_yaw` k místu. Hlava jde přes `_update_head` jako
  u reakční doby.
