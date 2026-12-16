# Obrana čímkoliv po ruce (milník 0.0.3d)

> **Schváleno režisérem 2026-12-16** podle doporučení: varianta A (0.0.3d hned po 0.0.3b),
> smrtelnost podle tabulky v sekci 5, souseda před proměnou dorazit nejde, ladicí druhá
> zombie (F5) jako P2, házení věcí jako samostatná specifikace po 0.0.3d. Konflikt níže je tím
> vyřešený; tato specifikace přepisuje „Mimo rozsah“ v `infikovany.md` a `promena_a_utek.md`
> v bodech zbraně, zdraví a smrt zombie.
>
> **Kolo 2 „pocit boje a výška rány“ schváleno režisérem 2026-12-16** (log: kolo „pocit boje“,
> vize kosení, výška rány). Podklad: playtest v0.0.2 (16 úderů, 2 zásahy). Sekce 11 přepisuje
> pravidla 10–12, 19 a 30–32, doplňuje 13a, 15, 18, 20, 21, 29 a 33 a ruší dva body „Mimo rozsah“ (sekce 6).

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

10. Levé tlačítko myši (nová akce `attack`) = jeden úder ve směru natočení postavy (k myši, existující schéma à la Path of Exile). Kliknutí v posledních 0,15 s cyklu se zapamatuje a úder proběhne hned po jeho konci. *(Kolo 2: přepsáno pravidly 35, 40 a 47. Směr se bere od kurzoru při puštění a úder s předmětem začíná puštěním.)*
11. Úder má **čas do zásahu** (nápřah + švih) a **cyklus** (do dalšího úderu). Během cyklu se hráč pohybuje rychlostí × `tune_swing_move_slow`. *(Kolo 2: hodnota přepsána pravidlem 39, pohyb při míření řeší pravidlo 46.)*
12. V okamžiku zásahu se vyhodnotí cíl: nejbližší aktivní zombie v kuželu ±`tune_hit_arc`/2 od natočení, do dosahu předmětu, bez zdi mezi (paprsek ve vrstvě zdí). Zasáhne nejvýš jednu zombii. Bez cíle je to máchnutí naprázdno: stojí staminu, nevydá hluk, neopotřebí předmět. *(Kolo 2: přepsáno pravidlem 37.)*
13. Když zásah a chycení nastanou ve stejném snímku, vyhodnotí se nejdřív zásah (zapotácená zombie nechytá).
13a. *(Kolo oprav po QA, BUG-17.)* Zombie v dosahu chycení nechytí hned: `tune_grab_windup` s se napřahuje (výpad, předklon v greyboxu, F3 „VÝPAD“ s odpočtem) a dál běží za hráčem. Chytí na konci výpadu, jen když je hráč pořád do `tune_attack_distance` + `tune_grab_lunge_reach`. Zásah, který ji během výpadu zapotácí, výpad zruší. *(Kolo 2: doplněno pravidlem 48.)*
14. Každý úder stojí staminu podle vzorce a nastaví prodlevu obnovy jako sprint. Když stamina nestačí, úder proběhne jako **unavený**: poškození × `tune_tired_damage`, cyklus × `tune_tired_slowdown`, stamina klesne na 0 a zamkne se jako po sprintu.
15. Hráč s prázdnýma rukama místo úderu **odstrčí**: pevné hodnoty `tune_shove_*`, žádné poškození, jen zapotácení a odhození. *(Kolo 2: doplněno pravidlem 49.)*
16. Chycený hráč nemůže útočit ani sbírat (chycení z 0.0.3 beze změny).

### Zombie po zásahu

17. Zombie má `tune_health` (výchozí 100). Zásah ubere poškození předmětu. Zdraví se neobnovuje, F4 a aktivace ho vrátí na plné.
18. *(Kolo oprav po QA, BUG-16: plížícího se hráče cítí blízký smysl jen do `tune_close_sense_sneak`; zombie je nic netušící až do konce reakční doby. Kolo 2: krok plížení (2 m) zombii na dálku neotočí, otočení za zvukem spouští jen hluk ≥ `tune_glance_min_radius`; hráč, který stojí a drží plížení, se pro blízký smysl počítá jako plížící. Uvnitř 2 m zombie krok plížení normálně slyší, to je zamýšlené riziko.)* Zásah zombie, která o hráči neví (stav `WANDER`, `INVESTIGATE` nebo `SEARCH`), má poškození × `tune_unaware_damage`. Zombie, která vstává po proměně, omámená po chycení nebo zapotácená, se počítá jako **vědomá** (bez bonusu). *(Kolo boje 2: doplněno pravidlem 57 o strop jedné rány. Ležící a vstávající zombie je vědomá.)*
19. Zásah zombii **zapotácí** na dobu podle vzorce: stojí, nehýbe se, nechytá a neotáčí se, ale dál vidí a slyší. Zároveň ji **odhodí** od hráče o vzdálenost podle vzorce (plynule za 0,15 s, zastaví se o zeď). *(Kolo 2: přepsáno pravidly 50–52. Takhle se chová zásah do trupu, hlava a nohy se liší.)*
20. Zásah během zapotácení ubírá zdraví, ale zapotácení neprodlouží. Po konci zapotácení je zombie `tune_stagger_immunity` s odolná proti dalšímu zapotácení (zásah ubírá zdraví, ale nezastaví ji). Nejde ji tak „zamknout“ rychlými ranami. *(Kolo 2: doplněno pravidlem 55.)*
21. Zasažená zombie po zapotácení přejde do `CHASE` za hráčem bez reakční doby (`tune_notice_time`); sprint `burst` podle pravidla 8 z 0.0.3 (jen když je připravený). *(Kolo 2: totéž po vstání, pravidlo 60.)*
22. Zombie se zdravím 0 **umře**: model / kapsle si lehne na zem (otočení uzlu `Visual`, bez nové animace), zbarví se do šeda, vypne se kolize, smysly a skupina `zombie`. Tělo zůstane ležet do resetu.
23. Soused (před proměnou) a kousač nejdou zasáhnout (pravidla 0.0.3c beze změny).

### Hluk a opotřebení

24. Každý zásah vyšle `Events.noise_emitted` z místa zásahu s poloměrem podle vzorce (tvrdý, zvučný, tupý a těžký úder je nejhlasitější). Upuštění předmětu taky (pravidlo 7). Sebrání a máchnutí naprázdno jsou tiché.
25. Každý zásah ubere předmětu jeden bod výdrže. Při výdrži ≤ 25 % (nejméně 1) předmět zčervená (varování „praská“). Při 0 se předmět **rozbije**: zmizí z ruky, vyšle hluk `tune_break_noise` a hráč má prázdné ruce.

### Aréna a pokus (navazuje na 0.0.3c)

26. Na aréně leží na zemi 8 předmětů ze sekce 5 na pevných místech. Jsou to greybox kvádry a válce v rozměrech `size`, barva podle materiálu. Žádný nový model.
27. Reset pokusu (F4) vrátí všechny předměty na výchozí místa s plnou výdrží, hráči vyprázdní ruce, zombii vrátí plné zdraví a zruší zapotácení.
28. Pokus z 0.0.3c dostane nový výsledek `KILLED` (zombie zemřela). Platí výsledek, který nastal první (`CAUGHT`, `ESCAPED`, `KILLED`, `UNNOTICED`).
29. Za každý pokus se navíc zapíše: zda hráč **bojoval** (aspoň jeden úder na vědomou zombii), počet úderů a zásahů, použité předměty, rozbité předměty, největší hluk zásahu a zda pokus skončil `ESCAPED` po aspoň jednom zásahu („úder a útěk“). *(Kolo 2: doplněno pravidlem 73.)*

### Pilíř 2 jako tvrdá pravidla (hlídají testy)

30. Žádný předmět z arény nezabije zombii s plným zdravím méně než **3 zásahy**. *(Kolo 2: přepsáno pravidlem 68.)*
31. Žádný předmět z arény nezabije zombii jednou ranou ani zezadu (poškození × `tune_unaware_damage` < `tune_health`). *(Kolo 2: přepsáno pravidlem 69.)*
32. Čistý čas zabití nejlepším předmětem ((zásahy − 1) × cyklus + čas do zásahu) je aspoň **2 s**. Druhá zombie tak má vždy čas hráče chytit. *(Kolo 2: přepsáno pravidlem 70.)*

### Debug a komunikace

33. F3 ukazuje: nad zombií pruh zdraví a odpočet zapotácení / odolnosti, u hráče jméno drženého předmětu a jeho vypočtené statistiky (poškození, dosah, cyklus, stamina, hluk, zbývající výdrž), kužel a dosah úderu při každém úderu, prstenec hluku zásahu a k souhrnu pokusů počty z pravidla 29. *(Kolo 2: doplněno pravidlem 72.)*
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
| `tune_hit_arc` | 90 (kolo 2: **120**, pravidlo 37) | stupně | 45–150 | Úder snáz trefí, míření myší je méně důležité. |
| `tune_swing_move_slow` | 0,5 (kolo 2: **0,7**, pravidlo 39) | × | 0,2–1 | Při úderu jde chodit rychleji (snazší úder za ústupu). |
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

Nová čísla kola 2 jsou v sekci 11.5.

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

Čtení: zabít jdou prakticky jen páčidlo (3 rány), kladivo (5) a nůž (6). Ostatní věci zombii **zdrží**: židle a pánev ji zastaví na ~2 s (židle odhodí, pánev slyší půl arény), lať drží zombii nejdál od těla. Nůž má dosah 1,0 m = dosah chycení (`tune_attack_distance`); bez výpadu by proti běžící zombii skoro nefungoval (okno 1 snímek). S výpadem 0,4 s (pravidlo 13a, BUG-17) má každý předmět i odstrčení okno na kliknutí asi 0,3–0,45 s, s burstem i bez něj (měřeno: odstrčení 450 ms, nůž, kladivo a kýbl 433, láhev a pánev 417, lať 400, páčidlo 367, židle 283). *(Kolo 2: okna přeměří QA, tolerance dosahu (pravidlo 37) je prodlouží.)* Nůž zůstává hlavně zbraň na plížení: plížícího se hráče cítí zombie zblízka jen do 0,8 m (BUG-16), takže nůž (1,0 m, 0,28 s do zásahu) zezadu dá × 2 = 37,8. Ve skutečné hře (kroky plížení, rozhlížení a otočení za zvukem zapnuté) dá plížení zezadu × 2 ve většině pokusů, ne vždy: nůž 98/104, kladivo 95/107, pánev 93/110, páčidlo 79/115, láhev 94/102. Nejčastěji o bonus připraví příchod pod 0,8 m nebo u pomalého páčidla krok uslyšený do 2 m. Poškození za sekundu je u nože, kladiva a páčidla podobné (~46–50), liší se dosahem, hlukem a zapotácením. Páčidlo zezadu: 94 HP, tedy ani zezadu ne jednou ranou (pravidlo 31).

**Očekávaná pořadí (testy):**
- Židle: nejpomalejší cyklus a nejdražší stamina ze všech, poškození < 10, největší odhození, rozbije se do 4 zásahů.
- Nůž: nejrychlejší cyklus ze všech, hluk zásahu ≤ 4 m a tišší než všechny kovové věci, dosah ≤ 1,0 m a kratší než páčidlo, lať i židle.
- Páčidlo: největší poškození, cyklus pomalejší než nůž, kladivo i pánev, výdrž ≥ 30.
- Pánev: nejhlasitější zásah a nejdelší zapotácení ze všech.
- Lať: největší dosah. Láhev: výdrž 1. Kýbl: nejmenší poškození.
- Pravidla 30–32 (kolo 2: 68–70) platí pro všech 8 předmětů s výchozími `tune_*`.

## 6. Mimo rozsah

- **Inventář, jídlo, pití, hlad a žízeň, „sebrat cokoliv“ z kontejnerů:** 0.0.6. Datový model je připravený (pravidlo 1), nic z toho se teď neimplementuje.
- **Zdraví, zranění, nákaza a smrt hráče, rvačka při chycení, vyprostění z chycení úderem:** budoucí milník (`infikovany.md`, sekce 5). Chycení zůstává znehybnění na 2 s a prohraný pokus.
- **Házení předmětů** (zbraň nebo odlákání hlukem), dvě věci v rukou, střelné zbraně, výroba a opravy předmětů. ~~Zásahy do hlavy a končetin.~~ *(Kolo 2: přepsáno sekcí 11, výška rány hlava / trup / nohy.)*
- **Hmotnost drženého předmětu jako zpomalení** pohybu (GDD a log: váha se nepoužívá).
- **Víc zombií** na aréně (0.0.9). Výjimka je jen ladicí druhá zombie v P2, pokud ji režisér chce (otázka 4).
- **Nové modely, animace hráče a zombie, finální grafika** (pravidlo „nejdřív zábava“). Švih = otočení kvádru předmětu, zapotácení = náklon uzlu `Visual`, smrt = položení `Visual` na zem. ~~Zvuky, částice.~~ *(Kolo 2: přepsáno pravidly 66 a 67. Zvuk se syntetizuje v kódu, částice jsou greybox kvádříky, žádný nový soubor.)*
- Útok na souseda, kousače, dveře, barikády (0.0.7), ovládání gamepadem (odloženo).
- Nic z „Co NEDĚLÁME“ v GDD (vozidla, multiplayer, obří svět, generativní AI) se nedotýká.

## 7. Jak poznáme, že je to zábavné

Playtest: 5 pokusů scénáře proměny s předměty na aréně (F4 mezi pokusy), Tomáš a ideálně 1–2 další lidé. Otázka pilotu: „Je zábavné utíkat před rychlou zombií, schovávat se...?“ Zde: **zůstává útěk a úkryt hlavním nástrojem, i když se jde bránit?**

1. **Obrana je volba, ne výchozí odpověď.** Z 5 pokusů hráč aspoň v 1 bojuje a aspoň ve 2 se boji vyhne (uteče nebo se schová), i když drží předmět (měření z pravidla 29).
2. **Úder a útěk.** Aspoň 1 pokus skončí `ESCAPED` po aspoň jednom zásahu: hráč úderem koupil čas a zmizel v úkrytu.
3. **Boj je riskantní, ne nemožný.** Z pokusů, kde hráč bojoval, skončí `KILLED` aspoň 1 a zároveň aspoň 1 `CAUGHT`. Zabití bez chycení ve všech soubojích = obrana je moc silná (ladit `tune_health`, `tune_stagger_immunity`).
4. **Věci se liší a dává to smysl.** Hráč použije aspoň 3 různé předměty a bez nápovědy řekne aspoň jeden důvod volby podle vlastností („pánev je moc hlasitá“, „židle je pomalá, ale odhodí“, „s nožem musím moc blízko“).

Pojistka pilíře: počet chycení za 5 minut zůstává 1–6 (kritérium 5 z `infikovany.md`).

Kritéria kola 2 jsou v sekci 11.7.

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

Rozsah kola 2 je v sekci 11.8.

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

## 11. Kolo 2: pocit boje a výška rány (schváleno 2026-12-16)

Záměr (log 2026-12-16): úder musí jít trefit a musí být cítit. Navíc výška rány: držením LMB hráč volí hlavu, trup nebo nohy, puštěním udeří. Hlava dává velké poškození a omráčí, trup zapotácí a odhodí, nohy způsobí kulhání a při silné ráně pád. Pilíř 2 platí dál.

Příčiny z playtestu v0.0.2 (16 úderů, 2 zásahy, chycení za 3,4 s): směr úderu se bral z pomalu se otáčejícího těla v okamžiku zásahu, kužel 90° neměl toleranci a zásah neměl odezvu (žádný obraz, zvuk ani pauza).

### 11.1 Konflikty a jejich řešení (rozhodnuto týmem, psaní nezastavují)

1. **„Hlava = velké poškození“ proti pravidlům 30 a 32.** Páčidlo × 1,5 do hlavy = 71 HP, zabilo by na 2 rány. Kladivo nebo nůž s velkým bonusem by zabily pod 2 s. Řešení drží záměr i pilíř:
   - **Strop jedné rány.** Vědomé zombii ubere jedna rána nejvýš 48 % zdraví (pravidlo 57), takže zabití vždy potřebuje aspoň 3 rány.
   - **Bonus do hlavy roste s tupostí.** Je to fyzika lebky: kladivo, pánev a židle ×1,85–2, nůž ×1,1 (pravidlo 50).
   - **Míření na hlavu stojí čas.** Hlava je na indikátoru nejdál a je nejmenší (pravidlo 41).
   - **Důsledek:** páčidlo je už u stropu (47,2 z 48), do hlavy mu přibude hlavně omráčení. Největší skok do hlavy má kladivo.
2. **Podražení a ležení by šlo řetězit** (podrazit, dorazit, znovu podrazit) a zombie by se tak dala zamknout, což odporuje pravidlu 20. Řešení: po vstání má zombie odolnost proti podražení (pravidlo 60) a zásahy do ležící zombie ležení neprodlouží (pravidlo 59).
3. **Sekce 6 „Mimo rozsah“** (zásahy do hlavy a končetin, zvuky, částice) je přepsána schválením režiséra (vyznačeno v sekci 6).
4. **„Nejdřív zábava“.** Zvuk se syntetizuje v kódu, třísky jsou greybox kvádříky a reakce zombie jsou procedurální (vzor `head_turn_modifier.gd`, už schválený u otáčení hlavy). Nevzniká žádný soubor assetu ani animační klip. Postavy z 0.0.3a se nerozšiřují o animace.

### 11.2 Cíl pro hráče

- Kam kliknu, tam udeřím. Když rána sedne, je to vidět, slyšet a cítit (krátké zastavení, záblesk, otřes, třísky, zvuk).
- Rychlé kliknutí je spolehlivá rána do trupu, kterou hráč použije pod tlakem. Podržením si hráč ránu vybere: nohy jsou rychlá obranná volba (zombie kulhá, dá se jí utéct), hlava je přesná a pomalá rána na dorážení.
- Těžká věc se v ruce třese, nůž je přesný a strach v přesile ruku rozklepe. Dvě zombie jsou pořád sebevražda.

### 11.3 Pravidla

#### A. Míření a dosah

35. Směr úderu je směr od hráče k bodu kurzoru na zemi **v okamžiku puštění** LMB. U zapamatovaného kliknutí (pravidlo 10, 47) se bere v okamžiku kliknutí. Směr se zamkne až do zásahu.
36. Při puštění se tělo postavy otočí do zamčeného směru **okamžitě** (bez plynulého otáčení) a do zásahu se za myší neotáčí.
37. Cíl se vyhodnotí v okamžiku zásahu v kuželu ±`tune_hit_arc`/2 (výchozí 120°) od zamčeného směru, do vzdálenosti dosah předmětu + `tune_reach_tolerance` (0,2 m). Ostatní z pravidla 12 platí: nejbližší, bez zdi, nejvýš jedna zombie, naprázdno bez hluku a opotřebení. Vzdálenost se měří stejně jako dnes v `select_target`.
38. Když hráč drží předmět, leží na zemi kolem něj plochá výseč dosahu: poloměr = dosah předmětu (bez tolerance), úhel = `tune_hit_arc`. Výseč míří ke kurzoru, během švihu do zamčeného směru. Při zásahu na `tune_ring_flash_time` blikne bíle. Výseč je vidět i mimo debug build. S prázdnýma rukama se nezobrazuje.
39. Ladění: `tune_turn_speed` hráče 12 → **25**, `tune_swing_move_slow` 0,5 → **0,7**.

#### B. Výška rány (indikátor)

40. S předmětem v ruce stisk LMB začne **mířit** a úder (nápřah a švih) začne až **puštěním**. Puštění do `tune_aim_click_time` (0,15 s) od začátku míření je rychlá rána do **trupu**. Do té doby se indikátor neukáže.
41. Po `tune_aim_click_time` se vedle postavy ukáže svislý pruh rozdělený na tři zóny:
    - dole **nohy**: `tune_zone_legs_size` = 0,3
    - uprostřed **trup**: zbytek, tedy 0,5
    - nahoře **hlava**: `tune_zone_head_size` = 0,2

    Značka startuje uprostřed pruhu (0,5) a jede **nejdřív dolů**. Na koncích se odráží (trojúhelníková vlna) a jede konstantní rychlostí `v` pruhů/s. Puštění vybere zónu pod značkou. Bez třesu je tedy cesta na nohy 0,2/v a na hlavu 1,3/v.
42. Rychlost značky je `v = tune_aim_speed / (1 + tune_aim_speed_inertia × I_tot) × (1 + tune_aim_speed_fear × n)`. Počet `n` jsou živé vědomé zombie (ne nic netušící) do `tune_fear_radius` od hráče, nejvýš `tune_fear_max_count`.
43. K poloze značky se přičte plynulý šum o frekvenci asi 6 Hz s amplitudou `J = min(tune_aim_jitter_max, tune_aim_jitter_inertia × I_tot + tune_aim_jitter_tired × (1 − stamina / max) + tune_aim_jitter_fear × n)`. Pruh ukazuje polohu včetně třesu: co hráč vidí, to dostane.
44. **Odkrytá hlava.** Kandidát cíle je výběr podle pravidla 37 s aktuálním směrem ke kurzoru. Když kandidát leží nebo je nic netušící, zóna hlavy má velikost `tune_zone_head_size × tune_head_zone_exposed` (0,4) a ubírá místo trupu (trup 0,3, nohy beze změny). Pruh se přepočítá hned při změně kandidáta.
45. Zóna se rozhodne puštěním a platí pro zombii, kterou úder v okamžiku zásahu skutečně zasáhne, i když se kandidát mezitím změnil.
46. Během míření se hráč pohybuje rychlostí × `tune_aim_move_slow`, otáčí se za kurzorem (`tune_turn_speed`) a sprint jde. Míření nestojí staminu. Sebrání (`E`), upuštění (`G`) a chycení míření zruší bez úderu.
47. Stisk během cyklu:
    - Když hráč stiskne LMB během cyklu a drží ho i po jeho konci, míření začne až koncem cyklu (`tune_aim_click_time` se počítá od konce cyklu).
    - Krátké kliknutí v posledních 0,15 s cyklu je zapamatovaná rána do trupu (pravidlo 10).
    - Krátké kliknutí dřív se zahodí jako dnes.
48. Výpad zombie (13a) se míření nepřizpůsobuje. Zásah, který zombii zapotácí, podrazí nebo omráčí, výpad zruší. Proti výpadu (0,4 s) stihne hráč jen rychlou ránu do trupu, nohy ani hlava se nestihnou (nejrychlejší nohy: nůž 0,25 + 0,28 = 0,53 s). Je to zamýšlené: pod tlakem jen trup.
49. S prázdnýma rukama proběhne odstrčení hned při stisku, ve směru kurzoru při stisku, bez míření a bez zón. Pravidlo 15 jinak platí beze změny.

#### C. Účinky zón

50. **Hlava:**
    - poškození × (1 + `tune_head_bonus` × (1 − s))
    - zapotácení × `tune_head_stun` (strop `tune_stagger_max`)
    - odhození × `tune_head_knockback`
51. **Trup:** chování podle pravidla 19 beze změny.
52. **Nohy:**
    - poškození × `tune_legs_damage`
    - zapotácení × `tune_legs_stagger`
    - odhození 0
    - kulhání (pravidlo 53)
    - při silné ráně podražení (pravidlo 54)
53. **Kulhání.** Každý zásah do nohou sníží násobič rychlosti zombie o `tune_limp_per_hit × (1 + tune_limp_sharp × s)`, nejníž na `tune_limp_floor` (0,6). Nůž tak dává 0,19 na zásah, páčidlo 0,13 a tupé věci 0,10–0,115. Násobič platí pro všechny rychlosti pohybu (bloudění, pronásledování, burst), ne pro výpad. Trvá do F4 nebo smrti. Při 0,6 běží zombie 2,7 m/s, tedy pomaleji než chůze hráče (3,5 m/s).
54. **Podražení.** Zásah do nohou s hybností `p ≥ tune_trip_impulse` (15 kg·m/s) zombii podrazí, pokud zrovna neleží, nevstává a nemá odolnost po vstání.
    - Podrazí: páčidlo (22,9), židle (33,6), pánev (18,3), lať (15,5).
    - Nepodrazí: nůž (3,0), kladivo (8,5), láhev (5,8), kýbl (7,4).
55. Omráčení do hlavy je zapotácení a podléhá odolnosti z pravidla 20. Podražení odolnost proti zapotácení neblokuje ani nespouští, má vlastní odolnost (pravidlo 60).
56. Jeden úder zasáhne nejvýš jednu zombii, ať míří do kterékoli zóny (pravidlo 37, log „kosení“: zásah víc zombií zamítnut).
57. **Strop jedné rány.** Násobiče se násobí v pořadí zóna × nic netušící × unavený. Výsledek je nejvýš:
    - `tune_max_hit_aware × tune_health` (48) u vědomé zombie, kam patří i ležící a vstávající
    - `tune_max_hit_unaware × tune_health` (95) u nic netušící

#### D. Pád, ležení a reakce zombie (procedurální, bez nových klipů)

58. Podražená zombie spadne: `Visual` se za `tune_fall_time` otočí do lehu (jako pravidlo 22, bez zešednutí).
    - Leží `tune_down_time` (2,5 s), potom vstává `tune_get_up_time` (0,6 s, vzor `_apply_rise_pose`).
    - Během ležení a vstávání nechodí a nechytá, rozběhnutý výpad se zruší. Dál vidí a slyší.
    - Kolize zůstává (greybox zjednodušení).
59. Zásah do ležící nebo vstávající zombie ubírá zdraví, ale ležení neprodlouží. Nezapotácí ji ani neodhodí a znovu ji nepodrazí. Kulhání ze zásahu do nohou platí.
60. Po vstání přejde zombie do `CHASE` bez reakční doby (jako pravidlo 21). Dalších `tune_down_immunity` s (3 s) ji zásah do nohou nepodrazí, jen způsobí kulhání a poškození.
61. **Reakce na zásah** (s modelem kosti, u kapsle náklon `Visual`):
    - **Trup:** trup (`spine`, `chest`, u kapsle `Visual` kolem X) se nakloní dozadu od hráče o `min(tune_react_tilt_max, tune_react_tilt_per_impulse × p)` rad a plynule se vrací do konce zapotácení. Zapotácení vzad tvoří tento náklon a existující odhození.
    - **Hlava:** navíc se kost `head` zakloní o `tune_react_head_tilt` rad.
    - **Nohy bez podražení:** bližší noha se na 0,3 s podlomí (`thigh` a `shin`, u kapsle `Visual` kolem Z o 0,2 rad).
62. Kulhající zombie se při chůzi kymácí: `Visual` se naklání kolem Z v rytmu kroku s amplitudou 0,25 × (1 − kulhání) rad.

#### E. Pocit zásahu (jen při zásahu, ne naprázdno)

63. **Hit-stop.** Hráč (pohyb a časovače úderu) a zasažená zombie (pohyb, mozek, časovače, animace) se zastaví na `min(tune_hitstop_max, tune_hitstop_base + tune_hitstop_per_joule × KE × H)` s. Páčidlo to dělá asi 0,09 s, pánev 0,08, kladivo 0,07, židle 0,06 a nůž 0,04. Zbytek světa běží dál (žádné `Engine.time_scale`).
64. **Záblesk.** Zasažená zombie (model i kapsle) na `tune_hit_flash_time` s zbělá.
65. **Otřes kamery.** Amplituda je `min(tune_shake_max, tune_shake_per_joule × KE × H)` m po dobu `tune_shake_time` s plynulým útlumem. Otřese se jen kamera hráče, který udeřil.
66. **Třísky.** Z místa zásahu vyletí `min(tune_chips_max, round(tune_chips_per_joule × KE × H))` greybox kvádříků v barvě materiálu předmětu a tmavě červené. Žijí 0,4 s a padají gravitací. Při rozbití předmětu jich vyletí 12 v barvě předmětu.
67. **Zvuk.** Každý zásah zahraje z místa zásahu zvuk syntetizovaný v kódu, bez zvukového souboru: krátký šum a doznívající tón.
    - Výška tónu se řídí materiálem (tabulka 11.4).
    - Doznívání trvá `0,05 + 0,4 × R` s.
    - Podíl šumu roste s ostrostí `s`.
    - Hlasitost roste lineárně s `KE × H / 110` (oříznuto na 0–1) mezi `tune_hit_volume_min_db` a `tune_hit_volume_max_db`.
    - Rozbití předmětu zní stejně, jen s dvojnásobným šumem.
    - Herní hluk (`Events.noise_emitted`) zůstává oddělený.

#### F. Pilíř 2 se zónami (hlídají testy)

68. *(Přepisuje 30.)* Žádná kombinace zón žádným předmětem z arény nezabije vědomou zombii s plným zdravím na méně než **3 zásahy**. Zaručuje to strop 0,48 < 0,5 a test to ověří pro všech 8 předmětů.
69. *(Přepisuje 31.)* **Žádná jediná rána** nezabije zombii s plným zdravím, ani zezadu do hlavy, ani ležící (strop 0,95 a 0,48).
70. *(Přepisuje 32.)* Pro každý předmět je nejkratší čistý čas zabití vědomé zombie přes všechny kombinace zón aspoň **2 s**.
    - Čas = Σ přípravy zón + (zásahy − 1) × cyklus + čas do zásahu.
    - Přípravy zón:
      - trup: 0
      - nohy: `click + 0,2/v`
      - hlava: `click + 1,3/v`
      - u předmětů, které podrazí, se pro všechny hlavy bere odkrytá hlava `click + 1,1/v` (dolní mez)
    - Počítá se bez třesu, při `n = tune_fear_max_count` (nejrychlejší značka) a bez hit-stopu (ten čas jen prodlužuje).
71. Testy pořadí kola 2:
    - páčidlo, pánev, židle a lať podrazí, nůž, kladivo, láhev a kýbl ne
    - násobič hlavy je u nože < 1,2 a u kladiva > 1,5
    - po 3 zásazích nožem do nohou je kulhání na stropu 0,6
    - cesta značky na nohy je kratší než na hlavu
    - značka u židle je pomalejší a víc se třese než u nože

#### G. Debug a měření

72. F3 navíc ukazuje:
    - nad zombií zónu posledního zásahu (HLAVA / TRUP / NOHY) na 1 s, kulhání v % rychlosti, „LEŽÍ x s“ / „VSTÁVÁ“ a odpočet odolnosti po vstání
    - u hráče `v`, `J` a `n` indikátoru a kruh `tune_fear_radius`
73. Měření pokusu (rozšiřuje pravidlo 29):
    - údery a zásahy, poměr zásahů
    - zásahy podle zón (H / T / N)
    - počet podražení
    - „podražení a dorazení“, tedy zásah do hlavy ležící zombie
    - nejnižší násobič kulhání
    - zda pokus skončil `ESCAPED` se zombií s kulháním < 1 („útěk po kulhání“)

    Řádek `[auto] pokus …` (F2, `NeighbourBrain.machine_line`) se doplní o např. `zásahy 5/9 (H2 T2 N1), podraž. 1, dorazení 1, kulhá 0,74`.

### 11.4 Čísla zón (výchozí `tune_*`, `tune_health` 100)

| Předmět | Hlava (× → HP) | Trup | Nohy | Podrazí (p) | Kulhání / zásah | Omráčení hlava (s) | Min. zásahů (vědomá) | Nejkratší zabití | Zezadu max |
|---|---|---|---|---|---|---|---|---|---|
| Páčidlo | ×1,7 → 80 → **48** (strop) | 47,2 | 28,3 | ano (22,9) | 0,13 | 1,35 | 3 | 2,40 s (3× trup) | 95 (strop) |
| Nůž | ×1,1 → 20,8 | 18,9 | 11,3 | ne (3,0) | **0,19** | 0,15 | 5 (3H + 2T) | 2,18 s (6× trup) | 41,6 |
| Kladivo | ×1,85 → **38,2** | 20,6 | 12,4 | ne (8,5) | 0,115 | 0,74 | 3 (3H) | **2,06 s** (5× trup) | 76,3 |
| Pánev | ×2,0 → 20,2 | 10,1 | 6,0 | ano (18,3) | 0,10 | 2,5 (strop) | 5 (5H) | ≈ 6,2 s | 40,3 |
| Židle | ×2,0 → 17,6 | 8,8 | 5,3 | ano (33,6) | 0,10 | 2,5 (strop) | – (rozbije se po 3) | – | 35,2 |

Rychlost značky `v` (pruh/s, n = 0 / n = 3) a třes `J` bez únavy a strachu:

| Předmět | v | Nohy (s) | Hlava (s) | J |
|---|---|---|---|---|
| Nůž | 2,11 / 3,06 | 0,25 | 0,77 | 0,01 |
| Kladivo | 1,98 / 2,88 | 0,25 | 0,81 | 0,01 |
| Pánev | 1,63 / 2,36 | 0,27 | 0,95 | 0,03 |
| Páčidlo | 1,32 / 1,91 | 0,30 | 1,13 | 0,05 |
| Židle | 0,87 / 1,26 | 0,38 | 1,64 | 0,12 |

Doba přípravy je při n = 0, bez třesu, včetně `tune_aim_click_time`. Židle se třese o 0,12 pruhu, což je víc než polovina zóny hlavy.

Čtení:
- Nejkratší zabití se nemění (pořád trup, nejkratší je kladivo 2,06 s). Zóny přidávají volbu, ne rychlost.
- Kladivo je zbraň „do hlavy“, nůž zbraň „na nohy“ (šlachy, kulhání). Pánev a páčidlo podrazí, židle podrazí, ale rozpadne se.
- Ležící zombie se dá dorazit jen jednou ranou: pánev a páčidlo stihnou do hlavy jen 1 zásah za ležení.

Tóny materiálů pro syntézu (konstanty v kódu): WOOD 220 Hz, STEEL 1100 Hz, CAST_IRON 650 Hz, GLASS 2000 Hz, PLASTIC 350 Hz.

### 11.5 Laditelná čísla (kolo 2)

| Název (uzel) | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_turn_speed` (Player, změna) | 25 (z 12) | 1/s | 10–40 | Postava se rychleji natáčí ke kurzoru během chůze a míření. |
| `tune_hit_arc` (Melee, změna) | 120 (z 90) | stupně | 90–150 | Rána snáz trefí, míření směrem je méně důležité. |
| `tune_swing_move_slow` (Melee, změna) | 0,7 (z 0,5) | × | 0,4–1 | Při švihu jde rychleji ustupovat. |
| `tune_reach_tolerance` (Melee) | 0,2 | m | 0–0,4 | Rána odpouští špatný odhad vzdálenosti, nůž dosáhne dřív než chycení. |
| `tune_ring_flash_time` (Melee) | 0,12 | s | 0,05–0,3 | Výseč dosahu bliká po zásahu déle. |
| `tune_aim_click_time` (Melee) | 0,15 | s | 0,08–0,25 | Rychlý klik je benevolentnější, míření začne později. |
| `tune_aim_speed` (Melee) | 2,4 | pruh/s | 1,2–4 | Značka jede rychleji, zóny jsou dřív, ale hůř se trefují. |
| `tune_aim_speed_inertia` (Melee) | 0,3 | 1/(kg·m²) | 0–0,8 | Těžké věci míří pomaleji. |
| `tune_aim_speed_fear` (Melee) | 0,15 | × / zombie | 0–0,4 | V přesile značka víc ujíždí. |
| `tune_aim_jitter_inertia` (Melee) | 0,02 | pruh/(kg·m²) | 0–0,05 | Těžké věci se v ruce víc třesou. |
| `tune_aim_jitter_tired` (Melee) | 0,08 | pruh | 0–0,2 | Vyčerpaný hráč míří hůř. |
| `tune_aim_jitter_fear` (Melee) | 0,04 | pruh / zombie | 0–0,1 | Strach v přesile víc rozklepe ruku. |
| `tune_aim_jitter_max` (Melee) | 0,2 | pruh | 0,1–0,4 | Nejhorší třes je větší. |
| `tune_fear_radius` (Melee) | 5 | m | 3–10 | Strach počítá zombie z větší dálky. |
| `tune_fear_max_count` (Melee) | 3 | zombie | 1–5 | Velká přesila zhorší míření ještě víc. |
| `tune_aim_move_slow` (Melee) | 0,85 | × | 0,5–1 | Při míření jde chodit rychleji. |
| `tune_zone_head_size` (Melee) | 0,2 | pruh | 0,1–0,3 | Hlava se trefí snáz. |
| `tune_zone_legs_size` (Melee) | 0,3 | pruh | 0,2–0,4 | Nohy se trefí snáz, trup se zmenší. |
| `tune_head_zone_exposed` (Melee) | 2,0 | × | 1–2,5 | Ležící a nic netušící zombie má větší hlavu. |
| `tune_head_bonus` (Melee) | 1,0 | × | 0–1,5 | Tupé věci do hlavy zraní víc (strop pravidla 57 drží pilíř). |
| `tune_head_stun` (Melee) | 1,5 | × | 1–2,5 | Rána do hlavy omráčí na déle. |
| `tune_head_knockback` (Melee) | 0,5 | × | 0–1 | Rána do hlavy odhodí dál. |
| `tune_legs_damage` (Melee) | 0,6 | × | 0,3–1 | Rány do nohou zraní víc. |
| `tune_legs_stagger` (Melee) | 0,5 | × | 0–1 | Rána do nohou zastaví zombii na déle. |
| `tune_limp_per_hit` (Melee) | 0,1 | podíl rychlosti | 0,03–0,2 | Kulhání nastoupí rychleji. |
| `tune_limp_sharp` (Melee) | 1,0 | × | 0–2 | Ostré věci (nůž) ochromí víc než tupé. |
| `tune_max_hit_aware` (Melee) | 0,48 | × `tune_health` | 0,3–0,49 | Silné rány se méně ořezávají. Nad 0,5 padá pravidlo 68. |
| `tune_max_hit_unaware` (Melee) | 0,95 | × `tune_health` | 0,5–0,99 | Útok zezadu se méně ořezává. 1 a víc ruší pravidlo 69. |
| `tune_hitstop_base` (Melee) | 0,03 | s | 0–0,06 | I slabá rána se znatelně zastaví. |
| `tune_hitstop_per_joule` (Melee) | 0,0006 | s/J | 0–0,0015 | Rozdíl mezi lehkou a těžkou ranou je víc cítit. |
| `tune_hitstop_max` (Melee) | 0,1 | s | 0,05–0,2 | Nejtěžší rána zastaví na déle (riziko „zaseknutí“). |
| `tune_trip_impulse` (Zombie) | 15 | kg·m/s | 8–30 | Podrazí méně věcí (při 19 už jen páčidlo a židle). |
| `tune_limp_floor` (Zombie) | 0,6 | × | 0,4–0,9 | Kulhající zombie zůstane rychlejší. Nad 0,78 jí chůzí neutečeš. |
| `tune_fall_time` (Zombie) | 0,25 | s | 0,1–0,5 | Pád je pomalejší. |
| `tune_down_time` (Zombie) | 2,5 | s | 2–3 | Ležící zombie dá víc času na útěk nebo dorážení. |
| `tune_get_up_time` (Zombie) | 0,6 | s | 0,3–1,2 | Vstávání trvá déle. |
| `tune_down_immunity` (Zombie) | 3,0 | s | 0–6 | Zombii jde podrazit znovu až později (proti zamknutí). |
| `tune_react_tilt_max` (Zombie) | 0,5 | rad | 0,2–0,8 | Silné rány zombii zakloní víc. |
| `tune_react_tilt_per_impulse` (Zombie) | 0,02 | rad/(kg·m/s) | 0–0,05 | I lehké rány jsou vidět víc. |
| `tune_react_head_tilt` (Zombie) | 0,6 | rad | 0–1 | Rána do hlavy hlavu víc zvrátí. |
| `tune_hit_flash_time` (Zombie) | 0,08 | s | 0–0,2 | Záblesk zásahu trvá déle. |
| `tune_shake_per_joule` (CameraRig) | 0,0015 | m/J | 0–0,004 | Kamera se třese víc i u lehkých ran. |
| `tune_shake_max` (CameraRig) | 0,12 | m | 0–0,3 | Nejtěžší rána otřese víc. |
| `tune_shake_time` (CameraRig) | 0,15 | s | 0,05–0,4 | Otřes trvá déle. |
| `tune_chips_per_joule` (HitFeel) | 0,08 | ks/J | 0–0,2 | Z ran letí víc třísek. |
| `tune_chips_max` (HitFeel) | 12 | ks | 0–30 | Nejtěžší rána vyhodí víc třísek. |
| `tune_hit_volume_min_db` (HitFeel) | −24 | dB | −40 až −10 | Lehké rány jsou hlasitější. |
| `tune_hit_volume_max_db` (HitFeel) | −3 | dB | −12 až 0 | Těžké rány jsou hlasitější. |

### 11.6 Mimo rozsah (kolo 2)

- Kosení: jedna rána do víc zombií (log 2026-12-16, zamítnuto; kosení až v zúžených místech).
- Levá a pravá končetina zvlášť, useknutí končetin, krev a gore, ragdoll, náhodné kritické zásahy.
- Zóny u odstrčení a zóny při útoku zombie na hráče.
- Zvukové soubory, hudba, zvuky zombie a kroků, zvuk máchnutí naprázdno (jen jako rezerva v 11.8).
- Nové animační klipy a modely (pravidlo „nejdřív zábava“), gamepad.
- Nic z „Co NEDĚLÁME“ v GDD se nedotýká.

### 11.7 Jak poznáme, že je to zábavné (kolo 2)

Playtest: 5 pokusů jako v sekci 7. Otázka pilotu: **zůstává útěk a úkryt hlavním nástrojem, i když rána sedí a je cítit?**

1. **Rána jde trefit.** Poměr zásahů k úderům je za celý playtest aspoň 50 % (v0.0.2: 2/16 = 13 %).
2. **Výška rány je volba.** Za 5 pokusů padnou aspoň 2 zásahy do hlavy a 2 do nohou (ne jen rychlé kliky do trupu).
3. **Podrazit a dorazit.** Aspoň jednou hráč podrazí zombii a zasáhne ležící zombii do hlavy.
4. **Útěk po kulhání.** Aspoň 1 pokus skončí `ESCAPED` se zombií s kulháním ≤ 0,9.

Pojistka pilíře: kritéria 1 a 3 ze sekce 7 platí dál (aspoň 2 pokusy bez boje, v soubojích aspoň 1 `CAUGHT`), chycení za 5 minut zůstává 1–6.

### 11.8 Rozsah a priority (asi 4 dny)

**A, opravy playtestu (1,5 dne):**
- míření a dosah (pravidla 35–39)
- hit-stop, záblesk, otřes a zvuk (pravidla 63–65 a 67)
- třísky (pravidlo 66)
- F3 zásah a poměr zásahů

Po A je hra hratelná a jde krátce ověřit kritérium 1.

**B, výška rány (2,5 dne):**
- indikátor (pravidla 40–49) a účinky zón (pravidla 50–57) s testy 68–71 (1 den)
- kulhání, pád, ležení a vstávání (pravidla 58–60) (0,5 dne)
- procedurální reakce (pravidla 61–62) (0,5 dne)
- měření, F2 a F3 (pravidla 72–73) a `CHANGELOG.md` (0,5 dne)

**Co vynechat, když se nestíhá (v tomto pořadí):**
1. kymácení při kulhání (pravidlo 62)
2. reakce na kostech modelu (pravidlo 61 jen přes náklon `Visual`)
3. třísky (pravidlo 66)
4. strach v rychlosti a třesu (`n` = 0)
5. odkrytá hlava (pravidlo 44)

Rezerva, jen když zbyde čas: syntetický zvuk máchnutí naprázdno a dopadu při pádu.

**Nevynechává se:** pravidla 35–37, 40–41, 50–57, 63, 67 a 68–70.

### 11.9 Otevřené otázky pro režiséra

Žádné. Při verdiktu sleduj hlavně dvě věci, které plynou z pilíře 2:
- Páčidlu dá hlava jen omráčení, ne víc poškození.
- Nůž do hlavy je skoro jako do trupu, protože ho lebka zastaví.

Když to bude působit špatně, ladí se `tune_head_bonus` a `tune_max_hit_aware` v rozmezí, které pilíř drží.

### 11.10 Technické poznámky (rozhodnuto týmem, po schválení zapsat do `docs/decisions/log.md`)

- **Čistá logika (testy `test_melee.gd`, `test_aim.gd`):**
  - Nový `game/scripts/player/aim_logic.gd` se statickými funkcemi `marker_position(t, v) -> float` (trojúhelník od 0,5 dolů), `zone_sizes(exposed, params) -> Vector3`, `zone_at(y, sizes) -> int`, `aim_speed(i_tot, n, params)`, `aim_jitter(i_tot, stamina_frac, n, params)`, `zone_prep_time(zone, v, exposed, params)` a `fear_count(player_pos, aware_positions, radius, max_count)`.
  - `enum Zone { LEGS, TORSO, HEAD }` je v `MeleeLogic`.
  - `MeleeLogic.zone_hit(stats, zone, sharpness, unaware, tired, params) -> Dictionary` vrací poškození po stropu, zapotácení, odhození, krok kulhání a podražení.
  - `MeleeLogic.limp_after(limp, step, floor)`.
  - `WeaponStats.min_kill_time(item, params) -> float` prochází počty zásahů do zón (h, t, l) a stačí mu to, protože pořadí čas nemění.
- **Zásah:**
  - `Zombie.take_hit(hit: HitInfo)`. `HitInfo` je RefCounted (`class_name HitInfo`) s poli `damage`, `stagger`, `knockback`, `dir`, `attacker`, `zone`, `impulse`, `limp_step`, `energy`, `material`, `sharpness`, `point`.
  - Signál `Events.zombie_hit(zombie, attacker, hit: HitInfo)` se rozšíří tak, aby nesl `HitInfo`. Přibude `Events.zombie_tripped(zombie)`.
- **Vstup:** `Melee` začne zpracovávat i puštění akce `attack` (`is_action_released`). Stav míření je v `Melee` (čas, zamčený směr, kandidát), indikátor je jen zobrazení.
- **Indikátor:** `Control` v HUD `CanvasLayer`, umístěný přes `camera.unproject_position()` vpravo od hráče. Tvoří ho 3 `ColorRect` a značka. Greybox barvy: hlava červená, trup šedá, nohy modrá.
- **Výseč dosahu:** `MeshInstance3D` pod hráčem, generovaný plochý `ArrayMesh` (y = 0,02, unshaded, alfa 0,25). Přestaví se při změně předmětu.
- **Hit-stop:** `freeze(duration)` na hráči/`Melee` a na `Zombie`. `_physics_process` se během zmrazení vrací hned a `AnimationPlayer.speed_scale` je 0. Žádné `Engine.time_scale`, aby to fungovalo i v co-opu.
- **Záblesk:** `CharacterVisual.flash(t)` nastaví bílý unshaded `material_overlay` na všechny `MeshInstance3D` pod `Visual`. Kapsle to má stejně.
- **Otřes:** `CameraRig.add_shake(amplitude)` posouvá `h_offset` a `v_offset` kamery, ne rig, takže sledování hráče se nemění. Reaguje jen na zásahy místního hráče.
- **Nový uzel `HitFeel`** pod Main (skupina `tunable`) poslouchá `Events.zombie_hit` a `item_broken`:
  - Třísky: jeden `CPUParticles3D` (one-shot, `BoxMesh` 0,04 m), barvy materiálu z existujících greybox barev předmětů.
  - Zvuk: pool 4× `AudioStreamPlayer3D`.
- **Syntéza:** `game/scripts/audio/synth.gd` má `static func hit_samples(material, energy_frac, sharpness, rate) -> PackedFloat32Array`. Výstup se převede na `AudioStreamWAV` (16 bit, mono, 22 050 Hz) a ukládá do cache podle materiálu, 5 košů energie a 3 košů ostrosti. Test ověří délku, začátek u špičky a doznívání. `AudioStreamGenerator` se nepoužije, protože cache je jednodušší a deterministická.
- **Ležení:** vnitřní časovač jako zapotácení, automat 0.0.3 se nemění. Pro ležení se použije póza ze `_die` bez šedé, pro vstávání `_apply_rise_pose`. `_reset_brain()` vrací kulhání, ležení a odolnost po vstání.
- **Kulhání:** násobič se aplikuje na rychlosti z `Brain`, výpad ho ignoruje.
- **Reakce:** nový `HitReactModifier` (SkeletonModifier3D, vzor `HeadTurnModifier`) pro kosti `spine`, `chest`, `head`, `thigh_*` a `shin_*`. `CharacterVisual` ho vloží jen tam, kde kosti existují, a nabídne `react(zone, strength, side)`. Kapsle používá jen náklon `Visual`.
