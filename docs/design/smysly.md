# Smysly: zorné pole hráče a prostorový zvuk (`smysly`, milník 0.0.4a)

> Zadání režiséra 2026-12-16 (GDD „Co hráč vidí a slyší“, log: otázka 9a pohled za myší, otázka 19 rozdělení 0.0.4).
> Na stávající aréně, **do 3 dnů**, greybox, bez města. Verze se nevydává zvlášť (0.0.4 vyjde po 0.0.4b).
> Kontrola: nekoliduje s pilíři (podporuje 2: strach z hluku, 1: hráč vidí a slyší blížící se hrozbu),
> „Co NEDĚLÁME“ ani ADR. Respektuje GDD „žádné herní berličky“ (žádné značky poslední polohy, šipky, ikony).
> Zapracuje rozpor 1 z `plan-z-knih.md` (ohlédnutí a „za zády nic“ vs. princip 24): pravidla 25–27.

## Pojmy (aby se nepletly)

- **Výhled hráče** (`view_*`, tato specifikace): co vidí **hráč** na obrazovce. Určuje, které postavy se kreslí.
- **Periferie zombie** (`peripheral_*`, `periferni_videni.md`): co vidí **zombie**. Tady se nemění.
- **Slyšitelnost** (`hear_*`): co hráč slyší. Odlišné od **hluku** (`noise_emitted`), kterým hráč láká zombie.
- Svět (terén, ulice, budovy zvenku, mrtvá těla) je vidět vždy a celý, beze mlhy.

## 1. Záměr

„Svět vidím celý, ale lidi a zombie jen tam, kam se dívám; co nevidím, slyším.“ (režisér 2026-12-16)

## 2. Cíl pro hráče

- Při útěku se **ohlédne** a ví, že to něco stojí: dokud se dívá za sebe, nevidí před sebe a jde pomaleji.
- Zombie za zády **neviděl, ale slyšel**: kroky zleva zezadu, hlasitost říká, jak je blízko. Napětí vzniká z toho,
  že neví, ale tuší (princip 2).
- Neprohrává „slepě“. Každé chycení jde vysvětlit („slyšel jsem ji, nevšiml jsem si“, „ohlédl jsem se pozdě“),
  nikdy „zabila mě zombie, kterou jsem nemohl ani vidět, ani slyšet“. Výpad zezadu je vždy slyšet dřív, než dopadne.
- Emoce: nejistota a ostražitost, pak úleva, když se ohlédne a nic tam není. Lidská hodnota: bezpečí a znalost.

## 3. Pravidla

### A. Směr pohledu a cena ohlédnutí

1. Směr pohledu hráče `view_yaw` míří ke kurzoru myši (už existuje: `Player.aim_yaw()`), pohyb zůstává na klávesách.
   Bez kurzoru platí natočení těla.
2. `view_yaw` sleduje kurzor rychlostí `tune_view_turn_speed` (720 °/s, 180° za 0,25 s). Otáčet se začne v prvním snímku
   po pohybu myši (odezva do 100 ms, princip 4).
3. Rychlost pohybu se násobí `look_slow_factor`: odklon pohledu od směru pohybu do `tune_look_free_angle` (90°) je zadarmo,
   od 90° do 180° násobič **lineárně klesá** na `tune_look_back_factor` (0,7). Stání a pohyb bez kláves se netrestají.
4. Zpomalení platí v chůzi, plížení, běhu i sprintu. Nahrazuje `backpedal_factor` a `tune_backpedal_factor` z 0.0.3d
   (0,75 jen v chůzi a plížení → hladká křivka 0,7 pro všechny režimy). Je to další násobič cílové rychlosti před
   `Motion.accel_step`, odezva na klávesy zůstává okamžitá, rychlost se mění plynule akcelerací (princip 4, 6).
5. Zpomalení **nebere kontrolu**: hráč se hýbe a mění směr dál, jen pomaleji (princip 24). Při chycení, přeskoku a rvačce
   se násobič nepoužije.

### B. Zorné pole (co se kreslí)

6. Skupina `viewable` = živé postavy (zombie, soused, později lidé). Postava je viditelná jen když ji hráč vidí podle
   pravidel 7–10; jinak se její `Visual` skryje **včetně stínu**. Svět a mrtvá těla se skupiny netýkají.
7. **Střed:** úhel mezi `view_yaw` a postavou ≤ `tune_view_half_angle` (55°), vzdálenost ≤ `tune_view_range` (20 m).
8. **Periferie:** úhel ≤ `tune_view_peripheral_angle` (100°), vzdálenost ≤ `tune_view_peripheral_range` (10 m).
   Periferie vidí i stojící postavy (na rozdíl od zombie).
9. **Blízký dotek:** vzdálenost ≤ `tune_view_sense_radius` (výchozí 0 m = za zády opravdu nic, GDD) je vidět bez ohledu na
   úhel. Páka spravedlnosti, zvedá se v F1.
10. **Volný výhled:** paprsek od očí hráče (1 m) k postavě nesmí zasáhnout vrstvu zdí (zeď, auto, sloup, zavřené dveře).
    Postava za překážkou je skrytá i ve středu kužele.
11. Použije se `ZombieBrain.can_see` (úhel + dosah + blízký smysl + zeď), dvakrát (střed, periferie). Platí „vidím ji, když by
    ona mohla vidět mě“ až na pravidla 8 a 9 (záměr: hráč je zrakově slabší než zombie, zvuk to vyrovnává).
12. **Vždy se kreslí:** zombie ve stavu ATTACK, zombie, která hráče drží (rvačka), a postava, kterou hráč právě zasáhl.
    Hráč, kterého něco drží, musí vidět, co ho drží.
13. Postava mimo pole **plynule zmizí** za `tune_view_fade_time` (0,15 s, `GeometryInstance3D.transparency`, bez shaderu).
    Zmizelá postava nenechá značku ani siluetu (jen F3, pravidlo 23). Při vstupu do pole se zobrazí za stejný čas.
14. **Hystereze proti blikání:** postava, která pole opustila, zmizí až po `tune_view_hold_time` (0,12 s) nepřetržité
    neviditelnosti. Vstup do pole je okamžitý.
15. Zorné pole se vyhodnocuje `tune_view_update_rate` (15×/s), rozloženě mezi postavy. Paprsek se pouští jen kandidátovi, který
    prošel úhlem a dosahem (stejný vzor jako `_sense_players`).

### C. Zvuk jako druhé oko

16. Zvuk je prostorový: `AudioStreamPlayer3D` v místě zdroje, **posluchač je na hráči** (`AudioListener3D`, výška
    `tune_audio_listener_height` 1,5 m), ne na kameře (ta je 14 m nad zemí a zkreslila by útlum).
17. **Panorama podle obrazovky, ne podle těla:** posluchač se otáčí podle `camera_yaw`. Zombie vpravo na obrazovce je vpravo
    v uších, i když se hráč dívá jinam; otočení kamery (Q / R) panoramu otočí s ní.
18. Hlasitost klesá se vzdáleností od `tune_audio_unit_size` (4 m); nad dosahem zdroje (pravidlo 20) se zdroj **nepřehrává**.
    Vzdálenost je čitelná z hlasitosti i z tlumení výšek (`attenuation_filter_cutoff_hz`).
19. **Akustická zeď:** zvuk jde za roh a kolem malých překážek (Millington kap. 10): tlumí ho jen **akustické zdi**, tedy budovy
    a silné zdi (vlastní kolizní vrstva), **ne** sloupy, auta a ploty. Leží-li mezi zdrojem a hráčem akustická zeď, zdroj
    se přefiltruje dolní propustí `tune_audio_wall_cutoff_hz` (1200 Hz) a dosah se zkrátí o `tune_audio_wall_range_factor`
    (0,6). Hráč pozná „je tu, ale za zdí“. (Zrak: pravidlo 10, ten zastaví i sloup a auto.)
20. **Zdroje a dosah slyšení** (zvuk nese stav zombie, princip 13). Kroky nastanou jen při skutečné rychlosti
    ≥ `tune_step_min_speed` jako u hráče:

    | Zdroj | Priorita | Dosah |
    |---|---|---|
    | Řev ohlášeného výpadu (`telo_a_utek.md` 20) | 1 (nejvyšší) | `tune_hear_range_burst` (32 m) |
    | Zachrčení při zahlédnutí / zaslechnutí (existuje) | 1 | `tune_alert_sound_range` (8 m) |
    | Krok zombie v CHASE | 2 | `tune_hear_range_chase` (26 m) |
    | Bouchání do dveří, zabouchnutí, páčení, boj | 3 | dosah hluku události × `tune_hear_noise_factor` (1,5) |
    | Krok zombie v INVESTIGATE / SEARCH | 4 | `tune_hear_range_investigate` (14 m) |
    | Krok zombie ve WANDER | 5 | `tune_hear_range_wander` (10 m) |

21. **Sluch nesmí lhát ani mlčet:** zvuk zombie vychází z její **skutečné polohy** (ne z `last_known`) a zombie v CHASE není
    nikdy tichá: do poloviny `tune_hear_range_chase` ji hráč slyší vždy (akustická zeď ji může ztlumit, ne ztišit).
22. Nejvýš `tune_audio_max_voices` (12) současně slyšitelných 3D přehrávačů, při přetečení se vypne zdroj s nejnižší
    prioritou a pak nejvzdálenější. **Priorita 1 (řev výpadu, zachrčení) se limitem nikdy nevypne a nesmí být zakryta**
    ostatními zvuky (hlasitost priority 1 ≥ ostatní). Zvuk hráčových kroků se do limitu nepočítá.

### D. Ochrana před slepým výpadem (rozpor s knihami, princip 24)

Ohlédnutí a „za zády nic“ berou hráči obraz. Kniha (Rogers kap. 11) a princip 24 požadují, aby nedobrovolná ztráta
kontroly (výpad) byla ohlášená. Proto:

25. **Výpad se vždy ohlásí zvukem.** Zombie nesmí zahájit pohyb výpadu, dokud neodezněl řev ohlášení po dobu `tune_burst_telegraph`
    (0,4 s, `telo_a_utek.md` 20) a zdroj nebyl **slyšitelný** hráči (vzdálenost ≤ `tune_hear_range_burst`, akustická zeď jen ztlumí).
    Dostane-li zombie povel k výpadu bez přehraného ohlášení (např. po přelézání nebo vyběhnutí zpoza rohu), ohlášení se přehraje
    a výpad se o jeho délku odloží.
26. **Minimální vzdálenost výpadu:** výpad nezačne blíž než `tune_burst_min_distance` (1,5 m) od hráče, měřeno k poloze hráče
    na začátku ohlášení. Do 1,5 m zombie přechází do běžného chycení (`tune_grab_windup`), ne do výpadu, takže hráč má vždy
    aspoň jeden korekční cyklus (~240 ms) na uhnutí.
27. **Směr a vzdálenost z ohlášení:** řev ohlášení se přehraje ze **skutečné polohy zombie** (ne z `last_known`) a podle pravidla 17
    zazní ve správném panoramatu. Hráč, který se dívá opačným směrem, tak ví, odkud výpad míří.

### E. Debug (F3)

23. F3 ukáže **zorné pole**: výseč středu a periferie kolem `view_yaw` v poloprůhledné barvě a kruh blízkého dotyku. Skryté
    postavy se kreslí jako **duch** (alfa `tune_view_ghost_alpha`) s důvodem `ÚHEL`, `DOSAH` nebo `ZEĎ`. Slyšené zdroje mají
    kruh dosahu a čáru k hráči (zdroje za akustickou zdí jinou barvou).
24. `RunRecorder` zapisuje `view_enter` / `view_leave` (zombie, vzdálenost, úhel), `heard` (zombie, zdroj, vzdálenost, za zdí
    ano/ne; jen při změně slyšitelnosti), `burst_telegraph` (zombie, vzdálenost, úhel proti `view_yaw`, byla v zorném poli
    ano/ne, slyšitelná ano/ne) a `burst_start`. K události `grab` pole `seen_ago` a `heard_ago` (s od posledního zahlédnutí
    a zaslechnutí zombie, která chytila). K události `reaction` (první změna směru pohybu o ≥ 30° nebo pohybu pohledu o ≥ 60°
    po `burst_telegraph`) doba reakce v s. Z nich se počítají kritéria 1 a 6.

## 4. Laditelná čísla

`@export var tune_*` (skupina `tunable`, F1). Hráč: `tune_view_*`, `tune_look_*` na `Player`; zvuk: `tune_audio_*`, `tune_hear_*`
na uzlu `SoundScape`; `tune_burst_min_distance` na zombii. V F1 seskupit podle vrstev a nahoře nechat hlavní tři:
`tune_look_back_factor`, `tune_view_peripheral_range`, `tune_hear_range_chase`.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_view_half_angle` | 55 | ° (poloviční) | 30–80 | Širší střed, ohlédnutí je potřeba méně často. |
| `tune_view_peripheral_angle` | 100 | ° | 60–140 | Slepý pruh za zády se zmenší; nad ~140° je vidět skoro vše. |
| `tune_view_range` | 20 | m | 10–30 | Zombie vidím z dálky, víc času na přípravu (kamera ukazuje ~20 m). |
| `tune_view_peripheral_range` | 10 | m | 3–20 | Bokem vidím dál, boční útok je méně nečekaný. |
| `tune_view_sense_radius` | 0 | m | 0–4 | Postavu těsně za zády vidím i bez ohlédnutí: spravedlivější, méně strachu. |
| `tune_view_turn_speed` | 720 | °/s | 180–1440 | Ohlédnutí je rychlejší, levnější. Pod 360 působí těžkopádně. |
| `tune_view_fade_time` | 0,15 | s | 0–0,5 | Postavy mizí a zjevují se pomaleji; 0 = okamžitě (nejlevnější). |
| `tune_view_hold_time` | 0,12 | s | 0–0,4 | Méně blikání u hran, postava za rohem zmizí později. |
| `tune_view_update_rate` | 15 | Hz | 5–30 | Přesnější okraj, víc práce CPU (ve městě držet nízko). |
| `tune_look_free_angle` | 90 | ° | 0–120 | Ohlédnutí je levnější, rozhlížení při běhu skoro nestojí. |
| `tune_look_back_factor` | 0,7 | × | 0,4–1,0 | Ohlédnutí méně bolí (1,0 = zadarmo, ztrácí smysl). |
| `tune_audio_listener_height` | 1,5 | m | 0–14 | Posluchač výš: plošší útlum blízkých zdrojů. |
| `tune_audio_unit_size` | 4 | m | 1–10 | Zdroje hlasitější z dálky, vzdálenost hůř čitelná. |
| `tune_audio_wall_cutoff_hz` | 1200 | Hz | 400–4000 | Akustické zdi tlumí méně (nad 3000 skoro vůbec). |
| `tune_audio_wall_range_factor` | 0,6 | × | 0,2–1,0 | Zdi zkracují dosah méně. |
| `tune_audio_max_voices` | 12 | ks | 4–24 | Víc zvuků najednou, víc práce (30 zombií ve městě). |
| `tune_hear_range_wander` | 10 | m | 4–20 | Bloudící zombii slyším dřív, ticho je kratší. |
| `tune_hear_range_investigate` | 14 | m | 6–24 | Zkoumající zombii slyším dřív. |
| `tune_hear_range_chase` | 26 | m | 12–40 | Pronásledující zombii slyším z dálky, ubývá „nevím odkud“. |
| `tune_hear_range_burst` | 32 | m | 12–45 | Řev výpadu zazní dál (ohlášení ve zvuku). |
| `tune_hear_noise_factor` | 1,5 | × | 1,0–3,0 | Bouchání, boj a páčení slyším dál než zombie. |
| `tune_burst_min_distance` | 1,5 | m | 0,8–3,0 | Výpad začíná dál od hráče, víc času na uhnutí, honička je zdlouhavější. |
| `tune_view_ghost_alpha` | 0,25 | – | 0–1 | Jen F3: sytost ducha skryté postavy. |

Test vztahů: `view_half_angle < view_peripheral_angle`, `view_peripheral_range ≤ view_range`, `look_free_angle ≤ 180`,
`0,4 ≤ look_back_factor ≤ 1`, `tune_hear_range_chase / 2 ≥ 8`, `tune_burst_min_distance ≥ 0,8`, `tune_burst_telegraph ≥ 0,3`.

## 5. Mimo rozsah

- **Tvorba zvuků** a nahrávky patří větvi `exp/zvuky` (soubory `tmp_*`, log 2026-12-17). Smysly počítají s tím, že zdrojem je
  libovolný `AudioStream` (dnes `synth.gd`, později `tmp_*`); mění se přiřazení souboru k události, ne přehrávač, útlum ani
  mapování. Do té doby jedou syntetické zvuky.
- Hudba, siréna, rozhlas a zvuk prostředí města (0.0.4b, 0.0.9a).
- **Noc** a menší dohled (0.0.8): `tune_view_range` a `tune_view_peripheral_range` se vynásobí parametrem `view_range_factor`.
- **Interiér** („do místnosti je vidět, až když v ní postava je“, 0.0.5a): zorné pole zůstává stejná funkce, zdi interiéru
  se přidají do vrstvy zdí.
- Značka poslední polohy zmizelé postavy, šipky, ikony nad hlavami, radar (GDD „žádné herní berličky“).
- Zorné pole zombie (zůstává, `periferni_videni.md`), nový stav automatu, animace a grafika.
- Hlasový chat a gamepad (0.2.0, menu). Kód ale nepředpokládá jediného hráče.
- Graf smyslů s místnostmi a průchody (Millington, kap. 10): až s interiéry; teď stačí akustická zeď.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií a schovávat se?“ Tady: **je útěk napínavý a spravedlivý, když za zády nic
není vidět a hráč se spoléhá na uši?** (verdikt plánu: napínavé a spravedlivé / upravit / zahodit).

**Záznam pokusů (`export_runs --analyze`, bot P1, hraní režiséra):**

1. **Spravedlnost:** `slepé chycení` = `grab`, kde `seen_ago > 3 s` **a** `heard_ago > 3 s`. Cíl: **0** v botských scénářích,
   v hraní režiséra nejvýš **1 z 10 chycení**. Víc = zvednout `tune_hear_range_chase`, `tune_view_peripheral_range` nebo
   `tune_view_sense_radius`.
2. **Čas na reakci:** medián od prvního vjemu (pohled nebo zvuk) po chycení ≥ **1,5 s**. Kratší = útěk je loterie.
3. **Ohlédnutí se používá:** aspoň v **1 ze 3** honiček přesune hráč pohled > 120° od směru pohybu a pohledem „zpět“ (> 90°)
   stráví **5–30 %** honičky. Pod 5 % je ohlédnutí zbytečné nebo moc drahé, nad 30 % je honička jen koukání zpět.
4. **Zvuk se čte:** v ≥ 70 % případů, kdy hráč při honičce změní směr nebo se ohlédne, to udělá do 1,5 s po začátku slyšitelného
   zdroje (`heard` → `view_yaw`). Zvuk tedy nese informaci.
5. **Regrese:** úspěšnost útěku v S3, S8, S9 a P1 se oproti 0.0.3e nezhorší o víc než 1 z 5; honička trvá dál 20–60 s.
6. **Reakce na výpad:** u každého `burst_telegraph` se měří doba reakce (událost `reaction`, pravidlo 24), zvlášť pro výpady
   zombie **v zorném poli** a **mimo něj** (za zády). Cíl: medián reakce na výpad **mimo** zorné pole ≤ **0,5 s**, ≥ **70 %**
   těchto výpadů má reakci do 0,8 s a rozdíl proti výpadům v zorném poli je ≤ **0,3 s** (zvuk nahradil obraz). **Výpadů mimo
   zorné pole bez slyšitelného ohlášení: 0** a výpadů zahájených blíž než `tune_burst_min_distance`: **0** (pravidla 25, 26). Chycení
   do 1 s po `burst_start` mimo zorné pole: nejvýš 1 z 10.

**Hraní režiséra (po 2 honičkách, F2):**

- „Kdy ses naposledy lekl? Viděl jsi, co tě lekla, nebo ne?“ (cíl: lekl ses zvuku nebo ohlédnutí, ne „zombie z ničeho“).
- „Chytila tě zombie, kterou jsi nemohl vidět ani slyšet?“ (cíl: nejvýš 1×).
- „Ohlédl ses aspoň jednou schválně? Stálo to za to?“ (cíl: ano, a ne „otrava“).
- „Poznal jsi podle zvuku, odkud zombie jde a jak je blízko? Slyšel jsi výpad dřív, než tě zasáhl?“ (cíl: směr, „blízko / daleko“,
  výpad ano).

**Naslepo (princip 25):** varianty **P1** (výchozí) a **P2** (`tune_view_sense_radius` 3 m, `tune_view_peripheral_range` 14 m)
bez prozrazení; režisér řekne, která víc „drží napětí a je fér“.

## 7. Kompromisy a nejlevnější test

- **Cena:** hráč ztrácí informaci a dohání ji sluchem a ohlédnutím, což je záměr. Největší riziko celého pilotu je frustrace
  „slepého“ chycení (plán 0.0.4a). Proto jsou všechny páky na F1 a kritéria 1 a 6 měří slepá chycení a výpady přímo.
- **Složitost pro hráče:** přibývá jedna dovednost (ohlédnutí) a jedno čtení (zvuk). Žádný nový ovládací prvek. Zpomalení je vidět
  na postavě, takže to není skrytý práh (princip 5).
- **Vazby:** `obrana.md` pravidlo 63 (zpomalení pozpátku nahrazeno), `telo_a_utek.md` (výpad: min. vzdálenost a ohlášení zvukem se
  doplňují k pravidlům 19–20), `periferni_videni.md` (zachrčení se využije), `rvacka_pri_chyceni.md` (pravidlo 12), 0.0.4b
  a 0.0.5a (zdi, výkon), 0.0.8 (násobič dohledu).
- **Výkon (60 FPS i ve městě):** žádný stínový, zakrývací ani postprocess průchod, žádný shader ani `SubViewport`. Jen `visible`
  a `transparency` na existujícím `Visual`; 15 Hz rozloženě; paprsek jen kandidátům po úhlu a dosahu (do ~450 paprsků/s i pro
  30 zombií); audio nejvýš 12 hlasů, zdroje mimo dosah se nepřehrávají. Zátěžový test v 0.0.4b (G3).
- **Nejlevnější test (půl dne):** nejdřív jen ohlédnutí (krok 2) + zorné pole (krok 3) **bez zvuku**, pak přidat **jen kroky
  zombie v CHASE a řev výpadu** a porovnat. Když hráč samotnými kroky pozná směr a vzdálenost, zbytek je doplněk; jinak se ladí zvuk,
  ne čísla.
- **Hodnota:** posouvá bezpečí a znalost; emoce je nejistota (principy 1, 2). „Neviděl jsem, ale slyšel jsem“ dělá z hrozby
  napětí, ne náhodu.

## 8. Rozsah a priority (max 3 dny, greybox)

**Den 1: ohlédnutí a logika.**
1. `game/scripts/player/view_logic.gd` (`extends RefCounted`, `static func`): `look_slow_factor`, `step_view_yaw`,
   `sees_character` (dvě volání `can_see`), `visibility_step` (hystereze + fade), `hear_range(state)`, `audible` (dosah + akustická
   zeď), `burst_allowed(telegraph_done, audible, distance, min_distance)`. Test `game/tests/test_view.gd`: stání, 90°, 135°, 180°
   (násobič), hranice 54° / 56° a 99° / 101°, dosah, zeď (zrak ano, akustická zeď jen budova), CHASE do poloviny dosahu vždy
   slyšitelná, hystereze, **výpad: bez dokončeného ohlášení nezačne, bez slyšitelnosti nezačne, v 1,4 m nezačne, v 1,6 m po
   ohlášení začne; zombie za zády (úhel 180°) při startu výpadu je slyšitelná v 100 % pokusů** (přesun hráče a zombie po
   mřížce vzdáleností 1,6–12 m a úhlů 0–360°).
2. Napojení `look_slow_factor` místo `backpedal_factor`, `view_yaw` za myší.

**Den 2: zorné pole ve hře + F3.**
3. Uzel `ViewField` v hlavní scéně, skupina `viewable`, `visible` + `transparency`, výjimky (pravidlo 12), F3 (23), `RunRecorder` (24).
   Bot: krok `look` (směr pohledu), scénář „výpad zezadu“ (zombie startuje za zády hráče, hráč běží od ní).

**Den 3: zvuk a ověření.**
4. Uzel `SoundScape`: `AudioListener3D` podle `camera_yaw`, přehrávače zombie (krok podle stavu, řev výpadu), útlum, akustická zeď,
   limit hlasů s prioritami; zdroj zvuku zaměnitelný za `tmp_*`. Napojení `burst_allowed` do výpadu zombie.
5. QA: bot scénáře (kritéria 1–6), hraní režiséra, `/verdikt`.

**Škrtá se (v pořadí), když se nestíhá:** fade a hystereze (okamžité), zvuky stavů mimo kroky a výpad, filtr akustické zdi,
`tune_view_ghost_alpha`. **Nevynechává se:** ohlédnutí s cenou, zorné pole se zdí, prostorový zvuk kroků zombie v CHASE,
**ochrana výpadu (pravidla 25–27)** a `seen_ago` / `heard_ago` / `reaction` (bez nich kritéria 1 a 6 nejdou změřit).

## 9. Technické poznámky (rozhodnuto týmem, zapsat do `docs/decisions/log.md` při stavbě)

- `AudioListener3D` na pomocném uzlu v hráči, který se netočí s tělem; `make_current()`; rotace = animovaný `camera_yaw`.
  `AudioStreamPlayer3D` s inverse distance, `unit_size` = `tune_audio_unit_size`, `max_distance` = dosah zdroje.
  Přehrávače zombie jsou v poolu 12.
- Akustická zeď je vlastní vrstva kolizí (budovy, silné zdi); zrak používá vrstvu zdí včetně sloupů a aut. Výsledek paprsku se
  cachuje pro dvojici zdroj–hráč ve snímku.
- `view_yaw` je jediný zdroj pravdy pro zorné pole i F3. Tělo se dál otáčí podle `facing_target` (běh po směru), zorné pole ho
  nenásleduje.
- Zvuk zombie nevysílá `noise_emitted` (princip 15); hluk hráče se nemění.
- Pravidla 25–26 jsou brána ve výpadu zombie (`ZombieBrain.burst_step`), čistá funkce `burst_allowed` ji hlídá; telegraph a
  řev jsou existující (`telo_a_utek.md` 20), přibývá jen podmínka slyšitelnosti a minimální vzdálenost.
- `tune_backpedal_factor` se ruší, preset se přepíše na `tune_look_back_factor`; zapsat do CHANGELOGu.

## 10. Soulad s knihami

| Princip / doporučení knihy | Jak specifikace plní (nebo proč se odchyluje) |
|---|---|
| 2: očekávání je polovina strachu | Zombie za zády se nezobrazí, ale ozve (kroky, řev výpadu): hráč tuší, neví (pravidla 6, 20). |
| 4: odezva do 100 ms, plynulost na vizuálu | `view_yaw` se točí od 1. snímku, zpomalení je akcelerace cílové rychlosti, ne zpožděný vstup (2, 4). |
| 5: žádné skryté prahy ani módy | Zpomalení je spojitá křivka a vidět na postavě; zorné pole je vidět v F3 (3, 23). |
| 6: únava mění schopnosti, ne odezvu | Cena ohlédnutí je v rychlosti, ne v zadrhnutí kláves (4). |
| 11: blízký smysl je dotek | Zombie beze změny. Hráčův `tune_view_sense_radius` 0 je odchylka (GDD: za zády nic); laditelná, kritérium 1 ji hlídá. |
| 13: hráč čte změny chování | Kroky se mění podle stavu zombie, řev ohlašuje výpad (20, 25). |
| 24 a Rogers kap. 11: nedobrovolná ztráta kontroly se ohlásí; výpad slyšet i mimo záběr | Pravidla 25–27: výpad jen po slyšitelném ohlášení, nejblíž 1,5 m, test a měření reakce (kritérium 6). Řeší rozpor 1 z `plan-z-knih.md`. |
| Millington (kap. 10): podnět má sílu a práh, zvuk jde za roh | Dosahy slyšení = síla; akustickou zeď tvoří jen budovy a silné zdi, ne sloupy, auta a ploty (19). |
| Millington: vyhodnocení od levného k drahému, zrak dotazem | Dosah, úhel, pak paprsek; 15 Hz rozloženě (15). |
| Millington: hry zkracují dohled, na dlouhé ulici útěk selhává | `tune_view_range` 20 m a násobič pro noc a město (5, 7). |
| Game feel (kap. 9, 10): zástupné zvuky mají priority, výstraha se nezakryje | Tabulka priorit a pravidlo 22 (priorita 1 se nikdy nevypne). |
| L4D (Booth): hráč má mít čas reagovat, zombie vznikají mimo dohled | Zvuk dává varování místo značek; spawn mimo zorné pole zůstává pro 0.0.9a. |
| Swink (game feel): ladí se vztahy čísel, pocit naslepo | Čísla jsou `tune_*` s rozsahy a varianty P1 / P2 (4, 6). |
| Rogers kap. 11: rozestupy v sekundách | Kritérium 2 a 6 jsou v sekundách reakce. |
| Odchylka: periferie hráče vidí i stojící postavy | Zombie jen pohyb (`periferni_videni.md`); hráč musí číst scénu z izometrie, kompromis čitelnosti. |
| Čitelnost (Norman, Schell čočka 41, principy 1 a 5): hráč musí chápat, proč něco nevidí | Ztmavení mimo pohled ukazuje hranici zorného pole a obrys poslední polohy říká „tam byla“, bez značky či ikony (28–36). |
| Millington (kap. 10, zrak i sluch jako podnět se směrem a silou); Swink: vjem se ukazuje tam, kde je pozornost | Ztmavení respektuje překážky (zrak a stín ze stejných obrysů, 37–41). Slyšené a neviděné zvuky mají oblouček u hráče se směrem a hrubou silou, rozmazaný, bez polohy (42–49): sluch dostane směr, který reproduktory shora nedávají, a pořád jen „tuší“, ne „ví“ (princip 2). |

## 11. Otevřené otázky pro režiséra (max 2)

1. **Rozhlížení ve stoje zdarma, nebo drahé?** Podle návrhu stojící hráč otáčí pohled zdarma (cena je jen za pohyb), takže
   „zastavit a rozhlédnout se“ je vždy bezpečná, jen pomalá volba. Má i rozhlížení ve stoje trochu stát (výdrž, pomalejší
   otáčení), nebo je zadarmo správně?
2. **Smí vzácně přijít „slepé“ chycení?** Návrh cílí na ≤ 1 z 10 (strach potřebuje i nespravedlnost, kterou jde zpětně vysvětlit);
   výpad bez ohlášení je ale zakázán vždy. Chceš tvrdou spravedlnost (0), nebo malé procento nečekaného?

## 12. Čitelnost skrytých postav (doplněk 2026-12-17)

> Zadání režiséra po hraní: „je super, jak nejsou vidět, když na ně nekoukáme, ale pochopí to hráči? Vypadá to, jako by zombie
> byli duchové.“ Příčina: postavy mimo pohled mizí, ale svět zůstává stejně světlý, takže hráč nevidí, **kam nevidí**.
> Pravidlo 13 („nenechá značku ani siluetu“) se **mění**: skrytá postava nechá krátce obrys (pravidla 31–35). GDD „žádné herní
> berličky“ platí dál: obrys není ikona ani šipka, je to doznívající vjem, zmizí sám a nenavádí.
> Výhoda pohledu shora zůstává: hráč nevidí za roh, ztmavení nic neodhaluje, jen ukazuje hranici.

### A. Ztmavení mimo pohled

28. Plocha mimo zorné pole se **jemně ztmaví** (`tune_view_shade_alpha`, výchozí 0,35, nikdy ne černá): ulice, zdi a dveře zůstávají
    čitelné, ztmaví se jen to, kam hráč nevidí. Tvar kopíruje `View.view_params`: střed (úhel `half`, dosah `range`), periferie
    (úhel `peripheral`, dosah `peripheral_range`) a kruh blízkého dotyku (`sense`), vše kolem `view_yaw`. Uvnitř je plocha čistá.
29. Okraj je **plynulý**: průhlednost roste od nuly na vnitřní hranici k plné hodnotě po šířce `tune_view_shade_soft` (výchozí
    3 m); úhlové hrany kuželů se vyhladí (přechod ±3°). Ztmavení sleduje hráče a jeho `view_yaw`, takže se otáčí s pohledem.
30. **Levná cesta, bez postprocessu:** jedna průsvitná unshaded plocha (`MeshInstance3D` s barvami vrcholů, 3 prstence × 96 úseků)
    těsně nad zemí (0,05 m), připnutá k hráči, přenastavovaná z CPU; jeden draw call, bez shaderu, `SubViewport` a stínového
    průchodu, bez zápisu hloubky, bez stínů. **Vědomý kompromis:** zdi, auta a předměty nad zemí výřezem neořezává a netmaví
    (ztmavuje se země, ne objemy). Ztmavení tedy neříká „za zdí je tma“, jen „sem se nedíváš“; zrak za zdí řeší pravidlo 10.
    Vypnutí: `tune_view_shade_alpha` = 0 (uzel se skryje).

### B. Poslední známá poloha

31. Když postava **zmizí z pohledu** (přechod `shown` z ano na ne, ne smrt a ne odstranění ze scény), zůstane na místě, kde
    byla vidět naposledy (poloha a natočení z posledního vyhodnocení, kdy ji hráč viděl), **obrys z drobných kuliček**.
    Obrys jsou body vzorkované z kapsle postavy (výška 1,8 m, poloměr 0,35 m, povrch), tedy v póze a směru v okamžiku zmizení.
    Počet `tune_view_memory_dots` (výchozí 60).
32. Vzorkování je **deterministické ze seedu** (id postavy a počet zmizení): stejný seed dá stejné body, obrys nemrská mezi snímky.
33. Kuličky **zůstávají na místě a mizí po jedné v náhodném pořadí** během `tune_view_memory_time` (výchozí 2,5 s): každá má
    své vteřinové místo v náhodné permutaci a krátce (0,3 s) zprůhlední, než zmizí. **Žádné rozlétání, pohyb ani třpyt.**
    Čas 0 = obrys se nevytvoří.
34. Barva je **tlumená tmavě šedá** (alfa 0,8 → 0, unshaded), čitelná na světlé zemi i na ztmavení. Je to jen doznívání,
    **nenavádí** (nehýbe se za postavou, netvoří šipku, nezobrazuje se pro mrtvá těla).
35. Když je postava **znovu vidět**, její obrys **hned zmizí**. Nejvýš 16 obrysů najednou, nejstarší se při přetečení zahodí.
    Vykreslení: jeden `MultiMeshInstance3D` (kuličky `SphereMesh` o 4 úsecích, bez stínů) pro všechny obrysy, stav na CPU,
    zapisují se jen živé kuličky (`visible_instance_count`).

### C. Cit zblízka

36. `tune_view_sense_radius` má výchozí hodnotu **1,5 m** (dřív 0): postavu do 1,5 m vidí hráč i za zády (pravidlo 9, stejně
    jako zombie `tune_sense_radius` 1,5 m). Pravidla to unesou: pravidlo 9 už existuje, pravidlo 10 (zeď) ho dál omezuje,
    ochrana výpadu (26) je na 1,5 m také a kritérium 1 se zlepší. Odchylka od GDD „za zády nic“ se zužuje na „za zády nic
    dál než krok“ (Tomáš schválil 2026-12-17).

### D. Laditelná čísla a presety

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_view_shade_alpha` | 0,35 | – | 0–0,8 | Hranice pohledu je jasnější, svět mimo pohled tmavší; 0 = vypnuto. |
| `tune_view_shade_soft` | 3 | m | 0,5–8 | Měkčí okraj, hranice je méně ostrá. |
| `tune_view_shade_color` | `#1A1F2E` (0,10; 0,12; 0,18) | barva | – | Barva ztmavení: tlumená tmavě šedomodrá, **ne černá** (režisér: černá je na takovou hru moc intenzivní). Interiéry (0.0.5a) kryjí místnosti ve stejném tónu. Jen inspektor, panel F1 umí čísla. |
| `tune_view_memory_time` | 2,5 | s | 0–6 | Obrys zmizelé postavy doznívá déle (0 = vůbec). |
| `tune_view_memory_dots` | 60 | ks | 20–120 | Hustší obrys, víc práce (a víc instancí v MultiMesh). |
| `tune_view_sense_radius` | 1,5 | m | 0–4 | (už existuje, mění se výchozí 0 → 1,5). |

Vše na `Player` (skupina `tunable`, panel F1). F3 duch (`tune_view_ghost_alpha`) zůstává.

Presety (`game/presets/`): `default.json`, `feel_p1.json` a `feel_p2.json` dostanou nové klíče se stejnými hodnotami
(P1 a P2 se smí lišit jen v `Melee.tune_hit_ends_swing`). Nové presety jen s klíči smyslů: `smysly_mirne.json` (shade 0,2,
memory 4 s, sense 2,0) a `smysly_prisne.json` (shade 0,5, memory 1,5 s, sense 0,8).

### E. Jak poznáme, že to funguje

- Hráč v první minutě po otázce „proč tam zombie není?“ odpoví „nedívám se tam“, ne „je to duch“ (F2 poznámka).
- Víc než jedno „to nebylo fér“ za pokus = zmírnit (`smysly_mirne`).
- Výkon: žádný nový draw call kromě 2 (plocha, MultiMesh); 60 FPS ve městě beze změny (měření v 0.0.4b).
- Test: tvar poloměru ztmavení (střed, bok, záda), vzorkování kuliček (počet, v kapsli, stejný seed = stejné body), pořadí
  mizení (permutace), alfa v čase (všechny na začátku, žádná na konci, monotónně ubývá počet).

Mimo rozsah: rozpoznatelný „typ“ postavy v obrysu, zvuková stopa obrysu, ztmavení zdí a stropů (až s interiéry 0.0.5a).

## 13. Překážky a slyšené směry (doplněk 2, 2026-12-17)

> Zadání režiséra po hraní (F2, 17:16): „překážky by měly viditelně omezovat výhled – takhle to vypadá, že mám vidět něco,
> co nevidím, protože je to za překážkou“ a „sluch moc nepomůže, z tohoto pohledu se nedá určit, jestli je zvuk vlevo
> nebo vpravo“. Schváleno (log 2026-12-17): ztmavení se zakrytím překážkami a obloučky slyšených, neviděných zvuků.
> Vizuální jazyk: co vidíš = plné, co víš nebo tušíš = kuličky a obloučky. Výkonová pravidla §12 platí dál: žádný
> postprocess, stínový průchod, shader ani `SubViewport`. Kompromis „ztmavuje se země, ne objemy“ (30) platí i tady.

### A. Ztmavení za překážkami

37. **Překážky = vrstva zdí zraku (2).** Z oka hráče (výška `View.EYE_HEIGHT` 1 m) se v rovině země spočítá viditelnostní
    polygon z **půdorysů kolizních tvarů ve vrstvě 2**, které leží do dosahu `max(tune_view_range, tune_view_peripheral_range)`
    a svisle sahají přes výšku očí. Dnes to jsou: aréna a hřiště (obvodové zdi, příčka, místnost, sloupy, auta, na hřišti
    navíc zídky a vysoká auta ≥ 1,2 m) a hřiště pohybu (obvod, sloupy, řada aut). **Nízký plot** (0,9 m) ve vrstvě 2 není:
    přes něj je vidět, nestíní a postava za ním se kreslí (beze změny proti dnešku). Půdorys tvaru = konvexní obal průmětu
    jeho rohů (Box: 8 rohů; jiný tvar: vrcholy `get_debug_mesh`), ve vlastní mezipaměti, přepočte se jen při změně
    transformace (dveře, které se pohnou, se tak promítnou samy).
38. **Za překážkou stejné ztmavení jako mimo pohled** (stejná barva `tune_view_shade_color` a alfa `tune_view_shade_alpha`,
    stejná jedna plocha z §12, 30). Vnitřní poloměr ztmavení v každém směru = menší z hranice pohledu (28) a vzdálenosti
    k první překážce. Za lícem překážky naroste ztmavení do plné síly za `tune_view_shadow_soft` (0,5 m), hranice pohledu
    si nechává `tune_view_shade_soft`. Boční hrana stínu (paprsek přes roh) je **ostrá**: je to čára „odsud nevidíš“ a sedí
    přesně na pravidlo 39. Plocha má kromě rovnoměrných 96 směrů i směry přesně na rozích překážek (± 0,0005 rad), takže
    hrana stínu leží na rohu a při pohybu necuká.
39. **Jeden zdroj pravdy:** postava je skrytá za překážkou (důvod `ZEĎ`, pravidlo 10) právě tehdy, když úsečka oko–postava
    v rovině protne hranu ze **stejných půdorysů**, ze kterých je stín. Fyzikální paprsek zraku **hráče** se tím nahrazuje
    (zrak zombie zůstává na svém paprsku, `periferni_videni.md`). Postava ve stínu je skrytá, ve světle vidět; rozdíl je jen
    v měkkém pásu za lícem (`tune_view_shadow_soft`), kde je zem už tmavší, ale postava za překážkou je skrytá vždy.
40. **Přepočet:** stín se přepočítá `tune_view_shadow_rate` (60 Hz) krát za sekundu, ale **jen když** se hráč posunul
    o > 2 cm, otočil pohled, nebo se změnily půdorysy. Plocha leží tam, odkud byla spočítána (stín se mezi přepočty neposouvá
    s hráčem). Seznam tvarů v dosahu se obnoví dotazem tvaru (koule dosah + 2 m) při posunu o > 1 m nebo 4×/s.
    Zorné pole postav (15) běží dál na `tune_view_update_rate`, ale proti aktuálním půdorysům.
41. **Háček pro interiéry (0.0.5a, exp/interiery):** (1) zdi interiéru stačí dát do vrstvy 2, stín i zrak je převezmou samy;
    (2) `ViewField.sees_point(world_pos) -> bool` odpoví „vidí hráč toto místo“ ze stejných půdorysů a zorného pole (kryt
    místnosti se rozhodne, zda místnost odkrýt); (3) nefyzikální zakrytí (např. zavřené dveře bez kolize, střecha)
    přidá později uzel ve skupině `view_occluder` s metodou `view_polygons(eye: Vector3) -> Array[PackedVector2Array]`, kterou
    `ViewField` přičte k půdorysům. Bod (3) se teď nestaví, jen se drží tvar rozhraní (čistá logika bere libovolné polygony).

### B. Obloučky slyšených zvuků

42. **Kdy:** zvuk zombie, který hráč **slyší** podle pravidel SoundScape, a zombie přitom **není vidět** (`ViewField.is_shown`):
    přehraný krok (20, pool SoundScape), řev ohlášení výpadu (`burst_audible`, 25) a zachrčení (do `tune_alert_sound_range`
    zombie, akustická zeď dosah zkrátí jako u kroků). Vlastní kroky hráče, viditelné zombie a hluk boje oblouček nemají.
43. **Kde:** na kružnici kolem hráče o poloměru `tune_sound_cue_radius` (2,5 m), těsně nad zemí, ve směru zdroje ve světě.
    Ne okraj obrazovky: pozornost je při útěku u postavy, kruh je ve stejném prostoru jako obrys z kuliček (31), směr
    na zemi platí i po otočení kamery (Q/R) a okraj obrazovky by byl HUD, tedy berlička. 2,5 m leží za blízkým dotekem
    (1,5 m), takže oblouček nepřekryje postavu u hráče.
44. **Tvar a síla:** oblouček z kuliček (stejné kuličky jako obrys, tlumená šedá). Krok: 3 malé kuličky, oblouk 12°;
    zachrčení: 5 kuliček, 22°; řev výpadu: 9 větších kuliček, 40°. Síla = základ druhu (krok 0,35, zachrčení 0,65, řev 1,0)
    × √(1 − vzdálenost / dosah), za akustickou zdí × 0,6, nejméně 0,15 (slyšený zvuk je vždy aspoň trochu vidět). Alfa =
    `tune_sound_cue_alpha` × síla, délka oblouku × (0,6 + 0,4 × síla). Hrubou vzdálenost tak nese jen síla.
45. **Rozmazání:** směr obloučku se posune o náhodný úhel v rozmezí ± `tune_sound_cue_spread` × (0,5 + 0,5 × vzdálenost / dosah),
    každý zvuk znovu (kroky téže zombie se chvějí kolem skutečného směru). Ukazuje jen směr a „blízko / daleko“,
    nikdy polohu.
46. **Čas:** oblouček žije `tune_sound_cue_time` (0,8 s), řev 1,5×: náběh 0,08 s, pak lineárně vyhasne. Nový krok téže zombie
    **nahradí** její krokový oblouček (nesčítají se), zachrčení a řev mají vlastní.
47. **Limit:** nejvýš 8 obloučků najednou. Při přetečení se nahradí nejslabší z obloučků se **stejnou nebo nižší** prioritou
    (řev > zachrčení > krok), jinak se nový zahodí. Řev se kvůli krokům nikdy nezahodí.
48. **Vykreslení:** jeden `MultiMeshInstance3D` (kuličky `SphereMesh` o 4 úsecích, bez stínů, unshaded) nad plochou ztmavení,
    stav na CPU, `visible_instance_count`. `tune_sound_cue_alpha` 0 = vypnuto.
49. **Bez navádění:** oblouček nesleduje zombii, po vzniku se nehýbe (jen hráč se posune, kruh jde s ním), nezobrazí se
    pro viditelné zombie a zmizí sám. Není to šipka ani ikona (GDD „žádné herní berličky“), je to doznívající vjem jako obrys.

### C. Laditelná čísla a presety

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_view_shadow_soft` | 0,5 | m | 0–3 | Stín za překážkou nabíhá pozvolněji; 0 = ostrá hrana na lícu. |
| `tune_view_shadow_rate` | 60 | Hz | 15–60 | Stín přesněji sleduje pohyb; víc práce CPU (přepočet jen při pohybu). |
| `tune_sound_cue_radius` | 2,5 | m | 1,5–5 | Obloučky dál od postavy: méně překážejí, hůř se sledují při útěku. |
| `tune_sound_cue_time` | 0,8 | s | 0,3–2 | Oblouček doznívá déle, víc „paměti“ zvuku, víc šumu na obrazovce. |
| `tune_sound_cue_spread` | 20 | ° | 0–45 | Směr je nepřesnější (víc „tuším“, méně „vím“); 0 = přesný směr. |
| `tune_sound_cue_alpha` | 0,6 | – | 0–1 | Obloučky výraznější; 0 = vypnuto. |

Vše na `Player` (skupina `tunable`, panel F1), stejně jako §12. Presety: `default.json`, `feel_p1.json`, `feel_p2.json`
dostanou nové klíče se stejnými hodnotami (P1 a P2 se liší dál jen v `Melee.tune_hit_ends_swing`). `smysly_mirne.json`:
shadow_soft 1,0, cue_alpha 0,8, cue_time 1,2, cue_spread 10. `smysly_prisne.json`: shadow_soft 0,3, cue_alpha 0,4,
cue_time 0,5, cue_spread 30.

### D. Jak poznáme, že to funguje

- Hráč na otázku „proč nevidíš zombie za autem?“ odpoví „je za autem, tam je stín“ (F2 poznámka), ne „je duch“.
- Hráč u zombie mimo pohled řekne, zda jde zleva, nebo zprava, a ohlédne se správným směrem (F2; v záznamu pokusů
  kritérium 4 v §6: změna směru nebo ohlédnutí do 1,5 s po slyšeném zdroji ≥ 70 %).
- Spravedlnost beze změny: víc než jedno „to nebylo fér“ za pokus = `smysly_mirne`.
- Výkon (hřiště, aréna, hřiště pohybu): přepočet stínu a obloučků **průměr ≤ 0,5 ms za snímek, žádná špička nad 2 ms**,
  jen 1 nový draw call (MultiMesh obloučků; stín je ve stávající ploše ztmavení).
- Testy: půdorys boxu (otočený, posunutý, mimo výšku očí), hrany čelem k oku, poloměr ve směru (volno, zeď, roh),
  směry na rozích, zakrytí bodu (za zdí, vedle zdi, uvnitř tvaru), shoda stínu a zakrytí pro mřížku bodů, mesh (počty
  vrcholů, alfa). Obloučky: kdy vzniknou, síla (druh, vzdálenost, zeď), rozmazání v mezích a deterministické ze seedu,
  počet a délka oblouku, alfa v čase, nahrazení kroku téže zombie, limit s prioritou.

### E. Kompromisy

- **Půdorysy tvarů, ne vějíř paprsků.** Vějíř 180–360 fyzikálních paprsků při 15 Hz je 2 700–5 400 dotazů/s, každý s režií
  GDScriptu (parametry, slovník výsledku), a hrana stínu by skákala po 1–2° (při 15 m to je 25–50 cm), tedy cukala při
  pohybu. Půdorysy: jeden dotaz tvaru za čas, půdorys v mezipaměti, pak jen geometrie hran v dosahu (desítky), přesná
  hrana na rohu. Cena: počítá se v 2D (výška jen jako filtr „sahá přes oči“), konkávní tvar (trimesh) se bere jako konvexní
  obal (přecení zakrytí). Ve městě (0.0.4b) jsou budovy a auta boxy, takže to nevadí; kdyby ne, rozdělí se na konvexní kusy.
- **Zrak hráče přechází z fyzikálního paprsku na 2D půdorysy** (39), aby stín a viditelnost postav nikdy neřekly něco jiného.
  Rozdíl proti paprsku je jen u tvarů, které nesahají přes výšku očí (ve vrstvě 2 dnes nejsou žádné).
- **Ostrá boční hrana stínu:** měkký okraj jen radiálně za lícem. Měkká boční hrana by ukazovala „napůl vidím“, které
  pravidla zraku neznají.
- **Obloučky dávají směr, který stereo shora nedává.** Je to informace navíc (zmírní strach), proto rozmazání, síla jen
  hrubá a vše na F1 s přísnou variantou. Kdyby hráč přestal poslouchat a jen koukal na obloučky, zvětšit spread a ztlumit
  alfu (`smysly_prisne`).
