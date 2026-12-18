# Domov (0.0.7)

Stav: návrh ke schválení producentem (autonomní režim). Greybox, žádná nová grafika.
Navazuje na: `telo_a_utek.md` (Door, bouchání, pravidlo 87), `interiery.md` (stavy dveří a oken,
`BuildingDiff`, háčky `Door.durability`, `Door.barricade`, `WindowState.BOARDED`), `loot.md`
(`ItemData`, `carry_class`, `HomeAnchor`, prkna, kladivo), `obrana.md` (materiály H/R/B),
`boj_jako_volba.md` (zásahy, kop, odstrčení), `rvacka_pri_chyceni.md` (druhá zombie = smrt),
`sireni.md` (fronta, `safe_home`, pravidla 33 a 35).

## 1. Záměr

Barikádování oken a dveří, výdrž barikád, zombie do nich bouchají. Odtlačit nábytek (skříň před
dveře), hodnota barikády z hmotnosti a materiálu, žádná „povolená místa“, víc řešení jedné
situace. Barikády ničí jen zombie přilákané hlukem nebo světlem. U barikády nebo v úzkém místě
jde zvládnout vlnu zombií, které lezou po jedné. Hluk boje přivolá další a barikáda slábne
(roadmapa 0.0.7).

## 2. Cíl pro hráče

Hráč zabere obyčejný byt a udělá z něj úkryt věcmi, které v něm najde nebo donese: zatluče okno,
přitlačí skříň ke dveřím, zbytečné věci nechá být, protože „polštář nic nezmění“. Obléhání cítí
jako **napětí s pravidly, kterým rozumí**: když je potichu, bouchání odezní. Když bojuje nebo
zatlouká, slyší, jak dřevo praská a venku jich přibývá. V úzkém místě se chvíli brání po jedné
(vybojovaná odměna), ale ví, že to nevydrží napořád, a má připravenou cestu ven.
Hodnota: **bezpečí, které si vybojoval sám**, a s ním **pocit kompetence**. Strach pak plyne
z toho, že ho může ztratit.

## 3. Pravidla

### 3.1 Otvor a jeho výdrž

1. **Otvor** jsou dveře nebo okno v přízemí. Okno výš než 1,5 m nad nohama zombie se dál jen
   vrčí (`interiery.md`), barikáda tam nic nemění.
2. Každý zavřený otvor má **výdrž**, tedy jedno číslo, které je součtem dílů:
   - dveře: `tune_door_hp`, vypáčené (PRIED) jen `tune_door_hp × tune_pried_factor`;
   - celé sklo: `tune_glass_hp`; rozbité okno: 0;
   - každé přibité prkno: `tune_board_hp`;
   - každý kus nábytku, který otvor blokuje (3.3): `BarricadeValue.of(item)`.
   Otevřené dveře nebo rozbité okno bez prken mají výdrž 0 a jsou průchozí.
3. `BarricadeValue.of(item) = floor10(mass × tune_hp_per_kg × H × (1 − 0,5 × B))`, kde H a B
   jsou z materiálu (`obrana.md` 4b) a `floor10` zaokrouhluje dolů na desetiny. Věc lehčí než
   `tune_min_block_mass` dává 0. Kontrolní hodnoty (test): dřevěná skříň 60 kg ≈ 23, dřevěný
   stůl 20 kg ≈ 7,6, plastová židle 4 kg = 0, lednice (ocel) 70 kg = 70, polštář = 0.
   Jde o `static func` bez tabulky povolených kusů. Rozhoduje jen `ItemData`.
4. Výdrž otvoru je součástí `BuildingDiff`: přežije zahození interiéru a domov (`safe_home`) se
   nezahazuje nikdy.
5. Když výdrž klesne na 0, otvor **povolí**: dveře přejdou do stavu BROKEN (průchozí, už nejdou
   zavřít), prkna odpadnou na zem jako nepoužitelná, nábytek se odsune o `tune_break_shove` po
   normále stěny dovnitř a stranou z otvoru. Povolení je **hluk bariéry**
   (`tune_break_noise`), takže podle `sireni.md` 35 může přidat rezidenty k frontě.
6. Rozbité sklo okna přejde do BROKEN stejně jako dnes (0.0.5b). Okno v přízemí je pak průchozí,
   ale zombie jím **leze** (3.5).

### 3.2 Zatloukání (dveře i okna)

7. Zatlouct jde jen s prknem (tag `barricade`) v inventáři **a** kladivem nebo jiným předmětem
   s tagem `hammer`. Hráč drží E u otvoru (do 1,5 m) po dobu `tune_board_time` za jedno prkno.
   Puštění E přeruší úkon, prkno zůstane v inventáři a postup se ztratí (princip 24: známá délka,
   úkon zvolil hráč).
8. Každý úder kladiva (`tune_board_hits` za prkno) je hluk hráče `tune_board_noise`. První úder
   zazní do 100 ms od stisku.
9. Na jeden otvor jde nejvýš `tune_boards_max` prken. Zatlučené okno má stav BOARDED, dokud má
   aspoň jedno prkno.
10. Zatlučené okno **blokuje zrak oběma směry** a hluk propouští jako celé okno. Hráč tak volí
    mezi bezpečím a výhledem (otázka 1 pro režiséra).
11. Zatlučené dveře nejdou otevřít z žádné strany. Hráč je odbije držením E po dobu
    `tune_unboard_time` za prkno a prkno se mu vrátí. Odbíjení je hlučné stejně jako zatloukání.
12. Prkno jde přitlouct i na otvor, do kterého se zrovna bouchá (oprava pod útokem). Přidá výdrž,
    ale hluk zatloukání bouchání obnoví (3.4).

### 3.3 Tlačení nábytku

13. Věc s `carry_class == push` jde tlačit: hráč drží E u věci a pohybem ji posouvá před sebou.
    Rychlost je `tune_push_speed × min(1, tune_push_ref_mass / mass)`, ale nejméně
    `tune_push_min_speed`. Věc těžší než `tune_push_max_mass` se nehne a ukáže gesto „nejde“.
14. Při tlačení hráč nemá zbraň, nesprintuje, nekope a neodstrkuje. Puštění E tlačení okamžitě
    ukončí (princip 24).
15. Tlačení je hluk hráče: `tune_push_noise` každých `tune_push_noise_interval`. Šoupání skříně
    slyší ulice.
16. Tlačená věc se pohybuje kinematicky (`move_and_collide` proti vrstvě zdí, nábytku a postav),
    nikdy neprojde zdí a nikdy nepostrčí zombii. Narazí a zastaví se.
17. Věc **blokuje otvor**, když její půdorys pokrývá aspoň `tune_block_cover` šířky otvoru
    a leží do `tune_block_depth` od roviny otvoru, z kterékoli strany. Žádná jiná podmínka
    (žádná povolená místa). Rozhoduje `static func BarricadeLogic.blocks_opening(...)`.
18. Do výdrže se počítá nejvýš `tune_block_items_max` blokujících věcí na otvor. Věci z třídy
    `hands` (stůl, židle) blokují také, když je hráč položí na správné místo, ale mají malou hodnotu.
19. Nábytek před dveřmi blokuje i hráče. Kdo zabarikáduje jediné dveře, musí je odtlačit, když
    chce ven, nebo použít jinou cestu.
20. Poloha nábytku se ukládá do `BuildingDiff`.

### 3.4 Kdo bouchá a jak

21. Zombie nikdy neotevírá dveře a nikdy neodtlačí nábytek. Otvor jen bouchá, dokud nepovolí.
22. Zombie bouchá do otvoru, jen když je **přilákaná**. Platí tabulka stav × podnět
    (`static func BarricadeLogic.should_bang(state, stimulus)`, test na každý řádek):

    | Stav zombie | Poslední podnět | Bouchá? |
    |---|---|---|
    | CHASE | vidí nebo slyší hráče za otvorem | ano |
    | INVESTIGATE | hluk se `source` hráč (krok, boj, zatloukání, tlačení, rvačka) nebo hluk bariéry | ano |
    | INVESTIGATE | světlo (`stimulus LIGHT`, háček pro 0.0.8, v 0.0.7 se nevysílá) | ano |
    | INVESTIGATE | hluk jiné zombie (pravidlo 87, generace ≥ 1) | ne, dojde k otvoru, postojí, pak SEARCH |
    | WANDER, IDLE, SEARCH, člen fronty bez podnětu | – | ne, obejde (cíle mimo `safe_home`, `sireni.md` 35a) |

23. Bouchající zombie dá úder každých `tune_bang_interval` a ubere `tune_bang_damage`
    × osobní násobič (±`tune_bang_spread`, ze seedu zombie). Úder je hluk se `source` zombie
    (`tune_bang_noise`) a podle pravidla 87 nikoho nestrhne do CHASE ani nepřidá k frontě.
24. Bouchání trvá `tune_door_bang_time` od posledního podnětu z tabulky (řádky „ano“). Každý nový
    takový podnět odpočet obnoví. Potom zombie přejde do SEARCH. Tichý hráč tedy barikádu
    neztrácí, hlučný ano.
25. U jednoho otvoru bouchá nejvýš `tune_bang_slots_door` zombií (u okna `tune_bang_slots_window`).
    Ostatní přilákané čekají ve frontě za nimi a cestu nepřepočítávají, dokud se slot neuvolní.
26. Mimo aktivní oblast (`tune_active_radius` ze šíření) se barikády nepoškozují. Zombie mimo
    aktivní oblast jsou jen čísla a nebouchají (otázka 3 pro režiséra).

### 3.5 Úzké místo a vlna po jedné

27. Povolené dveře, rozbité okno v přízemí a schodiště jsou **úzká místa** s kapacitou 1: v
    otvoru smí být jen jedna zombie (`ChokeToken` na otvor). Ostatní čekají za ní.
28. Zombie leze rozbitým nebo odbitým oknem `tune_window_climb_time`. Během lezení nechytá,
    každý zásah lezení přeruší a vrátí ji ven (odstrčení i kop ji vyhodí ven s plným
    `tune_window_climb_time` znovu).
29. Zombie ve dveřích chytá normálně. **Když chytí hráče, opustí otvor** (rvačka ji vtáhne
    o `tune_grab_pull` dovnitř) a token se uvolní. Další zombie tak může projít, a podle
    `rvacka_pri_chyceni.md` 17 druhá zombie znamená smrt. Úzké místo chrání jen toho, kdo se
    nenechá chytit.
30. Boj v úzkém místě se řídí beze změny pravidly `boj_jako_volba.md`: žádná rána nezabije,
    nejméně 3 zásahy, zabití trvá nejméně 2 s. Odstrčení a kop do otvoru zombii vrátí za práh
    a zablokují ty za ní (`boj_jako_volba.md` 117).
31. Každý zásah, odstrčení i kop je hluk hráče (už dnes). Přiláká rezidenty a frontu, které pak
    bouchají do **ostatních** otvorů domova. Barikáda jinde slábne, dokud hráč bojuje.
32. Hra hráči nikde neřekne, kolik jich ještě přijde. Ví to jen podle toho, co slyší a vidí.

### 3.6 Čitelnost (žádné skryté prahy)

33. Každý otvor ukazuje výdrž ve třech stupních podle podílu z výdrže v okamžiku, kdy začalo
    poslední bouchání: **drží** (> 66 %), **praská** (33–66 %: prkna i nábytek se při úderu
    viditelně cuknou, zvuk praskání), **povoluje** (< 33 %: dveře pootevřené o 10° a
    zablokované, světlá škvíra, prkna nakřivo). Greybox: změna barvy a natočení kvádrů.
34. Úder do otvoru je zástupný zvuk ze syntézy (dřevo / kov podle materiálu dílu s největší
    výdrží) a hráč ho slyší přes celý byt.
35. F3 ukazuje u každého otvoru číslo výdrže, počet obsazených slotů, držitele tokenu a důvod
    bouchání (řádek tabulky 22).
36. Vlastní pozice postav, které hráč nevidí, se řídí `smysly.md` (hráč za zatlučeným oknem
    zombie nevidí, jen slyší).

### 3.7 Domov a víc řešení

37. Barikádovat jde **kdekoli**, nejen v domově (`HomeAnchor`). Domov se liší jen tím, že se
    nezahazuje a že do něj nemíří bloudění (`safe_home`).
38. Testovací byt (krok 7 plánu, `/level`) má aspoň dva východy (dveře a okno do dvora nebo
    druhé dveře), aspoň jednu skříň ≥ 50 kg, stůl, dvě okna v přízemí a v bytě nebo cestou
    4 prkna a kladivo. Tak má jedna situace aspoň tři řešení: zatlouct, zatarasit nábytkem,
    utéct druhým východem (případně odlákat hodem, který dodalo 0.0.6).

## 4. Laditelná čísla

Uzel `BarricadeTuning` ve skupině `tunable`. Výchozí hodnoty jsou odhad a musí projít simulací
v kroku 0 (cíle v kap. 6).

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_door_hp` | 20 | výdrž | 8–40 | Holé dveře déle vydrží, zatloukání a nábytek ztrácejí smysl. |
| `tune_pried_factor` | 0.4 | × | 0.2–1.0 | Vypáčené dveře jsou skoro jako celé, páčení přestane mít cenu. |
| `tune_glass_hp` | 4 | výdrž | 1–10 | Celé okno vydrží déle, zatloukání oken se odkládá. |
| `tune_board_hp` | 12 | výdrž / prkno | 6–20 | Prkna jsou silnější než nábytek, tlačení ztrácí smysl. |
| `tune_boards_max` | 3 | ks | 2–5 | Jeden otvor jde zpevnit víc, prkna se hromadí na jedné díře. |
| `tune_board_time` | 2.4 | s / prkno | 1.2–4 | Zatloukání je delší a hlučnější, je potřeba ho udělat předem. |
| `tune_board_hits` | 4 | úder / prkno | 2–6 | Víc hlukových pulzů za prkno, zatloukání víc láká. |
| `tune_board_noise` | 14 | m | 8–20 | Zatloukání slyší víc zombií. |
| `tune_unboard_time` | 1.5 | s / prkno | 0.8–3 | Únik zatlučenými dveřmi trvá déle. |
| `tune_hp_per_kg` | 1.0 | výdrž / kg | 0.5–2 | Nábytek váží víc než prkna, skříň se stane univerzální odpovědí. |
| `tune_min_block_mass` | 5 | kg | 2–10 | Víc lehkých věcí nepočítá vůbec („polštář nic“). |
| `tune_push_speed` | 1.6 | m/s | 1.0–2.5 | Tlačení lehčích kusů je rychlejší. |
| `tune_push_ref_mass` | 20 | kg | 10–40 | Těžký nábytek zpomaluje méně. |
| `tune_push_min_speed` | 0.3 | m/s | 0.15–0.6 | Nejtěžší kusy jdou posunout rychleji. |
| `tune_push_max_mass` | 150 | kg | 80–250 | Pohne se i s lednicí nebo pianem. |
| `tune_push_noise` | 6 | m | 3–12 | Šoupání nábytku láká z větší dálky. |
| `tune_push_noise_interval` | 0.5 | s | 0.3–1.0 | Méně pulzů hluku při tlačení. |
| `tune_block_cover` | 0.6 | podíl šířky | 0.4–0.9 | Nábytek musí stát přesněji, aby se počítal. |
| `tune_block_depth` | 0.8 | m | 0.4–1.2 | Nábytek se počítá i dál od otvoru. |
| `tune_block_items_max` | 3 | ks | 1–5 | Víc kusů na sobě, jeden otvor jde zatarasit skoro navždy. |
| `tune_bang_interval` | 0.8 | s | 0.5–1.5 | (už existuje) Údery řidší, barikáda drží déle. |
| `tune_bang_damage` | 0.35 | výdrž / úder | 0.25–1.5 | Barikády padají rychleji. (krok 0: 0,5 → 0,35) |
| `tune_bang_spread` | 0.2 | ± podíl | 0–0.4 | Víc rozdílů mezi zombiemi, méně předvídatelný pád. |
| `tune_bang_noise` | 15 | m | 8–20 | (už existuje) Úder slyší víc zombií (jen INVESTIGATE, útlum). |
| `tune_door_bang_time` | 6 | s | 3–12 | (už existuje) Jeden hluk stojí víc výdrže, ticho chrání méně. |
| `tune_bang_slots_door` | 3 | zombie | 1–4 | U dveří bouchá víc najednou, pád rychlejší. |
| `tune_bang_slots_window` | 2 | zombie | 1–3 | U okna bouchá víc najednou. |
| `tune_break_shove` | 0.6 | m | 0.3–1.2 | Povolený nábytek odletí dál a uvolní víc místa. |
| `tune_break_noise` | 20 | m | 12–30 | Povolení otvoru přivolá víc (hluk bariéry). |
| `tune_window_climb_time` | 1.2 | s | 0.6–2.0 | Okno je lepší úzké místo, víc času na zásahy. |
| `tune_grab_pull` | 0.6 | m | 0.3–1.0 | Chycená zombie víc uvolní otvor, druhá se dostane dovnitř dřív. |

Kontrola cíle (výchozí čísla): dveře + skříň + 3 prkna ≈ 79. Tři zombie bouchají 1,9 výdrže/s,
tedy při nepřetržitém hluku hráče padne barikáda asi za 42 s. Jeden hlukový podnět (6 s) stojí
asi 11 výdrže. Tichý hráč tedy přečká asi 7 podnětů.

Krok 0 (`python tools/sim_barricade.py`, 200 běhů, příchod zombií 5–25 s): s úderem 0,5 povolí domov
D1/D2 (dveře + skříň 42,9, okno + 2 prkna 28) při 3–10 zombiích už za 26 s, pod cílem D2 (30–90 s).
S `tune_bang_damage` 0,35 vychází D2 při 3–10 zombiích 34–80 s ve všech bězích, D1 (1–3 podněty)
nepovolí nikdy. Jedna osamělá zombie potřebuje 62–143 s. Dveře + skříň + 3 prkna (79) pak padnou
při nepřetržitém hluku asi za 60 s.

## 5. Mimo rozsah

- Stavění od základů, výroba prken nebo hřebíků (GDD „Co NEDĚLÁME“). Hřebíky se nepočítají,
  stačí prkno a kladivo.
- Oprava povolených dveří a vrácení skla (BROKEN je konečný stav).
- Zombie otevírající dveře nebo odtlačující nábytek, šplhání zombií do pater.
- Světlo jako podnět: jen háček `stimulus LIGHT` v tabulce 22, vysílá ho až 0.0.8.
- Poškozování barikád mimo aktivní oblast (pravidlo 26).
- Víc materiálů, než už mají `obrana.md` a `loot.md`. Žádná nová grafika, jen kvádry a barvy.
- Pasti, hroty, „věžová obrana“. Kosení není cíl běhu, jen možnost (GDD Boj a kosení).
- Přeživší hlídající barikády (Fáze C).

## 6. Jak poznáme, že je to zábavné

Otázka milníku: **je zábavné zabrat existující byt a opevnit ho ze světa, ne z menu?** (pilíř 3)

Playtest (režisér, se zapsaným očekáváním předem):
1. Hráč použije aspoň **dvě různá řešení** (prkna, nábytek, druhý východ, odlákání) a aspoň
   jednou vědomě nechá něco být, protože „to nepomůže“ (polštář, židle).
2. Hráč aspoň jednou **ztichne, aby bouchání přestalo**, a nahlas nebo v poznámce F2 popíše
   pravidlo („když jsem potichu, přestanou“). Ověřuje se tím, že pravidlo 24 je čitelné.
3. V úzkém místě zvládne vlnu 3–6 zombií po jedné a pak **odejde dřív, než barikáda jinde
   povolí**, nebo zemře a umí říct proč (chytila mě, prošla druhá).
4. Verdikt: „Opevnil jsem to já“, ne „hra mi ukázala, kam dát barikádu“.

Měřitelné (záznam pokusů, `export_runs --analyze`) a boti (F6):

| Bot | Scénář | Cíl |
|---|---|---|
| D1 Tichý | domov s dveřmi + skříní, oknem zatlučeným 2 prkny, fronta projde ulicí, hráč stojí | barikáda nepovolí v ≥ 4 z 5 běhů, žádná zombie neudělá úder bez řádku „ano“ v tabulce 22 |
| D2 Hlučný | stejný domov, bot každé 2 s útočí do vzduchu (hluk boje) | některý otvor povolí za 30–90 s v 5 z 5 |
| D3 Bloudění | domov bez hluku, 10 min bez fronty, 8 rezidentů | 0 úderů do otvorů domova |
| D4 Úzké místo | povolené dveře, 5 zombií, bot s latí stojí 1,5 m za prahem, kope a seká | ≥ 3 zabité po jedné v ≥ 3 z 5 běhů, každé zabití ≥ 2 s a ≥ 3 zásahy, smrt jen přes druhou zombii po chycení |
| D5 Okno | rozbité okno v přízemí, 4 zombie, bot zasahuje lezoucí | žádné chycení během lezení, ≥ 1 zombie vyhozena ven zásahem |
| D6 Výkon | 30 aktivních zombií u domova (3 otvory, sloty a fronty čekajících) | ≥ 60 FPS, AI ≤ 4 ms na snímek, žádný přepočet cesty u čekající zombie mimo uvolnění slotu |

Testy čisté logiky: `BarricadeValue.of` (kontrolní hodnoty z pravidla 3), součet výdrže otvoru,
`blocks_opening` (pokrytí, hloubka, obě strany), `should_bang` (každý řádek tabulky), odpočet
bouchání a jeho obnova, sloty, `ChokeToken` (uvolnění při chycení), rychlost tlačení,
`BuildingDiff` zahodit → vytvořit → stejná výdrž, prkna i poloha nábytku.

## 7. Kompromisy a nejlevnější test

**Emoce a hodnota:** obléhání má být napětí, které hráč ovládá svým chováním (ticho = bezpečí,
hluk = cena), a pocit kompetence z vlastního opevnění. Bez čitelného pravidla 24 by bouchání
působilo jako náhoda a pilíř 3 by se změnil na loterii (principy: emoce místo funkce, žádné
skryté prahy, čitelná změna chování).

**Cena:**
- Vývoj: asi 6 dní (kap. 8). Nejdražší je tlačení (fyzika v Godotu) a úzké místo (fronta čekajících).
- Pro hráče: dvě nové akce (držet E u otvoru, držet E u nábytku). Obě používají existující E
  a gesto „nejde“, takže žádné nové tlačítko.
- Vazby: Door (výdrž místo nekonečna), okna (BOARDED), `BuildingDiff`, hluk a pravidlo 87,
  šíření (hluk bariéry podle 35, pool `tune_max_active`, fronta cest `tune_paths_per_frame`),
  boj (beze změny), rvačka (beze změny, jen token).
- Riziko pro pilíř 2: kosení v úzkém místě. Brzdí ho pravidla 29 (chycení uvolní otvor) a 31
  (boj láká k ostatním otvorům).

**Nejlevnější test (krok 0, dřív než Godot):** HTML nebo tabulka se simulací jednoho domova
(3 otvory, vstupy: kusy barikády, počet zombií, rytmus hluku hráče), která spočítá čas do
povolení. Musí vyjít cíle botů D1 a D2. Teprve pak greybox: jedna místnost se dvěma dveřmi,
skříň a 4 zombie na prázdné ploše, bez města. Pokud ani tam „ztichnout = přestanou“ nefunguje
na pocit, nemá smysl stavět zbytek.

## 8. Kroky (max 1 týden) a pořadí řezu

0. Simulace výdrže v HTML/tabulce (krok 0 výše), čísla do kap. 4. (designér + programátor, 0,5 dne)
1. `BarricadeValue`, výdrž otvoru, povolení (BROKEN, odsunutí, hluk bariéry), `BuildingDiff`.
   Testy. (1 den)
2. `should_bang`, odpočet a jeho obnova, sloty, čekání bez přepočtu cesty, údery a hluk.
   Testy, boti D1 a D3. (1 den)
3. Zatloukání a odbíjení prken, okno BOARDED blokuje zrak. (0,5 dne)
4. Tlačení nábytku (kinematika) a `blocks_opening`. Test „nikdy neprojde zdí“. (1 den)
5. Úzké místo: `ChokeToken`, lezení oknem, chycení uvolní token. Boti D4 a D5. (1 den)
6. Čitelnost: tři stupně, zástupné zvuky, F3. (0,5 dne)
7. `/level` testovací byt (pravidlo 38), boti D2 a D6, QA, `/verdikt`. (0,5–1 den)

**Pořadí řezu** (když se to nestíhá, škrtá se odshora, jádro 1–4 zůstává):
1. Oprava pod útokem (pravidlo 12) a odbíjení prken (11). Prkna na dveřích pak nejdou sundat.
2. Lezení oknem (28). Rozbité okno se chová jako dveře.
3. Tři stupně čitelnosti (33). Zůstane jen zvuk úderu a F3, stupně přijdou v 0.0.8.
4. `ChokeToken` (27, 29). Úzké místo se spolehne na vyhýbání navigace. Pak je nutné znovu
   změřit D4, jestli se kosení nestalo bezpečným.

## 9. Rizika

- **Fyzika tlačení** (zaseknutí, průchod zdí): proto kinematika místo RigidBody a test zdí.
  Když se nábytek zasekne, hráč ho může tlačit jen v ose kolmé ke zdi (záložní řešení, rozhodne
  programátor podle testu).
- **Zombie u barikády bez cesty**: čekající zombie stojí a nepřepočítává cestu (pravidlo 25).
  Po SEARCH dostane cíl mimo `safe_home`.
- **Kosení je bezpečné** (pilíř 2): hlídá ho D4. Když bot zvládá > 6 zombií po sobě bez rizika,
  zkrátí se `tune_window_climb_time` nebo prodlouží `tune_grab_pull`.
- **Pravidlo 24 je pro hráče neviditelné**: hlídá kritérium 2. Když neprojde, prodlouží se
  `tune_door_bang_time` a přidá se zřetelný zvuk „vzdávám to“ (vrčení), až zombie přejde do SEARCH.
- **Jedna odpověď na všechno** (skříň vyhrává vždy): simulace v kroku 0 ověří, že
  prkna + okno a nábytek + dveře mají srovnatelnou cenu v čase a hluku.
- **Výkon** s 30 zombiemi a frontami čekajících: D6, fronta cest z BUG-37.

## 10. Otevřené otázky pro režiséra (max 3)

1. **Zatlučené okno: bezpečí, nebo výhled?** Doporučuji, aby zatlučené okno blokovalo zrak
   oběma směry (pravidlo 10). Hráč volí, jestli frontu uvidí přicházet, nebo bude mít okno pevné.
   Alternativa: jedno prkno nechá škvíru, víc prken zrak zavře.
2. **Jak dlouho má jít kosit v úzkém místě?** Doporučuji 3–6 zombií po jedné (zhruba 30–60 s),
   pak hluk boje oslabí jiný otvor natolik, že je rozumné utéct. Delší kosení posouvá hru
   k akci, kratší k útěku.
3. **Bouchají zombie do domova, i když je hráč daleko?** Doporučuji v pilotu ne (pravidlo 26):
   co hráč opevnil, najde po návratu stejné. Pilíř 1 („svět žije i bez hráče“) by chtěl ano, ale
   ztráta bez možnosti cokoli udělat oslabí pilíř 3.

## 11. Soulad s knihami

| Doporučení (zdroj) | Jak to spec plní | Odchylka a důvod |
|---|---|---|
| Emoce a lidská hodnota před funkcí (experience-engine pravidla 1, 2, 5; principy) | Kap. 2 a 7: bezpečí vlastní prací, kompetence, napětí řízené hlukem | – |
| Odezva do 100 ms | Pravidlo 8: první úder kladiva do 100 ms, tlačení se rozjede hned | – |
| Žádné skryté prahy, čitelné změny chování | Pravidla 33–35 (tři stupně, zvuk, F3), 24 (ticho = konec bouchání) | Přesné číslo výdrže hráč nevidí, jen stupně. Diegetika a čtení stavu bez HUD (GDD) |
| Tabulka stav × vstup | Tabulka 22 jako `static func` s testem na řádek | – |
| Princip 15: handler hluku sám hluk nešíří; pravidlo 87 | Úder je hluk zombie s útlumem, nikoho nestrhne do CHASE ani do fronty (23) | Povolení otvoru je hluk bariéry a frontu posílit smí (`sireni.md` 35, už schváleno) |
| Princip 24: kontrolu bere jen zvolená akce se známou délkou | Zatloukání a tlačení jen při držení E, puštění okamžitě končí (7, 14) | – |
| Strukturovaná nepředvídatelnost | ±`tune_bang_spread` ze seedu, počet přilákaných dle hluku | Pád barikády zůstává předvídatelný v řádu (stupně), náhoda jen v sekundách |
| Střídání intenzity a oddech 30–45 s | Ticho bouchání ukončí, oddech po frontě drží šíření (`sireni.md` 42) | – |
| Příběh ze systémů | Hluk → bouchání → praskání → útěk druhým východem vzniká z pravidel, ne ze skriptu | – |
| Simulace dřív než Godot (plan-z-knih ❌) | Krok 0: HTML/tabulka před greyboxem | – |
| Rozpor 2: „hluk boje přivolá další“ vs. neřetězení hordy | Hluk boje má `source` hráč a láká (31). Hluk zombií jen INVESTIGATE s útlumem a nebouchá (22) | – |
| Rozpor 3: ruční tabulka statistik (ai-for-games) | Hodnota z `ItemData` (3) | Odchylka: log 2026-12-16 „statistiky z fyziky“. Riziko nevyváženosti hlídá simulace v kroku 0 |
| Fronta potřebuje hlasitý zástupný zvuk | Beze změny z `sireni.md` 37, úder je slyšet přes byt (34) | – |
| A/B naslepo, playtest s očekáváním | Kap. 6: očekávání se zapíše předem. A/B pro `tune_door_bang_time` 6 vs. 10 s, pokud kritérium 2 neprojde | A/B jen podmíněně (čas milníku) |
