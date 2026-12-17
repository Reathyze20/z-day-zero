# Plán z knih: kontrolní mapa doporučení

Mapa říká, kde se doporučení z výtahů v `docs/knowledge/` potkávají s plánem pilotu (`roadmap.md`, `plan-vyvoje.md`,
`docs/design/`). Producent ji kontroluje před schválením každé specifikace, ať tým nedělá nic proti knihám a nic
doporučeného nezapadne. Knihy radí, nerozhodují: přednost má CLAUDE.md, GDD a `docs/decisions/`.
Stavy: ✅ v pravidlech | 🟡 naplánováno | ❌ chybí v plánu | ⚠️ plán jde proti | 🚫 vědomě odmítnuto.
Stav je ověřen na stavu worktree `zdz-0.0.3d` (2026-12-17); specifikace `boj_jako_volba`, `smysly`, `mesto`, `sireni` zatím nevznikly.

## 0.0.3e boj a útěk (telo_a_utek.md, obrana.md)

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Na každý stisk odpověď do 100 ms, jinak gesto „nejde“ | principy 4; game-feel kap. 2 | telo_a_utek 65 | ✅ 65 |
| Buffer vstupu, tabulka stav × vstup (provést / odložit / zahodit) | principy 8; game-programming-patterns (State) | telo_a_utek 66, 67 | ✅ 66, 67 |
| Žádné skryté módy, režim čitelný na screenshotu | principy 5; game-feel kap. 6 | telo_a_utek 69 | ✅ 69 |
| Únava postupná, ne zpomalená odezva; výdrž viditelná u postavy | principy 6; game-feel kap. 11 | telo_a_utek 58–61 | ✅ 58–61 |
| Obálka rozjezdu / brzdy / obratu (čtyři zrychlení) | game-feel kap. 5, 6 | telo_a_utek 70 | ✅ 70 |
| Kroky podle skutečné rychlosti, animace bez klouzání | game-feel kap. 5 | telo_a_utek 72, 73 | ✅ 72, 73 |
| Vzor na zemi a kamera tak, aby šla rychlost vidět | game-feel kap. 8 | telo_a_utek 74, 75, 76 | ✅ 74–76 |
| Zvuk těla hráče (kroky, dopad), zástupný | game-feel kap. 9, 10 | telo_a_utek 77, 78 | ✅ 77, 78 |
| Sprint reaguje při stisku (varianta A bez čekání) | game-feel kap. 6, 17; level-up kap. 7 | telo_a_utek 68 | ⚠️ ťuk do 0,2 s (`tune_sprint_tap_time`) je skrytý práh; sprint se ale spouští hned, takže riziko je malé. Hlídat v F8 otázkou „bylo jasné, co Shift udělal?“ |
| Dotek zblízka bez paprsku, blízký smysl | ai-for-games kap. 3; level-up kap. 11 | telo_a_utek 79 | ✅ 79 |
| Žádné kroužení kolem sloupu (ostré otáčení, detekce kroužení, dojití) | ai-for-games kap. 3, 4, 10 | telo_a_utek 80, 83, 84 | ✅ 80, 83, 84 (BUG-33) |
| Minutý roh cesty je splněný, šetrný přepočet cesty | ai-for-games kap. 4 | telo_a_utek 93, 98 | ✅ 93, 98 |
| Stabilní náhoda (pád po přelezení se losuje jednou, seed) | ai-for-games kap. 10; level-up kap. 11 | telo_a_utek 85 | ✅ 85 |
| Pád z plotu nevázat jen na náhodu, ale na viditelnou příčinu | level-up kap. 11 | telo_a_utek 85 (30 % náhoda) | ⚠️ pád je pořád náhodný; návrh: F3 ukáže výsledek předem (již v 85), v `/verdikt` ověřit otázkou „proč zombie spadla?“ a případně navázat šanci na rychlost přelezení |
| Hluk má `source`, zombie neslyší vlastní hluk, žádné řetězení hordy | principy 14, 15; patterns (Event Queue) | telo_a_utek 87 | ✅ 87 |
| Každý přechod stavu zombie má důvod a tělesný projev (čitelná AI) | principy 9–13; ai-for-games kap. 5 | telo_a_utek 88, 96 | ✅ 88, 96 |
| Ohlášení výpadu aspoň jeden korekční cyklus; ztráta kontroly jen ohlášená | principy 24; game-feel kap. 2 | telo_a_utek 95 | ✅ 95 |
| Přeskok odpouští doběh (buffer 0,3 s) | game-feel kap. 2 | telo_a_utek 94 | ✅ 94 |
| Úder nezasekne hráče (`tune_swing_move_slow`) | principy 4; level-up kap. 10 | telo_a_utek 100 | ✅ 100 (0,85) |
| Lehký zásah čitelný, dokročení, kratší souboj | game-feel kap. 11; level-up kap. 10 | telo_a_utek 101, 102 | ✅ 101, 102 |
| Kop z nápřahu, nápřah není past | principy 8 | telo_a_utek 92 | ✅ 92 |
| Měřit čas rozjezdu, brzdnou dráhu, obrat, odložené stisky | game-feel kap. 2, 17 | telo_a_utek 89 | ✅ 89 |
| A/B naslepo (P1 / P2), klíč zapisuje producent | principy 25 | telo_a_utek 90, 97 | ✅ 90, 97 |
| `co_zkusit.md`: očekávání předem, „co tě překvapilo“, tři nejhorší chvíle | sylvester-podcast; art-of-game-design (playtest) | telo_a_utek 91, 99 | ✅ 91, 99 |
| Zátěžový test AI 30 a 100 zombií, ms snímku | ai-for-games kap. 4 | telo_a_utek 98 (A1); plán G3 | ✅ 98 |
| Reakční doby zombie v sekundách, ne ve snímcích | ai-for-games kap. 4 | `tune_*` jsou v sekundách | 🟡 platí v praxi, není v pravidle; zapsat jako konvenci do `/zadani` |
| Rozpočet AI v ms jako číslo v plánu | ai-for-games kap. 4 | G3 / 0.0.9a | 🟡 jen „60 FPS při 30 zombiích“, ms nejsou |
| Pevná fronta požadavků na cestu (`PathQueue`) | ai-for-games kap. 4; patterns (Event Queue) | telo_a_utek 98 (interval) | ❌ chybí fronta s limitem dotazů na snímek; návrh: přidat až když zátěžový test 100 zombií nevyjde |
| Latence vstupu měřená mimo hru (kamera telefonu), špičky snímků > 50 ms v záznamu | game-feel kap. 2 | RunRecorder, 0.0.3e | ❌ návrh: špičky snímků do `[auto]` hned (levné), měření telefonem jednou před 0.1.0 |
| Reakční doba na ohlášení výpadu do F2 `[auto]` | game-feel kap. 2; principy 24 | telo_a_utek 89 | ❌ návrh: doplnit do 89 jako čas od telegrafu do prvního pohybu úhybu |
| Tabulka metrik hráče a hřiště (rychlosti, výška, dosahy, zorné pole) | level-up kap. 5 | `docs/design/` nebo GDD | ❌ návrh: jedna tabulka v `docs/design/metriky.md` před 0.0.4b, ať `/level` čerpá odtud |
| Stejný vzhled = stejné chování u plotů a aut, rozestupy v sekundách běhu (2–4 s) | game-feel kap. 8 | testovací ulice (telo_a_utek 5), 0.0.4b | 🟡 testovací ulice existuje, rozestupy v sekundách nejsou jako kritérium; přidat do `/level` |
| Hra odpoví na nouzovou ránu bez zpomalení (princip 4) vs. klik zpomalí na 0,7× | level-up kap. 10 | telo_a_utek 100 | ✅ opraveno na 0,85 (původní plán 0,7 byl ⚠️) |
| Ohlédnutí zpomalí hráče | level-up kap. 7 | plán 0.0.4a | 🟡 viz 0.0.4a, tam je rozpor |
| Q/R nestáčí držený běh (BUG-35) | level-up kap. 7 | telo_a_utek 66 (Q/R vlastní místo) | 🟡 buffer řeší, ale stočení běhu (`_sync_target_yaw`) je v bugs; ověřit testem |
| Výtah „Co NEDĚLÁME“: bez taktiky, obklíčení, sdílené stopy zombií | ai-for-games kap. 2, 12; l4d-ai | GDD, pilíř 3 | 🚫 „agresivní, ne chytrá“ |
| Zbraň má ruční tabulku 2–3 čísel, ne počítané statistiky | ai-for-games kap. 2 | obrana.md pravidla 2–3 | ⚠️ obrana má „vždy počítané“ statistiky; podnět pro `/zadani`, rozhodne režisér (zapsat do logu) |

## 0.0.3e+ rvačka při chycení (rvacka_pri_chyceni.md)

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Při chycení vlastní odezva a žádné „nejde“ gesto | principy 4, 8 | telo_a_utek 65, 67 (řádek Chycen) | ✅ 65, 67 |
| Souboj nezamkne hráče bez možnosti jednat (ztráta kontroly jen vlastní a ohlášená) | principy 24 | rvacka_pri_chyceni.md | 🟡 hlídat při schválení: chycení musí mít ohlášení a hráč musí mít volbu |
| Sekce „Rizika“ ve specifikacích | art-of-game-design (Schell kap. 7) | všechny specifikace | ✅ obrana, rvacka, telo_a_utek; ❌ chybí v `infikovany`, `promena_a_utek`, `zombie_*`, `budovy-a-interiery` (doplnit při revizi) |
| `boj_jako_volba` ověřit slepě proti jednodušší verzi | principy 25 | boj_jako_volba (nevznikla) | 🟡 specifikace ještě nevznikla; ať přebere pravidlo 97 |

## 0.0.4a smysly

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Zorné pole hráče stejnou funkcí jako zrak zombie | ai-for-games kap. 3; l4d-ai | plán 0.0.4a | 🟡 plán 0.0.4a |
| Zástupný zvuk jedné míry abstrakce (synth only) | game-feel kap. 9; ADR | 0.0.4a, telo_a_utek 77 | 🟡 plán 0.0.4a |
| Pohled za myší a ohlédnutí zpomalí, „za zády nic nevidíš“ | level-up kap. 7, 11 | plán 0.0.4a | ⚠️ level-up kap. 11: výpad musí být slyšet, i když zombie není vidět; princip 24: výpad nesmí začít blíž než ~1,5 m, např. po vyběhnutí zpoza rohu. Návrh: do `smysly.md` dát pravidlo „zombie mimo záběr se vždy ohlásí zvukem; výpad nejdřív za 1,5 m od zorného pole“ a test |
| Zorné pole viditelné ve F3 | ai-for-games kap. 5 | plán 0.0.4a | 🟡 plán (F3 ukáže zorné pole) |
| Kosmetická variace zombií ze seedu (čitelnost, ne chování) | principy 9; art-of-game-design | 0.0.4b / 0.0.5 | ❌ návrh: až po 0.1.0 (nejdřív zábava); jen poznámka do napady.md |
| Zástupné zvuky mají jasné priority a nesmí zakrýt výstražný zvuk | game-feel kap. 9, 10 | `smysly.md` | ❌ návrh: tabulka efektů a očekávání (kap. 9, 10) jako příloha `smysly.md` |

## 0.0.4b město

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Mapa otevřenosti výřezu a kontrola trasy start → domov | level-up kap. 6 | `mesto.md`, `/level` | ❌ návrh: do kritérií plánu `/level` (trasa vždy existuje a má dvě varianty) |
| Heatmapa pohybu hráče z `export_runs` | level-up kap. 6; ai-for-games | 0.0.4b | ❌ návrh: přidat do `tools/export_runs` po prvním výřezu |
| Rozestupy překážek v sekundách běhu | game-feel kap. 8 | `/level` | 🟡 viz výše |
| Stejné objekty = stejné chování (ploty, auta) | game-feel kap. 8 | `mesto.md` | 🟡 pravidlo dopsat do `mesto.md` |

## 0.0.5 interiéry

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Dveře jako `NavigationLink3D` s cenou, navmesh per budova | ai-for-games kap. 4 | telo_a_utek 32–40; budovy-a-interiery | ✅ dveře a NavigationLink v telo_a_utek a logu; 🟡 navmesh per budova v plánu 0.0.5a |
| Hystereze stavů budovy (otevřená / zamčená / vypáčená) | ai-for-games kap. 6; patterns (State) | budovy-a-interiery | ✅ hystereze v budovy-a-interiery |
| Zombie neprohledává úkryty | ai-for-games kap. 12 | GDD | 🚫 odmítnuto |
| `concealment` 0–1 pro skrýše a noc | ai-for-games kap. 12 | 0.0.8 | ❌ návrh: zavést jako jedno číslo u skrýše a nočního dohledu při `/zadani` noci |

## 0.0.6 loot

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Seedované rozmístění lootu, více míst než předmětů | l4d-ai kap. 3 | plán 0.0.6 | 🟡 plán; ověřit „více míst“ při schvalování |
| Zranění = malé zpomalení + hlavní cena hluk | game-feel kap. 11 | roadmap 0.0.6 | 🟡 plán, ~10 % zpomalení |
| Zombie nepouští loot | GDD | log.md | 🚫 rozhodnuto (nepouští) |
| Loot, který hráče vede (zvýrazněný, čitelný z 14 m) | level-up kap. 6 | 0.0.6 | 🟡 doplnit do specifikace lootu |

## 0.0.7 domov

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Barikáda drží frontu po jedné | l4d-ai; plán | plán 0.0.7 | 🟡 plán |
| Hluk boje přivolá další, hluk hordu strhává | roadmap 0.0.7 / 0.0.9a | roadmap | ⚠️ princip 15 a výtah l4d-ai: hluk zombií se tlumí a řetězení hordy je nežádoucí. Návrh: zachovat `source` a útlum po generacích (pravidlo 87 to dělá pro zombie), „hluk hordu“ jen z hluku hráče a bariér |
| Okno / zombie v budově / stav budovy čitelné | principy 9 | plán 0.0.7 | 🟡 plán |
| Fronta potřebuje hlasitý zástupný zvuk | game-feel kap. 9 | plán | 🟡 plán |
| Simulace dřív než Godot (papír / HTML) | art-of-game-design (Schell kap. 7) | `sireni.md`, 0.0.7 | ❌ návrh: u obrany domova a šíření nejdřív tabulka v HTML (`tools/level_plan`), až pak scéna |

## 0.0.8 noc

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Noc zkracuje dohled, ne přidává nespravedlivé zombie | l4d-ai kap. 2; principy 16 | plán 0.0.8 | 🟡 plán |
| Tempo, ne obtížnost (oddech 30–45 s po vrcholu) | principy 16; l4d-ai kap. 4 | 0.0.8 / 0.0.9a | ❌ návrh: do kritérií 0.0.8 přidat „po vrcholu aspoň 30 s klidu“ a měřit v záznamu |
| Světlo a skrývání čitelné z výchozí kamery | principy 5, 9 | 0.0.8 | 🟡 doplnit do specifikace noci |

## 0.0.9 šíření

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Nákaza podle stavů zón s hysterezí, padlá zóna konečná | ai-for-games kap. 6; l4d-ai | plán 0.0.9a, `sireni.md` | ⚠️ „padlá zóna je konečná“ bez pásma může způsobit skokové chování; návrh: v `sireni.md` zapsat stavy s hysterezí (sirény, rozhlas) a monotónní test |
| Signály stavů zón ve hře (rozhlas, sirény) | principy 14 | plán 0.0.9a | 🟡 plán |
| Spawn nikdy v zorném poli, jen kolem hráče | l4d-ai kap. 3 | plán 0.0.9a | 🟡 plán; ❌ test „spawn nikdy v záběru“ chybí. Návrh: static func + test |
| `seed_report`, F3 zóny a míra nákazy | plán | plán | 🟡 plán |
| Zátěž 30 zombií (G3) | ai-for-games kap. 4 | plán G3 | 🟡 plán; 100 zombií doplnit (viz 98) |
| Graf intenzity a „režisér“ nad zónami | l4d-ai kap. 4 | 0.0.9a / 0.1.0 | ❌ návrh: jednoduchý graf intenzity z `export_runs`, režisér jen v 0.1.0 pokud tempo nevyjde |
| Rozdílový stav budovy a `carry_class` | plán | plán | 🟡 plán |
| Žádné behavior trees, HFSM jen při potřebě | patterns (State); ai-for-games kap. 5 | GDD | 🚫 odmítnuto |

## 0.0.10 a 0.1.0 oblouk a playtest

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Kritéria G6 (5 z 5 / 4 z 5), čerstvé seedy | plán | plán G6 | 🟡 plán |
| F2 poznámky a měřená čísla při playtestu | sylvester-podcast | plán 0.1.0 | 🟡 plán |
| Křivka zájmu, ploché místo (cesta domů, evakuace) | art-of-game-design kap. 9, 13 | 0.0.10 | ✅ zmíněno v napady.md a logu; ❌ rozhodnout u 0.0.10, že fronta a cesta k evakuaci nejsou dva vrcholy |
| Hraje jen režisér | plán 0.1.0 | plán | ⚠️ art-of-game-design kap. 25: pohled cizích hráčů na ovládání. Návrh: otevřít v `/vize` jako tichý předpoklad; stačí jeden cizí hráč na 10 minut ke konci 0.1.0 |
| „Co tě prozradilo“ shrnutí po smrti | napady.md | 0.0.10 | 🟡 napady.md |
| „Poznal jsi, kdy je chvíle utéct?“ jako stálá otázka | level-up kap. 11; principy 9 | `co_zkusit.md` | ❌ návrh: přidat vedle otázek z pravidel 91, 99 |
| Šest šipek diagnózy v `/verdikt` | sylvester-podcast | `/verdikt` | ❌ návrh: dopsat do příkazu při příští úpravě |
| Pocit z hraní zvlášť po první minutě a po 10 minutách | game-feel kap. 17 | telo_a_utek 91 | ✅ 91 |
| Dotazník chování zombie v šabloně `/zadani` | ai-for-games kap. 12 | `/zadani` | ❌ návrh: 6 řádků (co zná, co dělá, kdy se vzdá, jak je to vidět, jak to zjistí hráč, co mu hrozí) |
| Nová finální grafika do 0.1.0 | CLAUDE.md | roadmapa | 🚫 greybox |
| Mutanti, hlad, gamepad, přemapování | GDD, log | GDD | 🚫 odloženo / mimo rozsah |

## Obecné a proces

| Doporučení | Zdroj | Kam patří | Stav |
|---|---|---|---|
| Specifikace ukáže soulad s knihami | CLAUDE.md, autonomní režim | `/zadani` | ✅ commit 4852fcf |
| Sekce „Na co odpovídá“ ve specifikacích | art-of-game-design | GDD | ✅ GDD |
| Tabulka efektů a očekávání (co hráč vidí / slyší / čeká) | game-feel kap. 9, 10 | specifikace | ❌ jen v telo_a_utek 65–78; přidat do šablony `/zadani` |
| Komunikace přes signály, ne přes cesty uzlů | game-programming-patterns (Observer) | CLAUDE.md | ✅ konvence |
| Jeden Godot běh, headless testy mezi worktree | paměť | proces | ✅ konvence |
| Jeden pokus = jeden záznam (RunRecorder, `export_runs --analyze`) | level-up kap. 5 | `/verdikt` | ✅ |

## ⚠️ Rozpory (plán jde proti knihám)

1. **Ohlédnutí a „za zády nic“ (0.0.4a)** proti level-up kap. 11 a principu 24: výpad musí být slyšet a nesmí začít blíž než ~1,5 m. Zapsat do `smysly.md` pravidlo ohlášení zvukem a test.
2. **Hluk boje a hordy (0.0.7 / 0.0.9a)** proti principu 15: hluk zombií nesmí řetězit hordu. Zachovat `source` a útlum generací, „hluk hordu“ jen z hráče a bariér.
3. **Ruční tabulka zbraní vs. „vždy počítané“ statistiky (obrana.md 2–3)**: výtah ai-for-games kap. 2 doporučuje ruční tabulku. Předložit režisérovi, rozhodnutí do logu.
4. **Pád z plotu 30 % náhodně (pravidlo 85)** proti level-up kap. 11: ne smůla, ale čitelná příčina. F3 ukáže výsledek předem, ověřit v `/verdikt`.
5. **Sprint ťuk 0,2 s** (pravidlo 68) je skrytý práh proti principu 5. Riziko malé, sledovat v F8.
6. **Hraje jen režisér (0.1.0)** proti kap. 25: potřeba aspoň jednoho cizího hráče na ovládání.
7. **Padlá zóna je konečná bez hystereze (0.0.9a)**: dopsat stavy s hysterezí a monotónní test do `sireni.md`.

Opraveno již v plánu: klik zpomalí na 0,7× (nyní 0,85, pravidlo 100); buffer přeskoku 0,15 s (nyní 0,3 s, pravidlo 94); `tune_burst_telegraph` dolní mez (nyní 0,3 s, pravidlo 95).

## ❌ Chybí v plánu (s návrhem zařazení)

1. Tabulka metrik hráče a hřiště: `docs/design/metriky.md` před 0.0.4b.
2. Test „spawn nikdy v zorném poli“ jako `static func`: do 0.0.9a.
3. Šablona `/zadani` doplnit o dotazník chování zombie a tabulku efektů a očekávání.
4. `/verdikt` doplnit o šest šipek diagnózy a stálou otázku „Poznal jsi, kdy je chvíle utéct?“.
5. Reakční doba na výpad a špičky snímků > 50 ms do `[auto]` (pravidlo 89): 0.0.3e.
6. Mapa otevřenosti výřezu, kontrola trasy start → domov, heatmapa z `export_runs`: 0.0.4b.
7. `concealment` 0–1 pro skrýše a noc: 0.0.8.
8. Oddech 30–45 s po vrcholu jako kritérium a graf intenzity: 0.0.8 a 0.0.9a.
9. Simulace šíření a obrany na papíře / v HTML dřív než Godot: 0.0.7 a 0.0.9a.
10. Sekce „Rizika“ v ostatních specifikacích; `PathQueue` až při selhání zátěžového testu 100 zombií.
