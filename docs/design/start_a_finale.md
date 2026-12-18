# Start a finále (0.0.10)

Stav: **schváleno režisérem 2026-12-18** (otázky v kap. 8 podle doporučení).

Podklady: `docs/plan-vyvoje.md` 0.0.10 (vč. revize 2026-12-16), GDD „Začátek hry“, „Proč jít ven“ (Finále, Rytmus),
`docs/decisions/log.md` (rozhodnutí 13 mapa, 14 evakuace, 15 karanténní uzávěra), `sireni.md`, `den_noc.md`,
`mesto.md`, `loot.md`, `promena_a_utek.md`, `rvacka_pri_chyceni.md`. Do obsahu 0.0.11 (`zivy_svet.md`) nezasahuje.

## 1. Záměr

„Hra začne venku za běžného dne pár ulic od domova, svět během pár minut eskaluje, hráč má jednu příležitost
s časovým oknem a běh končí evakuací po průchodu poslední fronty; kdo ji nestihne, hraje dál v padlém městě.“

## 2. Cíl pro hráče

Hráč jde z práce domů a cestou vidí, jak se běžný den rozpadá: rozhlas, sirény, lidé, kteří zrychlují a pak
utíkají, a první člověk, který se před ním promění. Chce domů a ví jen, kde bydlí: má papírovou mapu bez
„tady jsi“. Rozhlas mu dá dvě informace, se kterými plánuje celý zbytek běhu. První je výdejna civilní obrany
s prkny a kladivem, otevřená jen do pádu její čtvrti. Druhá je evakuace „za rozbřesku“ na shromaždišti
u zátarasu. Vybírá mezi dvěma riziky: jít pro výdejnu, nebo se zavřít doma s tím, co má. Noc přečká, fronta
projde a za šera běží padlým městem na shromaždiště. Stihne to a cítí úlevu, nebo slyší odjíždějící motor
a ví, čí to byla chyba.

Emoce: zvědavost a tušení (0.–3. min) → naléhavost (cesta domů) → dilema (výdejna) → strach a napětí (noc,
fronta) → zoufalý spěch a úleva (evakuace). Lidská hodnota: **bezpečí domova proti šanci přežít**
(zůstat, nebo jít) a **odpovědnost za vlastní plán**.

## 3. Pravidla

Časy jsou při `tune_spread_speed` 1,0. Časy osy (označené „osa“) se dělí `tune_spread_speed`, stejně jako
`DayClock` při `tune_clock_follows_spread` = 1 (`den_noc.md`). Nová čistá logika patří do
`game/scripts/finale/` jako `static func` s testy (`game/tests/test_finale.gd`).

### A. Start

1. Běh začíná v čase 0 ve dne (`DayClock` fáze den). Hráč stojí na pozici startu ze `SeedReport`
   (`game/scripts/city/seed_report.gd`, `mesto.md`): na ose ulice, 200–300 m po trase od dveří domova,
   v jiné zóně než domov. Test: umístění startu (vzdálenost po trase, zóna, osa ulice).
2. Startovní zóna je v čase 0 ve stavu klid a není zdrojem (`sireni.md` pravidla 52–57).
3. Na začátku se na `tune_intro_caption_s` zobrazí jediný titulek „Jdeš z práce domů.“ a potom na
   `tune_map_hint_s` nápověda „M – mapa“. Jiná nápověda ani šipka k domovu ve světě není (směr k domovu ukazuje jen okraj minimapy, pravidlo 18a).
4. Hra hráče domů nenutí. Za zalezení do jiné budovy ani za to, že domov nenajde, není žádný trest ani
   hláška.
5. Byt v oblouku má vybavení z lootu 0.0.6, tedy „pár věcí, kterými se dá bránit“ (GDD). Testovací
   vybavení bytu z 0.0.7 (4 prkna, kladivo) v oblouku neplatí, jen ve scénáři F6. Výjimka (rozhodnutí
   režiséra 2026-12-18): **kladivo v bytě je**, prkna hráč získá jen z výdejny a z lootu.

### B. Eskalace (stav startovní zóny, ne skript)

6. Eskalaci řídí stav zóny, ve které hráč právě je (pilíř 1, log ř. 104). Žádný krok eskalace nemá pevný
   čas. Časová osa je jen důsledek šíření (`sireni.md` pravidlo 11): nervozita ~0,9 min, chaos ~3,3 min.
7. **Klid:** po chodnících v okruhu 30–60 m od startu chodí `tune_civilians_start` civilistů (greybox
   kapsle, jiná barva než zombie) rychlostí `tune_civilian_walk_speed` mezi body na ose ulice.
8. **Nervozita:** civilisté zrychlí na 1,5násobek chůze a jdou směrem od zóny zdroje. Rozhlas řekne
   hlášení `cviceni` a po něm `vydej` (pravidlo 13).
9. **Chaos:** jednorázově se na `tune_siren_s` spustí siréna (`tmp_siren`, ambientní, bez směru). Rozhlas
   řekne `evakuace`. Civilisté běží rychlostí `tune_civilian_flee_speed` ke dveřím nejbližší budovy
   (kromě domova hráče). U dveří zmizí. Když je hráč 5 s nevidí, zmizí kdekoli.
10. Civilisté kolidují jen s prostředím, hráče neblokují a zombie si jich nevšímají (P1). Proměna civilisty
    dostiženého zombií (`sireni.md` pravidlo 27) patří do P2.
11. Siréna ani rozhlas nevydávají hluk pro zombie (`Events.noise_emitted` se nevolá), stejně jako v
    `zivy_svet.md` pravidle 28.

### C. Rozhlas (obsah hlášení)

12. Hlášení událostí běží přes stávající ředitel (`game/scenes/level/spread_director.gd`, `_say`
    → `Events.broadcast_said`) a šablony v `game/data/broadcast_cs.json`. Mají přednost před hlášeními
    o stavu zóny: čekají na uplynutí `tune_broadcast_gap_s` a nezahazují se. Stavové hlášení se při
    kolizi zahodí.
13. Nové klíče šablon (texty jsou výchozí, režisér je smí přepsat):

    | Klíč | Kdy | Text |
    |---|---|---|
    | `cviceni` | startovní zóna → nervozita | „Pozor, pozor. Občanům {mesto}. Civilní obrana vyhlašuje cvičení. Zůstaňte v blízkosti svých domovů.“ |
    | `vydej` | hned po `cviceni` (po mezeře) | „Výdej prostředků civilní obrany: {vydejna}. Výdej potrvá do odvolání.“ |
    | `evakuace` | startovní zóna → chaos, znovu na začátku soumraku | „Evakuace obyvatel proběhne za rozbřesku. Shromaždiště {evakuace}, {smer}.“ |
    | `vydej_konec` | zavření výdejny (pravidlo 21) | „Výdej prostředků civilní obrany byl ukončen.“ |
    | `evakuace_probiha` | otevření evakuace (pravidlo 26) | „Evakuace probíhá. Shromaždiště {evakuace}. Nezdržujte se.“ |

14. `{vydejna}` a `{evakuace}` dosazují popisek místa z plánu úrovně (`seed_<SEED>.json`) a mapa ukazuje
    přesně tentýž popisek. `{smer}` je `BroadcastLogic.direction_word` od hráče k místu v okamžiku
    hlášení.
15. Po odjezdu evakuace (pravidlo 30) rozhlas do konce běhu mlčí.

### D. Mapa

16. Klávesa `M` (nová akce v `InputActions.ACTIONS`) otevře a zavře papírovou mapu výřezu. Podklad se
    kreslí ze stejných dat jako `tools/level_plan.py` (ulice, obrysy budov, `seed_<SEED>.json`) ve 2D UI
    na papírovém pozadí. Sever je nahoře a odpovídá výchozí kameře.
17. Domov je na mapě zakroužkovaný od začátku. Výdejna a shromaždiště evakuace přibudou jako ručně psaná
    značka s popiskem až po svém prvním hlášení.
18. Mapa ukazuje polohu a směr hráče a názvy ulic. Nikdy neukazuje zóny, zombie, frontu ani čas
    (změna režiséra 2026-12-18 po playtestu, dřív „nikdy polohu hráče“).
18a. **Minimapa** v rohu obrazovky je vidět stále (mimo otevřenou mapu M): okolí v okruhu
    `tune_minimap_radius` m, ulice, obrysy budov, poloha a směr hráče, sever podle kamery. Domov a
    ohlášená místa: uvnitř okruhu značka, mimo něj značka na okraji ve směru k nim. Nikdy zombie,
    zóny, fronta, čas ani civilisté.
19. Při otevřené mapě hráč stojí (vstupy pohybu se ignorují) a svět běží dál. Chycení (`player_grabbed`)
    mapu zavře.

### E. Příležitost: výdejna CO

20. **Výběr:** zóna výdejny je deterministická funkce seedu. Z předpovědi `sim_spread` se vybere zóna,
    jejíž čas pádu je nejblíž `tune_opportunity_close_target_s`, mimo zónu startu a zónu domova. V ní se
    vybere budova nejblíž domovu, nejvýš `tune_opportunity_max_dist` po trase. Když taková budova není,
    vezme se nejbližší budova v libovolné zóně kromě domovské a `SeedReport` to zapíše jako varování.
    Test: výběr zóny a budovy.
21. **Okno:** výdejna je otevřená od hlášení `vydej` do pádu své zóny (`Events.zone_state_changed` na
    padlou). Pád zavře okno a rozhlas řekne `vydej_konec`. Test: otevření a zavření okna.
22. **Obsah** je pevný a nelosuje se, aby hlášení rozhlasu platilo. Výdejní pult je nový druh kontejneru
    `vydej_co` v `game/scripts/loot/loot_rules.gd`: 2 místa, `mult` 1,0, `noise_mult` 1,0. Obsahuje
    `prkna`, `prkna`, `hammer`, `bateri` a `voda` (rozložené do 2–3 pultů). Hledání má normální hluk.
23. Dokud je okno otevřené, nevzniká uvnitř budovy výdejny spawn zombie (jako u `safe_home`, `sireni.md`
    pravidlo 22). Nebezpečná je ulice a čas, ne pult.
24. **Zavření:** po pádu zóny jsou dveře výdejny vyražené a obsah pultů zmizí. Stane se to až ve chvíli,
    kdy hráč není v budově a pulty nejsou v záběru (princip 10). Co si hráč vzal, má dál. Zákaz spawnu
    z pravidla 23 skončí.

### F. Evakuace a konec

25. **Místo:** shromaždiště je průchod v karanténním zátarasu (`mesto.md` pravidlo 25) na okraji výřezu,
    `tune_evac_min_dist` až `tune_evac_max_dist` po trase od dveří domova. Vybírá ho `SeedReport`.
    Vozidlo ani bránu nemá: je to mezera v zátarasu se spouštěcí plochou za ní.
26. **Stavy** jdou jen jedním směrem: `ANNOUNCED` → `OPEN` → `DEPARTED`.
    - `OPEN` nastane v okamžiku max(začátek svítání, `Events.front_done`). Když `front_done` nepřijde, otevře
      se nejpozději v `tune_evac_open_latest_s` (osa).
    - `DEPARTED` nastane `tune_evac_wait_s` (osa) po `OPEN`.

    Test: podmínka evakuace pro kombinace svítání, `front_done` a pojistky.
27. Při `OPEN` se nad průchodem rozsvítí reflektor (greybox emisní plocha, bez `light_emitted`) a z jeho
    směru hraje `tmp_evac_idle`. Rozhlas řekne `evakuace_probiha`.
28. Ve stavu `OPEN` platí v okruhu `tune_evac_clear_radius` od průchodu stejná pravidla jako u `safe_home`:
    nikdo se tam nespawnuje a bloudění tam necílí. Před `OPEN` je to obyčejné místo a čekání u zátarasu
    hráče před frontou nechrání.
29. Vstup na spouštěcí plochu ve stavu `OPEN` ukončí běh výsledkem **Evakuován**.
30. Při `DEPARTED` hraje v celém výřezu `tmp_evac_depart` (motor a houkačka) a průchod se zavře kvádrem.
    Jiné oznámení, že hráč evakuaci nestihl, nepřijde (rozhodnutí 14).
31. Po `DEPARTED` hraje hráč dál v padlém městě. Žádná nová fronta ani hlášení nepřijdou. Běh skončí
    smrtí (`grapple_ended` s DEAD, `rvacka_pri_chyceni.md` pravidlo 23), výsledkem **Kousnut**, nebo volbou
    „Ukončit běh“ v menu Esc, výsledkem **Zůstal ve městě**.
32. **Konečná obrazovka** (Evakuován, Kousnut, Zůstal ve městě) ukáže:
    - seed;
    - dobu běhu;
    - zda hráč byl ve výdejně;
    - zda přečkal frontu doma;
    - tlačítka „Další seed“ a „Znovu stejný seed“.

    Výsledek jde do záznamu pokusu (`game/scripts/debug/run_record.gd`).

### G. Oblouk (výchozí čísla, mřížka 2 × 2, `sireni.md` sim)

| min | Svět | Hráč |
|---|---|---|
| 0–1 | den, start v klidu, civilisté | jde domů, zkouší mapu |
| ~0,9 | start → nervozita, `cviceni`, `vydej` | slyší o výdejně |
| 1–3 | první proměna na trase (pravidlo 33) | vidí ji, jde dál nebo jinudy |
| ~3,3 | start → chaos, siréna, `evakuace` | doma nebo těsně u domova |
| 3–6 | | doma, prohledá byt, rozhodne |
| 6–9,4 | zóna výdejny padne ~9,4 → `vydej_konec` | výprava, nebo příprava doma |
| 10–12 | soumrak, `evakuace` znovu, zvuk fronty | návrat, barikády |
| 12–16 | noc, fronta v zóně hráče ~12,6, vše padlé ~15,4 | vrchol: přečkat |
| ~16 | svítání + `front_done` → `OPEN` | běh na shromaždiště |
| ~18,5 | `DEPARTED` | evakuován, nebo zůstal |

Délka 16–18,5 min sedí do cíle 15–20 min. Cesta na shromaždiště vede padlým městem s hustotou padlé zóny.
Je to tichý útlum po vrcholu, ne druhý vrchol (princip 16).

### H. První proměna (soft scripting)

33. `SeedReport` umístí na trasu start → domov, do `tune_first_turn_route_frac` délky trasy, dvojici
    soused + kousač z 0.0.3c (`game/scripts/neighbour/neighbour_brain.gd`, `promena_a_utek.md`). Kousač
    vzniká mimo záběr.
34. Proměna se spustí, když je startovní zóna aspoň v nervozitě a zároveň platí spouštěč 0.0.3c
    (`tune_trigger_radius`, soused v záběru). Fáze proměny jsou beze změny (15 s).
35. Když hráč místo mine, proběhne proměna nejpozději po `tune_first_turn_timeout_s` od nervozity mimo
    dohled. Soused i kousač potom jsou běžné zombie a počítají se do hustoty zóny.

## 4. Laditelná čísla

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_intro_caption_s` | 4 | s | 2–8 | Úvodní titulek zůstane déle, start je pomalejší. |
| `tune_map_hint_s` | 6 | s | 0–10 | Nápověda mapy svítí déle, víc hráčů mapu najde. |
| `tune_minimap_radius` | 60 | m | 30–120 | Minimapa ukáže větší okolí, hráč se míň dívá na ulici. |
| `tune_minimap_size_px` | 180 | px | 120–260 | Větší minimapa je čitelnější, ale zakrývá roh scény. |
| `tune_civilians_start` | 2 | ks | 0–4 | Ulice je živější a útěk lidí je výraznější signál, ale stojí víc výkonu i pozornosti. |
| `tune_civilian_walk_speed` | 1,3 | m/s | 1,0–1,8 | Civilisté v klidu působí uspěchaně a klid méně věrohodně. |
| `tune_civilian_flee_speed` | 4,5 | m/s | 3,0–6,0 | Útěk je dramatičtější, ale civilisté rychleji zmizí. |
| `tune_siren_s` | 60 | s | 20–120 | Siréna drží napětí déle a začne přehlušovat ostatní zvuky. |
| `tune_first_turn_route_frac` | 0,5 | podíl trasy | 0,3–0,7 | Proměna přijde blíž domovu a později, po nervozitě je jistější. |
| `tune_first_turn_timeout_s` | 240 | s (osa) | 120–400 | Pojistka přijde později, hráč má víc šancí proměnu vidět. |
| `tune_opportunity_close_target_s` | 570 | s (osa) | 360–780 | Výdejna se vybere v pomaleji padající zóně, výprava je delší a bezpečnější. |
| `tune_opportunity_max_dist` | 250 | m | 150–350 | Výdejna může být dál od domova, výprava je delší a riskantnější. |
| `tune_evac_min_dist` | 150 | m | 100–250 | Cesta na shromaždiště je delší i v nejkratším případě. |
| `tune_evac_max_dist` | 300 | m | 200–400 | Shromaždiště může ležet dál, na nestihnutí je víc šancí. |
| `tune_evac_wait_s` | 150 | s (osa) | 60–300 | Evakuace čeká déle, je odpouštějící a méně naléhavá. |
| `tune_evac_open_latest_s` | 1080 | s (osa) | 960–1200 | Pojistka otevře evakuaci později, oblouk se protáhne. |
| `tune_evac_clear_radius` | 25 | m | 10–40 | Bezpečná zóna u průchodu je větší a konec je jistější. |

Výchozí čísla šíření, dne a noci a rozhlasu (`tune_spread_speed`, `tune_broadcast_gap_s`, DayClock) se tu
nemění.

## 5. Mimo rozsah

- Vozidla: autobus, náklaďák, řízení (GDD „Co NEDĚLÁME“, žádná vozidla v pilotu). Evakuaci zastupuje
  průchod a zvuk.
- Agregát jako příležitost (patří do 0.0.9b, `proud_a_voda.md`) a druhá příležitost v jednom běhu.
- Alarm auta, pes, živé zombie, viditelnost (0.0.11, `zivy_svet.md`).
- Hodiny, ukazatel času, poloha na mapě, šipky, zvýrazněné cíle (GDD „Žádné herní berličky“).
- Dialogy s civilisty, televize, zprávy z rádia v bytě. Zprávy přicházejí jen venku (GDD).
- Útěk z města jinou cestou než evakuací, více nocí, skóre a meta-progrese mezi běhy.
- Finální grafika a zvuky: jen greybox a `tmp_*` (CLAUDE.md, „Nejdřív zábava“).

## 6. Jak poznáme, že je to zábavné

Otázka pilotu (G6, 0.1.0): chce hráč hrát další seed, protože se běhy liší podle jeho rozhodnutí?

1. **Fronta zůstane vrcholem (G6 5).** Na grafu `export_runs --intensity` je nejvyšší intenzita během
   průchodu fronty (12–16 min), ne v cestě na shromaždiště. V ≥ 2 ze 3 běhů hráč v debriefu bez návodné
   otázky nazve nejsilnější chvílí noc nebo frontu.
2. **Výdejna je volba mezi dvěma riziky (G6 2, 3).** Ve 3 bězích aspoň jednou jde a aspoň jednou nejde.
   V obou případech umí říct proč, například „neměl jsem čím zatlouct“ nebo „ta čtvrť už hořela“.
3. **Domov bez šipky (riziko z plánu).** V ≥ 2 ze 3 běhů dojde domů do 5 min (záznam pokusu) a aspoň
   jednou otevře mapu. Bloudění hlásí jako příběh, ne jako frustraci.
4. **Konec je „moje chyba“ a táhne dál (G6 1, 4).** Kdo evakuaci nestihl, jmenuje svou příčinu (například
   „zdržel jsem se ve výdejně“), ne „nevěděl jsem, kdy to je“. Po konečné obrazovce v ≥ 2 ze 3 případů sám
   klikne „Další seed“.

## 7. Kompromisy a nejlevnější test

**Co funkce posouvá:** dává běhu oblouk. Mění hodnotu „bezpečí“ z jistoty doma na sázku: domov chrání, ale
na evakuaci se musí ven. Micro-emoce: tušení z rozhlasu, dilema u výdejny, úleva u reflektoru, vina při
zvuku odjezdu. Bez konce a příležitosti playtest 0.1.0 neověří G6 3 ani G6 5 (pravidlo 1 skillu).

**Cena (pravidlo 2 skillu):**

- **Vývoj P1 ~5 dní:**
  - start a titulky: 0,5 dne;
  - eskalace a hlášení: 1 den;
  - první proměna: 0,5 dne;
  - mapa: 1 den;
  - výdejna: 1 den;
  - evakuace a konečná obrazovka: 1 den.

  Na QA zbývá málo, proto P1/P2 níže.
- **Hráč:** v prvních 3 minutách přijde hodně informací najednou: rozhlas, mapa, civilisté, proměna a
  dvě místa, která si má pamatovat. Riziko přehlcení zmírňuje mapa (místa se na ni zapíšou) a opakované
  hlášení `evakuace` za soumraku.
- **Vazby:**
  - předpověď šíření (`sim_spread`) a `DayClock`;
  - loot (nový druh `vydej_co`);
  - domov (byt bez prken v oblouku, to mění obtížnost noci);
  - rvačka (výsledek DEAD);
  - `SeedReport` (3 nová místa);
  - záznam pokusů (nové výsledky).
- **Riziko obtížnosti:** výdejna padne kolem 9,4 min. Pokud ale leží v zóně zdroje, je v chaosu skoro od
  startu (3 zombie v kruhu 50 m). Výprava pak může být sebevražda, ne volba. Ladí se přes
  `tune_opportunity_close_target_s`.
- **Riziko exploitu:** čekání u zátarasu před `OPEN` chrání pravidlo 28.

**P1 (musí stačit na playtest 0.1.0):** pravidla 1–35 s `tune_civilians_start` 2. Když se týden nestíhá,
řežou se jako první civilisté (pravidla 7, 10 a jejich část v 8 a 9). Eskalaci pak nesou rozhlas, siréna
a první proměna.
**P2:** civilista jako oběť a proměna (`sireni.md` 27), výkřiky lidí jako zdroj zpráv, reflektor
s animací, druhá podoba příležitosti (agregát po 0.0.9b).

**Nejlevnější test (pravidlo 5 skillu, hypotéza, ne jistota):** „čaroděj ze země Oz“ ještě před kódem,
~0,5 dne.

1. Hraje se aktuální build 0.0.9 (šíření, fronta, den a noc).
2. Producent čte hlášení nahlas podle stavu zóny na F3.
3. Hráč dostane vytištěnou mapu z `docs/levels/<seed>.html` s ručně zakroužkovaným domovem.
4. Jako výdejna poslouží budova s ručně naplněnou `garaz_police`.
5. „Evakuaci“ ohlásí producent podle stopek (svítání + 2,5 min u zvoleného okraje).

Dva běhy naslepo se sleduje: najde domov, jde pro výdejnu, kde je vrchol, a zda nestihnutí cítí jako
svou chybu. Pokud výdejnu nikdo nezvažuje nebo je cesta na shromaždiště silnější než fronta, upraví se
pravidla 20 nebo 25 dřív, než se postaví.

## 8. Otevřené otázky pro režiséra

1. **Výdejna na mapě:** má se výdejna po hlášení zapsat na mapu, i když rozhodnutí 13 jmenuje jen domov
   a evakuaci? Doporučuji ano, jinak si hráč musí pamatovat dvě místa a riskuje přehlcení.
2. **Evakuace bez vozidla:** stačí průchod v zátarasu, reflektor a zvuk odjezdu, bez autobusu (pilot nemá
   vozidla)? Doporučuji ano.
3. **Okno výdejny:** má výdejnu zavírat jen pád její čtvrti, což hráč čte ze stavu zóny a hlášení
   „ukončen“, nebo má rozhlas říct i čas, například „do soumraku“? Doporučuji jen pád čtvrti: odpovídá to
   pilíři simulace a nutí číst svět.
4. **Po odjezdu:** stačí „hraje dál do smrti“ doplnit o volbu „Ukončit běh“ v menu, aby playtest skončil
   konečnou obrazovkou? Doporučuji ano.
5. **Obtížnost výpravy:** může výdejna ležet ve čtvrti, která je v chaosu skoro od začátku, jako tvrdá
   volba? Nebo má být vždy v klidnější čtvrti? Doporučuji nechat výběr na simulaci a doladit
   `tune_opportunity_close_target_s` po prvním playtestu.

**Rozhodnutí režiséra (2026-12-18): vše podle doporučení.** (1) Výdejna se po hlášení zapíše na mapu.
(2) Evakuace je bez vozidla: průchod v zátarasu, reflektor a zvuk odjezdu. (3) Výdejnu zavírá jen pád její
čtvrti, hlášení neříká čas. (4) Po odjezdu přibude v menu volba „Ukončit běh“ s konečnou obrazovkou.
(5) Výdejna smí ležet i ve čtvrti v chaosu, výběr zůstává na simulaci a `tune_opportunity_close_target_s`
se doladí po prvním playtestu. (6) Kladivo v bytě je, prkna jen z výdejny a lootu (upravuje pravidlo 5).
Rozsah: P1 asi 5 dní; když se nevejde do týdne, škrtají se první civilisté (pravidla 7, 10 a jejich část
v 8 a 9).
