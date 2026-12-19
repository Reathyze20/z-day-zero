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

10. Levé tlačítko myši (nová akce `attack`) = jeden úder ve směru natočení postavy (k myši, existující schéma à la Path of Exile). Kliknutí v posledních 0,15 s cyklu se zapamatuje a úder proběhne hned po jeho konci. *(Kolo 2: přepsáno pravidly 35, 40 a 47. Směr se bere od kurzoru při puštění a úder s předmětem začíná puštěním.)* *(Přepsáno v 12.3: švih může počkat, až zombie vejde do dosahu.)*
11. Úder má **čas do zásahu** (nápřah + švih) a **cyklus** (do dalšího úderu). Během cyklu se hráč pohybuje rychlostí × `tune_swing_move_slow`. *(Kolo 2: hodnota přepsána pravidlem 39, pohyb při míření řeší pravidlo 46.)*
12. V okamžiku zásahu se vyhodnotí cíl: nejbližší aktivní zombie v kuželu ±`tune_hit_arc`/2 od natočení, do dosahu předmětu, bez zdi mezi (paprsek ve vrstvě zdí). Zasáhne nejvýš jednu zombii. Bez cíle je to máchnutí naprázdno: stojí staminu, nevydá hluk, neopotřebí předmět. *(Kolo 2: přepsáno pravidlem 37.)*
13. Když zásah a chycení nastanou ve stejném snímku, vyhodnotí se nejdřív zásah (zapotácená zombie nechytá).
13a. *(Kolo oprav po QA, BUG-17.)* Zombie v dosahu chycení nechytí hned: `tune_grab_windup` s se napřahuje (výpad, předklon v greyboxu, F3 „VÝPAD“ s odpočtem) a dál běží za hráčem. Chytí na konci výpadu, jen když je hráč pořád do `tune_attack_distance` + `tune_grab_lunge_reach`. Zásah, který ji během výpadu zapotácí, výpad zruší. *(Kolo 2: doplněno pravidlem 48.)*
14. Každý úder stojí staminu podle vzorce a nastaví prodlevu obnovy jako sprint. Když stamina nestačí, úder proběhne jako **unavený**: poškození × `tune_tired_damage`, cyklus × `tune_tired_slowdown`, stamina klesne na 0 a zamkne se jako po sprintu.
15. Hráč s prázdnýma rukama místo úderu **odstrčí**: pevné hodnoty `tune_shove_*`, žádné poškození, jen zapotácení a odhození. *(Kolo 2: doplněno pravidlem 49.)*
16. Chycený hráč nemůže útočit ani sbírat (chycení z 0.0.3 beze změny). *(Přepsáno v 12.5: v aréně chycení drží až do resetu.)* *(Přepsáno v `rvacka_pri_chyceni.md`: platí s výjimkou rány zblízka, pravidlo 11.)*

### Zombie po zásahu

17. Zombie má `tune_health` (výchozí 100). Zásah ubere poškození předmětu. Zdraví se neobnovuje, F4 a aktivace ho vrátí na plné.
18. *(Kolo oprav po QA, BUG-16: plížícího se hráče cítí blízký smysl jen do `tune_close_sense_sneak`; zombie je nic netušící až do konce reakční doby. Kolo 2: krok plížení (2 m) zombii na dálku neotočí, otočení za zvukem spouští jen hluk ≥ `tune_glance_min_radius`; hráč, který stojí a drží plížení, se pro blízký smysl počítá jako plížící. Uvnitř 2 m zombie krok plížení normálně slyší, to je zamýšlené riziko.)* Zásah zombie, která o hráči neví (stav `WANDER`, `INVESTIGATE` nebo `SEARCH`), má poškození × `tune_unaware_damage`. Zombie, která vstává po proměně, omámená po chycení nebo zapotácená, se počítá jako **vědomá** (bez bonusu). *(Kolo boje 2: doplněno pravidlem 57 o strop jedné rány. Ležící a vstávající zombie je vědomá.)*
19. Zásah zombii **zapotácí** na dobu podle vzorce: stojí, nehýbe se, nechytá a neotáčí se, ale dál vidí a slyší. Zároveň ji **odhodí** od hráče o vzdálenost podle vzorce (plynule za 0,15 s, zastaví se o zeď). *(Kolo 2: přepsáno pravidly 50–52. Takhle se chová zásah do trupu, hlava a nohy se liší.)* *(Odhoz: přepsáno v 12.2.)*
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
| `tune_knockback_per_impulse` | 0,03 (přepsáno v 12.2, nepoužívá se) | m/(kg·m/s) | 0–0,08 | Údery odhazují dál, víc místa na ústup. |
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
- **Odhození** = `tune_knockback_per_impulse × p × (1 − s)` (ostré věci pronikají, netlačí). *(Přepsáno v 12.2.)*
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

| Předmět | Poškoz. | Zásahů k zabití | Dosah (m) | Do zásahu (s) | Cyklus (s) | Stamina | Zapotácení (s) | Odhození (m, přepsáno v 12.2) | Hluk zásahu (m) | Výdrž (zásahů) |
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
- Židle: nejpomalejší cyklus a nejdražší stamina ze všech, poškození < 10, největší odhození, rozbije se do 4 zásahů. *(Odhození: přepsáno v 12.2, největší odhoz má pánev.)*
- Nůž: nejrychlejší cyklus ze všech, hluk zásahu ≤ 4 m a tišší než všechny kovové věci, dosah ≤ 1,0 m a kratší než páčidlo, lať i židle.
- Páčidlo: největší poškození, cyklus pomalejší než nůž, kladivo i pánev, výdrž ≥ 30.
- Pánev: nejhlasitější zásah a nejdelší zapotácení ze všech.
- Lať: největší dosah. Láhev: výdrž 1. Kýbl: nejmenší poškození.
- Pravidla 30–32 (kolo 2: 68–70) platí pro všech 8 předmětů s výchozími `tune_*`.

## 6. Mimo rozsah

- **Inventář, jídlo, pití, hlad a žízeň, „sebrat cokoliv“ z kontejnerů:** 0.0.6. Datový model je připravený (pravidlo 1), nic z toho se teď neimplementuje.
- **Zdraví, zranění, nákaza a smrt hráče, vyprostění z chycení úderem:** budoucí milník (`infikovany.md`, sekce 5). Chycení zůstává znehybnění na 2 s a prohraný pokus. *(Chycení: přepsáno v 12.5, v aréně drží až do resetu.)*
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

Pojistka pilíře: počet chycení za 5 minut zůstává 1–6 (kritérium 5 z `infikovany.md`). *(Přepsáno v 12.8.)*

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
38. Když hráč drží předmět, leží na zemi kolem něj plochá výseč dosahu: poloměr = dosah předmětu (bez tolerance), úhel = `tune_hit_arc`. Výseč míří ke kurzoru, během švihu do zamčeného směru. Při zásahu na `tune_ring_flash_time` blikne bíle. Výseč je vidět i mimo debug build. S prázdnýma rukama se nezobrazuje. *(Přepsáno v 12.3: výseč má navíc stav „připravený úder“ a „zombie v dosahu“.)*
39. Ladění: `tune_turn_speed` hráče 12 → **25**, `tune_swing_move_slow` 0,5 → **0,7**.

#### B. Výška rány (indikátor)

40. S předmětem v ruce stisk LMB začne **mířit** a úder (nápřah a švih) začne až **puštěním**. Puštění do `tune_aim_click_time` (0,15 s) od začátku míření je rychlá rána do **trupu**. Do té doby se indikátor neukáže. *(Přepsáno v 12.3: po puštění může úder počkat, až zombie vejde do dosahu.)*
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
49. S prázdnýma rukama proběhne odstrčení hned při stisku, ve směru kurzoru při stisku, bez míření a bez zón. Pravidlo 15 jinak platí beze změny. *(Přepsáno v 12.3: i odstrčení může počkat, až zombie vejde do dosahu.)*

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
    - **Trup:** trup (`spine`, `chest`, u kapsle `Visual` kolem X) se nakloní dozadu od hráče o `min(tune_react_tilt_max, tune_react_tilt_per_impulse × p)` rad a plynule se vrací do konce zapotácení. Zapotácení vzad tvoří tento náklon a existující odhození. *(Přepsáno v 12.1: amplituda z účinku rány S, platí i bez zapotácení.)*
    - **Hlava:** navíc se kost `head` zakloní o `tune_react_head_tilt` rad.
    - **Nohy bez podražení:** bližší noha se na 0,3 s podlomí (`thigh` a `shin`, u kapsle `Visual` kolem Z o 0,2 rad).
62. Kulhající zombie se při chůzi kymácí: `Visual` se naklání kolem Z v rytmu kroku s amplitudou 0,25 × (1 − kulhání) rad.

#### E. Pocit zásahu (jen při zásahu, ne naprázdno)

63. **Hit-stop.** Hráč (pohyb a časovače úderu) a zasažená zombie (pohyb, mozek, časovače, animace) se zastaví na `min(tune_hitstop_max, tune_hitstop_base + tune_hitstop_per_joule × KE × H)` s. Páčidlo to dělá asi 0,09 s, pánev 0,08, kladivo 0,07, židle 0,06 a nůž 0,04. Zbytek světa běží dál (žádné `Engine.time_scale`).
64. **Záblesk.** Zasažená zombie (model i kapsle) na `tune_hit_flash_time` s zbělá. *(Přepsáno v 12.4: barva a délka záblesku podle účinku rány S.)*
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

Pojistka pilíře: kritéria 1 a 3 ze sekce 7 platí dál (aspoň 2 pokusy bez boje, v soubojích aspoň 1 `CAUGHT`), chycení za 5 minut zůstává 1–6. *(Chycení za 5 minut: přepsáno v 12.8.)*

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

## 12. Úpravy po playtestu 3 (čitelný boj)

> **Schváleno režisérem 2026-12-16** (log „[režisér] Po playtestu 3“, 5 úprav). Podklad: `docs/playtests/2026-12-16-v0.0.2.md`, sekce „Playtest 3“. Stavba až po dokončení `zombie_honicka` (sekce 12.10). Ověřují ji testy a bot scénáře O1–O5 z `game/tests/bot_scenarios.json` (`docs/playtests/scenare.md`).
> **Přepisuje:** vzorec odhození (4b, pravidlo 19, `tune_knockback_per_impulse`), pořadí „židle má největší odhození“ (sekce 5), pravidla 10, 16, 38, 40, 49, trupovou část 61 a 64, chycení v sekci 6 a pojistku „chycení za 5 minut“ v sekcích 7 a 11.7. Na původních místech je poznámka „přepsáno v 12.x“. Poškození, cykly, dosahy ani pravidla 68–70 se nemění.

Záměr (Tomáš, playtest 3): „obrana se blbě používá, to samé útok.“

Co ukázal záznam (35 úderů, 15 zásahů, 1 zabití, 6 chycení):
- Polovina zásahů je bez reakce. Odolnost 0,8 s je delší než švih (~0,5 s), proto zásah zombii nezapotácí a nic se nestane.
- Odhoz 0,22 m nedá žádný prostor.
- Údery začínají 1,3–2,9 m od zombie, ale dosah je ~1,2 m.
- Kbelík dává 1,3 poškození a hráč nemá jak poznat, že je k ničemu.
- Chycení se opakuje dokola (6× za pokus).

**Cíl pro hráče:** každý zásah je vidět a slabá rána vypadá slabě. Těžká rána dá hráči krok prostoru. Když hráč klikne o chvilku dřív, rána přijde ve chvíli, kdy zombie dojde do dosahu. Podle nápisu pozná, čím se bránit vyplatí. Chycení znamená jasný konec a hned může zkusit znovu. Zombie přitom nezpomalí a boj zůstává nouzový (pilíř 2).

**Dvě míry síly rány** (definice pro celou sekci 12):
- **Tvrdost rány E** = `clamp(KE × H / tune_knockback_energy_ref, 0, 1)`. Udává, jak rána zatlačí: odhoz (12.2). Zvuk, hit-stop a otřes už na `KE × H` stojí (pravidla 63, 65, 67).
- **Účinek rány S** = `clamp(poškození / tune_strong_hit_damage, 0, 1)`. Poškození je skutečně ubrané, tedy po všech násobičích a stropech (57). Udává, jak rána bolí: cuk (12.1), záblesk a nápisy (12.4).

Míry jsou dvě, protože fyzika a čitelnost se tu rozcházejí. Nůž netlačí (E 0,20), ale bolí (S 0,47).

### 12.1 Zásah cukne vždy, i při odolnosti

**Pravidla**

74. Každý nezabíjející zásah zombii **cukne**: `Visual` (kapsle i model) se nakloní dozadu od útočníka o `tune_flinch_min + (tune_flinch_max − tune_flinch_min) × S` rad a za `tune_flinch_time` s se plynule vrátí. Platí i během zapotácení, odolnosti a výpadu.
75. Cuk je jen obraz. Nemění pozici, rychlost, směr, stav mozku, výpad ani žádný časovač zombie (zapotácení, odolnost, reakční dobu, stopu z `zombie_honicka`). Při zásahu zombii zastaví jen hit-stop (pravidlo 63), jako dnes.
76. Zásah, který zároveň zapotácí, použije větší ze dvou náklonů, tedy cuk, nebo náklon zapotácení (`STAGGER_TILT` 0,35 rad). Návrat pak řídí zapotácení jako dnes.
77. Bez cuku jsou zabíjející zásah (pravidlo 22), zásah do vstávající zombie po proměně a v B zásah do ležící zombie (58–59). U nich je reakcí jen záblesk.
78. Trupová reakce pravidla 61 (kolo 2B) použije amplitudu z pravidla 74 místo `tune_react_tilt_per_impulse × p`. Kosti hlavy a nohou zůstávají podle 61.

**Laditelná čísla** (uzel `Zombie`, `tune_strong_hit_damage` na `Melee`)

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_strong_hit_damage` | 40 | HP | 20–60 | Stejná rána působí slaběji: menší cuk, šedší záblesk a slabší slovo síly. |
| `tune_flinch_min` | 0,08 | rad | 0–0,2 | I nejslabší rána je víc vidět (kbelík přestane vypadat „k ničemu“). |
| `tune_flinch_max` | 0,35 | rad | 0,15–0,6 | Silné rány zombii zakloní víc. |
| `tune_flinch_time` | 0,18 | s | 0,08–0,4 | Cuk trvá déle a je čitelnější, při rychlých ranách se slévá. |

Cuk podle předmětu (vědomá zombie, trup): páčidlo 0,35, kladivo 0,22, nůž 0,21, lať 0,16, pánev 0,15, židle 0,14, láhev 0,13, kýbl 0,09 rad.

**Ověření**
- Test `test_melee.gd`, `flinch_angle(S, params)`: pro S = 0 vrací `tune_flinch_min` a pro S = 1 `tune_flinch_max`, roste monotónně. `flinch_envelope(t, time)` je 1 v t = 0 a 0 od `t ≥ time`.
- Test pilíře `test_melee.gd`: zásah během odolnosti (`resolve_hit` s `immunity_left > 0`) vrátí `staggered = false`, nezmění `immunity_left` ani `stagger_left` a výsledné `HitInfo.knockback_applied` je 0.
- Bot O2 (nůž, cyklus 0,38 s < odolnost 0,8 s): v záznamu má **100 %** nezabíjejících zásahů reakci `stagger` nebo `flinch` (baseline asi 50 %).
- Bot O1 a O2: průměrná doba, kdy zombie po zásahu stojí (zapotácení + hit-stop), se proti baseline nezvýší o víc než 5 %. Cuk zaváhání neprodlužuje.

### 12.2 Odhoz podle síly rány

**Pravidla**

79. Odhození zásahem do trupu = `tune_knockback_min + (tune_knockback_max − tune_knockback_min) × E × (1 − s)` m. Vzorec přepisuje odhození v 4b. Ostré věci dál pronikají a netlačí, proto `(1 − s)`. Odstrčení (`tune_shove_knockback` 1,2 m) se nemění.
80. Odhoz nastane jen se zapotácením (pravidla 19 a 20). Zásah během zapotácení nebo odolnosti neodhodí, jen cukne (74). Násobiče zón (50 hlava × `tune_head_knockback`, 52 nohy 0) se použijí až po vzorci 79, takže hlava může být pod `tune_knockback_min`. Odhoz trvá jako dnes 0,15 s a zastaví se o zeď.
81. **Test pilíře.** Odhoz nikdy nekoupí víc času než polovinu odolnosti: `max(tune_knockback_max, tune_shove_knockback) / tune_chase_speed ≤ 0,5 × tune_stagger_immunity`. Výchozí hodnoty dávají 1,2 / 4,5 = 0,27 s ≤ 0,4 s. Zombie, kterou zásah zapotácí a odhodí, tak má po zapotácení vždy okno, ve kterém ji nic nezastaví a může chytit. Hráč si odhozem nekoupí bezpečné kroužení.

**Odhoz podle předmětu** (trup, výchozí `tune_*`; dřív → teď, m):

| Předmět | E | dřív | teď |
|---|---|---|---|
| Páčidlo | 0,95 | 0,5 | **0,63** |
| Pánev | 0,77 | 0,6 | **0,68** |
| Kladivo | 0,55 | 0,2 | 0,53 |
| Židle | 0,46 | 1,0 | 0,53 |
| Lať | 0,41 | 0,4 | 0,49 |
| Láhev | 0,23 | 0,2 | 0,40 |
| Kýbl | 0,08 | 0,2 | **0,34** |
| Nůž | 0,20 | 0,0 | **0,31** |

Tvrdá rána odhodí 0,6–0,7 m, slabá asi 0,3 m (záměr režiséra). Kladivo z playtestu odhodí 0,53 m místo 0,22 m. Židle přijde o největší odhoz (otázka 3 v 12.11) a největší ho teď má pánev.

**Laditelná čísla** (uzel `Melee`)

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_knockback_min` | 0,3 | m | 0–0,5 | Každá rána, i kbelíkem nebo nožem, dá kus prostoru. |
| `tune_knockback_max` | 0,8 | m | 0,5–1,2 | Tvrdé rány (páčidlo, pánev) odhodí dál. Nad 1,8 m padá test 81. |
| `tune_knockback_energy_ref` | 110 | J | 60–200 | Plného odhozu dosáhne jen tvrdší rána, středně silné věci odhodí méně. |

`tune_knockback_per_impulse` se přestane používat (sekce 4). Vzorec zapotácení na hybnosti `p` stojí dál.

**Ověření**
- Test `test_items.gd`: tabulka výše s tolerancí 0,02 m. Pánev a páčidlo ≥ 0,6, nůž a kýbl ≤ 0,35 a pánev má největší odhoz z 8 předmětů. Pořadí v sekci 5 se upraví.
- Test pilíře 81 v `test_melee.gd` s výchozími hodnotami. Druhý test: při `tune_knockback_max` 1,9 nerovnost neplatí, takže hlídá i ladění.
- Bot O1 (páčidlo): medián skutečného odhozu (`knockback_applied`, včetně zastavení o zeď) při zapotácujícím zásahu je ≥ 0,55 m. Bot O2 (nůž): ≤ 0,35 m.
- Bot O5 (úder a útěk): podíl `ESCAPED` po zásahu je aspoň jako baseline. Bot O1: v ≥ 30 % pokusů `KILLED` zombie aspoň jednou začne výpad (13a), tedy zabití není bez rizika.

### 12.3 Připravený úder a rozsvícený kruh dosahu

**Pravidla**

82. Když má úder začít (stisk v A, puštění v B, konec cyklu u zapamatovaného kliknutí) a v kuželu ±`tune_hit_arc`/2 od zamčeného směru není živá zombie do dosahu + `tune_reach_tolerance`, ale je do dosahu + tolerance + `tune_ready_range`, úder **počká** (připravený úder). Bez zombie v rozšířeném dosahu švihne hned jako dnes.
83. Připravený úder švihne v prvním snímku, kdy odhad vzdálenosti v okamžiku zásahu `d − v_c × čas do zásahu` je ≤ dosah + tolerance. Značení: `d` je vzdálenost nejbližší zombie v kuželu, `v_c` rychlost, kterou se k hráči přibližuje (≥ 0). Zombie, která stojí, tedy nezpůsobí předčasný švih.
84. Nejpozději po `tune_ready_max` s (0,4) švihne úder i bez splnění 83. Zásah se pak vyhodnotí normálně podle 37: buď trefí, nebo jde naprázdno.
85. Směr zůstává zamčený od kliknutí nebo puštění (35), zbraň se nedotáčí na zombii. Tělo míří zamčeným směrem a hráč se během čekání pohybuje rychlostí × `tune_swing_move_slow`. Zóna z B (rozhodnutá puštěním) se nemění.
86. Čekání nic nestojí. Staminu, počet úderů (BUG-22, `melee_swing_started`) a začátek cyklu počítá až začátek švihu. Chycení, sebrání (`E`) a upuštění (`G`) čekání zruší bez úderu a nic se nezapočítá. Další stisk během čekání se zahodí.
87. **Test pilíře.** Čekání nezkracuje cyklus. Mezi začátky dvou švihů uplyne vždy aspoň cyklus (u unaveného úderu prodloužený, pravidlo 14) a čekání se do cyklu nezapočítává.
88. Odstrčení s prázdnýma rukama čeká stejně (dosah `tune_shove_reach`).
89. Výseč dosahu (38) má tyto stavy:
    - **normální:** světle šedá, alfa 0,25 (jako dnes)
    - **zombie v dosahu:** v kuželu je živá zombie do dosahu + tolerance, výseč je jasnější (alfa 0,45)
    - **připravený úder čeká:** žlutá, alfa 0,5
    - **zásah:** bílé bliknutí podle 38

    Když platí víc stavů najednou, vyhraje ten níž v seznamu. Stav „zombie v dosahu“ se ukazuje i bez kliknutí, takže hráč vidí, kdy má smysl udeřit.

**Laditelná čísla** (uzel `Melee`)

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_ready_range` | 1,8 | m | 0,5–2,5 | Připravený úder počká i na vzdálenější zombii, víc „brzkých“ kliknutí se změní v zásah. |
| `tune_ready_max` | 0,4 | s | 0,2–0,6 | Hráč smí kliknout dřív, ale ruka déle visí v nápřahu. Nad 0,5 s působí ovládání líně. |

Výchozí 1,8 m je zhruba dráha zombie za 0,4 s (4,5 m/s). Pokryje kliknutí z playtestu (1,3–2,9 m): kladivo má dosah s tolerancí 1,23 m a 1,23 + 1,8 = 3,03 m. Příklad: kladivo (0,29 s do zásahu) proti zombii v CHASE švihne při d ≤ 1,23 + 4,5 × 0,29 = 2,54 m.

**Ověření**
- Test `test_melee.gd`, `ready_decision(d, v_c, time_to_hit, reach, tol, ready_range, waited, ready_max) -> int` (`SWING_NOW`, `WAIT`, `SWING_TIMEOUT`):
  - zombie v dosahu → `SWING_NOW`
  - d = 2,9 a v_c = 4,5 (kladivo) → `WAIT`, při d = 2,5 → `SWING_NOW`
  - stojící zombie ve 2 m → `WAIT` až do `waited ≥ 0,4`, pak `SWING_TIMEOUT`
  - d = 3,5 (mimo rozšířený dosah) → `SWING_NOW`
- Test pilíře 87: simulace 10 kliknutí po sobě s čekáním a bez něj. Rozestup začátků švihů je vždy ≥ cyklus.
- Bot: nové varianty `O1e` a `O2e` (kopie O1 a O2 s parametrem kroku `fight` `"click_dist": [1.3, 2.9]`: bot klikne, když je zombie v náhodné vzdálenosti z rozmezí, jako člověk v playtestu 3). Poměr zásahů ≥ 60 % (playtest 43 %). Baseline stejných variant na sestavení bez 12.3 slouží k porovnání.
- Bot O1–O5 bez změny: poměr zásahů nesmí klesnout proti baseline o víc než 5 procentních bodů.

### 12.4 Síla předmětu je čitelná při sebrání i při zásahu

**Pravidla**

90. Po dokončení sebrání (5) se nad hráčem na `tune_pickup_label_time` s ukáže nápis se jménem předmětu a slovem síly, např. „PÁČIDLO · síla: velká“. Slovo určuje podíl poškození do trupu vědomé zombie a `tune_health`:
    - ≥ `tune_strength_strong`: „velká“
    - ≥ `tune_strength_medium`: „střední“
    - ≥ `tune_strength_weak`: „malá“
    - jinak „skoro žádná“

    Počítá to čistá funkce ze statistik. Nápis je vidět i mimo debug build.
91. (P2) Pod slovem síly je jeden řádek s nejvýš dvěma nápadnými vlastnostmi v tomto pořadí přednosti:
    - „křehké“: výdrž ≤ 3
    - „omráčí“: zapotácení ≥ 1,5 s
    - „hlučné“: hluk zásahu ≥ 10 m
    - „tiché“: ≤ 4 m
    - „odhodí“: odhoz ≥ 0,6 m
    - „dlouhé“: dosah ≥ 1,5 m

    Prahy jsou konstanty v kódu.
92. Popisek předmětu na zemi („E: vzít pánev“, pravidlo 8) se nemění (otázka 1 v 12.11).
93. Záblesk zásahu (přepisuje 64) má barvu `lerp(šedá 0,55, bílá, S)` a trvá `tune_hit_flash_time × (0,5 + 0,5 × S)` s. Slabá rána blikne krátce a šedě, silná dlouho a bíle.
94. (P2) Zásah, který ubere méně než `tune_weak_hit_damage`, ukáže nad zombií na `tune_weak_label_time` s šedý nápis „slabé“. Hodnota 0 nápis vypne.
95. Zvuk (67) se nemění: hlasitost už roste s `KE × H`. Test hlídá, že zásah kbelíkem je o ≥ 15 dB tišší než páčidlem (−22,4 proti −4,0 dB).

**Síla podle předmětu** (výchozí `tune_*`):

| Předmět | Poškoz. / `tune_health` | Slovo | Vlastnosti (P2) | S | Záblesk |
|---|---|---|---|---|---|
| Páčidlo | 0,47 | velká | hlučné · odhodí | 1,00 | bílý |
| Kladivo | 0,21 | velká | – | 0,52 | světle šedý |
| Nůž | 0,19 | střední | tiché | 0,47 | světle šedý |
| Lať | 0,12 | střední | dlouhé | 0,31 | šedý |
| Pánev | 0,10 | střední | omráčí · hlučné | 0,25 | šedý |
| Židle | 0,09 | malá | křehké · omráčí | 0,22 | šedý |
| Láhev | 0,08 | malá | křehké | 0,20 | šedý |
| Kýbl | 0,01 | skoro žádná | tiché | 0,03 | tmavě šedý, krátký |

Až kolo 2B sníží poškození do trupu (log 2026-12-16, „trupem 4–5 ran“), slova se přepočítají sama. Prahy se pak doladí tak, aby páčidlo zůstalo „velká“.

**Laditelná čísla** (uzel `Melee`, `tune_weak_*` na `HitFeel`)

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_pickup_label_time` | 2,0 | s | 0–4 | Nápis po sebrání zůstane déle, víc překáží v boji. 0 = vypnuto. |
| `tune_strength_strong` | 0,2 | × `tune_health` | 0,15–0,4 | Méně předmětů je „velká“. |
| `tune_strength_medium` | 0,1 | × `tune_health` | 0,05–0,2 | Víc předmětů spadne do „malá“. |
| `tune_strength_weak` | 0,03 | × `tune_health` | 0,01–0,08 | Víc předmětů je „skoro žádná“. |
| `tune_weak_hit_damage` (P2) | 5 | HP | 0–15 | Nápis „slabé“ se ukáže i u silnějších ran (pánev a židle unavené). |
| `tune_weak_label_time` (P2) | 0,6 | s | 0–1,5 | Nápis „slabé“ zůstane déle. 0 = vypnuto. |

**Ověření**
- Test `test_items.gd`: `strength_word` pro 8 předmětů podle tabulky, `item_traits` (P2) podle tabulky a pořadí přednosti.
- Test `test_melee.gd`: `flash_color(S)` je šedá pro S = 0 a bílá pro S = 1, délka záblesku je monotónní. Rozdíl hlasitosti kbelíku a páčidla je ≥ 15 dB (`HitFeelLogic`).
- Bot O1, O2 a O3: záznam obsahuje událost `item_label` s textem „PÁČIDLO · síla: velká“, „NŮŽ · síla: střední“ a „ŽIDLE · síla: malá“.
- Čitelnost změří jen člověk (12.8).

### 12.5 Chycení = konec pokusu

> Platí jen pro `grab_mode` 0 (`TurnScenario`, bot scénáře H1, O1, O1z, V1z). Výchozí režim 1 je rvačka podle `rvacka_pri_chyceni.md`. Přepínač `grab_ends_attempt` nahradil `grab_mode` (0 = chycení drží do resetu, 1 = rvačka, 2 = stará zástupná 2 s).

**Pravidla**

96. V arénovém scénáři (`TurnScenario`) chycení ukončí pokus. Zombie hráče drží až do F4 nebo Shift+F4 a `tune_grab_duration` se nepoužije. Hráč se nehýbe, neútočí a nesbírá. Omámení po chycení ani hledání po chycení v aréně nenastane.
97. Při chycení se uprostřed obrazovky ukáže nápis „CHYCEN – F4 / Shift+F4“ (`Label` v HUD), i mimo debug build. Reset ho skryje.
98. Další zombie (F5) dál vidí a honí. Druhé chycení držícího hráče se nepočítá a výsledek pokusu zůstává první `CAUGHT` (28).
99. Mimo arénový scénář platí chycení z 0.0.3 beze změny (pustí po `tune_grab_duration`). Úprava je přepínač scénáře, ne změna zombie, takže kód omámení po chycení (`zombie_honicka`, BUG-4) zůstává pro budoucí milníky.

**Laditelná čísla:** žádná nová. Přepínač `grab_ends_attempt` (výchozí true) je `@export bool` na `TurnScenario`, ne `tune_*` (panel F1 ukazuje jen čísla).

**Ověření**
- Test (`test_neighbour.gd` nebo `test_zombie.gd`): čistá funkce `Brain.grab_released(time_left, hold) -> bool` vrací při `hold = true` vždy false a při `hold = false` true, když `time_left ≤ 0`.
- Bot: nová varianta `O4h` (kopie O4 s `"end_on_outcome": false`, limit 20 s). Po `CAUGHT` je počet `player_grabbed` za pokus 1 a hráč se do konce limitu neposune o víc než 0,1 m.
- Bot O1–O5: žádný pokus nemá víc než 1 chycení (playtest 3: 6).

### 12.6 Pilíř 2: porovnání s testy 30–32 a 68–70

| Test | Platí dál? | Proč |
|---|---|---|
| 30 / 68: min. 3 zásahy | ano | Žádná úprava nemění poškození ani strop 57. |
| 31 / 69: žádná jediná rána | ano | Totéž. |
| 32 / 70: zabití ≥ 2 s | ano | Vzorec počítá cyklus a čas do zásahu. Připravený úder přidává jen čekání ≥ 0 a cyklus nezkracuje (87). Cuk nemění časovače (75). Větší odhoz zombii vzdálí, takže skutečný čas zabití se prodlouží. |

Nové testy pilíře: 75 (cuk nemění pohyb ani časovače), 80 (při odolnosti bez odhozu), 81 (odhoz < polovina odolnosti) a 87 (čekání nezkracuje cyklus).

Co úpravy pro pilíř hlídají:
- Cukání při odolnosti zaváhání neprodlouží (pravidla 75 a 80, bot 12.1).
- Odhoz nevede k zabití bez rizika (test 81, bot O1: výpad před zabitím, V1).
- Připravený úder není automatická obrana: směr je zamčený a čeká nejvýš 0,4 s, pak švihne, i když to znamená máchnutí naprázdno se staminou a cyklem.
- Poškození se v této sekci nemění. Snížení poškození do trupu podle logu 2026-12-16 patří do kola 2B.

### 12.7 Mimo rozsah

- Čísla poškození nad hlavou, pruh zdraví zombie mimo F3, výsledkové nápisy pro `KILLED`, `ESCAPED` a `UNNOTICED`.
- Odhoz během odolnosti, automatické natočení na cíl (aim assist), dotáčení směru během čekání.
- Změna poškození, cyklů a dosahů (snížení do trupu je kolo 2B).
- Nové modely, animační klipy a zvukové soubory (pravidlo „nejdřív zábava“). Cuk je náklon `Visual`, nápisy jsou `Label`.
- Vyproštění z chycení, zdraví a smrt hráče (sekce 6, budoucí milník).
- Nic z „Co NEDĚLÁME“ v GDD se nedotýká.

### 12.8 Jak poznáme, že je to zábavné

Otázka pilotu: **zůstává útěk a úkryt hlavním nástrojem, když je boj čitelný?**

**Bot.** O1–O5 a varianty O1e, O2e a O4h, 20 opakování. Porovnává se s baseline na sestavení po `zombie_honicka` a před sekcí 12.
1. **Zásah je vidět:** v O1–O3 má 100 % nezabíjejících zásahů reakci (`stagger` nebo `flinch`).
2. **Rána dá prostor:** medián odhozu v O1 je ≥ 0,55 m a v O2 ≤ 0,35 m.
3. **Brzké kliknutí trefí:** poměr zásahů v O1e a O2e je ≥ 60 %.
4. **Pilíř drží:**
   - podíl `KILLED` v O1 nevzroste proti baseline o víc než 15 procentních bodů
   - v ≥ 30 % zabití v O1 zombie aspoň jednou začne výpad
   - V1 (dvě zombie) skončí `CAUGHT` v ≥ 90 %
   - O4 nikdy `KILLED`
5. **Chycení je konec:** O4h má 1 chycení na pokus a O1–O5 nemají žádný pokus s víc chyceními.

**Režisér** (5 pokusů, F4 / Shift+F4, sleduj se F2):
- Poznáš po prvním zásahu kbelíkem bez F3, že je k ničemu?
- Je každý zásah vidět? Působí odolnost zombie jako „necítí bolest“, nebo jako chyba?
- Když klikneš o chvilku dřív, přijde rána ve správnou chvíli? Nebo máš pocit, že hra hraje za tebe?
- Je konec po chycení jasný a chceš hned zkusit znovu?

Pojistka pilíře (přepisuje „chycení za 5 minut 1–6“ ze sekcí 7 a 11.7): z 5 pokusů hráč aspoň ve 2 boji uteče nebo se schová a v soubojích je aspoň 1 `CAUGHT`. Chycení se teď počítá po pokusech, nejvýš 1 na pokus.

### 12.9 Rozsah a priority (1,5–2 dny)

**P1 (1,5 dne):**
- 12.1 cuk, 74–78 (0,25 dne)
- 12.2 odhoz, 79–81 a testy (0,25 dne)
- 12.3 připravený úder, 82–88 a stav výseče „čeká“ (0,5 dne)
- 12.4 nápis síly, 90, a záblesk, 93 (0,25 dne)
- 12.5 chycení, 96–99 (0,25 dne)

**Měření (0,5 dne):**
- záznam zásahu nese `reaction`, `knockback_applied` a `effect`
- nové události `lunge_started`, `ready_wait` a `item_label`
- parametr bota `click_dist`, varianty O1e, O2e a O4h
- baseline a běh po změně
- `CHANGELOG.md`

**P2 (0,5 dne, jen když zbyde čas):**
- vlastnosti na nápisu (91)
- nápis „slabé“ (94)
- stav výseče „zombie v dosahu“ (89)

**Když se nestíhá, odložit v tomto pořadí:**
1. P2 celé
2. F3 doplňky (12.12)
3. barva záblesku, ponechat jen délku podle S

**Nevynechává se:** 74–76, 79–81, 82–87, 90 a 96–97. Bez nich se žádný z pěti nálezů playtestu neopraví.

### 12.10 Překryv se `zombie_honicka`

- **Zombie po zásahu ví, kde je útočník.** Už to dělá kód honičky: `Hunt.chase_on_hit` a `_chase_attacker` při každém zásahu nastaví `last_known` na útočníka a zruší omámení. Sekce 12 to nepřidává ani nemění. Cuk při odolnosti volá `take_hit` stejně, takže cíl honičky se aktualizuje i bez zapotácení. To je v pořádku, zombie o hráči ví a pilíř to nemění.
- **Hit-stop** zastaví i časovač stopy (honička 11). Cuk nepřidává další zastavení (75).
- **Chycení = konec (12.5).** V aréně se nepoužijí: omámení po chycení (honička 5 a 17, BUG-4), střed hledání po chycení bez směru (honička 13) a zesílení sluchu vypnuté při omámení. Kód a jednotkové testy honičky zůstávají (99). Bot scénáře honičky končí prvním výsledkem, takže se jich to netýká.
- **Kmitání SEARCH ↔ INVESTIGATE** u hráče (playtest 3) opraví programátor honičky. Baseline O1–O5 se proto pouští až po té opravě, jinak by kmitání zkreslilo poměr zásahů.
- **Předpověď pozice** (honička 3): po odhozu a zapotácení míří zombie na předpokládané místo hráče. Větší odhoz tak neznamená, že ztratí stopu.

### 12.11 Otevřené otázky pro režiséra

1. **Síla už na popisku na zemi?** Nápis teď přijde až po sebrání (záměr). Chceš slovo síly i v popisku „E: vzít kýbl“? **Doporučuji ne:** před sebráním má hráč odhadovat selským rozumem (sekce 7, kritérium 4) a nápis po sebrání ho jen potvrdí.
2. **Nápis „slabé“ u slabé rány (P2):** stačí, že slabá rána vypadá slabě (malý cuk, šedý záblesk, tichý zvuk), nebo chceš i text? **Doporučuji začít s textem**, pro test, jestli to hráč bez něj pozná, ho jde vypnout (`tune_weak_label_time` = 0).
3. **Židle a odhoz:** podle síly rány odhodí židle 0,53 m místo 1,0 m a největší odhoz má pánev. Původní představa byla „židle je pomalá, ale odhodí“. Vadí ti to? Alternativou je odhoz z hybnosti (židle 1,0, ale kladivo jen 0,3 m, tedy skoro jako v playtestu). **Doporučuji sílu rány**, protože opravuje hlavní nález s kladivem.
4. **Výsledkové nápisy:** stačí „CHYCEN“, nebo chceš stejně jasný konec i pro zabití a útěk? **Doporučuji jen CHYCEN.** Ostatní výsledky nekončí hru a hráč pokračuje.

### 12.12 Technické poznámky (rozhodnuto týmem, po schválení zapsat do `docs/decisions/log.md`)

- **Čistá logika:**
  - `MeleeLogic`: `hit_effect(damage, ref) -> float` (S), `hit_hardness(ke_h, ref) -> float` (E), `flinch_angle(s, params)`, `flinch_envelope(t, time)`, `ready_decision(...)` (enum `ReadyStep`).
  - `WeaponStats`: `knockback(ke, h, sharpness, params)` (nahrazuje starý výpočet v `compute`), `strength_word(frac, params) -> String`, `item_traits(stats) -> PackedStringArray`.
  - `HitFeelLogic`: `flash_color(s)`, `flash_time(s, base)`.
  - Testy patří do `test_melee.gd` a `test_items.gd`.
- **`HitInfo`** dostane pole `effect` (S), `hardness` (E), `reaction` (`&"stagger"`, `&"flinch"`, `&"none"`) a `knockback_applied`. Zombie je doplní v `take_hit` jako `stagger_applied`.
- **Cuk:** `Zombie._flinch_left` a `_flinch_angle`, náklon `Visual.rotation.x` jako `max(cuk, zapotácení)` v `_process`, bez vlivu na `_physics_process`. Kapsle i model jdou přes stejný `Visual`.
- **Připravený úder:** stav `READY_WAIT` v `Melee` (zamčený směr, `waited`). Rychlost přibližování `v_c` = −d(vzdálenost)/dt z posledních dvou snímků. Výseč dostane `ReachArc.set_state(state)` s enum `{ NORMAL, IN_REACH, READY, FLASH }` a barvy jsou konstanty.
- **Nápisy:** `PickupLabel` a `WeakHitLabel` jsou `Label` v HUD `CanvasLayer`, umístěné přes `camera.unproject_position()` (vzor indikátoru 11.10). `CaughtLabel` je `Label` uprostřed HUD. Všechno jen greybox text, bez nových fontů.
- **Chycení:** `TurnScenario.grab_ends_attempt` předá zombii `hold_grab = true` při `start` a `restart`. `Zombie` v `ATTACK` při `hold_grab` neodpočítává `_attack_time_left` a `Player.grab(INF)`. Reset volá existující `_reset_brain()` a hráčovo uvolnění.
- **Záznam a bot:** `RunRecorder` zapisuje u zásahu `reaction`, `knockback_applied` a `effect` a nové události `lunge_started`, `ready_wait` (doba) a `item_label` (text). `bot_runner.gd` krok `fight` dostane nepovinný `click_dist` [min, max]. `analyze_runs --by-scenario` počítá podíl zásahů s reakcí, medián odhozu, poměr zásahů, výpady před zabitím a chycení na pokus. Varianty O1e, O2e a O4h se přidají do `bot_scenarios.json` a `scenare.md`.
- **F3** navíc ukazuje nad zombií „CUK“ (0,3 s) a u hráče „ČEKÁ x s“ při připraveném úderu.

## 13. Kolo 2B: zóny a sražení (schváleno režisérem 2026-12-16)

Podklad: hraní hřiště 2026-12-16. Tomáš: „nemám moc šanci je ubít nebo zabít“ a „když ho fláknu do hlavy, můžu ho srazit na zem, vůbec tam nemáme zaměřování hlava, trup, nohy“. Bot to potvrzuje: páčidlo proti jedné zombii (O1) 0 zabití z 20. Pilíř 2 říká, že sebevražda je **víc než jedna** zombie. S jednou má být šance.

Staví se část B ze sekce 11 (pravidla 40–62, 68–73, čísla 11.4 a 11.5, priority 11.8) s těmito změnami:

### 13.1 Rána do hlavy sráží (změna režiséra)

100. *(Doplňuje 50.)* Zásah do **hlavy** s hybností `p ≥ tune_head_knockdown_impulse` (výchozí 15 kg·m/s, rozmezí 8–30) zombii **srazí na zem**. Pád, ležení a vstávání jsou stejné jako u podražení (pravidla 58–60).
    - Srazí: páčidlo, židle, pánev, lať. Nesrazí: nůž, kladivo, láhev, kýbl. Ty do hlavy jen omráčí (pravidlo 50).
    - Sražení a podražení sdílí odolnost `tune_down_immunity` (pravidlo 60): po vstání ji ani rána do hlavy znovu nesrazí, jen omráčí.
    - Ležící zombii znovu srazit nejde (pravidlo 59).
    - Měření a F3 rozliší „podražení“ (nohy) a „sražení“ (hlava). `Events.zombie_tripped(zombie)` dostane druhý parametr `zone`.

### 13.2 Trup 4–5 ran, hlava 3 (připomínka rozhodnutí z 2026-12-16)

101. Poškození do trupu se sníží tak, aby vědomou zombii zabil páčidlem trup za 4–5 zásahů a hlava za 3 (log 2026-12-16, schválení kola 2). Hlava má být znatelně nejúčinnější. Prahy slov síly (sekce 12.4) se přepočítají tak, aby páčidlo zůstalo „velká“.

### 13.3 Jedna zombie jde porazit, dvě ne (cíl pro bota)

102. Nové varianty bota v `bot_scenarios.json` (stejné rozestavení jako O1 a V1, 20 opakování):
    - **O1z** (páčidlo, jedna zombie, míří: nohy nebo hlava → dorazit ležící do hlavy): zabití v **40–60 %** pokusů.
    - **O1** (páčidlo, jen rychlé rány do trupu): zabití nejvýš 20 %. Bez míření se vyhrát nemá.
    - **V1z** (dvě zombie, stejná taktika jako O1z): chycen v **≥ 90 %** pokusů.
    - H1, S1–S9 a P6 beze změny proti poslednímu běhu.
103. Když cíl 102 nevyjde, ladí se jen v mezích pilíře (pravidla 68–70): `tune_down_time`, `tune_head_knockdown_impulse`, `tune_trip_impulse`, `tune_get_up_time`. Pravidla 68–70 se nemění.

### 13.4 Navázání na sekci 12

104. Puštění tlačítka spustí úder do vybrané zóny. Když zombie ještě není v dosahu, úder počká jako připravený úder (12.3) a zónu si pamatuje.
105. Cuk (12.1) a odhoz (12.2) platí i se zónami. Sražení a podražení cuk nahrazuje pádem.

### 13.5 Jak poznáme, že je to zábavné

Platí kritéria 11.7. Navíc: Tomáš na hřišti aspoň jednou porazí jednu zombii tak, že ji srazí nebo podrazí a dorazí, a aspoň jednou ho při pokusu o totéž chytí druhá zombie.

### 13.6 Čísla po stavbě (přepisují tabulky 11.4 a 11.5)

- `Melee.tune_damage_scale` 0,3 → **0,18** (páčidlo do trupu vědomé zombie 28,3 = 4 zásahy, hlava se stropem 48 = 3). `tune_strong_hit_damage` 40 → **24**, `HitFeel.tune_weak_hit_damage` 5 → **3** ve stejném poměru (pravidlo 101).
- `Zombie.tune_down_time` 2,5 → **3,0**, `tune_get_up_time` 0,6 → **1,0** (pravidlo 103: se starými hodnotami bot O1z zabil 0/20, s novými 11/20).
- Vynechány kostní reakce (11.8 bod 2) a třísky (bod 3), tedy bez `tune_react_tilt_max`, `tune_react_tilt_per_impulse` a `tune_react_head_tilt`.
- Bot 20 opakování: O1 0/20 zabití, O1z 11/20 (55 %), V1z chycen 20/20, H1, S8 a P6 beze změny. Detail `docs/playtests/runs/bots/2026-12-16_kolo2b/vysledky.md`, záznamy v logu 2026-12-16 `[programátor] Kolo 2B`.

## 14. Zjednodušení míření: nápřah a kopnutí místo pruhu (schváleno režisérem 2026-12-16)

Podklad: hraní kola 2B. Tomáš: „přijde mi to hrozně překombinované, mám z toho nervy jen z playtestu“. Na jednu ránu hráč hlídal směr, vzdálenost, ujíždějící značku, třes a výpad zombie. Ujíždějící pruh tahá oči od zombie k postavě. Hráč se má rozhodovat **co** udělá a **kdy**, ne trefovat značku.

### 14.1 Ovládání

106. *(Přepisuje 40–44 a 47.)* Ukazatel výšky (pruh, značka, třes, strach v míření) se **ruší**.
107. **Levé kliknutí** (puštění do `tune_aim_click_time`) = rychlá rána do **trupu** jako dnes (pravidla 10–12, 12.3 připravený úder).
108. **Podržet levé** = **nápřah do hlavy**. Nabíjí se `tune_heavy_charge_time` (výchozí 0,5 s × (1 + `tune_heavy_charge_inertia` × I_tot)). Hráč vidí jen jednoduchý stav nabití (např. výseč dosahu se plní nebo změní barvu), žádnou pohyblivou značku.
    - Puštění po plném nabití = rána do **hlavy** (účinky pravidla 50 a 100: silná rána srazí).
    - Puštění před plným nabitím = rána do trupu (jako kliknutí, nic se neztratí).
    - Během nápřahu jde hráč pomaleji (`tune_aim_move_slow`) a zombie ho může chytit. Chycení, E a G nápřah zruší.
    - Plně nabitý nápřah jde držet libovolně dlouho (čeká na zombii) a připravený úder z 12.3 platí.
109. **Pravé kliknutí** = **kopnutí do nohou** (nová akce `kick` v `InputActions`, pravé tlačítko myši). Jde s předmětem v ruce i s prázdnýma rukama.
    - Nápřah `tune_kick_windup`, zotavení `tune_kick_recovery`, dosah `tune_kick_range`, stojí staminu `tune_kick_stamina` a dělá hluk jako úder.
    - Účinek jako zásah do nohou (pravidla 52–54): malé poškození `tune_kick_damage`, kulhání a podražení, když hybnost `tune_kick_impulse` ≥ `tune_trip_impulse` a zombie nemá odolnost (pravidlo 60).
    - Kopnutí do ležící zombie nedělá nic navíc (jen poškození).
110. **Ležící a vstávající zombie** dostane každou ranou předmětem zásah do **hlavy** bez nápřahu (dorazit shora). Strop pravidla 57 (0,48) platí dál.

### 14.2 Co zůstává

- Zóny a jejich účinky (50–57), sražení ranou do hlavy (100), kulhání, pád, ležení a vstávání (58–62), trup 4 rány / hlava 3 (101).
- Pilíř 2 a testy 68–70 (min. 3 zásahy, žádná jediná rána nezabije, zabití ≥ 2 s). Do času zabití se počítá nabití nápřahu.
- F3 a měření (72–73), bez hodnot míření `v`, `J`, `n`. Do F3 nad zombií přibude rozlišení „PODRAŽENA“ / „SRAŽENA“ (BUG-31).

### 14.3 Cíle bota (přepisují 102)

111. 20 opakování, stejná rozestavení:
    - **O1z** (páčidlo, jedna zombie, kopnout nebo nápřah do hlavy → dorazit ležící): zabití **40–60 %**.
    - **O1** (jen rychlé rány do trupu): zabití nejvýš 20 %.
    - **K1** (prázdné ruce, jen kopání): zabití 0 %, útěk po podražení aspoň v 1/4 pokusů (kopnutí je nástroj k útěku).
    - **V1z** (dvě zombie, taktika O1z): chycen **≥ 90 %**.
    - H1, S8 a P6 beze změny.
112. Ladit jen v mezích pilíře: `tune_kick_windup`, `tune_kick_recovery`, `tune_kick_impulse`, `tune_heavy_charge_time`, `tune_down_time`, `tune_get_up_time`.

### 14.4 Jak poznáme, že je to zábavné

Tomáš po hraní neřekne „překombinované“ a nebude mít nervy z ovládání (nervy ze zombie jsou v pořádku). Jednu zombii porazí kopnutím nebo nápřahem a dorazením, dvě ho chytí.

### 14.5 Čísla po stavbě (programátor, 2026-12-16)

Postaveno podle 106–110, laděno podle 112 (záznam v `docs/decisions/log.md`).

| Hodnota | Výchozí | Poznámka |
|---|---|---|
| `Melee.tune_heavy_charge_time` | 0,5 s | × (1 + `tune_heavy_charge_inertia` 0,3 × I_tot); páčidlo asi 0,6 s |
| `Melee.tune_kick_windup` | 0,25 s | beze změny (0,35 a 0,45 dalo v O1z stejný výsledek) |
| `Melee.tune_kick_recovery` | **1,0 s** | z 0,45 (laděno botem O1z), rozsah 0,2–1,5 |
| `Melee.tune_kick_range` / `_stamina` / `_damage` / `_impulse` | 1,1 m / 12 / 5 HP / 18 kg·m/s | impulz ≥ `tune_trip_impulse` 15, kopnutí podrazí |
| `Zombie.tune_down_time` | **2,0 s** | z 3,0 (kolo 2B), spodní mez rozsahu |
| `Zombie.tune_get_up_time` | **0,3 s** | z 1,0 (kolo 2B), spodní mez rozsahu |
| `Melee.tune_aim_click_time` | 0,15 s | jen prodleva, než se ukáže nabíjení ve výseči |

Nejkratší zabití páčidlem (pilíř 70): kopnutí 1,25 s + dvě rány do hlavy ležící 1,02 + 0,37 s = **2,64 s** (dřív 2,09 s se zotavením 0,45 s). Pravidla 68 a 69 platí i pro kopnutí (5 HP).

Boti, 20 opakování (`docs/playtests/runs/bots/2026-12-16_kolo2c/vysledky.md`):

| Scénář | Výsledek | Cíl (111) | Splněno |
|---|---|---|---|
| O1z (páčidlo, kopnout / nápřah → dorazit) | KILLED 10/20 (50 %), 18 podražení kopnutím, 28 dorazení | 40–60 % | ano |
| O1 (jen trup) | KILLED 0/20 | ≤ 20 % | ano |
| K1 (prázdné ruce, jen kopání) | KILLED 0/20, podraženo 18/20, útěk po podražení 0/20 | 0 % a útěk ≥ 1/4 | **ne** (útěk) |
| V1z (dvě zombie) | CAUGHT 20/20 | ≥ 90 % | ano |
| H1, S8, P6 | H1 CAUGHT 20/20, S8 ESCAPED 15/20, P6a–l jako před stavbou | beze změny | ano |

Co z toho plyne:
- Kopnutí do běžící zombie bot podrazí skoro vždy (předčasné kopnutí zachrání připravený úder 12.3). O tom, jestli zombie umře, rozhoduje jen to, jestli druhá dorážecí rána dopadne před vstáním. S původními 0,45 / 3,0 / 1,0 to bylo 18/20, okno jde zúžit jen delším zotavením a kratším ležením a hranice je ostrá (zotavení 0,9 s = 16/20, 1,0 s = 10/20).
- **K1 se s O1z nesnese:** útěk potřebuje dlouhé ležení, O1z krátké. Ani s ležením 3,0 / 1,0 bot po podražení neutekl (0/8 na každou ze čtyř cest), zombie ho najde hledáním. Režisér rozhodne: přijmout K1 jako nesplněný do 0.0.3e (útěk), nebo jiné rozdělení (např. kopnutí s kratším zotavením a menší hybností, která podrazí jen unavenou nebo kulhající zombii).
