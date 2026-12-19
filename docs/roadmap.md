# Roadmapa

Každý milník = jedna verze. Milník je hotový, až splní kritéria v „Hotovo, když“.
Po každém milníku: `python tools/bump_version.py patch`, doplnit CHANGELOG, tag.

## Pilot (0.0.x) – je to zábavné?

Všechno greybox (kvádry, kapsle). Žádná finální grafika.

> **Pravidlo „nejdřív zábava“:** dokud milník **0.1.0** nepotvrdí, že je hra zábavná,
> nevzniká **žádná nová finální grafika ani koncepty** (modely, textury, turnaroundy,
> reference k novým assetům). Nové věci jsou jen greybox: kvádry, kapsle, barevné
> plochy. Výjimky, které už existují a platí jen pro ně: **look-dev scéna**
> (`game/scenes/lookdev/`) a **postavy z 0.0.3a** (schváleno 2026-12-15). Na ně se smějí
> dělat jen opravy chyb, ne rozšiřování. Cokoli dalšího vyžaduje výslovné rozhodnutí
> režiséra zapsané v `docs/decisions/log.md`.

Spojení 0.0.2 (hráč) a 0.0.3 (infikovaný) do jednoho prototypu už nedává smysl:
oba milníky jsou hotové. Místo toho je před městem vložen krátký milník
**0.0.3c Proměna a útěk**, který ověří jádro hry dřív, než se investuje do generátoru.

Pořadí je záměrně „zábava dřív než generátor“: zombie a hráč se ověří na malé
ručně postavené scéně a teprve potom se investuje do procedurálního města
a interiérů (viz [ADR 0003](decisions/0003-proceduralni-mesto-z-osm.md)
a [ADR 0004](decisions/0004-generovani-interioru.md)).

**Pořadí stavby od 0.0.4 (režisér 2026-12-16):** 0.0.3e (vloženo 2026-12-16, vize pohybu) → 0.0.4a → 0.0.4b → 0.0.5a → **0.0.9a** → 0.0.5b →
0.0.6 → 0.0.7 → 0.0.8 → 0.0.9b → 0.0.10 → 0.1.0. Čísla verzí se nemění. Šíření a fronta
jsou nejrizikovější část pilotu, proto se hrají už v polovině a loot, domov i noc se ladí
proti skutečnému tlaku. Kroky, odhady a časová osa oblouku: [`plan-vyvoje.md`](plan-vyvoje.md).

| Verze | Cíl | Hotovo, když |
|---|---|---|
| **0.0.1** | Kostra projektu | Hra se spustí, hráč chodí po greybox ulici, kamera ho sleduje, asset pipeline vyrobí panelák. Je to jen důkaz, že kostra funguje. ✅ |
| 0.0.2 | Hráč | Stamina (sprint i plížení, zámky po vyčerpání), hluk po krocích (0 / 2 / 8 / 18 m), otáčení kamery po 90° (Q / R), F3 debug (prstenec hluku + pruh staminy). Testy `static func`: stamina, zámky, poloměr a interval hluku, krok kamery. Ručně: chůze / sprint / plížení jsou znatelně odlišné, žádné zaseknutí ani procházení zdí. Kód co-op friendly. ✅ |
| 0.0.3 | Infikovaný | Jedna zombie na malé ručně postavené scéně: bloudí, slyší hluk, vidí v kuželu, sprintuje, ztrácí stopu. Debug zobrazení stavu. |
| 0.0.3a | Postavy | Výjimka z greyboxu: stylizované low-poly modely hráče a základního infikovaného (ruční Blender, rig, 7 animací), kapsle ve hře nahrazeny, logika se nemění. Prostředí zůstává greybox. Viz `docs/design/postavy.md`. |
| 0.0.3c | Proměna a útěk | **Nejrizikovější otázka pilotu:** „Je zábavné utíkat před rychlou zombií a vidět souseda, jak se promění?“ Na aréně z 0.0.3 (greybox, kapsle, bez nového modelu) stojí jeden neutrální soused (NPC, kapsle jiné barvy). Skriptovaná proměna: kousač souseda kousne a zmizí, soused se do ~15 s promění (šok, křeče, ztuhnutí, vstání; pak zombie s `burst`), hráč musí utéct nebo se skrýt a použít hluk a ticho z 0.0.2 a 0.0.3. Žádné město, interiéry ani loot. Hotovo, když: proměna je čitelná, má laditelné časy (`tune_*`), čistá logika stavů souseda je v `static func` s testy, a režisér po zahrání řekne verdikt „zábavné / upravit / zahodit“. Specifikace `docs/design/promena_a_utek.md`, schválena 2026-12-16. |
| 0.0.3b | Procházení zombie | Po 0.0.3c, před 0.0.4. Zombie bez podnětu chodí jako živá: trasy mezi body zájmu místo kruhu kolem domova, paměť míst a návraty, proměnné tempo, rozhlížení (výrazné), reakce na vzdálený hluk (otočení ke zdroji), řešení zaseknutí. Plný rozsah P1 + P2 podle `docs/design/zombie_prochazeni.md`, 4–5 dní. Na aréně ručně rozmístěné body zájmu, POI z OSM a domácí oblast podle zóny až 0.0.4. Specifikace schválena 2026-12-16. |
| 0.0.3d | Obrana | Po 0.0.3b, před 0.0.4. Bránit se jde čímkoliv po ruce, obrana je nouzová (pilíř 2): na aréně 8 greybox předmětů, jeden v ruce, bez inventáře (inventář a jídlo až 0.0.6). Statistiky zbraně se počítají z fyzikálních vlastností předmětu (`static func` s testy), zombie má zdraví, zapotácení a smrt, boj je hlučný, stojí staminu a předměty se ničí. Testy hlídají pilíř 2 (min. 3 rány na zabití, ani zezadu jednou ranou, zabití ≥ 2 s). P1 4–5 dní. Specifikace `docs/design/obrana.md`, schválena 2026-12-16. |
| 0.0.3e | Tělo a útěk | Po 0.0.3d, před 0.0.4a, 1 týden (pilot se posune o týden). Útěk jako souboj prostředí s tělem zombie (GDD „Pohyb a útěk“): třetí rychlost běh, setrvačnost a přeběhnutí zombie, ohlášený výpad, přelézání s rizikem pádu, bušení do dveří, přeskok a zabouchnutí dveří, odstrčení ramenem. Ovládání sprintu ve dvou variantách přepínatelných v F1. Prostředí: testovací ulice (3–4 budovy, 2 otevřené, plot, auta), nejdřív 2D plán přes `/level`, hřiště zůstává. Hotovo, když honička trvá 20–60 s a režisér řekne, že útěk je zábavný. Specifikace přes `/zadani`. |
| 0.0.3e+ | Rvačka při chycení | Vloženo 2026-12-17 (režisér), před 0.0.4a, ~2 dny. Chycení není konec: rvačka (RMB vytržení za výdrž, LMB rána tím, co držíš), neúspěch = zranění, druhý = kousnutí a konec, druhá zombie během rvačky = konec. Přesunuto ze 0.0.6. Spec `design/rvacka_pri_chyceni.md`. |
| 0.0.4a | Smysly | Rozhodnuto 2026-12-16 jako vlastní krátký milník (do 3 dnů, na aréně z 0.0.3, bez města). **Zorné pole:** svět je vidět celý a bez mlhy, postavy (zombie, lidé) jen tam, kam postava hráče vidí přímo a periferně, za zády nic. **Pohled jde za myší**, pohyb na klávesách; ohlédnutí zpomalí (laditelné). **Zástupné syntetické zvuky** (kroky, zombie; výjimka režiséra z „zvuky až ve vertical slice“), prostorové. F3 ukáže zorné pole. Testy: zorné pole hráče, zpomalení podle úhlu. Režisér řekne verdikt „útěk je napínavý a spravedlivý / upravit / zahodit“. Verze se vydává až po 0.0.4b. |
| 0.0.4b | Procedurální město | Nástroj v `tools/` předzpracuje OSM data Dobříše. Seed vybere výřez ~400 × 400 m, hra z polygonů postaví exteriéry a ulice (budovy jen greybox kvádry, hotové modely paneláku a domu až ve vertical slice), výřez je rozdělený na zóny 2 × 2. Seed je vidět a jde zadat. Stejný seed = stejná mapa (test). **F3 ukazuje hranice zón** (první vrstva zón v kódu). **Město je parametr** (kód obce / hranice, nic natvrdo pro Dobříš); test: příprava dat projde i na druhém malém městě (jen data); zátěžový test: celé exteriéry Dobříše, změřit FPS a paměť. Doplněno 2026-12-16: okraj výřezu je **karanténní uzávěra**; ploty a parkující auta jako kryt; smysly z 0.0.4a platí i ve městě. Po 0.0.4b vychází verze 0.0.4. |
| 0.0.5a | Interiéry: budovy a průhled | Do každé budovy jde vstoupit. Obecná šablona (patra, pokoje, dveře, schody) generovaná z polygonu v Godotu, interiér vzniká jen v okolí hráče. Výřez zdí kolem hráče a skrytí pater nad ním. Dveře zamčené / otevřené podle seedu, vypáčení s hlukem. Doplněno 2026-12-16: **do místnosti je vidět, až když v ní postava je** (budovy zvenku vždy); hráč dveře zavírá; okna, kterými je vidět ven i dovnitř; **zombie jde za hráčem do budovy** i do patra. |
| 0.0.5b | Interiéry: vybavení | **Pokoje zaplněné nábytkem a drobnostmi** (greybox kvádry, hustota jako cíl), nábytek je levný statický objekt, dokud na něj hráč nesáhne. 60 FPS na středním HW s interiéry. Doplněno 2026-12-16: okno jde rozbít a v přízemí jím prolézt; stav budovy (dveře, později loot a barikády) přežije zahození interiéru, domov se nezahazuje. |
| 0.0.6 | Loot a potřeby | Kontejnery s lootem, inventář (pár předmětů), **žízeň** a pití (hlad v pilotu není, rozhodnutí 2026-12-16). **Zranění a smrt hráče** (postaveno v 0.0.3e+): ověřit s lootem v rukou a cestou domů; bez ukazatele zdraví a léčení. **Vzít jde, co člověk unese:** malá věc → batoh (sloty), velká → do rukou (jedna, zpomalí), těžká → jen tlačit. Věci pilotu odpovídají hrozbám oblouku (barikáda, zamčené dveře, voda, světlo, obrana, odlákání, agregát), bez výroby. **Rozmístění lootu (2026-12-16):** obchody prázdné už před nákazou, zásoby ve sklepech, garážích, skladech a krytech CO. |
| 0.0.7 | Domov | Barikádování oken a dveří, výdrž barikád, zombie do nich bouchají. **Odtlačit nábytek** (skříň před dveře); hodnota barikády z hmotnosti a materiálu, žádná „povolená místa“, víc řešení jedné situace. Barikády ničí jen zombie přilákané hlukem nebo světlem. U barikády nebo v úzkém místě (dveře, okno, schody) jde zvládnout vlnu zombií, které lezou po jedné; hluk boje přivolá další a barikáda slábne (kosení jako vybojovaná odměna, viz GDD). |
| 0.0.8 | Den / noc | Cyklus dne a noci, v noci horší výhled a aktivnější zombie. Rytmus: den venku, noc obrany doma. V pilotu zrychlený čas, ať se jedna krátká noc vejde do oblouku 0.1.0. |
| 0.0.9a | Šíření: zóny a fronta | Stav zón roste v čase z místa určeného seedem, podle něj spawn zombií (20–30 najednou drží výkon). **F3 ukazuje stav (míru nákazy) každé zóny.** **Fronta nákazy:** zombie z padlé zóny táhnou do sousední (horda, kterou hráč vidí a slyší přicházet). Doplněno 2026-12-16: staví se hned po 0.0.5a; každý stav zóny má signál poznatelný ve hře (ne jen F3); eskalace na startu je stav startovní zóny. **Signál stavu zóny je i hlášení obecního rozhlasu** (2026-12-16; v pilotu text a syntetická znělka, nahraný hlas až ve vertical slice). |
| 0.0.9b | Šíření: proud a voda | **Proud a voda** jako příznaky zón (horní patra bez vody první), agregát vrátí proud za cenu hluku. |
| 0.0.10 | Start a finále | Hra začne venku za běžného dne pár ulic od domova, cíl „domů“; eskalace během pár minut (sirény, pár greybox civilistů, kteří pak utíkají). Jedna příležitost s časovým oknem. Konec: evakuace po průchodu poslední fronty. Doplněno 2026-12-16: **papírová mapa** výřezu (domov a místo evakuace vyznačené, bez značky polohy hráče); čas a místo evakuace oznámí rozhlas při eskalaci; kdo ji nestihne, hraje dál v padlém městě. |
| 0.0.11 | Živý svět | Rozhodnuto 2026-12-18 (`/vize` Živá hra), po sloučení pilotu (domov), před playtestem 0.1.0, 4–6 dní, 0.1.0 se posune asi o týden. Jen greybox, bez ragdollu a nových animací. **Pád o zeď nebo roh** (náhoda podle rychlosti, ostrosti zatáčky a hustoty hordy, cooldown, zvuk `tmp_*`), **podráždění se sčítá** (trhnutí hlavou → otočení a rychlejší krok ke zdroji, sjednotit s nervozitou ze šíření), **reakce na nejbližší sousedku** (strhnutí jen o 1 skok, ~8 m, zakopnutí o padlou, odstrčení; bez řetězového řevu). **Levné okolí:** alarm auta, pes, rozhlas (navazuje na 0.0.9a), každý s jedním spouštěčem. **Přepínač viditelnosti** `tune_view_mode` (zorné pole × normální, zombie mimo zorné pole jako tmavá silueta) jako dva presety naslepo na 0.1.0. RunRecorder počítá pády, podráždění a strhnutí. Hotovo, když běh má 1–3 viditelné pády a aspoň jedno podráždění až do honu a režisér si takovou situaci sám zapíše v F2. Spec přes `/zadani`. |
| **0.1.0** | Pilot playtest | 15–20 minut hratelného oblouku: ulice → domů → výprava → krátká noc doma → průchod fronty → evakuace (fronta projde v noci, jeden vrchol běhu). Hraje režisér sám (debug build, poznámky přes F2 a `/verdikt`), na čerstvých seedech, které předtím neviděl. Rozhodnutí: pokračovat / upravit / zahodit podle pěti kritérií sepsaných předem v `plan-vyvoje.md` (pokračovat při 4 z 5; „upravit“ nejvýš 2 týdny a druhý playtest). |

## Po pilotu (0.1.x) – jen když playtest 0.1.0 řekne „pokračovat“

Rozhodnuto 2026-12-19 (`/vize` Odlišení a zážitek, GDD „Zážitek a výzva“). Rozsah každého milníku
se upřesní přes `/zadani`, milník max 1 týden.
Upraveno 2026-12-19 (`/vize` Otevřený svět, komunita, proč se vracet): otevřená kampaň na mapě místo
uzavřeného běhu, smrt nemaže uložení, přeživší (první verze) před co-opem.

| Verze | Cíl | Hotovo, když |
|---|---|---|
| 0.1.x | Stav světa a uložení | Celý stav mapy (hráč, zombie, zóny a šíření, loot, dveře, barikády, čas) jde uložit a obnovit. Smrt uložení **nemaže**: hráč převezme dalšího přeživšího bez věcí, stará postava zůstane jako zombie s jeho věcmi. Stejný stav později slouží synchronizaci co-opu. |
| 0.1.x | Více dní | Mapa má víc dní (kostra na ověření: den 0 vypuknutí → 1 zásoby → 2 domov → 3 finále), každý den přinese jednu změnu, která přepíše plán. Město každý den houstne. Mapa končí odchodem z města (kdy, rozhodne hráč) nebo když dojdou lidé, konečná obrazovka s bilancí se jmény (kdo odjel, kdo zůstal), bez skóre. |
| 0.1.x | Přeživší (první verze) | Rozhodnuto 2026-12-19, posunuto před co-op. Konečný počet zabarikádovaných lidí ve městě, najdou se podle signálů světa (světlo v okně, rádio, nápis). Každý = život navíc + jedna schopnost, která otevírá možnost. Po smrti hraješ za dalšího, stará postava je zombie s tvými věcmi. Bez party, povelů a komunity. Viz GDD „Mapa, komunita a cesta“. |

## Co-op (0.2.0) – jen když playtest 0.1.0 řekne „pokračovat“

| Verze | Cíl | Hotovo, když |
|---|---|---|
| **0.2.0** | Co-op | 2–4 hráči, autoritativní host, mapa ze sdíleného seedu. Připojení přes ENet (LAN) i Steam. Hlasový chat s push-to-talk, hlasitost určuje hluk. Postavu řídí „zdroj ovládání“ (lokální hráč / síť / NPC), základ i pro přepínání postav. Mrtvý hráč převezme NPC z party, jinak sleduje ostatní; hra končí, když padne celá parta. Menu jen jako lobby. První playtest s kamarády (co-op). |
| po 0.2.0 | Komunita | Parta hráči + NPC ≤ 4, přepínání postav, povely (následuj, čekej, prohledej, hlídej), role doma bez menu. Panika ve stupních, potřeby po dnech (nejvýš 1 problém komunity za den), nákaza přeživších (proměna po hodinách, zabít / zavřít / vyhnat), tvrdé volby (první verze 2 reakce: bojí se, odejde). Viz GDD „Přeživší“ a „Mapa, komunita a cesta“. |
| po komunitě | Cesta mezi mapami | Odvoz s omezenými místy, věci zůstanou. Postavy se přenášejí se jménem, schopností, historií, vztahy a jizvami; schopnost vyplyne z role na mapě. Jednu schopnost navíc dostane jen X vybraných (návrh 1–2). |
| po cestě | Druhé město | Těžší mapa s novými hrozbami, ne vyššími čísly. Jen když první mapa prokazatelně baví. |
| po cestě | Starty | Odemykání startů za čin (kde / kdo / kdy), start mění rozhodnutí, ne čísla. Start za člověka používá model přeživšího. Žádná trvalá vylepšení hráčovy postavy. |

## Vertical slice (po 0.2.0)

Jedna čtvrť ve finální grafice, finální zvuky (pilot má jen zástupné syntetické), menu (uložení hry je už z 0.1.x), Steam stránka
a sbírání wishlistů. Detail se naplánuje po 0.1.0. Sem patří i typové šablony
interiérů (panelák, rodinný dům, obchod / trafika, hospoda), další **kurátorovaná** města (postupné odemykání, výzvy ze šablon + modifikátory, mapy seřazené podle obtížnosti podle GDD „Mapa, komunita a cesta“)
a velké mapy z dlaždic.

## Odložená rozhodnutí

- **NEROZHODNUTO – neimplementovat:** finální postavy a zombie (ZBrush / Blender / Tripo).
  Do 0.1.0 platí pravidlo „nejdřív zábava“, ADR 0002 platí beze změny.
- **NEROZHODNUTO – neimplementovat:** gamepad a přemapování kláves. Řeší se s menu
  ve vertical slice.

## Demo a early access

Steam Next Fest demo → early access. Plán až podle výsledků vertical slice.
