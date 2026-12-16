# Obrana čímkoliv po ruce (milník 0.0.3d)

> **Schváleno režisérem 2026-12-16** podle doporučení: varianta A (0.0.3d hned po 0.0.3b),
> smrtelnost podle tabulky v sekci 5, souseda před proměnou dorazit nejde, ladicí druhá
> zombie (F5) jako P2, házení věcí jako samostatná specifikace po 0.0.3d. Konflikt níže je tím
> vyřešený; tato specifikace přepisuje „Mimo rozsah“ v `infikovany.md` a `promena_a_utek.md`
> v bodech zbraně, zdraví a smrt zombie.

## KONFLIKT (částečný, psaní nezastavuje, vyžaduje rozhodnutí v sekci 9)

1. **Pilíř 2** („bojovat s víc než jednou je sebevražda, hlavní nástroje jsou skrývání, ticho, útěk a barikády“). Boj sám pilíři neodporuje (s jednou zombií bojovat jde), ale **silná** obrana by ho rozbila: kdo má páčidlo, přestane se schovávat. Proto je obrana v této specifikaci **nouzová**: zabít jde jen po několika přesně načasovaných ranách, boj je hlučný, stojí staminu a předměty se ničí. Pilíř hlídají testy (pravidla 30–32).
2. **Scope / roadmapa.** „Sebrat lze celkem cokoliv, jak pro jídlo, tak pro obranu“ v plném rozsahu patří do **0.0.6 Loot a potřeby** (inventář 8 slotů, jídlo). Teď se dělá jen obrana: předmět v ruce, bez inventáře a bez jídla. Datový model předmětu je ale navržený i pro jídlo (pravidlo 1).
3. **Nový milník 0.0.3d** v roadmapě není. Vejde se do týdne jen jako krátký samostatný milník po 0.0.3b a před 0.0.4. Město se tím posune potřetí. Varianty: **A)** 0.0.3d hned teď (P1 4–5 dní), **B)** obranu spojit s 0.0.6 (loot), město se neposune, ale otázka „je obrana zábavná“ zůstane do té doby neověřená.
4. **Přepis dřívějších specifikací:** `infikovany.md` (sekce 5) a `promena_a_utek.md` (sekce 5) mají v „Mimo rozsah“ zbraně, zdraví a zabití zombie. Tato specifikace zavádí **zdraví a smrt zombie** a **předměty jako zbraně**. Zdraví, nákaza a smrt **hráče** se nemění: chycení zůstává zástupný stav z 0.0.3.

Ostatní: „Co NEDĚLÁME“ v GDD se nedotýká, ADR 0002 ani pravidlo „nejdřív zábava“ neporušuje (předměty jsou kvádry a válce, žádný nový model ani animace).

## 1. Záměr

„Má to být simulace reálného světa, sebrat lze celkem cokoliv, jak už pro jídlo, tak už pro obranu. Ale například židle nedává moc dmg a je pomalá atp.“ a „Určitě je potřeba mít možnost se bránit, vlastně čímkoliv, co je po ruce. Ale samozřejmě každá věc dělá jiný dmg.“ (Tomáš)

## 2. Cíl pro hráče

- Hráč v nouzi sáhne po **tom, co leží nejblíž**: židle, pánev, lať. Bránit se jde vždycky, ale většina věcí zombii jen **zdrží**, nezabije. Úder kupuje čas na útěk do úkrytu.
- Každá věc se **chová jinak a dá se to odhadnout selským rozumem**: židle je těžká, pomalá, odhodí, ale po pár ranách se rozpadne. Nůž je rychlý a tichý, ale tak krátký, že hráč musí k zombii až na dosah jejích rukou. Páčidlo je silné, pomalé a vydrží. Pánev zazvoní přes půl arény a omráčí.
- Zabít jednu zombii jde, ale je to **riskantní tanec**: úder, zapotácení, ústup, další úder. Chyba v načasování = chycení. Dvě zombie najednou = sebevražda.
- Boj je **rozhodnutí s cenou**: hluk přivolá další, stamina chybí na útěk, předmět se ničí. Schovat se je pořád často lepší.
- Pocit: „tohle bych v reálu udělal taky“ a „zachránila mě pánev, ale všichni ji slyšeli“.

## 3. Pravidla

### Předmět (data)

1. Každý předmět je datový záznam `ItemData` (Resource) s **fyzikálními vlastnostmi**: `size` (rozměry kvádru v m), `mass` (kg), `material` (výčet), `sharpness` (0–1, 0 = tupý, 1 = ostří / hrot), `face` (0–1, šíře úderné plochy: 0 = tyč / hrot, 1 = plochá deska) a `sturdiness` (0–1, pevnost konstrukce: 1 = jeden kus kovu, 0,3 = slepovaná židle). `length` = nejdelší rozměr `size`. Pro 0.0.6 má záznam navíc pole, která 0.0.3d nepoužívá: `tags` (např. `food`, `drink`, `tool`, `barricade`), `nutrition`, `hydration`, `slots` (výchozí 1). Jídlo bude stejný záznam, jen s jinými poli.
2. Materiál určuje tři konstanty z pevné tabulky: tvrdost `H`, zvučnost `R` a křehkost `B` (tabulka v sekci 4). Nový předmět = jeden záznam s šesti čísly, **bez ručního ladění bojových statistik**.
3. Bojové statistiky se **vždy počítají** z vlastností předmětu, materiálu a globálních `tune_*` čistou funkcí (vzorce v sekci 4b): poškození, dosah, čas do zásahu, cyklus úderu, cena staminy, zapotácení, odhození, hluk zásahu, výdrž (počet zásahů do rozbití) a hluk upuštění.

### Sebrání a držení

4. Hráč drží v ruce **nejvýš jeden** předmět. Inventář není (0.0.6).
5. `E` (existující akce `interact`) sebere předmět do `tune_pickup_radius` od hráče: přednost má nejbližší předmět ve směru natočení (±90°), jinak nejbližší vůbec. Sebrání trvá `tune_pickup_time` s, během něj hráč nemůže útočit a pohybuje se rychlostí plížení.
6. Když hráč už něco drží, `E` předměty **vymění**: držený položí k nohám, nový vezme.
7. `G` (nová akce `drop`) položí držený předmět k nohám. Upuštění vyšle hluk podle vzorce (těžká a zvučná věc je hlasitější).
8. Předmět v dosahu sebrání má nad sebou popisek se jménem a klávesou („E: vzít pánev“). Popisek u předmětu v ruce není, předmět je vidět v ruce postavy.
9. Držený předmět neovlivňuje rychlost pohybu ani staminu při chůzi (GDD: váha se nepoužívá).

### Úder

10. Levé tlačítko myši (nová akce `attack`) = jeden úder ve směru natočení postavy (k myši, existující schéma à la Path of Exile). Kliknutí v posledních 0,15 s cyklu se zapamatuje a úder proběhne hned po jeho konci.
11. Úder má **čas do zásahu** (nápřah + švih) a **cyklus** (do dalšího úderu). Během cyklu se hráč pohybuje rychlostí × `tune_swing_move_slow`.
12. V okamžiku zásahu se vyhodnotí cíl: nejbližší aktivní zombie v kuželu ±`tune_hit_arc`/2 od natočení, do dosahu předmětu, bez zdi mezi (paprsek ve vrstvě zdí). Zasáhne nejvýš jednu zombii. Bez cíle je to máchnutí naprázdno: stojí staminu, nevydá hluk, neopotřebí předmět.
13. Když zásah a chycení nastanou ve stejném snímku, vyhodnotí se nejdřív zásah (zapotácená zombie nechytá).
13a. *(Kolo oprav po QA, BUG-17.)* Zombie v dosahu chycení nechytí hned: `tune_grab_windup` s se napřahuje (výpad, předklon v greyboxu, F3 „VÝPAD“ s odpočtem) a dál běží za hráčem. Chytí na konci výpadu, jen když je hráč pořád do `tune_attack_distance` + `tune_grab_lunge_reach`. Zásah, který ji během výpadu zapotácí, výpad zruší.
14. Každý úder stojí staminu podle vzorce a nastaví prodlevu obnovy jako sprint. Když stamina nestačí, úder proběhne jako **unavený**: poškození × `tune_tired_damage`, cyklus × `tune_tired_slowdown`, stamina klesne na 0 a zamkne se jako po sprintu.
15. Hráč s prázdnýma rukama místo úderu **odstrčí**: pevné hodnoty `tune_shove_*`, žádné poškození, jen zapotácení a odhození.
16. Chycený hráč nemůže útočit ani sbírat (chycení z 0.0.3 beze změny).

### Zombie po zásahu

17. Zombie má `tune_health` (výchozí 100). Zásah ubere poškození předmětu. Zdraví se neobnovuje, F4 a aktivace ho vrátí na plné.
18. *(Kolo oprav po QA, BUG-16: plížícího se hráče cítí blízký smysl jen do `tune_close_sense_sneak`; zombie je nic netušící až do konce reakční doby. Kolo 2: krok plížení (2 m) zombii na dálku neotočí, otočení za zvukem spouští jen hluk ≥ `tune_glance_min_radius`; hráč, který stojí a drží plížení, se pro blízký smysl počítá jako plížící. Uvnitř 2 m zombie krok plížení normálně slyší, to je zamýšlené riziko.)* Zásah zombie, která o hráči neví (stav `WANDER`, `INVESTIGATE` nebo `SEARCH`), má poškození × `tune_unaware_damage`. Zombie, která vstává po proměně, omámená po chycení nebo zapotácená, se počítá jako **vědomá** (bez bonusu).
19. Zásah zombii **zapotácí** na dobu podle vzorce: stojí, nehýbe se, nechytá a neotáčí se, ale dál vidí a slyší. Zároveň ji **odhodí** od hráče o vzdálenost podle vzorce (plynule za 0,15 s, zastaví se o zeď).
20. Zásah během zapotácení ubírá zdraví, ale zapotácení neprodlouží. Po konci zapotácení je zombie `tune_stagger_immunity` s odolná proti dalšímu zapotácení (zásah ubírá zdraví, ale nezastaví ji). Nejde ji tak „zamknout“ rychlými ranami.
21. Zasažená zombie po zapotácení přejde do `CHASE` za hráčem bez reakční doby (`tune_notice_time`); sprint `burst` podle pravidla 8 z 0.0.3 (jen když je připravený).
22. Zombie se zdravím 0 **umře**: model / kapsle si lehne na zem (otočení uzlu `Visual`, bez nové animace), zbarví se do šeda, vypne se kolize, smysly a skupina `zombie`. Tělo zůstane ležet do resetu.
23. Soused (před proměnou) a kousač nejdou zasáhnout (pravidla 0.0.3c beze změny).

### Hluk a opotřebení

24. Každý zásah vyšle `Events.noise_emitted` z místa zásahu s poloměrem podle vzorce (tvrdý, zvučný, tupý a těžký úder je nejhlasitější). Upuštění předmětu taky (pravidlo 7). Sebrání a máchnutí naprázdno jsou tiché.
25. Každý zásah ubere předmětu jeden bod výdrže. Při výdrži ≤ 25 % (nejméně 1) předmět zčervená (varování „praská“). Při 0 se předmět **rozbije**: zmizí z ruky, vyšle hluk `tune_break_noise` a hráč má prázdné ruce.

### Aréna a pokus (navazuje na 0.0.3c)

26. Na aréně leží na zemi 8 předmětů ze sekce 5 na pevných místech. Jsou to greybox kvádry a válce v rozměrech `size`, barva podle materiálu. Žádný nový model.
27. Reset pokusu (F4) vrátí všechny předměty na výchozí místa s plnou výdrží, hráči vyprázdní ruce, zombii vrátí plné zdraví a zruší zapotácení.
28. Pokus z 0.0.3c dostane nový výsledek `KILLED` (zombie zemřela). Platí výsledek, který nastal první (`CAUGHT`, `ESCAPED`, `KILLED`, `UNNOTICED`).
29. Za každý pokus se navíc zapíše: zda hráč **bojoval** (aspoň jeden úder na vědomou zombii), počet úderů a zásahů, použité předměty, rozbité předměty, největší hluk zásahu a zda pokus skončil `ESCAPED` po aspoň jednom zásahu („úder a útěk“).

### Pilíř 2 jako tvrdá pravidla (hlídají testy)

30. Žádný předmět z arény nezabije zombii s plným zdravím méně než **3 zásahy**.
31. Žádný předmět z arény nezabije zombii jednou ranou ani zezadu (poškození × `tune_unaware_damage` < `tune_health`).
32. Čistý čas zabití nejlepším předmětem ((zásahy − 1) × cyklus + čas do zásahu) je aspoň **2 s**. Druhá zombie tak má vždy čas hráče chytit.

### Debug a komunikace

33. F3 ukazuje: nad zombií pruh zdraví a odpočet zapotácení / odolnosti, u hráče jméno drženého předmětu a jeho vypočtené statistiky (poškození, dosah, cyklus, stamina, hluk, zbývající výdrž), kužel a dosah úderu při každém úderu, prstenec hluku zásahu a k souhrnu pokusů počty z pravidla 29.
34. Komunikace přes `Events` a skupiny (`player`, `zombie`, nová `item`), žádné `get_node("../...")`. Kód je co-op friendly: každý hráč drží svůj předmět.

## 4. Laditelná čísla

Všechny `@export var tune_*`. Konstanty vzorců jsou na novém uzlu `Melee` pod hráčem, zdraví a odolnost na `Zombie` (skupina `tunable`, panel F1, preset `game/presets/`).

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_swing_energy` | 120 | J | 60–250 | Hráč je silnější: těžké věci švihají rychleji a dávají víc poškození. |
| `tune_max_angular_speed` | 20 | rad/s | 12–30 | Lehké věci (nůž, láhev) jsou ještě rychlejší. |
| `tune_arm_length` | 0,6 | m | 0,4–0,8 | Dlouhé a těžké věci mají větší setrvačnost, švihají pomaleji. |
| `tune_arm_inertia` | 0,35 | kg·m² | 0,1–0,8 | Rozdíl mezi lehkými a těžkými věcmi se zmenší. |
| `tune_swing_arc` | 1,6 | rad | 1,0–2,5 | Delší švih, delší čas do zásahu i cyklus. |
| `tune_windup` | 0,2 | s | 0,05–0,5 | Delší nápřah u všeho, úder se musí začít dřív. |
| `tune_recovery_per_inertia` | 0,2 | s/(kg·m²) | 0–0,5 | Těžké věci se po úderu déle srovnávají, židle je ještě pomalejší. |
| `tune_damage_scale` | 0,3 | × | 0,1–0,6 | Všechno zraňuje víc, zombie padne na méně ran (pozor na pravidla 30–32). |
| `tune_sharp_bonus` | 2,0 | × | 0–4 | Ostré věci (nůž) zraňují víc proti tupým. |
| `tune_face_spread` | 0,6 | × | 0–0,9 | Ploché věci (pánev, židle) zraňují méně, víc omračují. |
| `tune_reach_base` | 0,7 | m | 0,5–1,0 | Všechny věci (i odstrčení) dosáhnou dál. |
| `tune_hit_arc` | 90 | stupně | 45–150 | Úder snáz trefí, míření myší je méně důležité. |
| `tune_swing_move_slow` | 0,5 | × | 0,2–1 | Při úderu jde chodit rychleji (snazší úder za ústupu). |
| `tune_stamina_base` | 3 | bod | 0–10 | Každý úder stojí víc, i ty lehké. |
| `tune_stamina_per_inertia` | 6 | bod/(kg·m²) | 2–15 | Těžké věci vyčerpají rychleji (židle, páčidlo). |
| `tune_tired_damage` | 0,5 | × | 0,2–1 | Unavený úder zraňuje víc, vyčerpání méně trestá. |
| `tune_tired_slowdown` | 1,5 | × | 1–2,5 | Unavený úder je pomalejší. |
| `tune_unaware_damage` | 2,0 | × | 1–4 | Útok na nic netušící zombii je silnější (odměna za plížení). |
| `tune_stagger_per_impulse` | 0,03 | s/(kg·m/s) | 0,01–0,08 | Těžké údery zapotácí na déle. |
| `tune_stun_per_joule` | 0,02 | s/J | 0–0,05 | Tvrdé ploché údery (pánev) omráčí na déle. |
| `tune_stagger_max` | 2,5 | s | 1–4 | Nejdelší možné omráčení je delší. |
| `tune_knockback_per_impulse` | 0,03 | m/(kg·m/s) | 0–0,08 | Údery odhazují dál, víc místa na ústup. |
| `tune_hit_noise_base` | 3 | m | 0–8 | I tichý zásah je slyšet dál. |
| `tune_hit_noise_per_joule` | 0,15 | m/J | 0,05–0,3 | Tvrdé zvučné údery (pánev, páčidlo) jsou slyšet dál. |
| `tune_break_noise` | 10 | m | 0–20 | Rozbití předmětu přivolá z větší dálky. |
| `tune_drop_noise_per_kg` | 1,5 | m/kg | 0–4 | Upuštění těžkých zvučných věcí je hlasitější. |
| `tune_durability_energy` | 4000 | J | 1000–10000 | Všechny věci vydrží víc zásahů. |
| `tune_shove_reach` | 1,1 | m | 0,9–1,5 | Odstrčení dosáhne dřív, než zombie chytí. |
| `tune_shove_stagger` | 0,6 | s | 0,2–1,5 | Odstrčená zombie stojí déle. |
| `tune_shove_knockback` | 1,2 | m | 0,3–2 | Odstrčení odhodí dál. |
| `tune_shove_stamina` | 10 | bod | 0–25 | Odstrčení stojí víc staminy. |
| `tune_shove_cycle` | 0,8 | s | 0,4–1,5 | Odstrčit jde méně často. |
| `tune_pickup_radius` | 1,5 | m | 0,8–3 | Předměty jde sebrat z větší dálky. |
| `tune_pickup_time` | 0,4 | s | 0–1,5 | Sebrání v nouzi trvá déle (riskantnější). |
| `tune_health` (Zombie) | 100 | HP | 40–250 | Zombie snese víc ran. |
| `tune_stagger_immunity` (Zombie) | 0,8 | s | 0–2 | Po zapotácení je zombie déle „neudržitelná“, boj je těžší. |
| `tune_grab_windup` (Zombie, BUG-17) | 0,4 | s | 0–1 | Delší okno na úder proti běžící zombii, chycení je snazší přežít. 0 = chycení hned jako v 0.0.3. |
| `tune_grab_lunge_reach` (Zombie, BUG-17) | 0,3 | m | 0–1 | Výpad chytí i hráče, který na jeho konci kousek ucukl. |
| `tune_close_sense_sneak` (Zombie, BUG-16) | 0,8 | m | 0–2 | Plížícího se hráče zombie zblízka ucítí dřív, útok zezadu je těžší. |
| `tune_glance_min_radius` (Zombie, BUG-16 kolo 2) | 3,0 | m | 0–10 | Zombie se za zvukem otočí i při slabším hluku; pod 2 m ji otočí i krok plížení, útok zezadu je těžší. 0 = jako v 0.0.3b. |

Čas do zásahu u odstrčení = `tune_windup` + 0,05 s, hluk odstrčení = `tune_hit_noise_base`.

### 4a. Materiály (konstanty v kódu, ne `tune_*`)

| Materiál | Tvrdost H | Zvučnost R | Křehkost B |
|---|---|---|---|
| `WOOD` (dřevo) | 0,45 | 0,5 | 0,3 |
| `STEEL` (ocel) | 1,0 | 0,7 | 0,0 |
| `CAST_IRON` (litina) | 0,9 | 1,0 | 0,1 |
| `GLASS` (sklo) | 0,6 | 0,8 | 0,95 |
| `PLASTIC` (plast) | 0,15 | 0,15 | 0,2 |

### 4b. Vzorce (zjednodušená fyzika švihu)

Značení: m hmotnost, L délka, s ostrost, f plocha, k pevnost, H R B z materiálu, a = `tune_arm_length`.

- Setrvačnost věci `I = m × (a + L/2)²`, celková `I_tot = I + tune_arm_inertia`.
- Úhlová rychlost `ω = min(tune_max_angular_speed, √(2 × tune_swing_energy / I_tot))`, energie věci `KE = ½ × I × ω²`, hybnost `p = m × ω × (a + L/2)`.
- **Poškození** = `tune_damage_scale × KE × H × (1 + tune_sharp_bonus × s) × (1 − tune_face_spread × f)`.
- **Dosah** = `tune_reach_base + L`.
- **Čas do zásahu** = `tune_windup + tune_swing_arc / ω`; **cyklus** = `tune_windup + 2 × tune_swing_arc / ω + tune_recovery_per_inertia × I`.
- **Stamina** = `tune_stamina_base + tune_stamina_per_inertia × I_tot`.
- **Zapotácení** = `min(tune_stagger_max, tune_stagger_per_impulse × p + tune_stun_per_joule × KE × H × f)`.
- **Odhození** = `tune_knockback_per_impulse × p × (1 − s)` (ostré věci pronikají, netlačí).
- **Hluk zásahu** = `tune_hit_noise_base + tune_hit_noise_per_joule × KE × H × R × (1 − s)`.
- **Výdrž** (zásahy) = `max(1, floor(tune_durability_energy × k² × (1 − B) / KE))`.
- **Hluk upuštění** = `1 + tune_drop_noise_per_kg × m × R`.

## 5. Předměty na aréně

Rozmístění drží „nejlepší věci daleko“: u startu hráče [8, 12] je jen haraburdí, nůž a pánev v místnosti (úkryt), páčidlo a kladivo za příčkou u souseda. Místa jsou ≥ 0,6 m od zdí, do plánu `docs/levels/zombie_arena.json` je zapíše `/level`.

**Vlastnosti (data):**

| Předmět | Místo [X, Z] | Rozměry `size` (m) | m (kg) | Materiál | s | f | k |
|---|---|---|---|---|---|---|---|
| Dřevěná židle | [5, 12] | 0,45 × 0,9 × 0,45 | 5,0 | WOOD | 0 | 0,7 | 0,35 |
| Plastový kýbl | [12, 11] | 0,3 × 0,35 × 0,3 | 0,5 | PLASTIC | 0 | 0,8 | 0,4 |
| Pivní láhev | [6, 6] | 0,07 × 0,25 × 0,07 | 0,4 | GLASS | 0,1 | 0,2 | 0,6 |
| Dřevěná lať | [12, 3] | 0,05 × 0,03 × 1,2 | 1,2 | WOOD | 0,05 | 0,3 | 0,5 |
| Litinová pánev | [-11, 7] | 0,28 × 0,05 × 0,45 | 1,8 | CAST_IRON | 0 | 1,0 | 0,95 |
| Kuchyňský nůž | [-7, 4] | 0,03 × 0,02 × 0,3 | 0,2 | STEEL | 0,9 | 0 | 0,6 |
| Páčidlo | [12, -7] | 0,03 × 0,03 × 0,75 | 2,5 | STEEL | 0,3 | 0,1 | 1,0 |
| Kladivo | [-2, -11,5] | 0,1 × 0,03 × 0,33 | 0,6 | STEEL | 0,15 | 0,2 | 0,9 |

**Vypočtené statistiky** (výchozí `tune_*`, zaokrouhleno; zásahy k zabití = při `tune_health` 100, zombie o hráči ví):

| Předmět | Poškoz. | Zásahů k zabití | Dosah (m) | Do zásahu (s) | Cyklus (s) | Stamina | Zapotácení (s) | Odhození (m) | Hluk zásahu (m) | Výdrž (zásahů) |
|---|---|---|---|---|---|---|---|---|---|---|
| Židle | 8,8 | 12 (rozbije se po 3) | 1,60 | 0,45 | **1,80** | **38** | 1,7 | **1,0** | 6,8 | **3** |
| Kýbl | **1,3** | 78 | 1,05 | 0,28 | 0,43 | 6,9 | 0,4 | 0,2 | 3,2 | 9 |
| Láhev | 8,0 | 13 (rozbije se po 1) | 0,95 | 0,28 | 0,40 | 6,4 | 0,3 | 0,2 | 5,7 | **1** |
| Lať | 12,2 | 9 (rozbije se po 7) | **1,90** | 0,35 | 0,84 | 15,5 | 0,7 | 0,4 | 6,2 | 7 |
| Pánev | 10,1 | 10 | 1,15 | 0,33 | 0,70 | 12,5 | **2,2** | 0,6 | **15,6** | 34 |
| Nůž | 18,9 | 6 | 1,00 | 0,28 | **0,38** | 5,8 | 0,1 | 0,0 | **3,2** | 63 |
| Páčidlo | **47,2** | **3** | 1,45 | 0,37 | 1,02 | 19,4 | 0,9 | 0,5 | 10,7 | 38 |
| Kladivo | 20,6 | 5 | 1,03 | 0,29 | 0,44 | 7,2 | 0,5 | 0,2 | 8,4 | 53 |
| Holé ruce (odstrčení) | 0 | – | 1,10 | 0,25 | 0,80 | 10 | 0,6 | 1,2 | 3,0 | – |

Čtení: zabít jdou prakticky jen páčidlo (3 rány), kladivo (5) a nůž (6). Ostatní věci zombii **zdrží**: židle a pánev ji zastaví na ~2 s (židle odhodí, pánev slyší půl arény), lať drží zombii nejdál od těla. Nůž má dosah 1,0 m = dosah chycení (`tune_attack_distance`); bez výpadu by proti běžící zombii skoro nefungoval (okno 1 snímek). S výpadem 0,4 s (pravidlo 13a, BUG-17) má každý předmět i odstrčení okno na kliknutí asi 0,3–0,45 s, s burstem i bez něj (měřeno: odstrčení 450 ms, nůž, kladivo a kýbl 433, láhev a pánev 417, lať 400, páčidlo 367, židle 283). Nůž zůstává hlavně zbraň na plížení: plížícího se hráče cítí zombie zblízka jen do 0,8 m (BUG-16), takže nůž (1,0 m, 0,28 s do zásahu) zezadu dá × 2 = 37,8. Ve skutečné hře (kroky plížení, rozhlížení a otočení za zvukem zapnuté) dá plížení zezadu × 2 ve většině pokusů, ne vždy: nůž 98/104, kladivo 95/107, pánev 93/110, páčidlo 79/115, láhev 94/102. Nejčastěji o bonus připraví příchod pod 0,8 m nebo u pomalého páčidla krok uslyšený do 2 m. Poškození za sekundu je u nože, kladiva a páčidla podobné (~46–50), liší se dosahem, hlukem a zapotácením. Páčidlo zezadu: 94 HP, tedy ani zezadu ne jednou ranou (pravidlo 31).

**Očekávaná pořadí (testy):**
- Židle: nejpomalejší cyklus a nejdražší stamina ze všech, poškození < 10, největší odhození, rozbije se do 4 zásahů.
- Nůž: nejrychlejší cyklus ze všech, hluk zásahu ≤ 4 m a tišší než všechny kovové věci, dosah ≤ 1,0 m a kratší než páčidlo, lať i židle.
- Páčidlo: největší poškození, cyklus pomalejší než nůž, kladivo i pánev, výdrž ≥ 30.
- Pánev: nejhlasitější zásah a nejdelší zapotácení ze všech.
- Lať: největší dosah. Láhev: výdrž 1. Kýbl: nejmenší poškození.
- Pravidla 30–32 platí pro všech 8 předmětů s výchozími `tune_*`.

## 6. Mimo rozsah

- **Inventář, jídlo, pití, hlad a žízeň, „sebrat cokoliv“ z kontejnerů:** 0.0.6. Datový model je připravený (pravidlo 1), nic z toho se teď neimplementuje.
- **Zdraví, zranění, nákaza a smrt hráče, rvačka při chycení, vyprostění z chycení úderem:** budoucí milník (`infikovany.md`, sekce 5). Chycení zůstává znehybnění na 2 s a prohraný pokus.
- **Házení předmětů** (zbraň nebo odlákání hlukem), dvě věci v rukou, střelné zbraně, výroba a opravy předmětů, zásahy do hlavy a končetin.
- **Hmotnost drženého předmětu jako zpomalení** pohybu (GDD a log: váha se nepoužívá).
- **Víc zombií** na aréně (0.0.9). Výjimka je jen ladicí druhá zombie v P2, pokud ji režisér chce (otázka 4).
- **Nové modely, animace hráče a zombie, zvuky, částice, finální grafika** (pravidlo „nejdřív zábava“). Švih = otočení kvádru předmětu, zapotácení = náklon uzlu `Visual`, smrt = položení `Visual` na zem.
- Útok na souseda, kousače, dveře, barikády (0.0.7), ovládání gamepadem (odloženo).
- Nic z „Co NEDĚLÁME“ v GDD (vozidla, multiplayer, obří svět, generativní AI) se nedotýká.

## 7. Jak poznáme, že je to zábavné

Playtest: 5 pokusů scénáře proměny s předměty na aréně (F4 mezi pokusy), Tomáš a ideálně 1–2 další lidé. Otázka pilotu: „Je zábavné utíkat před rychlou zombií, schovávat se...?“ Zde: **zůstává útěk a úkryt hlavním nástrojem, i když se jde bránit?**

1. **Obrana je volba, ne výchozí odpověď.** Z 5 pokusů hráč aspoň v 1 bojuje a aspoň ve 2 se boji vyhne (uteče nebo se schová), i když drží předmět (měření z pravidla 29).
2. **Úder a útěk.** Aspoň 1 pokus skončí `ESCAPED` po aspoň jednom zásahu: hráč úderem koupil čas a zmizel v úkrytu.
3. **Boj je riskantní, ne nemožný.** Z pokusů, kde hráč bojoval, skončí `KILLED` aspoň 1 a zároveň aspoň 1 `CAUGHT`. Zabití bez chycení ve všech soubojích = obrana je moc silná (ladit `tune_health`, `tune_stagger_immunity`).
4. **Věci se liší a dává to smysl.** Hráč použije aspoň 3 různé předměty a bez nápovědy řekne aspoň jeden důvod volby podle vlastností („pánev je moc hlasitá“, „židle je pomalá, ale odhodí“, „s nožem musím moc blízko“).

Pojistka pilíře: počet chycení za 5 minut zůstává 1–6 (kritérium 5 z `infikovany.md`).

## 8. Rozsah a priority (max 1 týden)

**P1 (4–5 dní):**
- `ItemData` + tabulka materiálů + čistá funkce statistik a testy pořadí a pravidel 30–32 (1 den).
- Sebrání, výměna, upuštění, držení v ruce, popisek v dosahu (1 den).
- Úder, odstrčení, stamina a unavený úder, zásah, zapotácení, odolnost, odhození, hluk, opotřebení a rozbití (1,5 dne).
- Zdraví a smrt zombie, 8 předmětů na aréně, reset F4, výsledek `KILLED`, měření, F3 (1 den), řádek v `CHANGELOG.md`.

**P2 (jen když zbyde čas):**
- Ladicí druhá zombie (klávesa F5, jen debug build) na pevném místě, pro ověření „dvě = sebevražda“ (podle otázky 4).
- Strojový řádek s výsledkem pokusu do F2 poznámek.

**Co vynechat, když se nestíhá:** nejdřív P2, pak hluk upuštění (upuštění je tiché), pak výměnu `E` (nejdřív `G`, pak `E`), pak varovné zčervenání předmětu. Výpočet statistik z fyziky, zapotácení s odolností a pravidla 30–32 se nevynechávají, bez nich funkce nemá smysl.

## 9. Otevřené otázky pro režiséra

Jen záměr, pocit a priority. Technické volby jsou v sekci 10.

1. **Priorita:** varianta A (milník 0.0.3d hned po 0.0.3b, město 0.0.4 se posune o týden) nebo B (obrana až s lootem v 0.0.6, město hned)? **Doporučuji A**: otázka „nezabije obrana strach ze zombie?“ je riziko pilíře 2 a je levnější ji ověřit na aréně než ve městě.
2. **Smrtelnost:** páčidlo zabije na 3 rány, kladivo na 5, nůž na 6, ostatní věci zombii jen zdrží (židle se rozpadne po 3 ranách). Sedí to tvé představě, nebo má být zabití vzácnější / snazší? **Doporučuji začít takto** a ladit jedním číslem (`tune_health`).
3. **Kousnutý soused:** během ~15 s proměny ho nejde udeřit. Chceš, aby šlo souseda „dorazit“ před proměnou? **Doporučuji ne** (ruší napětí scénáře 0.0.3c a otevírá téma, které pilot neřeší).
4. **Druhá zombie na zkoušku (F5, P2):** chceš si sám ověřit, že boj se dvěma je sebevražda, nebo stačí, že to hlídají čísla (pravidla 30–32)? **Doporučuji ano, jako P2.**
5. **Házení věcí** (hodit láhev za roh a odlákat zombii) je silný nástroj pro ticho a úkryt, ale je to další funkce. Chceš ji jako samostatnou specifikaci po 0.0.3d, nebo až s lootem v 0.0.6? **Doporučuji po 0.0.3d**, pokud playtest řekne, že obrana je zábavná.

## 10. Technické poznámky (rozhodnuto týmem, po schválení zapsat do `docs/decisions/log.md`)

- Ovládání: útok = levé tlačítko myši (akce `attack`), sebrání a výměna = `E` (existující `interact`), upuštění = `G` (akce `drop`). `InputActions.ACTIONS` dnes zná jen klávesy; rozšíří se tak, aby položka mohla být i `MouseButton` (stejný mechanismus `register()`). F5 (P2) = `debug_spawn_zombie`.
- Soubory: `game/scripts/items/item_data.gd` (`class_name ItemData`, Resource), záznamy `game/data/items/*.tres`, čistá logika `game/scripts/items/weapon_stats.gd` (`static func compute(item, material, params) -> Dictionary`, `hits_to_kill`, `kill_time`, `material_constants`) a `game/scripts/player/melee_logic.gd` (výběr cíle v kuželu, unavený úder, zapotácení s odolností, opotřebení). Testy `game/tests/test_items.gd` a `game/tests/test_melee.gd`.
- Scény: `game/scenes/items/pickup_item.tscn` (RigidBody není potřeba, stačí `Area3D` + greybox mesh ze `size`, skupina `item`), uzel `Melee` pod hráčem (skupina `tunable`, všechny `tune_*` vzorců), `Stamina.spend(state, cost)` jako nová `static func` (nastaví prodlevu obnovy a zámek).
- Zombie: `tune_health`, `tune_stagger_immunity`, metody `take_hit(damage, stagger, knockback_dir, knockback, attacker)` a `is_unaware()`; `_reset_brain()` vrací zdraví, zapotácení a odolnost. Zapotácení je vnitřní časovač, ne nový stav `next_state` (automat 0.0.3 se nemění, jen `ATTACK` se během zapotácení nespustí).
- Nové signály v `Events`: `zombie_hit(zombie, attacker, damage, stagger)`, `zombie_killed(zombie, attacker)`, `item_picked(player, item)`, `item_dropped(player, item)`, `item_broken(item)`. Výsledek `KILLED` přibude do `NeighbourBrain.evaluate_attempt` (první výsledek vyhrává) a do `summarize`.
- Pořadí v jednom snímku: nejdřív zásahy hráčů, potom rozhodování zombie (pravidlo 13).
