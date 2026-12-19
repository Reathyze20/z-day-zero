# Loot a potřeby (milník 0.0.6)

Stav: návrh ke schválení producentem (autonomní režim). Navazuje na `obrana.md` (předmět v ruce, `ItemData`
s poli `tags`, `hydration`, `slots`), `rvacka_pri_chyceni.md` (zranění, rána zblízka předmětem), `telo_a_utek.md`
(tabulka vstupů 67) a `smysly.md`. Greybox: kvádry, žádná nová grafika, žádné nové modely.

Poznámka k podkladům: `mesto.md` a `sireni.md` zatím nevznikly, takže zóny a město jsou tady jen **háčky**
(sekce 7), ne závislost. Interiéry 0.0.5a/b se specifikují souběžně; kontejnery jsou samostatná scéna, která
jde postavit na aréně i na ulici a v interiérech se jen napojí.

## 1. Záměr

„Kontejnery s lootem, inventář pár předmětů, žízeň a pití; hlad v pilotu není.“ (roadmapa 0.0.6, režisér
2026-12-16) K tomu zranění a smrt z 0.0.3e+ ověřené s lootem v rukou a cestou domů.

## 2. Cíl pro hráče

- Hráč má **důvod jít do rizika**: voda, prkna, páčidlo, baterka a kanystr leží v místech, kam se ven neleze
  (sklep, garáž, kryt, auto), a doma jsou k ničemu bez toho, co přinese. Jde tedy ven s plánem: „potřebuju prkna a vodu“.
- Hráč **nesmí chtít všechno**. Prohledávání hlučí a trvá, batoh má 8 míst, velká věc zabere ruce (a tím zbraň)
  a zpomalí, žízeň tiká. Nejlepší výprava je krátká: vzít, co je potřeba, a jít domů.
- Hráč **se rozhoduje pod tlakem**: pustit kanystr a utéct, nebo ho vzít s sebou a riskovat chycení. Nůž v batohu
  je bezpečnější pro záda, nůž v ruce pro rvačku.
- Pocit: chytrá chamtivost, zlodějské napětí („ještě jednu skříň, nebo už domů?“) a úleva, když doma
  položí na hromadu to, co přinesl.

Emoce: napětí z rozhodnutí a strach ze ztráty (příručka 01), úleva po návratu. Lidská hodnota: **zásoby a
bezpečí** (příručka 01, pravidlo 1 skillu). Odměňovaná dovednost: plánování výpravy, čtení světa („kam by dal
zavařeniny člověk té doby“), hospodaření s hlukem (příručka 02, 04).

## 3. Pravidla

### A. Předměty a nesení

1. Nové záznamy `ItemData` pilotu (greybox kvádry): `voda` (láhev, `hydration` 35, tag `drink`), `kompot`
   (zavařovací sklenice, 25, tag `drink`, sklo, rozbije se při upuštění z ruky na tvrdo jako láhev v obraně),
   `prkna` (svazek, tag `barricade`), `bateri` (baterka, tag `light`), `kanystr` (palivo, tag `fuel`, plastový).
   Páčidlo, kladivo, nůž, pánev, lať, židle, kýbl a láhev z `obrana.md` zůstávají. Barikáda a agregát se jimi
   neřeší (0.0.7, 0.0.9b), tady jen leží a nosí se.
2. Každý předmět má třídu nesení `carry_class(size, mass)` jako `static func`: `pack` (nejdelší rozměr ≤
   `tune_pack_max_length` a hmotnost ≤ `tune_pack_max_mass`), `hands` (větší, hmotnost ≤ `tune_push_only_mass`),
   `push` (těžší). `slots` z `ItemData` vždy 1 v pilotu.
3. Ruka (uchopený předmět) je jedna, jako v `obrana.md`. Batoh má `tune_pack_slots` (8) míst, váha se nesčítá (GDD).
4. `E` na předmětu v dosahu: třída `pack` jde do prvního volného místa batohu; když je plný a ruka prázdná, jde
   do ruky; když je plný i ruka, předmět se **vymění s rukou** (pravidlo 6 z obrany). Třída `hands`: do ruky, nebo
   výměna. Třída `push`: nic se nezvedne a ukáže se popisek „příliš těžké, jde jen tlačit“ (tlačení až 0.0.7).
5. Klávesy `1`–`8` vymění ruku s daným místem batohu (prázdná ruka vezme, prázdné místo uloží, jen třída `pack`).
   Odezva (blik místa, ruka se změní v modelu) do 100 ms; zbraň z batohu je použitelná za `tune_draw_time` (0,3 s),
   úder v té době se **zapamatuje** a provede po uplynutí (princip 8). `G` položí držený předmět jako dnes.
6. Držení třídy `hands` zpomalí všechny rychlosti pohybu × `tune_hands_slow` (0,85). Zranění z `rvacka` (× 0,9)
   se násobí, ale výsledný násobič nesmí klesnout pod `tune_slow_floor` (0,75). Odezva na klávesy se **nemění**
   (princip 6), jen rychlost.
7. Pustit nebo odhodit držený předmět je vždy okamžité (`G`, výměna `E`) a nikdy ho nic nezablokuje, ani zranění.
8. Rozbitý předmět (obrana) zmizí z ruky; předmět v batohu se **nerozbíjí** (zbraň se neničí, dokud se jí nebije).
9. Předmět, který hráč položí doma, zůstane ležet (sklad); položené věci jsou součást stavu budovy (sekce 7).

### B. Kontejnery a hledání

10. Kontejner je uzel ve skupině `container` (`LootContainer`, greybox kvádr s barevnou horní plochou). Má `id`
    (řetězec), `kind` (druh, tabulka 4a), `zone_id` a stav `closed → searched`. Kontejnery jsou k dispozici i venku
    (popelnice, kufr auta, bedna, skříňka v garáži) a na aréně, ne jen v interiéru.
11. Hráč drží `E` na kontejneru v dosahu `tune_pickup_radius`. Pruh kolem kontejneru se plní `tune_search_time ×
    kind.mult` sekund. Pustit `E` nebo se pohnout hledání **pozastaví**, postup se **drží** (žádný skrytý práh); `attack`
    hledání zruší a úder se provede hned (nouzová rána nebere pohyb, princip 4).
12. Hledání vydává hluk `tune_search_noise × kind.noise_mult` m na začátku a při dokončení (zdroj: hráč, jako kroky).
    Kovové a velké kontejnery hlučí víc (`noise_mult` > 1), popelnice a skříňka tišeji.
13. Po dokončení se obsah kontejneru (0–3 předměty) **vysype** jako obyčejné `pickup_item` kolem kontejneru (rozložené
    do kruhu 0,5 m). Hráč je sbírá `E` jako jakékoli jiné; co nesebere, zůstane ležet. Kontejner je `searched`
    (šedý, bez barevné plochy) a znovu se nedoplňuje.
14. Prázdný kontejner je legitimní výsledek (`tune_loot_fill` < 1). Hráč zjistí, že je prázdný, až po hledání.
    Výjimka: **zjevně vybrakované místo** (police v samoobsluze, prázdná lednice v obchodě) je vidět prázdné hned
    a hledání se nenabízí. Zjevné místo je prázdné vždy (GDD „samozřejmé místo je prázdné, chytré místo je plné“).
15. Kontejner je čitelný ze své třídy zvenku: stejný `kind` = stejný tvar a barva (princip 9, 13; level-up kap. 6).
    Horní plocha má kontrast vůči okolí, takže ho hráč pozná z výchozí kamery do **14 m** (ověří se snímkem F12).
    Neukazuje se šipka ani obrys přes zdi (GDD „žádné berličky“).

### C. Rozmístění a obsah (seedované)

16. Obsah slotu je čistá funkce `LootRules.roll(seed, container_id, slot_index, kind, richness) -> StringName`
    (`""` = prázdno). Stejný seed a `container_id` = stejný obsah (test). Tabulka lootu je datový záznam
    `loot_table[kind]` s váhami předmětů a **výchozí řádkou** pro neznámý `kind` (test).
17. Pravděpodobnost neprázdného slotu = `tune_loot_fill × richness`, kde `richness` = `zone_mult(stav zóny)` ×
    (1 + `tune_loot_distance_bonus` × vzdálenost od domova / nejvzdálenější bod výřezu). **Čím dál od domova, tím víc.**
18. `zone_mult(klid)` = 1,0, `nervozita` 0,85, `chaos` 0,5, `padlá` 0 (hodnoty `tune_zone_mult_*`, háček pro 0.0.9a).
    V 0.0.6 platí zóna `klid` všude, funkce ale existuje a má test.
19. Druhy kontejnerů a rozmístění vyjadřují socialistický nedostatek: obchody a samoobsluhy jsou prázdné (zjevné místo),
    zásoby jsou ve sklepech, garážích kutilů, skladech za obchodem, krytech CO, autech a na chatách (tabulka 4a).
20. Míst je **víc než předmětů**: očekávaný počet užitečných předmětů v celém výřezu je nejvýš polovina počtu
    kontejnerů (test statistiky přes sadu seedů). Hráč tedy nemůže vzít „všechno“ a každé hledání je sázka.
21. Pevný seed rozhoduje i o „výběru“: ze dvou stejných garáží může jedna být plná a druhá prázdná. Hráč se nemůže
    naučit loot nazpaměť (princip 9, strukturovaná nepředvídatelnost).
22. Každý začátek (byt, dům) dává hráči jen předměty k nouzové obraně (GDD „Začátek hry“): nůž, pánev. Lepší věci
    jsou venku. Rozmístění startovních věcí ve městě je v 0.0.5b, tady jen aréna.

### D. Žízeň

23. `Thirst` je hodnota 0–100 (čistá logika ve `static func`, test): roste rychlostí `100 / tune_thirst_full_time`
    za sekundu; hráč začíná na 0. Nezávisí na pohybu (hra je krátká, bez dalšího knoflíku).
24. Stav je jedno ze tří pásem: `fresh` (< `tune_thirsty_at`), `thirsty`, `parched` (≥ `tune_parched_at`). Přechody mají
    hysterezi 5 bodů dolů, aby stav neblikal při pití po malých dávkách.
25. Účinky nezpomalují odezvu (princip 6): `thirsty` = obnova staminy × `tune_thirsty_regen_mult`; `parched` =
    obnova × `tune_parched_regen_mult` a maximum staminy `tune_parched_stamina_cap` (70). Zombie, hluk kroků ani rychlost se nemění.
26. V pásmu `parched` hráč občas **zakašle**: interval `tune_cough_interval` s ± 30 % (seedovaný), hluk `tune_cough_noise`
    m (zdroj: hráč). Kašel předem ohlásí hlas a zášklub postavy 0,25 s před hlukem (princip 24: žádná ztráta kontroly, jen hluk).
27. Žízeň nezabíjí (pilot trvá 15–20 min, pilíř 2 nese zombie, ne statistika). Maximum je 100, stav `parched` pak zůstane.
28. Pít jde: držený předmět s `hydration` > 0 klávesou `F` (nová akce `use`, trvá `tune_drink_time` s, pohyb jen rychlostí
    plížení, hluk 2 m, zruší se pohybem rychlejším než plížení, předmět se spotřebuje až na konci) a z kohoutku `E`
    (`tune_tap_drink_time` s, srazí žízeň na 0). `hydration` snižuje hodnotu `Thirst` (nejméně na 0).
29. Pitná voda doma je **kohoutek** (`water_tap`, skupina `interactable`). Dokud je zapnutý, funguje. V 0.0.6 je „zapnuto“
    do `tune_tap_off_time` sekund od začátku běhu (náhrada výpadku vody z 0.0.9b), potom kape a nepije se z něj. Vlastní
    zdroj pravdy je `WaterSupply.is_on(zone_id, run_time) -> bool` (`static func`, 0.0.9b ji přepíše stavem zóny).
30. Hlad v pilotu není (GDD, log 2026-12-16). Předměty s `nutrition` zůstávají v datech, ale nespotřebují se.

### E. Inventář a rozhraní (greybox)

31. HUD: dole osm čtverců (barva materiálu + zkratka jména), větší čtverec pro ruku, ikona stavu žízně (3 stavy, bez čísla,
    žádný pruh). Žádný ukazatel zdraví, žádné číslo váhy.
32. Popisek nad předmětem a kontejnerem v dosahu říká, co `E` udělá („E: prohledat skříň“, „E: vzít prkna“, „plno“, „příliš
    těžké“). Pokud `E` nemůže, ukáže se **gesto „nejde“** do 100 ms (princip 4), nikdy tichá nečinnost.
33. F3 ukáže: obsah slotů a rukou, třídu nesení, `Thirst` v číslech, pásmo, čas do dalšího kašle, `id`, `kind`, `richness` a
    obsah nejbližšího kontejneru (jen ladění, ne ve hře).
34. Tabulka vstupů (princip 8): hledání × pohyb = pozastaví, hledání × `attack` = zruší a úder se provede, hledání × `G`
    = provede, pití × pohyb rychlejší než plížení = zruší bez ztráty předmětu, přebírání (draw) × `attack` = odloží do konce
    draw času, chycení (rvačka) × cokoli z této specifikace = hledání a pití se přeruší, rvačka má přednost (pravidla `rvacka`).
35. Rvačka a nesení: v rvačce se pro ránu zblízka bere **držený** předmět, kanystr a prkna jako zbraň se počítají z fyziky
    (kanystr jako kýbl, prkna jako lať). Prázdná ruka = gesto „nejde“ (jako dnes). Pustit těžkou věc během rvačky nejde bez
    vytržení (hráč je chycen) a není to ztráta kontroly navíc.
36. Boj a nesení: každý nový předmět splní pravidla 68–70 z `obrana.md` (min. 3 zásahy, žádná rána nezabije, nejkratší zabití
    ≥ 2 s) jako test přes **všechny** `ItemData` (včetně nových). Když nesplní, upraví se rozměr nebo hmotnost, ne `tune_*`.
37. Zranění z `rvacka_pri_chyceni.md` s lootem v rukou: zraněný hráč nese třídu `hands` pořád jen s `slow_floor`; úkol
    „dojít domů zraněný s kanystrem v rukou“ musí být splnitelný (měří bot, kritérium 4).
38. Měření pokusu (rozšiřuje RunRecorder, F2 řádek `[auto]`): počet prohledaných kontejnerů, počet prázdných, nasbíraných
    předmětů podle tagu, vzdálenost nejdál od domova, stav žízně a kdy ho hráč zkazil, počet kašlů, počet vypití, předmět
    **pustený při honičce** (`G` do 3 s po `chase`), předměty přinesené domů (vzdálenost ≤ 5 m od domovského bodu na konci),
    hluk hledání, který zombii probudil, a počet zraněných / kousnutí s věcí v rukou.

## 4. Laditelná čísla

Všechna jako `@export var tune_*` na uzlech ve skupině `tunable` (panel F1, preset do `game/presets/`).

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_pack_slots` | 8 | míst | 4–12 | Hráč unese víc, výprava může být delší, hromadění je snazší. |
| `tune_pack_max_length` | 0,8 | m | 0,4–1,2 | Víc věcí jde do batohu, ruce jsou volnější. |
| `tune_pack_max_mass` | 4,0 | kg | 2–8 | Do batohu jde i těžší věc, `hands` je vzácnější. |
| `tune_push_only_mass` | 25 | kg | 10–60 | Zvedne se i těžká věc, víc věcí zpomaluje. |
| `tune_hands_slow` | 0,85 | × | 0,7–1,0 | Nesení velkého je lacinější, méně rozhodování o pustění. |
| `tune_slow_floor` | 0,75 | × | 0,6–0,9 | Zraněný s nákladem je rychlejší; menší číslo = hrozí spirála smrti. |
| `tune_draw_time` | 0,3 | s | 0–0,8 | Zbraň z batohu se bere déle, nůž v ruce je cennější. |
| `tune_search_time` | 2,0 | s | 0,8–4 | Hledání je delší a riskantnější, výprava dražší. |
| `tune_search_noise` | 5 | m | 0–15 | Hledání přiláká zombie z větší dálky. |
| `tune_loot_fill` | 0,45 | pravd. | 0,2–0,8 | Víc kontejnerů je plných, loot je levnější. |
| `tune_loot_distance_bonus` | 0,5 | × | 0–1,5 | Dál od domova se víc vyplatí, riskantní výpravy lákají víc. |
| `tune_zone_mult_nervous` | 0,85 | × | 0,5–1 | Nervózní zóna je skoro tak štědrá jako klidná. |
| `tune_zone_mult_chaos` | 0,5 | × | 0,2–0,9 | Chaos zóna ještě něco dává, ztráta příležitosti je mírnější. |
| `tune_thirst_full_time` | 720 | s | 360–1200 | Žízeň roste pomaleji, voda není důvod k výpravě. |
| `tune_thirsty_at` | 40 | bod | 20–60 | `thirsty` nastane později. |
| `tune_parched_at` | 75 | bod | 50–95 | `parched` (kašel, nižší strop) nastane později. |
| `tune_thirsty_regen_mult` | 0,85 | × | 0,6–1 | Žíznivý se unaví méně. |
| `tune_parched_regen_mult` | 0,7 | × | 0,4–1 | Vyschlý se unaví méně. |
| `tune_parched_stamina_cap` | 70 | bod | 40–100 | Vyschlý má větší zásobu dechu. |
| `tune_cough_interval` | 30 | s | 15–60 | Kašel je vzácnější, ticho je levnější. |
| `tune_cough_noise` | 10 | m | 4–20 | Kašel prozradí z větší dálky. |
| `tune_drink_time` | 1,2 | s | 0,4–3 | Pití je delší a zranitelnější. |
| `tune_tap_drink_time` | 3,0 | s | 1–6 | Doma pít trvá déle, návrat „za vodou“ stojí víc. |
| `tune_tap_off_time` | 480 | s | 0–99999 | Kohoutek teče déle (0 = nikdy, 99999 = vždy); později nahradí stav zóny. |

### 4a. Druhy kontejnerů (data, ne `tune_*`)

| `kind` | Kde | `mult` času | `noise_mult` | Obsah (váhy předmětů, výřez) |
|---|---|---|---|---|
| `popelnice` | ulice, dvory | 0,5 | 0,6 | haraburdí, kýbl, láhev (málo voda) |
| `auto_kufr` | ulice | 1,0 | 1,5 | páčidlo, kladivo, kanystr, baterka |
| `skrinka` | byt, kuchyně | 1,0 | 0,8 | voda, kompot, nůž, pánev |
| `sklep_bedna` | sklep | 1,5 | 1,0 | kompot, voda, prkna, kladivo |
| `garaz_police` | garáž kutila | 1,5 | 1,3 | páčidlo, kladivo, kanystr, prkna, baterka |
| `sklad` | zadní sklad obchodu | 1,5 | 1,3 | voda, prkna, baterka |
| `kryt_co` | kryt CO | 2,0 | 1,5 | voda, baterka, kompot, kanystr |
| `obchod_police` | prodejna | – (zjevně prázdná) | – | nic |

## 5. Mimo rozsah

- **Hlad a jídlo**: GDD „Co NEDĚLÁME“ (hlad v pilotu není); `nutrition` zůstává v datech.
- **Výroba, opravy, rozebírání** předmětů; **léčení** (zranění se nevyléčí, GDD).
- **Barikáda, tlačení, agregát, voda z proudu**: 0.0.7 a 0.0.9b. Tady jen leží a nosí se.
- **Házení věcí** (odlákání hlukem): vlastní specifikace po potvrzení G2; sem jen třída nesení a háček.
- **Zombie nepouští loot** (log). **Obchodování, NPC s věcmi, statistiky postavy, váha v kg, velikost batohu podle věci.**
- **Mapa lootu, ukazatel „tady je něco“, šipky** (GDD žádné berličky).
- **Uložení hry** (vertical slice), **gamepad**, přemapování kláves.
- Nové modely a textury (pravidlo „nejdřív zábava“, ADR 0002).

## 6. Jak poznáme, že je to zábavné

Otázka pilotu, která se tu řeší: **„vracet se domů s lootem“**. Kritéria pro playtest (5–10 pokusů na aréně s
kontejnery, později na ulici) a pro boty:

1. **Hráč se aspoň jednou vrátí dřív**, než plánoval, protože se bál (hluk hledání, kašel, zombie poblíž), a doma má
   aspoň 2 užitečné věci. Měření: `přinesl_domů ≥ 2` a `kontejnerů < max` v ≥ 2 z 5 pokusů.
2. **Hráč aspoň jednou pustí věc při honičce** (`G` do 3 s po `chase`) a pak jde pro ni znovu nebo ne (pravidlo 38).
   Pokud to nenastane, je nesení buď moc levné, nebo moc drahé (ladit `tune_hands_slow`).
3. **Hamoun nevyhrává.** Bot „hamoun“ (prohledá vše v okruhu R, pak domů) je v ≥ 40 % běhů zraněn / chycen / vyschlý, bot
   „cílený“ (3 kontejnery, domů při `thirsty`) v ≤ 25 %. Jinak loot učí hromadit, ne riskovat (ladit `tune_search_noise`,
   `tune_loot_fill`, `tune_thirst_full_time`).
4. **Zranění s nákladem je přežitelné, ne spirála.** Bot s kanystrem v rukou a zraněním doběhne domů na vzdálenost 30 m od
   `chase` aspoň ve 3 z 10 pokusů; v 0 z 10 je pasce moc těžká (zvětšit `tune_slow_floor`).
5. **Hráč vysvětlí volbu:** „vzal jsem prkna, bez nože“ nebo „nechal jsem kanystr, bál jsem se“ (otázka z `co_zkusit.md`:
   „Poznal jsi, kdy je chvíle utéct?“). Zapsat dvě nejhorší chvíle.

Pocit se hlásí zvlášť po první minutě a po 10 minutách (příručka 06, princip 22). Očekávání se zapíše předem.

## 7. Kompromisy, háčky a nejlevnější test

**Co to stojí.** Nový systém (inventář, kontejnery, žízeň, HUD) v jediném týdnu; váže se na `obrana` (ruka), `rvacka`
(zranění), `smysly` (hluk), `mesto` a `budovy` (rozmístění) a `sireni` (příležitosti). Složitost pro hráče: jedna nová
klávesa (`F`), čísla `1`–`8`, jedno přidržení `E`. Rizika viz 9.

**Háčky pro interiéry a město (bez hotového města):**
- `LootContainer.setup(container_id: String, kind: StringName, zone_id: int, seed: int)` volá kdokoli, kdo staví svět
  (aréna, ulice, interiéry 0.0.5b). Furniture → `kind` je tabulka v 0.0.5b (skříň → `skrinka`, police v garáži →
  `garaz_police`). Interiér se po zahození smaže, stav ne.
- Stav je `Dictionary[container_id → {stav, vysypané předměty}]` v statickém `LootState`; změny emituje
  `Events.container_state_changed(id, state)`. 0.0.5a/b ho zařadí do rozdílového stavu budovy; do té doby žije v paměti.
- Zóna přes `zone_mult(state)` a `WaterSupply.is_on(...)`, obojí `static func`, 0.0.9a/b dodají skutečný stav.
- Domov je jen **bod a poloměr** (`HomeAnchor`, skupina `home`): na aréně ručně, ve městě z 0.0.4b / 0.0.5a.

**Nejlevnější greybox:** aréna z 0.0.3d + 6 kontejnerů z plánu `/level` (2D nejdřív) + místnost „domov“ s kohoutkem.
Bez města a bez interiérů. Bot hamoun / cílený běží headless na 20 seedech (jeden Godot, viz paměť). Teprve potom ulice.

**Pilíře:** pilíř 3 (domov), pilíř 1 (okno příležitosti přes `zone_mult`), pilíř 2 (hluk hledání a kašle, boj z fyziky).

## 8. Kroky (max 1 týden, ~5,5 dne + rezerva)

1. **Data a logika (1 d):** nové `ItemData` (5 záznamů), `carry_class`, `LootRules.roll`, tabulky, `Thirst`, `WaterSupply`
   jako `static func`; testy determinismu, výchozí řádka, `carry_class`, pásma žízně a hystereze, pravidla 68–70 pro všech
   13 předmětů, statistika „míst víc než předmětů“.
2. **Inventář (1 d):** `Inventory` (stav + uzel), `E` / `1`–`8` / `G`, výměna s rukou, zpomalení třídy `hands`, tabulka
   vstupů, HUD čtverce, popisky a gesto „nejde“.
3. **Kontejnery (1 d):** `LootContainer`, hledání s postupem, hluk, vysypání, stav `searched`, aréna: 6 kontejnerů z plánu
   `docs/levels/zombie_arena.json` (přes `/level`), reset F4.
4. **Žízeň a pití (1 d):** `F` (nová akce `use`), kohoutek, kašel, účinky na výdrž, ikona, měření a F3.
5. **Boti a měření (0,5 d):** RunRecorder rozšířen (pravidlo 38), boti hamoun / cílený, `export_runs --analyze`.
6. **Háčky, QA, CHANGELOG (1 d):** `setup`, `Events.container_state_changed`, ověření s rvačkou a zraněním, `co_zkusit.md`.

**Pořadí řezu (když se nestíhá):** 1) kašel, 2) zóna (`zone_mult` jen funkce a test), 3) třída `hands` a zpomalení (nechat
jen batoh a ruce bez zpomalení), 4) HUD jen text, 5) `kompot` a `bateri` (zůstanou `voda`, `prkna`, `kanystr`).
**Nevynechat:** kontejnery s hledáním a hlukem, inventář s batohem, žízeň se stavy, determinismus, test pilíře 2 pro nové věci.

## 9. Rizika

- **Loot zabije napětí** (moc věcí): pravidlo 20 a `tune_loot_fill`; měřit prázdná hledání (≥ 40 % prázdných je zdravé).
- **Hromadění**: boti hamoun / cílený (kritérium 3); když hamoun vyhrává, zvýšit hluk a cenu hledání, ne snížit zásoby.
- **Žízeň se stane hlavním důvodem jít ven** (GDD říká opak, žízeň je pozadí): `parched` až po ~9 min; měřit, kolikrát
  hráč šel „jen kvůli vodě“.
- **Spirála smrti** zraněný + náklad: `tune_slow_floor`, pravidlo 7 (pustit vždy jde), kritérium 4.
- **UI inventáře sežere týden:** greybox čtverce, žádné tahání, žádný grid.
- **Kolize s `obrana`:** ruka a batoh přepisují „bez inventáře“ z obrany; změny předmětů musí zachovat testy 0.0.3d.
- **`mesto.md` a `sireni.md` nevznikly:** zóny jsou jen funkce a hodnoty, nic se nestaví na jejich pravidlech.

## 10. Otevřené otázky pro režiséra

Jen záměr a pocit; technika je rozhodnutá výše.

1. **ROZHODNUTO (ano, hluk, předem ohlášený; log 2026-12-17 režisér).** Kašel při žízni (prozradí tě hluk): chceš, aby žízeň trestala hlukem, nebo má jen snižovat výdrž? **Doporučuji hluk**
   (pilíř 2), vypnutelné jedním číslem.
2. **ROZHODNUTO (ano, žádná zbraň, dokud hráč nepustí).** Bezmocnost při nesení: má velká věc v rukou (kanystr, prkna) znamenat, že nemáš zbraň (jen rvačku holýma)?
   **Doporučuji ano**, je to jádro „chamtivost vs. bezpečí“; pustit jde vždy hned.
3. **ROZHODNUTO (jen hromada, viditelná odměna až 0.0.7).** Co se děje doma s nákladem: stačí v 0.0.6 „položit na hromadu“ a zápis v záznamu pokusu (použití až 0.0.7), nebo chceš
   i tady nějakou viditelnou odměnu? **Doporučuji jen hromadu**, ať se nepředbíhá domov.

## 11. Soulad s knihami

| Princip / doporučení | Zdroj | Jak ho plníme | Odchylka a důvod |
|---|---|---|---|
| Navrhuj emoci, ne funkci (princip 1) | Sylvester; Schell | Sekce 2: napětí z rozhodnutí, úleva po návratu, lidská hodnota zásoby a bezpečí | – |
| Odezva do 100 ms, i při odmítnutí (4) | Swink; Rogers | Pravidla 5, 32: blik slotu a gesto „nejde“ | – |
| Žádné skryté prahy, stav je vidět (5) | Swink; Schell | Pozastavené hledání drží postup (11); kontejner čitelný stavem (13) | Ikona žízně je jediný HUD stav těla; GDD „žádné berličky“ se tím neporušuje (není to šipka ani poloha) |
| Únava mění schopnosti, ne odezvu (6) | Swink | Pravidla 6, 25: pomalejší pohyb, nižší výdrž, ne zpožděné klávesy | – |
| Stav × vstup: provést / odložit / zahodit (8) | Nystrom (State) | Tabulka 34, buffer úderu po draw | – |
| Strukturovaná nepředvídatelnost (9) | Booth, L4D kap. 3 | Pravidla 16, 20, 21: seed, více míst než předmětů, nenaučitelné pevné místo | – |
| Systém smí podvádět ve prospěch očekávání (10) | Sylvester | Pustit věc vždy jde (7), výměna s plným batohem (4) | – |
| Zranění = malé zpomalení + cena hluk | game-feel kap. 11 (plán 0.0.6) | Zranění 0,9 × náklad 0,85, strop `slow_floor`; hluk z `rvacka` beze změny | – |
| Zombie nepouští loot | GDD, log | Mimo rozsah | – |
| Seedované rozmístění, víc míst než předmětů | l4d-ai kap. 3 (plán 0.0.6) | Pravidla 16–21 + test statistiky | – |
| Loot, který hráče vede (čitelný z 14 m) | level-up kap. 6 (plán 0.0.6) | Pravidlo 15, ověřit F12 | Ukazujeme kontejner (objekt světa), ne obsah |
| Kontrola smí vzít jen akce se známou délkou (24) | Swink kap. 2 | Hledání a pití jsou hráčem spuštěné, zrušitelné, s viditelným postupem; kašel je ohlášen | – |
| Střídej intenzitu, ne obtížnost (16) | Sylvester; Booth kap. 4 | Hledání a kašel = hluk, nenavyšují počet zombií | – |
| Jádro první, obohacení nakonec (19) | Sylvester | Loot staví na hotovém útěku, rvačce a obraně | – |
| Hrát naslepo P1 / P2 (25) | Swink; Millington | Preset P1 / P2 pro `tune_hands_slow` a `tune_search_noise`, klíč zapíše producent | – |
| Playtest s otázkou a očekáváním (22) | Schell kap. 25 | Kritéria sekce 6 | – |
| Zbraň = ruční tabulka 2–3 čísel, ne počítané statistiky | ai-for-games kap. 2 (plán „Rozpory“ 3) | Neplníme | Nové předměty (kanystr, prkna) dostanou statistiky z fyziky `weapon_stats` jako ostatní věci. Důvod: log 2026-12-16, jeden datový záznam slouží boji, barikádě i lootu; test pilíře 2 hlídá všechny. |
| „Sebrat lze cokoliv“ vs. jednoduchost | GDD, Schell | Jen 5 nových věcí, 8 míst, bez crafting | – |
| Rizika ve specifikaci | Schell kap. 7 | Sekce 9 | – |
| Tabulka efektů a očekávání (plán „Obecné“) | game-feel kap. 9, 10 | Pravidla 5, 12, 26, 32 (blik, hluk, kašel, popisek); zvuky zástupné syntetické | Tabulku nepíšeme zvlášť, je uvnitř pravidel |
