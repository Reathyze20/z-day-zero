# Živý svět (0.0.11)

Stav: **schváleno režisérem 2026-12-18** (otázky v kap. 8 podle doporučení). Podklad: `/vize` Živá hra (log 2026-12-18, tři záznamy [režisér]),
GDD „Živý svět“, roadmapa 0.0.11. Navazuje na `telo_a_utek.md` (tělo, pád z plotu),
`periferni_videni.md` (signál pozornosti), `smysly.md` (zorné pole), `sireni.md` (stav zón),
`den_noc.md` (`lure_source`).

## 1. Záměr

„Hra má být živá hratelností a okolím, ne grafikou: zombie se občas svalí o zeď nebo roh, zvuky je
dráždí a podráždění se sčítá, reagují na nejbližší sousedku, okolí (alarm auta, pes) reaguje levně
a čitelně.“ (Tomáš, `/vize` Živá hra, 2026-12-18)

## 2. Cíl pro hráče

Hráč má mít dojem, že zombie jsou těla v reálném prostoru a ne roboti na kolejích.

- **Rychlá zombie v zatáčce občas narazí a svalí se.** Hráč to vidí a slyší a dostane krátkou šanci
  navíc. Nedá se to ale vyvolat schválně, takže je to překvapení, ne taktika.
- **Svět si pamatuje, kolik hluku hráč dělá.** První rána zombii jen zarazí. Druhá rána brzy po ní ji
  otočí a pošle ke zdroji rychlejším krokem. Hráč se naučí pauzu mezi dvěma hluky a hlídá ji.
- **Hlouček zombií působí jako hlouček lidí.** Běžící zombie strhne nejbližší sousedku, jiná zakopne
  o padlou a další se odstrčí. Nikdy to ale nepřeroste v lavinu celé ulice.
- **Okolí zrazuje hráče i zombie.** Alarm auta táhne hordu na místo pádu. Pes za plotem štěká na
  každého, kdo jde kolem. Hráč z toho čte, co se kde děje, a může toho využít.

Emoce: napětí (svět reaguje na můj hluk), úleva a překvapení (zombie se svalila, mám šanci) a
zvědavost (proč tam štěká pes). Lidská hodnota: přežití a zranitelnost, protože i zombie je jen
tělo, které může selhat, a hráč taky.

## 3. Pravidla

### A. Pád o zeď nebo roh

1. **Kdy se pád vyhodnocuje.** Zombie v CHASE nebo v podrážděném INVESTIGATE (pravidlo 13) dostane
   „příležitost k pádu“, když:
   - má vodorovnou rychlost aspoň `tune_wall_fall_min_speed`,
   - a zároveň se dotkne zdi, nebo projíždí zatáčku ostřejší než 60° do `tune_wall_fall_wall_margin`
     od zdi.
2. Jedna zombie dostane příležitost k pádu nejvýš jednou za 1 s. Během té 1 s se další kontakty se
   zdí nevyhodnocují.
3. **Šance na pád:** `p = min(tune_wall_fall_max_chance, tune_wall_fall_base × s × t × c)`.
   - `s` = `(v − tune_wall_fall_min_speed) / (tune_burst_speed − tune_wall_fall_min_speed)`, oříznuté
     na 0–1.
   - `t` = `1 + tune_wall_fall_turn_weight × min(úhel změny směru za posledních 0,3 s / 90°, 1)`.
   - `c` = `1 + tune_wall_fall_crowd_weight × min(počet zombií do 1,5 m, 3) / 3`.
4. **Náhoda a cooldowny.** Náhoda jde z RNG zombie odvozeného ze seedu běhu, takže stejný seed a
   stejný průběh dají stejný pád (replay) a jiný seed jiný.
   - Po pádu nemá zombie `tune_wall_fall_cooldown` žádnou další příležitost.
   - Po jakémkoli pádu o zeď nebo zakopnutím (pravidlo 20) nespadne `tune_wall_fall_global_cooldown`
     žádná zombie v okruhu `tune_wall_fall_radius` od hráče.
5. Pád se nevyhodnocuje ve výpadu před chycením (`tune_grab_windup`), v ATTACK, ve FEEDING, při
   přelézání ani u zombie, která je dál než `tune_wall_fall_radius` od všech hráčů.
6. **Průběh pádu.** Pád použije stávající sražení těla (`DOWN`) ve směru pohybu a leží
   `tune_wall_fall_lie` místo `tune_down_time`. Vstávání (`tune_get_up_time`) a odolnost po vstání
   (`tune_down_immunity`) platí beze změny.
7. **Zvuk pádu.**
   - Hráč slyší zvuk `tmp_zombie_fall`.
   - Pro zombie je pád hluk typu ZOMBIE s poloměrem `tune_wall_fall_noise` (× `tune_zombie_noise_factor`).
     Zombie v CHASE ho ignorují stejně jako dnes a sám o sobě nikdy nespustí CHASE.
8. Ležící zombie po pádu o zeď jde dorazit stejně jako po sražení ranou. Pád nepřidává zranění.

### B. Podráždění

9. **Úrovně.** Každá zombie má úroveň podráždění 0, 1 nebo 2 (klid, ostražitá, podrážděná).
   Zobrazuje ji F3 a zapisuje se do záznamu.
10. **Co úroveň zvedá.** Zvedá ji každý slyšený hluk, který dnes zombii pošle do INVESTIGATE nebo k
    pohledu (glance). Patří sem i světlo, protože jde přes `lure_source`. Zahlédnutí hráče úroveň
    nemění, to řeší zrak.
11. **První podnět (0 → 1).** Je to dnešní signál pozornosti beze změny: zaražení
    (`tune_alert_freeze`), škubnutí hlavou a pak INVESTIGATE běžnou rychlostí
    (`tune_investigate_speed`).
12. **Okno pro druhý podnět.** Úroveň 1 vydrží `tune_irritation_window` od posledního podnětu.
    - Když v okně přijde další podnět, úroveň stoupne na 2.
    - Když nepřijde, úroveň klesne na 0.
13. **Druhý podnět (1 → 2).** Zombie se nezarazí, otočí se ke zdroji rychlostí
    `tune_irritated_turn_speed` a jde do INVESTIGATE rychlostí `tune_irritated_speed`. Jde o nový
    důvod přechodu `IRRITATED` (F3 i záznam).
    - Tělo dá jeden projev: stávající STARTLE. Žádná nová animace.
    - Rychlejší krok je vidět i na stávajícím náklonu podle zrychlení.
14. **Úroveň 2 trvá** `tune_irritation_hold` od posledního podnětu, pak klesne na 1 a dál podle
    pravidla 12. Další podněty na úrovni 2 jen posunou cíl INVESTIGATE na nový zdroj a obnoví
    `tune_irritation_hold`.
15. **Podráždění až do honu.** Na úrovni 2 spustí CHASE krok hráče (ne plížení) do
    `tune_irritated_step_chase_range`, ne jen do `tune_step_chase_range`. Hluk jiné zombie, světlo ani
    okolí (alarm, pes) CHASE nespustí nikdy.
16. **Vazba na nervozitu ze šíření.** Stojí-li zombie v zóně ve stavu NERVOUS nebo CHAOS, okno z
    pravidla 12 se násobí `tune_irritation_zone_factor`, takže v neklidné zóně se podráždění sčítá
    snáz. V CALM a FALLEN platí okno beze změny.
17. **`lure_source` zůstává jediný záznam o tom, co zombii přilákalo.** Podráždění ho nepřepisuje a
    nemaže. Úroveň podráždění se nuluje při návratu do WANDER, stejně jako se dnes maže
    `lure_source`.

### C. Nejbližší sousedka

18. **Strhnutí.** Strhnout sousedku může zombie v CHASE s rychlostí aspoň `tune_pull_min_speed`, a za
    celou svou honičku nejvýš jednou.
    - Strhne vždy jen nejbližší zombii, která je ve WANDER, INVESTIGATE nebo SEARCH, je do
      `tune_pull_radius` a má na běžící volný výhled.
    - Strhnutá zombie po náhodném zpoždění `tune_pull_delay_min` až `tune_pull_delay_max` přejde do
      INVESTIGATE s úrovní podráždění 2 (důvod `PULLED`) k místu, kam běžící zombie míří.
    - Do CHASE přejde jen vlastním smyslem.
19. **Strhnutí jen o 1 skok.** Strhnutá zombie nestrhává nikoho, dokud se nevrátí do WANDER, ani když
    mezitím sama přejde do CHASE.
20. **Zakopnutí o padlou.** Zombie s rychlostí nad 2,5 m/s, která projde do `tune_body_trip_radius` od
    ležící zombie, se zapotácí na `tune_body_trip_stagger`. Pro jednu dvojici se to stane nejvýš
    jednou.
    - S šancí `tune_body_trip_fall_chance` místo zapotácení spadne. Na takový pád platí pravidla 4 až
      7 a ležení `tune_wall_fall_lie`.
21. **Odstrčení.** Když se dvě pohybující se zombie dotýkají (do 0,8 m) a jedna z nich je
    `tune_shove_block_time` zablokovaná druhou (rychlost pod 30 % chtěné), odstrčí ji ta rychlejší.
    - Odstrčená dostane boční posun `tune_shove_speed` na 0,25 s a projev SWAY.
    - Ta, která strčila, nezpomalí.
    - Jedna zombie neodstrčí ani nebude odstrčená častěji než jednou za `tune_shove_cooldown`.
22. Strhnutí, zakopnutí ani odstrčení nevydá zombie hluk ani řev. Žádná reakce na sousedku se
    neřetězí přes víc než jeden skok.

### D. Levné okolí

23. **Alarm auta, spouštěč.** Auto s alarmem je greybox kvádr s meta `alarm` a jeho místa určuje plán
    úrovně. Alarm spustí jediný spouštěč: zombie spadne nebo je sražena do `tune_alarm_trigger_radius`
    od auta. Platí to pro pád o zeď, zakopnutí, sražení ranou i odhoz, takže alarm může spustit i hráč
    bojem u auta.
24. **Alarm auta, průběh.** Alarm houká `tune_alarm_time`:
    - zvuk `tmp_car_alarm`,
    - blikající oranžová plocha na kvádru,
    - každých `tune_alarm_pulse` hluk typu WORLD s poloměrem `tune_alarm_noise`.

    Potom je alarm do konce běhu mrtvý (vybitá baterie).
25. **Pes, spouštěč.** Pes je greybox kapsle za plotem ve dvoře (meta `dog` v plánu úrovně). Nehýbe se,
    neútočí a nedá se zabít. Spustí ho jediný spouštěč: jakákoli živá postava v pohybu, hráč i
    zombie, do `tune_dog_trigger_radius`. Plížící se hráč psa nespustí.
26. **Pes, průběh.** Série štěkání trvá `tune_dog_bark_time`. Každých 1,5 s vydá zvuk `tmp_dog_bark` a
    hluk WORLD s poloměrem `tune_dog_noise`.
    - Další série může začít nejdřív za `tune_dog_cooldown`.
    - Po `tune_dog_max_series` sériích pes zaleze a do konce běhu mlčí.
27. Hluk alarmu i psa jde přes podráždění (pravidla 10 až 14), takže opakované pulsy pošlou zombie v
    dosahu rychlejším krokem. CHASE nespustí nikdy (pravidlo 15).
28. **Rozhlas** (0.0.9a) se v tomto milníku nemění a pro zombie nevydává hluk. Jeho obsah a využití
    řeší 0.0.10.

### E. Viditelnost

29. **Přepínač `tune_view_mode`** na hráči má dvě hodnoty.
    - **0 = zorné pole**, dnešní stav. Zombie mimo zorné pole se skryjí.
    - **1 = normální viditelnost.** Všechny zombie na obrazovce jsou vidět. Ty mimo zorné pole (úhel,
      dosah nebo za zdí) se kreslí jako tmavá silueta.
30. **Silueta** je model v jednobarevném tmavém materiálu s jasem `tune_view_silhouette_luma` a
    neprůhledností `tune_view_silhouette_alpha`.
    - Je bez štítku a bez bílého záblesku zásahu.
    - Tvar těla a pohyb jsou čitelné, barvy a detail ne.
    - Nesmí být černá (jas > 0,1).
31. **Budovy.** Režim 1 neodkrývá zombie, které skrývá průhled budov (interiér, kde hráč není). Ztmavení
    světa mimo zorné pole zůstává v obou režimech.
32. **Výchozí režim.** Až do verdiktu 0.1.0 je výchozí 0. Pro playtest 0.1.0 vzniknou dva presety v
    `game/presets/` s neutrálními jmény `viditelnost_p1` a `viditelnost_p2`. Které jméno patří kterému
    režimu, ví jen producent a do logu to zapíše až po verdiktu.

### F. Měření

33. **RunRecorder zapisuje události.** Každá nese čas, zombii a polohu.
    - `zombie_fell`: příčina `wall` nebo `trip`, rychlost, úhel, počet zombií v hloučku, zda byla v
      zorném poli hráče.
    - `zombie_irritated`: nová úroveň, typ zdroje.
    - `zombie_pulled`: kdo strhl, vzdálenost.
    - `zombie_tripped`.
    - `zombie_shoved`.
    - `alarm_started`.
    - `dog_barked`: číslo série.
34. **Souhrn pokusu** (`export_runs --analyze`) ukáže:
    - počet pádů celkem a ve výhledu, pád z plotu zvlášť,
    - počet podráždění na úroveň 2,
    - počet „podráždění až do honu“, tedy zombie, která přešla do CHASE do 15 s od dosažení úrovně 2,
    - počet strhnutí a nejdelší řetěz strhnutí (musí být 1),
    - spuštěné alarmy a série psa.

### G. Sluch po průchodech (doplněk 2026-12-18, Game AI Pro / Walsh, princip 26 a 27)

Upravuje pravidla 19 a 20 v `smysly.md` pro hluk, který slyší **zombie** (zvuky, které slyší hráč, se
nemění). Důvod: přání režiséra, aby zombie bez zraku šla hlavně po zvuku, když je hráč uvnitř.

35. **Vzdálenost hluku přes průchody.** Když zdroj hluku a zombie nejsou ve stejném prostoru (venek,
    budova, místnost), počítá se vzdálenost po grafu prostorů a průchodů (dveře, okna, díry v barikádě),
    ne vzdušnou čarou. Zavřený nebo zatlučený průchod hluk propustí, ale zkrátí dosah o
    `tune_hear_closed_passage_factor` (0,6, jako akustická zeď). Prostor bez průchodu ke zdroji hluk
    neslyší vůbec.
36. **Zombie jde k průchodu, ne k hráči.** Zombie, která hráče nevidí, dostane jako cíl INVESTIGATE
    **průchod, kterým k ní zvuk přišel** (nejbližší průchod na cestě od zdroje), ne polohu zdroje.
    U průchodu poslouchá dál. Zatlučené dveře nebo okno tak láká bouchání zevnitř, ale zombie nezná
    přesnou polohu hráče v bytě.
37. **Nedosažitelný průchod se nehledá znovu.** Když hledání cesty k průchodu selže, označí se průchod pro
    tu zombii jako nedosažitelný na `tune_unreachable_retry_s` (8 s) nebo do změny světa (barikáda padla,
    dveře se otevřely, nový hluk z jiného průchodu). Do té doby zombie stojí a poslouchá nebo bouchá,
    nepřepočítává cestu (souvisí s D6 a BUG-37).
38. **Výkon.** Graf prostorů a průchodů se předpočítá při stavbě úrovně (budovy a interiéry ho už mají jako
    zóny). Hluk se nikdy nevyhodnocuje dotazem na navmesh; dotaz na cestu vznikne jen u zombie, která
    na hluk opravdu reaguje.
39. **Měření.** RunRecorder přidá událost `noise_via_passage` (zombie, průchod, délka po grafu, vzdušná
    vzdálenost) a souhrn pokusu ukáže počet opakovaných hledání nedosažitelného cíle (cíl: 0).

Volitelné, mimo rozsah: `tune_hear_offscreen_factor` (zombie mimo záběr slyší o kus hůř, výchozí 1,0 =
vypnuto). Zapnout jen jako A/B naslepo, pokud playtest ukáže „chytila mě zombie, kterou jsem neviděl“.

## 4. Laditelná čísla

Kde čísla leží:

- čísla zombie: `zombie.gd`,
- alarm: uzel auta,
- pes: uzel psa,
- viditelnost: `player.gd`.

Všechno je ve skupině `tunable`. Výchozí hodnoty jsou odhad pro cíl 1–3 pády za běh a doladí se v F1.

| Název | Výchozí | Jednotka | Rozmezí | Co se stane, když zvětším |
|---|---|---|---|---|
| `tune_wall_fall_base` | 0,15 | pravděpodobnost | 0–0,5 | Zombie padají častěji při každé příležitosti. |
| `tune_wall_fall_max_chance` | 0,35 | pravděpodobnost | 0,1–0,6 | Ideální roh při výpadu „funguje“ spolehlivěji, a pád se tím dá víc plánovat. |
| `tune_wall_fall_min_speed` | 3,0 | m/s | 2,2–4,5 | Padají jen ty nejrychlejší (výpad), pomalejší honička bez pádů. |
| `tune_wall_fall_turn_weight` | 1,0 | násobič | 0–2 | Ostré zatáčky jsou proti přímému nárazu nebezpečnější. |
| `tune_wall_fall_crowd_weight` | 1,0 | násobič | 0–2 | Hloučky padají víc než osamělé zombie. |
| `tune_wall_fall_wall_margin` | 0,5 | m | 0,2–1,0 | Příležitost k pádu dá i zatáčka dál od zdi, takže je jich víc. |
| `tune_wall_fall_lie` | 1,2 | s | 0,6–2,0 | Pád dá hráči delší okno k útěku nebo dorážení. |
| `tune_wall_fall_cooldown` | 30 | s | 10–90 | Táž zombie nepadne dvakrát brzy po sobě. |
| `tune_wall_fall_global_cooldown` | 60 | s | 20–180 | Méně pádů za běh, pád je vzácnější a víc překvapí. |
| `tune_wall_fall_radius` | 25 | m | 15–40 | Padají i vzdálenější zombie (spíš slyšet než vidět). |
| `tune_wall_fall_noise` | 6 | m | 0–12 | Pád víc dráždí okolní zombie. |
| `tune_irritation_window` | 6 | s | 2–15 | Dva hluky daleko od sebe se ještě sečtou, svět je přísnější. |
| `tune_irritation_hold` | 12 | s | 5–30 | Podrážděná zombie zůstává rychlá a citlivá déle. |
| `tune_irritated_speed` | 3,4 | m/s | 2,4–4,4 | Podrážděná zombie dojde ke zdroji dřív, přechod k honu je ostřejší. |
| `tune_irritated_turn_speed` | 14 | rad/s | 6–25 | Otočka na druhý zvuk je prudší a čitelnější. |
| `tune_irritated_step_chase_range` | 6 | m | 2,5–10 | Podrážděnou zombii rozhoní krok hráče z větší dálky. |
| `tune_irritation_zone_factor` | 1,5 | násobič okna | 1–3 | V nervózní zóně se podráždění sčítá snáz. |
| `tune_pull_radius` | 8 | m | 0–12 | Běžící strhává sousedky z větší dálky (0 = vypnuto). |
| `tune_pull_min_speed` | 3,5 | m/s | 2,5–5 | Strhávat smí jen opravdu běžící zombie. |
| `tune_pull_delay_min` / `_max` | 0,3 / 0,6 | s | 0–1,5 | Reakce sousedky působí pomaleji a lidštěji. |
| `tune_body_trip_radius` | 0,7 | m | 0,3–1,2 | Víc zombií zakopne o padlou. |
| `tune_body_trip_stagger` | 0,35 | s | 0,15–0,8 | Zakopnutí víc zdrží. |
| `tune_body_trip_fall_chance` | 0,1 | pravděpodobnost | 0–0,4 | Častější pády přes padlou (hromádky). |
| `tune_shove_block_time` | 0,4 | s | 0,1–1,0 | Odstrčení přijde až po delším zaseknutí, je ho méně. |
| `tune_shove_speed` | 2,5 | m/s | 1–5 | Odstrčení je prudší a viditelnější. |
| `tune_shove_cooldown` | 3 | s | 1–10 | Méně strkání v hloučku. |
| `tune_alarm_trigger_radius` | 1,5 | m | 0,5–3 | Alarm spustí i pád dál od auta. |
| `tune_alarm_time` | 25 | s | 10–60 | Alarm táhne zombie déle a na větší vzdálenost. |
| `tune_alarm_noise` | 20 | m | 10–35 | Alarm přitáhne zombie z většího okolí. |
| `tune_alarm_pulse` | 2,0 | s | 1–5 | Řidší pulsy, zombie se dráždí pomaleji. |
| `tune_dog_trigger_radius` | 8 | m | 3–15 | Pes reaguje na víc kolemjdoucích. |
| `tune_dog_bark_time` | 5 | s | 2–10 | Delší štěkání, víc hluku. |
| `tune_dog_noise` | 14 | m | 6–25 | Štěkot přitáhne zombie z většího okolí. |
| `tune_dog_cooldown` | 20 | s | 5–60 | Pes štěká méně často. |
| `tune_dog_max_series` | 3 | počet | 1–10 | Pes vydrží štěkat déle do běhu. |
| `tune_view_mode` | 0 | 0 = zorné pole, 1 = normální | 0–1 | (Přepínač, ne stupnice.) |
| `tune_view_silhouette_luma` | 0,2 | jas 0–1 | 0,1–0,4 | Silueta je světlejší a čitelnější, režim 1 víc napovídá. |
| `tune_view_silhouette_alpha` | 0,6 | neprůhlednost | 0,3–1 | Silueta je zřetelnější. |

## 5. Mimo rozsah

- **Ragdoll, nové animace pádů, finální zvuky a grafika auta a psa.** Platí GDD „Co NEDĚLÁME“,
  „Nejdřív zábava, grafika až potom“ a zamítnutí v `napady.md`. Zvuky jsou jen `tmp_*`, auto a pes
  jen greybox.
- **Řetězový řev a lavina reakcí** (zamítnuto v `/vize`). Strhnutí je jen o 1 skok.
- **Chytré zombie** (pilíř 2 „agresivní, ne chytré“). Žádné krytí, úhyby ani koordinace. Pád i
  strhnutí jsou tělo a náhoda, ne taktika.
- **Horda si pamatuje** a **bohatší okolí** (ptáci, světla, rádia) přijdou po 0.1.0 (`napady.md`).
- **Pes jako postava.** Nehýbe se, neútočí, neumírá a zombie na něj neútočí.
- **Obsah a hluk rozhlasu.** Řeší 0.0.10.
- **Normální viditelnost jako výchozí.** O tom rozhodne až verdikt 0.1.0.

## 6. Jak poznáme, že je to zábavné

Režisér hraje sám. Měřítkem je jeho zápis v F2 a čísla z RunRecorderu (log 2026-12-18). Vztah k
otázce pilotu: pád je šance k útěku, podráždění trestá hluk a tlačí ke schovávání.

1. V aspoň jednom ze tří běhů si režisér sám, bez vyzvání, zapíše v F2 pád zombie nebo zombii, kterou
   rozhonil jeho druhý hluk, a nezapíše to jako chybu ani grotesku.
2. Záznam z každého běhu ukáže 1–3 pády, aspoň jeden v zorném poli hráče, a aspoň jedno podráždění až
   do honu (pravidlo 34).
3. Žádný běh nemá lavinu: nejdelší řetěz strhnutí je 1 a režisér nezapíše „celá ulice se rozjela
   najednou“.
4. Aspoň jednou za tři běhy režisér kvůli psovi nebo alarmu změní trasu, nebo počká či se schová, a
   v F2 to zmíní nebo to jde vidět v záznamu (zastavení nebo zahnutí do 5 s po `dog_barked` či
   `alarm_started`).

## 7. Kompromisy a nejlevnější test

**Co se tím posouvá.** Emoce napětí a překvapení a lidská hodnota přežití a zranitelnosti (pravidla 1
a 2 skillu). Pád zombie jako tělo, které selhává, posiluje pilíř 2 bez chytrosti a dává hráči
nečekanou šanci. Podráždění dělá z hluku rozhodnutí se zpětnou vazbou (princip 13): hráč vidí, že
druhá rána měla jiný následek než první.

**Co to stojí.**

- **Vývoj** 4–6 dní, napjaté. Návrh rozdělení, když se to nevejde do týdne:
  - **P1 (3–4 dny):** pád o zeď (A), podráždění (B), sousedka (C), `tune_view_mode` (E), měření (F).
  - **P2 (1–2 dny):** alarm auta a pes (D).
- **Složitost pro hráče** je nízká. Nic se neučí z nápovědy, čte to z těla a zvuku. Riziko: náhodný pád
  působí jako chyba. Brání tomu vzácnost (globální cooldown), viditelná příčina (rychlost, roh, hlouček),
  zvuk a jediný projev na přechod (princip 13).
- **Plánovatelnost.** Strop šance a cooldowny brání tomu, aby se z rohu stal „trik“ (princip 9:
  částečná předvídatelnost). Kdyby hráč začal úmyslně kličkovat kolem rohů, snížit
  `tune_wall_fall_max_chance`.
- **Vazby:**
  - mozek zombie: nové důvody `IRRITATED` a `PULLED`,
  - tělo: stávající DOWN, STAGGERED a SWAY,
  - šíření: stav zóny,
  - hluk: princip 15, takže reakce na hluk nevysílá další hluk a hluk zombií se tlumí,
  - ViewField,
  - RunRecorder.
- **Výkon.** Hledání sousedky a hloučku jen u zombie do `tune_wall_fall_radius` od hráče a v rámci
  AI LOD.
- **Riziko laviny.** Alarm s 12 pulsy rychle podráždí všechno v dosahu 20 m. Je to záměr (alarm má
  táhnout), ale CHASE z něj nikdy nevznikne. Při playtestu sledovat počet zombií u auta.

**Nejlevnější test (pravidlo 5 skillu).** Scénář F6 „Živý roh“: aréna s rohem budovy, auto s alarmem
u rohu, pes za plotem, 6 zombií v hloučku. Hráč je rozhoní a vede kolem rohu, pak dvakrát po sobě
udělá hluk. Režisér ho zahraje 5× (asi 10 minut) a v F2 napíše, jestli pád vypadal jako tělo, nebo
jako chyba. Teprve potom ladit čísla na městě. Boti ověří jen meze: rozložení šance (pravidla 3 a 4),
řetěz strhnutí = 1 a že alarm ani pes nespustí CHASE. Živost samotnou boti neměří (log 2026-12-18).

**Technická rozhodnutí** (zapsat do `docs/decisions/log.md` při schválení):

- **Čistá logika jako `static func` s testy:**
  - `FallLogic.chance(v, turn_deg, crowd, params)`,
  - `IrritationLogic.step(level, timer, event, window, hold)`,
  - `NeighbourLogic.pick_pull(...)`,
  - automaty alarmu a psa.
- **Pád** používá stávající `ZombieBody.knock_down(timers, lie)` s `lie = tune_wall_fall_lie`. Nový
  stav těla nevzniká.
- **Podráždění** je čítač na zombii vedle `lure_source`, ne nový stav mozku. Úroveň 2 jen mění
  rychlost, otáčení a dosah kroku v pravidle 82 (`telo_a_utek.md`).
- **Nové signály v `Events`:**
  - `zombie_fell(zombie, cause, info)`,
  - `zombie_irritated(zombie, level, source_kind)`,
  - `zombie_pulled(zombie, by, distance)`,
  - `zombie_tripped(zombie)`,
  - `zombie_shoved(zombie, by)`,
  - `alarm_started(at)`,
  - `dog_barked(at, series)`.

  RunRecorder je jen poslouchá.
- **Zóna** pro pravidlo 16 se určuje podle pozice zombie, ne podle `home_zone`, protože členové
  fronty zónu mění.
- **Silueta** je přepsání materiálu na modelu (jednobarevný, bez nového shaderu). Uzel a stín řídí
  ViewField jako dnes.
- **Auto a pes** jsou nové greybox scény v `scenes/world/` a jejich místa jsou v JSON plánu úrovně.

## 8. Otevřené otázky pro režiséra

1. **Platí silueta jen v režimu 1 (normální viditelnost), nebo má nahradit úplné skrytí i v režimu 0?**
   Doporučuji jen v režimu 1. Režim 0 zůstane čisté jádro GDD a A/B porovnání bude ostré.
2. **Má pes štěkat i na zombie, nebo jen na hráče?** Doporučuji i na zombie: pes pak hráči prozradí,
   co se děje za rohem, a svět působí živěji. Cenou je, že se dřív „vyštěká“ (`tune_dog_max_series`).
3. **Má podráždění vést až k honu i bez zraku?** Tedy krok hráče do 6 m od podrážděné zombie ji
   rozhoní. Doporučuji ano, jinak kritérium „podráždění až do honu“ závisí jen na náhodě, jestli
   zombie hráče uvidí.
4. **Když se 0.0.11 nevejde do týdne, mám odložit alarm a psa (P2) až za 0.1.0, nebo zmenšit P1?**
   Doporučuji odložit P2. Pád a podráždění jsou jádro živosti, okolí je nadstavba.

**Rozhodnutí režiséra (2026-12-18): vše podle doporučení.** (1) Silueta jen v režimu 1, režim 0 zůstává
čisté jádro GDD. (2) Pes štěká i na zombie. (3) Krok hráče do 6 m rozhoní podrážděnou zombii i bez zraku.
(4) Když se 0.0.11 nevejde do týdne, odkládá se P2 (alarm, pes) až za 0.1.0, P1 se nezmenšuje.

## Návrh z knih (čeká na schválení režiséra)

Z rešerše výtahů 2026-12-18 (rozhodnutí režiséra v `docs/decisions/log.md`): jde do této specifikace
jako návrh, ne do pilotu.

**(5) Svět si pamatuje změny hráče** (Darkwood, This War of Mine)
- Cíl: otevřené dveře, rozbité okno, posunutý nábytek jsou stopa, kterou zombie může najít.
- Pravidla: jedna změna = jeden podnět pro nejvýš jednu zombii (nejbližší bloudící do `tune_trace_range`,
  pak příznak „spotřebováno“). Podnět je slabý INVESTIGATE (`Lure.NOISE`), ne CHASE. Zombie hledá místo,
  ne hráče.
- Navázání: `BuildingDiff` už ukládá dveře, otvory a nábytek (`record`, `record_opening`,
  `record_furniture`); přibude příznak `trace_used` u položky, přežije zahození interiéru.
- Rizika: zaplavení mapy a „trik“ s rozbíjením oken jako návnadou. Pojistky: příznak, globální
  cooldown, podnět jen pro jednu zombii.
- Odhad: 1 kolo AI týmu.

**(6) Zvuky skutečných událostí mimo dohled** (Alien: Isolation, L4D)
- Cíl: hráč slyší proměnu souseda nebo rozbité okno jinde ze správného směru.
- Pravidla: zdroj je jen událost simulace (`zombie_fell`, proměna, rozbité okno), nikdy fejk. Hlasitost
  klesá se vzdáleností a zdí, směr podle skutečné polohy. Nejvýš 1 takový zvuk za
  `tune_far_event_cooldown` s.
- Rizika: každý zvuk musí mít v záznamu pokusu svou událost (test). Nesmí prozradit přesnou polohu
  neviděné zombie. Souvisí s větví `exp/zvuky`.
- Odhad: 1–2 kola AI týmu.
