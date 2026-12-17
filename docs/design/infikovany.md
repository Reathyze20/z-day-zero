# Infikovaný (milník 0.0.3)

Kontrola: záměr nekoliduje s pilíři (podporuje pilíř 2), s „Co NEDĚLÁME“ ani s ADR. Zombie ladí smysly a stavy podle GDD (kapitola Infikovaní).

## 1. Záměr

Milník 0.0.3 Infikovaný: jedna zombie na malé ručně postavené scéně, bloudí, slyší hluk (`Events.noise_emitted`), vidí v kuželu ve směru pohledu, sprintuje, ztrácí stopu. Debug zobrazení stavu.

## 2. Cíl pro hráče

- Hráč má z zombie respekt: když ji uvidí první, může se schovat nebo odejít. Když ji nechá, aby ho uviděla, musí utíkat.
- Hluk je vědomá volba: sprint je rychlý, ale volá zombie z 18 m. Plížení je pomalé, ale dá se projít kolem.
- Pronásledování je děsivé a spravedlivé. První sekundy zombie sprintuje, hráč ví, že neutíká zadarmo, a že úkryt za zdí + ticho stopu opravdu zlomí.
- Po ztrátě stopy zombie hledá, nezmizí. Hráč cítí napětí „je ještě blízko?“.
- Pocit: napětí, ne frustrace. Chycení je chyba hráče, ne náhoda.
- **Realismus (zadání režiséra):** zombie reaguje na to, co by reálně vnímala. Když hráč zmizí z pohledu, ale dál dělá hluk, ví, kam za ním jít. Když se rychle schová za roh a je potichu, neví kam přesně běžet: dojde k místu, kde ho naposledy viděla, a hledá. Tohle je vyvážené agresivní zombií: kdo dělá hluk nebo zůstane na očích, nemá šanci utéct. *(0.0.3d, `zombie_honicka.md`: zblízka, do `tune_track_radius` 5 m po navmesh, zná zombie skutečnou pozici ještě `tune_track_time` 1,5 s po ztrátě zraku, protože slyší kroky a dech. Ticho za rohem funguje dál, jen ne na dosah ruky.)*

## 3. Pravidla

### Stavy

Stavy: `WANDER`, `INVESTIGATE`, `CHASE`, `SEARCH`, `ATTACK`.

1. Zombie začíná ve `WANDER` na svém výchozím místě (`home`).
2. `WANDER`: zombie vybere náhodný bod do `tune_wander_radius` od `home`, jde k němu rychlostí `tune_wander_speed`, tam stojí `tune_wander_pause_min` až `tune_wander_pause_max` s a vybere další.
3. `WANDER` / `SEARCH` / `INVESTIGATE` → `INVESTIGATE`, když zombie slyší hluk (pravidla slyšení). Cílem je pozice hluku.
4. `INVESTIGATE`: zombie jde na pozici hluku rychlostí `tune_investigate_speed`. Nový slyšený hluk cíl přepíše, pokud je blíž k zombii než dosavadní cíl nebo je dosavadní cíl dosažen.
5. `INVESTIGATE`, dojde-li zombie na vzdálenost `tune_arrive_distance` od cíle a nic neviděla ani neslyšela, přejde do `SEARCH`.
6. Libovolný stav kromě `ATTACK` → `CHASE`, když zombie vidí hráče nepřetržitě `tune_notice_time` (reakční doba, během ní zombie zastaví a otočí se ke zjištěnému hráči).
7. `CHASE`: zombie jde za viditelným hráčem. Ukládá `last_known` (poslední viděná pozice). Když hráče nevidí, ale slyší (pravidla slyšení), `last_known` se aktualizuje na pozici hluku. *(0.0.3d, `zombie_honicka.md` pravidla 1–8: v CHASE se otáčí `tune_chase_turn_speed`, dívá se na hráče, míří na předpověď jeho pozice, krátce ho sleduje stopou, na dosaženém cíli nestojí, ale doběhne `tune_chase_overrun` m ve směru útěku, a stranu u překážky drží `tune_side_commit` s.)*
8. `CHASE` při vstupu začne sprintem (`tune_burst_speed`) na `tune_burst_duration` s, pak pokračuje rychlostí `tune_chase_speed`. Sprint se znovu spustí jen když od jeho posledního startu uplynulo `tune_burst_cooldown` s.
9. `CHASE` → `SEARCH`, když zombie hráče nevidí a zároveň neslyší hluk déle než `tune_lose_sight_time` s. Každý slyšený hluk časovač ztráty vynuluje (zombie „ví, kde je“). Cílem `SEARCH` je `last_known` a v pravidle 10a ještě kousek za něj.
10. `SEARCH`: zombie dojde na `last_known` rychlostí `tune_investigate_speed`, tam se `tune_search_time` s rozhlíží (pomalu se otáčí na místě). Během toho znovu reaguje na zrak (→ `CHASE`) a sluch (→ `INVESTIGATE`). *(0.0.3d, `zombie_honicka.md` pravidla 13–20: místo otáčení na místě obchází `tune_search_points` bodů hledání kolem `last_known`, na každém naslouchá se zesíleným sluchem a rozhlíží se; čas běží od příchodu na `last_known`.)*
10a. `SEARCH` začíná u `last_known` a první třetinu času se zombie dívá a jde o `tune_search_extrapolate` m ve směru, kterým hráč naposledy utíkal (hráč zmizel za rohem, zombie ho hledá tam, kam utíkal, ne přesně na místě zmizení). Teprve potom se rozhlíží kolem. *(0.0.3d, `zombie_honicka.md` pravidlo 15: nahrazeno, první bod hledání leží `tune_search_extrapolate` m ve směru útěku a aspoň polovina bodů do ±`tune_search_cone`.)*
11. `SEARCH` → `WANDER`, když `tune_search_time` vyprší bez nového vjemu. Nové místo `home` se nastaví na aktuální pozici, aby se zombie nevracela přes celou scénu.
12. `CHASE` → `ATTACK`, když je vzdálenost zombie a hráče ≤ `tune_attack_distance`.
13. `ATTACK` = **zombie zaútočí na blízko a chytí hráče** (režisér: může nakazit a začne se rvačka). Zombie pošle `Events.player_grabbed(player, zombie)` (nový signál) a drží hráče `tune_grab_duration` s; hráč je během toho znehybněný. Je to **zástupný stav**: skutečná rvačka (odstrčení, nákaza, animace) přijde v budoucím milníku a napojí se na stejný signál. Po uvolnění přejde zombie do `SEARCH` s `last_known` na hráči a hráč se může hýbat; zombie je ještě `tune_post_grab_daze` s „omámená“ (nevidí), aby plížící se hráč stihl odejít a nebyl chycen dokola. Zdraví, nákaza a smrt v 0.0.3 nejsou (sekce 5).

### Slyšení

14. Zombie slyší hluk, když vzdálenost od jeho zdroje (vodorovně) ≤ `poloměr × tune_hearing_factor`. Výška se ignoruje.
15. Je-li mezi zombií a zdrojem hluku zeď (jeden paprsek ve fyzikální vrstvě zdí), poloměr se navíc násobí `tune_wall_muffle`. Hluk se tak přes zeď šíří, ale slaběji, a plížení za zdí zůstává bezpečné.
15a. Zombie nezná pozici hluku přesně: čím je zdroj dál, tím větší je náhodná odchylka cíle, `tune_hearing_error` m na každý metr vzdálenosti (u 18 m hluku ≈ 2,7 m). Zblízka je cíl přesný a hráč ho při sprintu nemůže „zjemnit“ plížením, jen ztišit.
16. Hluk se vyhodnocuje jen v okamžiku signálu (`noise_emitted`). Zombie si pamatuje pozici, ne zdroj; nemusí vědět, kdo hluk udělal.
17. Hluk s poloměrem 0 se ignoruje.

### Vidění

18. Zombie vidí hráče, když platí všechno: vzdálenost ≤ dosah, úhel mezi směrem pohledu zombie a hráčem ≤ `tune_sight_half_angle` a mezi nimi není zeď (paprsek ve vrstvě zdí). *(0.0.3d, přepsáno v periferni_videni.md: střední kužel platí beze změny, navíc pásmo ±45° až ±`tune_peripheral_half_angle` (100°) do `tune_peripheral_range` (7 m, plížení 3 m), kde zombie zahlédne jen pohybujícího se hráče po `tune_peripheral_notice_time` (1 s) a místo CHASE se ohlédne a ověří.)*
19. Dosah vidění je `tune_sight_range`. Hráč v plížení má dosah násobený `tune_sight_sneak_factor`.
20. Zombie má „blízký smysl“: hráč ve vzdálenosti ≤ `tune_sense_radius` je viděn bez ohledu na úhel (ne však přes zeď). Plížení za zády tak funguje, ale ne dotykem.
21. Směr pohledu zombie je směr jejího pohybu. Při stání (`WANDER` pauza, `SEARCH`) se zombie pomalu otáčí (`tune_turn_speed`, v `SEARCH` rozhlížení). *(0.0.3d, `zombie_honicka.md` pravidla 1, 2: v `CHASE` a `ATTACK` se otáčí `tune_chase_turn_speed` a v `CHASE` míří na hráče, kterého vidí nebo sleduje stopou.)*
22. Zombie vybírá cíl ze všech hráčů ve skupině `player`: viditelné hráče bere podle nejmenší vzdálenosti; žádné předpoklady o jediném hráči.
23. Dosah ve tmě (den/noc) do 0.0.3 nepatří. Dosah a úhel vstupují do funkce přes parametr, takže v 0.0.8 stačí předat jinou hodnotu.

### Pohyb a rychlosti

24. Hráč: plížení 1,6, chůze 3,5, sprint 6,5 m/s (existuje). Zombie musí platit: `wander < investigate < walk hráče < chase < burst < sprint hráče`. Hráč je rychlejší, ale omezený staminou; zombie je vytrvalejší (nemá staminu).
25. Zombie na pronásledování chůzi hráče pomalu dohání (`tune_chase_speed` 4,5 vs. 3,5 m/s). Hráč ve sprintu (6,5 m/s) zombii ujede i její úvodní sprint (6,0), ale stamina (100, 25/s ≈ 4 s) ho zamkne a zombie, která se nikdy neunaví, ho dohoní. Útěk sprintem tedy pomůže, jen když hráč stihne úkryt nebo zlomí zrak a hluk. Budoucí druhy zombií (rychlejší, vytrvalejší, tišší) se liší jen hodnotami `tune_*`.
26. Zombie se nesmí zaseknout o zeď. Pohyb po navigační síti (technická volba: `NavigationAgent3D` s předpečenou navmesh ve scéně arény; pro 0.0.4 se nahradí městem).

### Debug

27. Při F3 zombie zobrazí: text stavu nad hlavou (barva podle stavu), poloprůhledný kužel vidění (úhel a dosah z aktuálních `tune_*`), čáru ke `last_known` s koulí na jeho pozici, prstenec posledního slyšeného hluku (jeho poloměr po zeslabení) a číslo časovače (reakce / ztráta / hledání).
28. Debug overlay hráče (F3) navíc ukazuje počet chycení od startu scény.

### Co-op

29. Zombie pracuje jen s `get_nodes_in_group("player")` a signálem `noise_emitted`. Žádné `get_node("../Player")`.

## 4. Laditelné hodnoty

Všechny jako `@export var tune_*` na zombie (skupina `tunable`, panel F1). Preset do `game/presets/`.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_wander_speed` | 1,0 | m/s | 0,5–2 | Zombie bloudí svižněji, hůř se míjí. |
| `tune_wander_radius` | 8 | m | 3–20 | Pokrývá větší plochu, hůř předvídatelná. |
| `tune_wander_pause_min` / `_max` | 1,0 / 3,0 | s | 0–6 | Zombie dlouho stojí, víc příležitostí k proklouznutí. |
| `tune_investigate_speed` | 2,2 | m/s | 1,5–3,5 | K hluku dorazí dřív, méně času na únik. |
| `tune_chase_speed` | 4,5 | m/s | 3,5–6,5 | Útěk chůzí i pozdější sprint hráče je horší. Nad 6,5 se zombie nedá ujet. |
| `tune_burst_speed` | 6,0 | m/s | 4,5–6,5 | Úvodní sprint je rychlejší, hráč ve sprintu je ale pořád o 0,5 m/s rychlejší (viz pravidlo 24). |
| `tune_burst_duration` | 3,0 | s | 1–5 | Zombie dohání déle, útěk je bolestivější. |
| `tune_burst_cooldown` | 6,0 | s | 2–15 | Další sprint přijde později, hráč má víc oddechu. |
| `tune_notice_time` | 0,35 | s | 0–1 | Hráč má víc času na reakci po zpozorování. |
| `tune_lose_sight_time` | 2,5 | s | 0,5–6 | Zombie drží stopu déle, těžší únik za roh. |
| `tune_search_time` | 6,0 *(0.0.3d: 18, rozmezí 6–30, `zombie_honicka.md`)* | s | 2–15 | Zombie hledá déle, déle se nelze hnout. |
| `tune_arrive_distance` | 1,0 | m | 0,5–2 | Zombie se zastaví dál od cíle. |
| `tune_sight_range` | 14 | m | 6–30 | Zombie vidí dál, schovávání je těžší. |
| `tune_sight_half_angle` | 45 | stupně | 20–80 | Kužel je širší, víc nebezpečných úhlů. |
| `tune_sight_sneak_factor` | 0,5 | × | 0,2–1 | Plížení méně chrání. |
| `tune_sense_radius` | 1,5 | m | 0–4 | Zombie „cítí“ hráče za zády z větší blízkosti. |
| `tune_hearing_factor` | 1,0 | × | 0,5–2 | Zombie slyší všechno z větší vzdálenosti (noc později). |
| `tune_wall_muffle` | 0,5 | × | 0–1 | Zdi tlumí hluk méně, za zdí je méně bezpečno. |
| `tune_hearing_error` | 0,15 | m/m | 0–0,5 | Zombie míří na hluk nepřesněji, hráč má víc prostoru uniknout. |
| `tune_search_extrapolate` | 3,0 *(0.0.3d: 4, `zombie_honicka.md`)* | m | 0–8 | Zombie hledá dál ve směru útěku, dobrý úkryt za rohem musí být hlouběji. |
| `tune_turn_speed` | 6,0 | rad/s | 2–15 | Zombie se rychleji otáčí za cílem, kužel se hůř obchází. |
| `tune_attack_distance` | 1,0 | m | 0,5–2 | Zombie chytí z větší dálky. |
| `tune_grab_duration` | 2,0 | s | 0,5–5 | Zombie drží hráče déle (zástupná rvačka). |
| `tune_post_grab_daze` | 2,0 | s | 0–4 | Hráč má po uvolnění víc času na odchod (min. (sense_radius + attack_distance + 0,5) / 1,6 = 1,875 s). |

Kontrola vztahů (výchozí hodnoty): `1,0 < 2,2 < 3,5 < 4,5 < 6,0 < 6,5` (wander < investigate < chůze hráče < chase < burst < sprint hráče). Test hlídá pořadí (viz sekce 7).

## 5. Mimo rozsah

- Více zombií, hordy, skupinová koordinace (GDD pilíř 2, ale milník 0.0.9 Šíření).
- Navigace městem, spawn podle zón (0.0.4, 0.0.9).
- Rvačka s chyceným hráčem, nákaza, zdraví a smrt, zbraně, animace útoku. V 0.0.3 je chycení jen signál `player_grabbed`, znehybnění hráče na `tune_grab_duration` s a čítač (ověří zábavnost honičky, ne přežití). Rvačka a nákaza hráče si vyžádají vlastní milník a specifikaci. *(Rvačka s chyceným hráčem, zranění a smrt: `rvacka_pri_chyceni.md`, 0.0.3e+.)*
- Druhy zombií (rychlé, silné, tiché). V 0.0.3 jen jeden druh, ale hodnoty jsou `tune_*`, takže další druh je jen jiná sada čísel.
- Barikády, dveře, otevírání, vylamování (0.0.7). Zombie ignoruje dveře.
- Noc, tma, zhoršené vidění (0.0.8) – jen předpřipravené parametrem.
- Zvuky, animace, finální model. Zombie je kapsle v barvě stavu.
- Zombie neoznačuje cíl jiné zombii (žádné skupinové křičení).
- Nic z „Co NEDĚLÁME“ (vozidla, multiplayer, obří svět) se nedotýká.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií a schovávat se?“

1. Hráč aspoň jednou zombii úmyslně obejde plížením nebo počká v úkrytu, místo aby utekl.
2. Hráč aspoň jednou úspěšně zlomí pronásledování (zombie přejde z `CHASE` do `SEARCH` a `WANDER`) a řekne, že to bylo napínavé.
3. Hráč po kontaktu řekne „to byla moje chyba“ (hluk nebo zorný úhel), ne „to bylo nespravedlivé“.
4. Z 5 pokusů hráč nesprintuje pokaždé. Plížení se použije aspoň v polovině přiblížení.
5. Za 5 minut hry je počet chycení nejméně 1 a nejvýše ~6 (méně = zombie je příliš slabá, více = příliš tvrdá).

## 7. Testovatelná čistá logika

Nový soubor `game/scripts/zombie/zombie_brain.gd` (`extends RefCounted`, jen `static func`) a test `game/tests/test_zombie.gd`.

- `can_hear(listener_pos, noise_pos, radius, hearing_factor, wall_between, wall_muffle) -> bool`: vzdálenost × poloměr, ignoruje výšku, nulový poloměr = false, zeď zmenší poloměr.
- `can_see(eye_pos, facing_yaw, target_pos, range, half_angle_rad, sense_radius, wall_between) -> bool`: v kuželu true, mimo kužel false, za zdí false, uvnitř `sense_radius` true i za zády, ale ne přes zeď. Plížení se řeší předanou hodnotou `range`.
- `sight_range(base, sneaking, sneak_factor) -> float`.
- `next_state(state, inputs) -> Dictionary`: čistý automat. Vstupy: `sees_target`, `heard_noise`, `notice_progress`, `lost_time`, `search_time_left`, `arrived`, `distance_to_target`, `attack_time_left`. Výstup: nový stav a flagy (např. `emit_caught`). Testy: každý přechod z pravidel 3–13, priorita `CHASE` nad sluchem, `ATTACK` nepřerušitelný, `SEARCH` → `WANDER` až po vypršení času.
- `chase_speed(time_in_chase, burst_ready, tune) -> float`: burst nejdřív, pak základní rychlost, po cooldownu znovu.
- `update_lose_timer(lost, sees, heard, delta) -> float`: ztráta stopy se nuluje při zrakovém kontaktu i slyšeném hluku a roste jen v tichu a bez zraku.
- `noisy_target(noise_pos, listener_pos, error_per_m, rng) -> Vector3`: odchylka roste se vzdáleností, zblízka je nulová.
- `search_target(last_known, last_dir, extrapolate) -> Vector3`: bod za `last_known` ve směru útěku.
- `pick_wander_target(home, radius, rng) -> Vector3`: bod uvnitř poloměru.
- `speeds_are_ordered(...) -> bool`: test pořadí rychlostí (wander < investigate < walk hráče < chase < burst < sprint hráče).
- `closest_visible(...)`: vybere nejbližšího viditelného hráče z více kandidátů (co-op).

Scéna a navigace se ověřují ručně a screenshotem přes MCP.

## 8. Scéna

Malá ručně postavená aréna v `game/scenes/level/` (cca 30 × 30 m, greybox kvádry): obvodové zdi, 2–3 volné překážky (sloupy, auta), jedna malá místnost s otvorem jako úkryt a jeden úzký průchod. Hráč začíná na jedné straně, zombie bloudí na druhé. Zdi mají vlastní fyzikální vrstvu pro paprsky vidění a sluchu. Zombie je kapsle s barvou stavu: bloudění šedá, šetření žlutá, pronásledování červená, hledání oranžová, útok tmavě červená.

## 9. Rozhodnutí režiséra

1. **Chycení:** zombie zaútočí na blízko a může hráče nakazit, začne se rvačka. Animace a rvačka později, v 0.0.3 zástupný stav (pravidlo 13).
2. **Rychlost:** hráč je rychlejší, ale omezený staminou. Zombie je vytrvalejší. Další druhy zombií později.
3. **Zeď hluk jen tlumí** (`tune_wall_muffle` 0,5).
4. **Plížení** výrazně zmenšuje dosah zraku (×0,5).
5. **Zombie** je realistická, agresivní, ale spravedlivá (sekce 2).
