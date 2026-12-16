# Plán vývoje

Plán rozpadá roadmapu na kroky, které jdou dělat po dnech. **Závazný obsah milníků
a kritéria „Hotovo, když“ jsou v [`roadmap.md`](roadmap.md)**, tady se nemění. Kde plán
navrhuje něco, co v roadmapě není (rozdělení milníku, pořadí), je to označené **návrh**
a platí až po schválení režisérem. Odhady jsou **odhad**, ne slib. Plán se aktualizuje
po každém `/verdikt` a `/release`.

Stav k 2026-12-16: `VERSION` 0.0.2. Hotové jsou 0.0.3 Infikovaný a 0.0.3a Postavy
(v CHANGELOGu zatím „čeká na playtest“). 0.0.3c Proměna a útěk a 0.0.3b Procházení
zombie jsou implementované ve větvi `exp/promena-a-utek` a čekají na hraní. 0.0.3d Obrana
je ve větvi `exp/obrana`: P1 + P2 hotové, dvě kola QA, playtest s verdiktem, schválené
kolo 2 „pocit boje a výška rány“: část A má na větvi commity (míření ke kurzoru, hit-stop,
záblesk, otřes, třísky a syntetický zvuk, F3) a čeká na QA a krátké hraní, část B čeká
na implementaci.

**Revize 2026-12-16:** plán prošel oponenturou. Doplněné díry jsou u milníků v blocích
„Doplněno revizí“, technické věci tým rovnou zařadil, věci záměru čekají jako otázky 6–18
v sekci 6.

---

## 1. Přehled

| Fáze | Milník | Délka (odhad) | Kumulativně | Rozhodovací bod na konci |
|---|---|---|---|---|
| A | Dokončit 0.0.3 (0.0.3b, c, d → release) | 1–1,5 týdne | ~1,5 | **G1** verdikt 0.0.3c + b, **G2** verdikt obrany |
| B | 0.0.4 Procedurální město | 1 týden | ~2,5 | **G3** zátěžový test Dobříše |
| B | 0.0.5a Interiéry: budovy a průhled | 1 týden | ~3,5 | – |
| B | 0.0.5b Interiéry: vybavení | 1 týden | ~4,5 | **G4** 60 FPS s interiéry |
| B | 0.0.6 Loot, potřeby a smrt | 1 týden | ~5,5 | – |
| B | 0.0.7 Domov | 1 týden | ~6,5 | – |
| B | 0.0.8 Den / noc | 0,5–1 týden | ~7,5 | – |
| B | 0.0.9a Šíření: zóny a fronta | 1 týden | ~8,5 | **G5** fronta je čitelná a výkon drží |
| B | 0.0.9b Šíření: proud a voda | 0,5–1 týden | ~9,5 | – |
| B | 0.0.10 Start a finále | 1 týden | ~10,5 | – |
| B | 0.1.0 Pilot playtest | 0,5–1 týden | **~11** | **G6** pokračovat / upravit / zahodit |
| C | 0.2.0 Co-op, Přeživší, Vertical slice, Demo | až po G6 | – | – |

**Pilot celkem: odhad 10–11 týdnů.** Režisér 2026-12-16 rozdělil 0.0.5 a 0.0.9 na dva
milníky (precedens 0.0.3a–d), každý z nich dál platí „max 1 týden, zmenšit, neprodlužovat“.
Verze se vydává po druhé části (0.0.5 po 0.0.5b, 0.0.9 po 0.0.9b).

**Na čem odhad stojí (revize):** dny v plánu jsou dny týmu. Podle gitu ale 0.0.2 až 0.0.3d
kolo 2A vznikly za dva dny (15.–16. 12.) a na hraní režiséra čekají čtyři milníky najednou.
Kalendář pilotu tedy neurčuje programátor, ale počet sezení režiséra: každý milník chce 3–4
(schválení specifikace, případně 2D plán, hraní, verdikt), celý pilot 30–40. Odhad v týdnech
se přepočítá podle odpovědi na otázku 16.

### Závislosti

```mermaid
graph LR
  B3c["0.0.3c + 0.0.3b<br/>hraní a verdikt (G1)"] --> M3[merge do main]
  D3["0.0.3d kolo 2<br/>verdikt (G2)"] --> M3
  M3 --> R3[release 0.0.3]
  R3 --> C4["0.0.4 Město (G3)"]
  C4 --> C5["0.0.5a/b Interiéry (G4)"]
  C5 --> C6[0.0.6 Loot, potřeby a smrt]
  C6 --> C7[0.0.7 Domov]
  C7 --> C8[0.0.8 Den / noc]
  C4 --> C9["0.0.9a/b Šíření (G5)"]
  C5 --> C9
  C8 --> C9
  C9 --> C10[0.0.10 Start a finále]
  B3c --> C10
  C10 --> P1["0.1.0 Playtest (G6)"]
  P1 -->|pokračovat| CO[0.2.0 Co-op]
  CO --> PR[Přeživší]
  CO --> VS[Vertical slice]
  VS --> DM[Demo / early access]
```

Proč takhle: 0.0.9 potřebuje zóny (0.0.4), patra kvůli vodě (0.0.5), barikády, které fronta
zkouší (0.0.7), a světlo v noci jako podnět (0.0.8). 0.0.10 znovu použije proměnu souseda
z 0.0.3c a příležitosti mizí s pádem zóny (0.0.9).

### Rozhodovací body (gate)

- **G1 – verdikt 0.0.3c + b:** „zábavné / upravit / zahodit“. Při „zahodit“ se město
  nezačíná, nejdřív `/vize` o jádru hry. Je to nejrizikovější otázka pilotu.
- **G2 – verdikt obrany:** obrana nezabila strach ze zombie (pilíř 2). Rozhodne i o
  samostatné specifikaci házení věcí (log 2026-12-16).
- **G3 – po 0.0.4:** zátěžový test celé Dobříše (FPS, paměť) a aspoň 3 hratelné seedy.
  Když výkon nestačí, LOD a slučování budov se přesunou dřív. **(revize)** Měří se i 30 zombie
  s plnou AI na navmeshi výřezu: o navigaci se rozhoduje tady, v 0.0.9a by bylo pozdě.
- **G4 – po 0.0.5:** 60 FPS na středním HW s interiéry a čitelný průhled do budov. **(revize)**
  Zombie dojde za hráčem dveřmi i do patra a stav budovy přežije zahození interiéru.
  „Střední HW“ určí otázka 17.
- **G5 – po 0.0.9:** hráč vidí frontu přicházet a dá se přečkat; 20–30 zombie drží FPS.
- **G6 – playtest 0.1.0:** hraje režisér sám, rozhodnutí pokračovat / upravit / zahodit. Bez
  „pokračovat“ se Fáze C nezačíná.

### Jak se dělá každý milník (společný tok)

1. Větev `exp/<téma>`. 2. `/zadani` → specifikace v `docs/design/` → schválení režisérem.
3. Kde je mapa, `/level` (2D plán) a schválení před 3D. 4. `/postav`: malé kroky, test
červený → zelený, commit + push po každém kroku. 5. QA (testy, hra přes MCP, `docs/bugs.md`).
6. Režisér hraje (F1 ladění, F2 poznámky, F3 overlay, F12 snímek). 7. `/verdikt`, kolo oprav.
8. `CHANGELOG.md`, merge do `main`, `/release`, `/devlog` návrh. V krocích níže se tyto
body opakují zkráceně.

### Časová osa oblouku (návrh revize, čeká na schválení, otázka 6)

Plán ladí tempo až v 0.1.0 (1,5 dne), ale úbytek potřeb (0.0.6), délku dne (0.0.8), rychlost
šíření (0.0.9) i okno příležitosti (0.0.10) musí každá specifikace nastavit dřív. Aby čísla
od začátku mířila na stejných 20 minut, výchozí rozvrh:

| Minuta | Co dělá hráč | Co dělá svět | Dodá |
|---|---|---|---|
| 0–1 | stojí na ulici 200–300 m od domova | běžný odpolední den | 0.0.10 |
| 1–3 | jde domů | startovní zóna: nervozita → chaos; rozhlas oznámí evakuaci, sirény, lidé utíkají, první proměna | 0.0.9a, 0.0.10 |
| 3–6 | doma: věci k obraně, okna | proud a voda ještě jdou | 0.0.5, 0.0.6 |
| 6–10 | výprava za příležitostí | první zóna padá, okno příležitosti se zavírá | 0.0.6, 0.0.10 |
| 10–12 | návrat, barikáda | soumrak, v sousední zóně vypadne proud | 0.0.7, 0.0.8, 0.0.9b |
| 12–16 | přečkává doma | noc, fronta projde ulicí (vrchol běhu) | 0.0.8, 0.0.9a |
| 16–19 | jde padlým městem k evakuaci | svítání, všechny zóny padlé | 0.0.10 |
| 19–20 | evakuace, nebo konec | – | 0.0.10 |

Čísla jsou výchozí bod pro `tune_*`, ne slib. Důsledky: fronta a noc jsou jeden vrchol, ne dva;
výprava je jedna; hlad se za 20 minut neprojeví (otázka 11).

---

## 2. Fáze A – dokončit 0.0.3

**Cíl:** uzavřít všechny čtyři části 0.0.3 jedním vydáním a mít v `main` čistý základ pro město.

1. Režisér hraje 0.0.3c + 0.0.3b na `exp/promena-a-utek`: aspoň 5 pokusů (F4), poznámky
   F2, sledovat kritéria „Jak poznáme, že je to zábavné“ v `promena_a_utek.md`
   a `zombie_prochazeni.md`. Ověřit i bugy „čeká na ověření“ (BUG-6, 8, 9, 11–14). (režisér, 0,5 dne)
2. `/verdikt` → `docs/playtests/`, rozhodnutí do logu, **G1**. (producent, 0,5 dne)
3. Kolo oprav podle verdiktu, nejvýš 1–2 dny; zbytek jde do bugů nebo nápadů. (programátor + QA)
4. Merge `exp/promena-a-utek` → `main`, testy zelené. (producent, 0,5 dne)
5. 0.0.3d kolo 2, část A (míření, dopad, třísky, F3): commity na větvi jsou, zbývá QA
   a krátké hraní. (QA, režisér)
6. **(revize, přesunuto před část B)** Merge `exp/promena-a-utek` → `exp/obrana` a vyřešit
   konflikty. Zkušební merge 2026-12-16 je hlásí v 7 souborech kódu (`zombie.gd`,
   `zombie_debug.gd`, `events.gd`, `neighbour_brain.gd`, `turn_scenario.gd`, `test_neighbour.gd`,
   `test_zombie.gd`) a ve 4 dokumentech (`bugs.md`, `log.md`, `napady.md`, `roadmap.md`).
   Část B sahá do reakcí zombie, takže by konflikt každým dnem rostl. Platí novější GDD
   z `exp/promena-a-utek` (start venku). Po merge testy zelené. (programátor, 0,5–1 den)
7. 0.0.3d kolo 2, část B (ukazatel výšky rány, zóny, kulhání, pád, reakce): ~2,5 dne.
   (programátor, QA)
8. Režisér hraje obranu, `/verdikt`, **G2**. (režisér, producent, 0,5 dne)
9. `exp/obrana` → `main`, už bez konfliktů v kódu. (producent)
10. Triage otevřených bugů (BUG-2, 5, 10, 21): opravit, nebo vědomě nechat. (QA, programátor)
11. `/release patch` → 0.0.3, v roadmapě ✅ u 0.0.3, a, b, c, d; tag; `/devlog`. (producent)

**Úspora sezení režiséra (návrh revize):** po kroku 6 je všechno na jedné větvi, takže G1
a G2 jdou odehrát v jednom sezení: nejdřív 5 pokusů bez sebrání předmětu (G1, čistý útěk),
potom s předměty (G2).

**Řez, když se nestíhá:** z kola 2 obrany vypadne nejdřív to, co `obrana.md` 11.8 vyjmenovává
(kymácení, reakce na kostech, třísky, strach, odkrytá hlava). Kolo oprav 0.0.3c se nezvětšuje.

---

## 3. Fáze B – pilot

### 0.0.4 Procedurální město

**Otázka / cíl:** dá se z reálných dat postavit výřez Dobříše, ve kterém se dá hrát, a je
město od začátku jen parametr? Bez toho pilíř 4 (známé místo) neexistuje.

**Závisí na:** release 0.0.3. Podklady: [ADR 0003](decisions/0003-proceduralni-mesto-z-osm.md),
[`osm-pipeline.md`](design/osm-pipeline.md) (§6 kroky), existující `tools/prepare_city.py`
(dnes jen budovy z RÚIAN) a `tools/city_classify.py` (14 testů).

**Kroky:**
1. `/zadani` město: formát souboru města, seed, zóny, co se vynechá. Schválení. (designér, režisér)
2. `prepare_city.py` rozšířit o ulice, plochy a body z OSM (Overpass, jen v `tools/`),
   spárování RÚIAN ↔ OSM, výstup jako soubor města v `game/data/cities/` s dlaždicemi
   100 × 100 m. Test na malém výřezu. (programátor)
3. Město jako parametr (kód obce / hranice) a příprava dat druhého malého města, jen data
   + test. Histogram typů budov z `classify`. (programátor)
4. Parser souboru města v Godotu (`static func`) + test. (programátor)
5. Seed `CZ-XXXXX`: formát, výběr výřezu ~400 × 400 m, test „stejný seed = stejný výřez“.
   Seed vidět ve hře a jde zadat (jednoduché pole, menu až ve vertical slice). (programátor)
6. 2D náhled výřezu pro 2–3 seedy přes `/level` s `base_map`, režisér připomínkuje. (producent, režisér)
7. Greybox exteriéry (jen kvádry, rozhodnutí režiséra 2026-12-16): obecná extruze polygonů (zjednodušení na pravé úhly), ulice a plochy
   z polygonů, barva ze seedu. Navmesh města. (programátor)
8. Zóny 2 × 2 (`zone_of(pos)`, test) a **F3 hranice zón**. Body zájmu pro procházení
   z OSM do skupiny `wander_poi`, domov procházení = zóna. 1–3 zombie pro hraní (rozmístění
   seedem nebo F5, plný spawn až 0.0.9). (programátor)
9. Zátěžový test: celé exteriéry Dobříše, změřit FPS a paměť, zapsat do logu (**G3**).
   Atribuce ODbL (`docs/licenses/odbl.md`, kredity). (QA, producent)
10. QA, hraní režiséra, `/verdikt`, CHANGELOG, `/release`. (QA, režisér, producent)

**Hotovo, když** (roadmapa): nástroj předzpracuje Dobříš, seed vybere výřez a hra postaví
exteriéry a ulice, zóny 2 × 2, seed vidět a zadat, stejný seed = stejná mapa, F3 hranice
zón, město je parametr (test na druhém městě), zátěžový test změřen. Testy: parser,
výběr výřezu podle seedu, `zone_of`, klasifikace (Python), příprava druhého města.

**Co si režisér zahraje:** zadá seed, projde výřez Dobříše (pozná náměstí a hlavní ulici),
zapne F3 a vidí zóny, zombie bloudí po ulicích mezi body zájmu.

**Rizika:** rozsah (data, parser, extruze, navmesh, zóny v jednom týdnu); nepravidelné půdorysy
rozbijí extruzi nebo navmesh; některé seedy jsou nezábavné (úzké průchody).

**Co vynechat, když se nestíhá:** patch vrstvu a kontrolu průchodnosti (osm-pipeline §5)
nahradit seznamem zakázaných seedů; tvary střech (všechno ploché); RÚIAN párování (jen OSM
tagy + odhad); body zájmu z OSM (náhradní mřížka bodů na ulicích).

**Laditelné:** minimum, velikost výřezu je konstanta (ADR 0003). Případně jen počet zombií
pro hraní.

**Doplněno revizí (2026-12-16):**
- **Kryt venku:** z OSM brát i `barrier=*` (ploty, zdi, živé ploty) a parkující auta podle
  pravidel osm-pipeline §5, všechno jako greybox kvádry. Bez nich je město kvádry na rovině
  a útěk ani schovávání venku nejde posoudit.
- **30 zombie na navmeshi výřezu** se měří už tady (G3), ne až v 0.0.9a.
- **`seed_report(seed)`** (`static func` + test): je seed hratelný? Obytná budova pro domov
  200–300 m od startu po ulicích, místo pro evakuaci, počet budov, průchodnost. Z něj vznikne
  seznam zakázaných seedů i čerstvé seedy pro 0.1.0, které režisér neuvidí.
- **Okraj výřezu:** okolní město jako statické kvádry bez interiérů (zátěžový test je stejně
  staví), podoba hranice podle otázky 15.
- **Zvuk:** když projde otázka 8, první část (kroky hráče a zombie ze `synth.gd`) patří sem.

### 0.0.5a + 0.0.5b Interiéry

**Otázka / cíl:** dá se vejít do každé budovy a v interiéru se hráč neztratí? Interiéry jsou
místo, kde se schovává, hledá loot a kde bude domov (pilíř 3).

**Závisí na:** 0.0.4. Podklady: [ADR 0004](decisions/0004-generovani-interioru.md) včetně
aktualizace o vypáčení, [`budovy-a-interiery.md`](design/budovy-a-interiery.md) (kroky C1–C6).
Nábytek je greybox kvádry, generátor `nabytek.py` až po 0.1.0 (log 2026-12-16).

**Kroky:**
1. `/zadani` interiéry: co z návrhu budov jde do pilotu (viz rozpor níže). Schválení. (designér, režisér)
2. C1: interiérový builder z obdélníku: podlahy, zdi, dveře, kolize; obecná šablona podle
   plochy (malá stavba = 1 místnost, větší = chodba + místnosti), `static func` + testy. (programátor, 1,5 dne)
3. C1: životní cyklus: interiér vzniká do ~25 m od dveří, zaniká za ~40 m (hystereze, test). (programátor)
4. C2: průhled: `floor_index`, `visible_parts`, `is_inside` (testy), dither stěn mezi kamerou
   a hráčem, skrytí střechy a pater nad hráčem jen u budovy, kde hráč je. (programátor, 1,5 dne)
5. Schody mezi patry (rampa), patra podle počtu podlaží z dat. (programátor)
6. C6: dveře: `door_state(seed, building_id, door_id, type)` (test determinismu), panelák
   2–3 byty na sekci otevřené, vypáčení s hlukem přes `Events.noise_emitted`. (programátor, 1 den)
7. C5 v greyboxu: `place_furniture(room_type, room_rect, doors, seed)` (test: nikdy do dveří),
   hustota pokojů jako cíl, nábytek je levný statický objekt. (programátor, 1 den)
8. Měření FPS na středním HW ve výřezu s interiéry (**G4**). (QA)
9. QA, hraní režiséra, `/verdikt`, CHANGELOG, `/release`. (QA, režisér, producent)

**Hotovo, když** (roadmapa): do každé budovy jde vstoupit, obecná šablona (patra, pokoje,
dveře, schody) z polygonu, interiér jen v okolí hráče, výřez zdí a skrytí pater, pokoje
zaplněné greybox nábytkem, 60 FPS. Testy: rozdělení půdorysu, `floor_index`, `visible_parts`,
`is_inside`, `door_state`, `place_furniture`, hystereze cyklu.

**Co si režisér zahraje:** vejde do paneláku, vyjde po schodech, patra nad ním zmizí;
u zamčeného bytu se rozhodne, jestli páčit (4 s, hluk 15 m) a jestli přijde zombie.

**Rizika:** výkon (~1 350 volání vykreslení u ~150 budov po částech, odhad v návrhu budov);
nepravoúhlé půdorysy; čitelnost průhledu při otáčení kamery.

**Rozděleno (režisér 2026-12-16):** **0.0.5a Budovy a průhled** = kroky 1–6 (builder, cyklus,
průhled, schody, dveře a vypáčení), končí hraním a `/verdikt`. **0.0.5b Vybavení** = kroky 7–9
(greybox nábytek a hustota, měření **G4**, release 0.0.5). Typové dispozice paneláku
a rodinných domů (C3, C4 z návrhu budov) zůstávají podle roadmapy ve vertical slice.

**Co vynechat, když se nestíhá:** typové dispozice (C3, C4); drobnosti v pokojích (jen velký
nábytek); hladký přechod průhledu (okamžité skrytí místo ditheru u pater).

**Laditelné:** `tune_pry_time` (4 s), `tune_pry_noise_radius` (15 m),
`tune_pry_break_noise_radius` (22 m), poloměr vzniku a zániku interiéru (25 / 40 m).

**Doplněno revizí (2026-12-16), vše patří do 0.0.5a:**
- **Okna:** otvory ve vnějších zdech se stavem celé / rozbité / zatlučené, v přízemí průchozí
  pro hráče i zombie (jinak by zatloukání v 0.0.7 nemělo smysl), zrak oknem prochází. Kroky
  je neměly a stojí na nich 0.0.7 (zatloukání), 0.0.8 (světlo v okně) i útěk oknem.
- **Zombie v budově:** navigační síť interiéru vzniká s interiérem (zkusit ji složit přímo
  z obdélníků místností místo pečení z geometrie, ověřit první den), napojení ve dveřích
  a na schodech. `zombie_prochazeni.md` chození do budov do 0.0.5 slibuje, kroky ho neměly.
  Bez toho je každá budova tři milníky dokonale bezpečná.
- **Dveře a zombie do 0.0.7:** hráč dveře zavírá (`interact`), zavřené blokují pohyb i zrak
  a tlumí hluk jako zeď; zombie, která za nimi hráče ztratí, prohledává okolí. Bouchání
  a výdrž až 0.0.7, vypáčené dveře tam dostanou nižší výdrž (páčení má důsledek i pro úkryt).
- **Stav budovy přežije zahození interiéru:** změny proti seedu (dveře, od 0.0.6 loot
  a položené věci, od 0.0.7 nábytek a barikády) drží rozdílový stav budovy, test „zahodit →
  vytvořit → stejný stav“. Stejný rozdíl později synchronizuje co-op a ukládá hru. Domov
  hráče se nezahazuje nikdy. Zombie v zahazovaném interiéru se uspí a vrátí s ním (test).
- **Specifikace musí říct, co hráč uvnitř vidí** (otázka 9).
- **Rozsah:** 0.0.5a tím naroste asi o 3 dny. Když se nevejde do týdne, jako první se odkládá
  hladký přechod průhledu a schody se zjednoduší na jednu rampu na budovu.

### 0.0.6 Loot, potřeby a smrt

**Otázka / cíl:** má hráč důvod jít dovnitř a rozhodovat se, co si vezme? Loot je půlka
otázky pilotu („vracet se domů s lootem“).

**Závisí na:** 0.0.5 (nábytek s loot sloty), 0.0.3d (`ItemData` má pole `tags`, `nutrition`,
`hydration`, `slots` už teď). Podklad: `budovy-a-interiery.md` §2.6 (krok D, odhad 4,5 dne).

**Kroky:**
1. `/zadani` loot, potřeby a smrt hráče (rozhodnutí režiséra 2026-12-16). Schválení. (designér, režisér)
2. Loot sloty na nábytku, `loot_table[typ_budovy][typ_místnosti]` s obecnou výchozí, obsah
   z (seed, `osm_id`, index slotu) – test determinismu. Bohatší zóna = víc plných slotů. (programátor, 1,5 dne)
3. Inventář 8 slotů, váha se nesčítá (`static func` + testy). (programátor, 1 den)
4. Kam věc patří: `carry_class(size, mass)` → batoh / ruce / jen tlačit (test). Velká věc
   do rukou, jen jedna, zpomalí. Tlačení je až 0.0.7. (programátor, 0,5 dne)
5. Hlad a žízeň jako pomalé pozadí, jídlo a pití z `ItemData` (testy úbytku a spotřeby). (programátor, 1 den)
6. Byt na startu: pár věcí k obraně (nůž, pánev), lepší věci venku (GDD „Začátek hry“).
   Páčidlo jako nástroj na rychlejší a tišší vypáčení (návrh budov). (programátor)
7. Greybox HUD inventáře a potřeb, F3 obsah slotů. (programátor)
8. Zdraví a smrt hráče: chycení přestane být zástupný stav, smrt = konec běhu (GDD), greybox
   obrazovka konce a nový běh (test podmínky smrti). (programátor, 1 den)
9. QA, hraní, `/verdikt`, CHANGELOG, `/release`. (QA, režisér, producent)

**Hotovo, když** (roadmapa): kontejnery s lootem, inventář, hlad + žízeň, jídlo / pití, malá
věc do batohu, velká do rukou (zpomalí), těžká jen tlačit, zdraví a smrt hráče. Testy: loot deterministický podle
seedu, tabulky s výchozí řádkou, sloty, `carry_class`, úbytek potřeb.

**Co si režisér zahraje:** projde byt a garáž, rozhoduje, co vzít do 8 slotů, nese židli
v rukou a cítí zpomalení.

**Rizika:** loot zabije napětí (moc věcí); hlad začne být hlavní důvod jít ven (GDD říká opak);
UI inventáře sežere týden.

**Co vynechat, když se nestíhá:** smrt nevynechávat (oblouk 0.1.0 ji potřebuje); velké věci
v rukou (nechat jen batoh); vyváženost tabulek
(jedna obecná tabulka); páčidlo jako nástroj.

**Laditelné:** úbytek hladu a žízně, zpomalení s věcí v rukou, naplněnost slotů podle zóny.

**Doplněno revizí (2026-12-16):**
- **Rozsah:** kroky 2–8 dávají přes 7 dní programátora. Když zůstane hlad i plná smrt, dělit
  jako 0.0.5: a = loot, inventář, nošení; b = potřeby, zranění a smrt.
- **Specifikace musí říct:** seznam věcí pilotu a k čemu každá je (otázka 12); co hráče zabije
  (otázka 10, pravidlo světa „kousnutý je do 15 s zombie“ platí i pro hráče a `infikovany.md`
  počítal pro rvačku a nákazu s vlastním milníkem, ne s jedním dnem); jestli je v pilotu
  hlad (otázka 11).
- **Odlákání hlukem:** když G2 schválí házení, patří sem (věci už existují), jen jako hluk
  v místě dopadu. Bez něj má hráč proti frontě z nástrojů GDD jen ticho.
- **Položené věci** se ukládají do rozdílového stavu budovy z 0.0.5a (sklad doma).

### 0.0.7 Domov

**Otázka / cíl:** je zábavné zabrat existující byt a opevnit ho ze světa, ne z menu? Pilíř 3.

**Závisí na:** 0.0.5 (dveře, okna, nábytek), 0.0.6 (těžká věc = jen tlačit, materiál).

**Kroky:**
1. `/zadani` domov: zatlučení oken a dveří, odtlačení nábytku, výdrž, bouchání. Schválení. (designér, režisér)
2. Tlačení těžkého nábytku (skříň před dveře), rychlost podle hmotnosti (test). (programátor, 1 den)
3. Hodnota barikády z hmotnosti a materiálu, žádná povolená místa (`static func` + testy). (programátor, 1 den)
4. Zombie bouchají do dveří a barikád, výdrž klesá, bouchání je hluk. Zombie už dveře
   neignoruje (výjimka z `infikovany.md` končí). (programátor, 1 den)
5. Pravidlo: barikády ničí jen zombie přilákané hlukem nebo světlem (test rozhodnutí). (programátor)
6. Po merge `exp/obrana` roadmapa doplní: zvládnutí vlny v úzkém místě (dveře, okno, schody),
   hluk boje přivolá další, barikáda slábne. Ověřit testy pilíře 2. (programátor, QA)
7. `/level`: plán bytu a okolí pro testovací scénu obrany domova. (producent, režisér)
8. QA, hraní, `/verdikt`, CHANGELOG, `/release`. (QA, režisér, producent)

**Hotovo, když** (roadmapa): barikádování oken a dveří, výdrž, bouchání, odtlačení nábytku,
hodnota z hmotnosti a materiálu, víc řešení jedné situace, ničí jen přilákané zombie.
Testy: hodnota barikády, poškození, tlačení, pravidlo přilákání.

**Co si režisér zahraje:** zatlačí skříň před dveře, udělá hluk a sleduje, jestli barikáda
vydrží; zkusí jiné řešení (zatlouct okno, utéct jinudy).

**Rizika:** fyzika tlačení v Godotu (zasekávání, prostřelení zdí); zombie u barikády bez
cesty (navigace kolem dveří); kosení v úzkém místě oslabí pilíř 2.

**Co vynechat, když se nestíhá:** zatloukání oken (jen dveře a nábytek); vlnu v úzkém místě;
víc materiálů (dřevo a kov stačí).

**Laditelné:** výdrž barikády, poškození za úder zombie, rychlost tlačení, poloměr hluku bouchání.

**Doplněno revizí (2026-12-16):**
- **Krok 6 má obrácenou závislost:** vlna v úzkém místě potřebuje vyhýbání a zácpy víc
  zombie, které plán staví až v 0.0.9a (krok 4). Řeší to pořadí z otázky 7, jinak krok 6
  přejde do 0.0.9a.
- **Materiál na zatloukání** (prkna, hřebíky, kladivo) je loot z 0.0.6, prkno je velká věc
  do rukou (víc cest), zatloukání dělá hluk. Výroba v pilotu není, i když ji GDD má ve smyčce.
- **Domov se nezahazuje** (0.0.5a), takže barikády fungují, i když je hráč pryč.

### 0.0.8 Den / noc

**Otázka / cíl:** dá rytmus „den venku, noc obrany doma“ hře tempo? Pilíř 1 (svět se mění v čase).

**Závisí na:** 0.0.7 (je co bránit). `infikovany.md` pravidlo 23 a `zombie_prochazeni.md` mají
parametry pro noc připravené.

**Kroky:**
1. `/zadani` den / noc: délka dne (GDD odhad 20–30 min, v pilotu zrychlený čas, ať se jedna
   krátká noc vejde do 15–20 minut oblouku), co je v noci jinak. Schválení. (designér, režisér)
2. Herní čas a fáze dne jako `static func` (test), signál v `Events`. (programátor, 0,5 dne)
3. Osvětlení podle času (greybox, bez nové grafiky). (programátor, 0,5 dne)
4. Noc: menší dosah zraku (parametr z pravidla 23), aktivnější zombie (tempo a pauzy procházení). (programátor, 1 den)
5. Světlo jako podnět: rozsvícené okno v noci přiláká (navazuje na pravidlo barikád z 0.0.7). (programátor, 1 den)
6. QA, hraní, `/verdikt`, CHANGELOG, `/release`. (QA, režisér, producent)

**Hotovo, když** (roadmapa): cyklus dne a noci, v noci horší výhled a aktivnější zombie,
rytmus den venku / noc doma. Testy: čas → fáze, násobiče zraku a aktivity v noci.

**Co si režisér zahraje:** jeden zrychlený den: ven za světla, domů za soumraku, noc za barikádou.

**Rizika:** tma je nečitelná (hráč nevidí nic); noc je nuda, když se nic neděje.

**Co vynechat, když se nestíhá:** světlo jako podnět (přesunout do 0.0.9 spolu s proudem).
Milník je menší, ušetřený čas jde do 0.0.9.

**Laditelné:** délka dne, délka soumraku, násobič zraku v noci, násobič aktivity zombie v noci.

**Doplněno revizí (2026-12-16):**
- **Zdroje světla v pilotu:** stropní světlo, dokud jde proud; baterka nebo svíčky jako loot.
  Světlo hráče přitahuje stejně jako rozsvícené okno.
- **Noc se nepřeskakuje** (spánek v pilotu není), proto musí mít obsah: podle časové osy
  projde fronta ulicí právě v noci.

### 0.0.9a + 0.0.9b Šíření

**Otázka / cíl:** vidí hráč, jak se nákaza blíží, a dělá kvůli tomu rozhodnutí? Pilíř 1
„šíření je hodiny hry“ a důvod jít ven (GDD „Proč jít ven“). **Nejrizikovější milník pilotu.**

**Závisí na:** 0.0.4 (zóny), 0.0.5 (patra kvůli vodě), 0.0.7 (barikády), 0.0.8 (světlo, noc).

**Kroky:**
1. `/zadani` šíření. Schválení. (designér, režisér)
2. Stav zóny `klid → nervozita → chaos → padlá`, růst z místa podle seedu, šíření do
   sousedních zón podle hustoty a času (`static func` + testy). (programátor, 1 den)
3. **F3 míra nákazy každé zóny.** (programátor, 0,5 dne)
4. Spawn zombií podle stavu zóny; víc zombií najednou: vyhýbání, zácpy, vyrušení jinou
   zombií (`zombie_prochazeni.md` „Až do 0.0.9“). Měřit výkon pro 20–30 zombie hned první den. (programátor, 1,5 dne)
5. Fronta nákazy: zombie z padlé zóny táhnou do sousední, hluk je strhává a horda roste;
   hráč ji vidí přicházet (testy cesty a růstu). (programátor, 1,5 dne)
6. Proud po zónách (lednice, světlo, zprávy), voda nejdřív v horních patrech, agregát vrátí
   proud za cenu hluku. Každé se signálem (kape kohoutek, blikají světla, rádio) v greyboxu. (programátor, 1,5 dne)
7. QA (výkon **G5**), hraní, `/verdikt`, CHANGELOG, `/release`. (QA, režisér, producent)

**Hotovo, když** (roadmapa): stav zón roste v čase z místa podle seedu, spawn podle stavu,
F3 míra nákazy, fronta nákazy viditelná, proud a voda jako příznaky zón, agregát za hluk.
Testy: přechody stavů zóny, šíření (stejný seed = stejný průběh), počty spawnu, cesta fronty,
voda podle patra a proudu.

**Co si režisér zahraje:** sleduje v F3, jak padá zóna, vidí hordu táhnout ulicí, rozhodne
se přečkat v tichu nebo přesunout; doma kape kohoutek v 8. patře.

**Rizika:** výkon a navigace 20–30 zombie s plnou AI; fronta, kterou nejde přečkat (nebo nic
nehrozí); rozsah je na jeden týden moc.

**Rozděleno (režisér 2026-12-16):** **0.0.9a Zóny a fronta** = kroky 1–5 a 7 (jádro pilíře 1,
bez něj nejde 0.0.10, hraní, `/verdikt`, **G5**). **0.0.9b Proud a voda** = krok 6 + QA,
hraní a release 0.0.9.

**Co vynechat, když se nestíhá:** vodu (nechat proud); agregát; vyrušení zombie jinou zombií;
růst hordy hlukem (fronta s pevnou velikostí).

**Laditelné:** rychlost šíření (hlavní knoflík obtížnosti), prahy stavů zóny, počet zombií
podle stavu, velikost a rychlost fronty, poloměr hluku agregátu.

**Doplněno revizí (2026-12-16):**
- **Stav zóny musí být poznat ve hře, ne jen v F3** (pilíř 1). Každý stav má aspoň jeden
  greybox signál znatelný ze sousední zóny: nervozita = rozhlas a lidé spěchají pryč, chaos =
  sirény, křik, lidé běží, padlá = ticho, tma a zombie.
- **Eskalace z 0.0.10 je stav startovní zóny** (klid → nervozita → chaos během pár minut),
  ne zvláštní skript. Ubere práci v 0.0.10 a odstraní riziko „skript, ne simulace“.
- **Pravidla spawnu:** nikdy v záběru kamery, nikdy uvnitř domova; zombie vycházejí z budov
  a od okraje; civilista, kterého zombie dostihne, se promění (logika souseda).
- **Specifikace musí říct,** co je padlá zóna pro hráče uvnitř (kolik zombie, jde v ní potichu
  přežít) a kolik front hráč v pilotu zažije (časová osa počítá s jednou).

### 0.0.10 Start a finále

**Otázka / cíl:** má hra začátek a konec, tedy oblouk od běžného dne po evakuaci? Bez toho
playtest 0.1.0 neověří celý zážitek.

**Závisí na:** 0.0.9 (fronta, pád zón), 0.0.3c (proměna souseda), 0.0.5–0.0.7 (domov).
Podklad: GDD „Začátek hry“ a „Proč jít ven“.

**Kroky:**
1. `/zadani` start a finále. Schválení. (designér, režisér)
2. `/level`: plán pilotního seedu: start 200–300 m od domova, domov, příležitost, místo
   evakuace, místa první proměny. Schválení před 3D. (producent, režisér)
3. Start venku za běžného dne, cíl „domů“ bez šipek (hráč ví, kde bydlí), pozice startu
   ze seedu (test vzdálenosti). (programátor, 1 den)
4. Časová osa eskalace během pár minut jako `static func` (test): sirény, greybox civilisté
   (kapsle), kteří pak utíkají, první proměna s logikou souseda z 0.0.3c. (programátor, 1,5 dne)
5. Jedna příležitost s časovým oknem (např. evakuační autobus ve 14:00 nebo agregát v garáži);
   zmizí, když zóna padne (test okna). (programátor, 1 den)
6. Konec: evakuace po průchodu poslední fronty; smrt = konec (test podmínky konce). (programátor, 1 den)
7. QA, hraní, `/verdikt`, CHANGELOG, `/release`. (QA, režisér, producent)

**Hotovo, když** (roadmapa): hra začne venku pár ulic od domova, eskalace (sirény, civilisté),
jedna příležitost s oknem, konec evakuací po poslední frontě. Testy: časová osa eskalace,
otevření a zavření okna příležitosti, podmínka evakuace, umístění startu.

**Co si režisér zahraje:** celý běh od chodníku přes první proměnu domů, jednu výpravu za
příležitostí a evakuaci.

**Rizika:** hráč nenajde domov (bez šipek); eskalace je skript, ne simulace (pilíř 1 chce
šíření); zvuk sirén bez zvukových assetů (zvuky až vertical slice, odhad: syntetický zvuk
z kódu jako v obraně, nebo jen hluk + text).

**Co vynechat, když se nestíhá:** civilisty (eskalace jen sirény a proměna); druhou podobu
příležitosti; animované utíkání civilistů (stačí přesun kapslí).

**Laditelné:** časy eskalace, délka okna příležitosti, počet civilistů, čas evakuace.

**Doplněno revizí (2026-12-16):**
- **Specifikace musí říct:** jak hráč na čerstvém seedu pozná, kde bydlí (otázka 13); kdo,
  kde a kdy evakuuje, jak se to hráč dozví a co se stane, když to nestihne (otázka 14).
- **Příležitost pilotu není evakuační autobus:** splýval by s finále. Lepší je věc, která
  pomůže přečkat noc (agregát v garáži, železářství s prkny a páčidlem).
- **Eskalaci dodá 0.0.9a** (stav startovní zóny), tady zbývá start, příležitost a konec.

### 0.1.0 Pilot playtest

**Otázka / cíl:** odpověď na otázku pilotu: „Je zábavné utíkat před rychlou zombií, schovávat
se a vracet se domů s lootem?“

**Závisí na:** 0.0.4–0.0.10.

**Kroky:**
1. Integrace a tempo: 15–20 minut oblouku ulice → domů → výprava → krátká noc doma → průchod
   fronty → evakuace,
   ladění `tune_*` a preset v `game/presets/`. (producent, programátor, režisér, 1,5 dne)
2. Výběr 1–3 pilotních seedů, seznam zakázaných seedů. (producent, režisér)
3. Kouřový test: headless běh seedu bez `SCRIPT ERROR` (test). (QA, 0,5 dne)
4. Příprava 2–3 čerstvých seedů, které režisér během vývoje neviděl (vybere producent). (producent, QA)
5. Režisér zahraje celý oblouk na známém seedu, poslední kolo oprav. (režisér, programátor)
6. Playtest: režisér hraje čerstvé seedy v debug buildu, poznámky přes F2 do `docs/playtests/`. Producent měří i čísla (čas cesty domů, počet smrtí, kolikrát hráč prošel frontou), ať verdikt nestojí jen na pocitu autora. (režisér, producent)
7. `/verdikt`, souhrn, **G6**: pokračovat / upravit / zahodit, zápis do logu. (producent, režisér)
8. `/release minor` → 0.1.0, `/devlog`. (producent)

**Hotovo, když** (roadmapa): 15–20 minut hratelného oblouku, režisér ho dohrál na čerstvých seedech, poznámky
sepsané, rozhodnutí padlo. Testy: celá sada zelená, kouřový test seedu.

**Co si režisér zahraje:** celý oblouk, nejdřív na známém seedu, pak na čerstvých. Kamarádi
přijdou na řadu až s co-opem 0.2.0.

**Rizika:** oblouk je dohromady delší nebo kratší než 15–20 min; autor hry zná pravidla
a čte zábavu jinak než nový hráč (tlumí to čerstvé seedy a měřená čísla); greybox podcení zábavu (vědomé riziko pravidla „nejdřív zábava“).

**Co vynechat, když se nestíhá:** méně seedů (jeden stačí); méně čerstvých seedů (jeden).

**Laditelné:** rychlost šíření a časy eskalace jako hlavní knoflíky délky oblouku.

**Doplněno revizí (2026-12-16):**
- **Kritéria G6 předem** (návrh, otázka 18), ať po deseti týdnech nerozhoduje úleva, že je hotovo:
  1. Po smrti nebo evakuaci režisér sám od sebe spustí další seed.
  2. Dva běhy na různých seedech dopadly jinak kvůli jeho rozhodnutím, ne náhodě.
  3. Aspoň tři chvíle, kdy vybíral mezi dvěma riziky (páčit / jít dál, zůstat / přesunout se).
  4. Po smrti řekne „moje chyba“, ne „to bylo nespravedlivé“.
  5. Průchod fronty je vrchol běhu, ne čekání.
- **„Upravit“ má strop:** nejvýš 2 týdny úprav a druhý playtest, potom už jen pokračovat / zahodit.

---

## 4. Fáze C – po pilotu (jen když G6 řekne „pokračovat“)

Hrubý rozpad. Detail se naplánuje po 0.1.0 (roadmapa).

### 0.2.0 Co-op ([ADR 0006](decisions/0006-co-op.md))
- „Zdroj ovládání“ postavy (lokální hráč / síť / NPC), společný základ i pro přeživší.
- Autoritativní host (listen server): zombie, zóny, loot; klienti posílají vstup.
- ENet pro vývoj a LAN; replikace hráčů, zombií, dveří, barikád a lootu.
- Ověření determinismu: mapa, `door_state` a loot ze sdíleného seedu u všech klientů.
- Steam networking (GodotSteam, plugin jen se schválením, ADR + CHANGELOG).
- Hlas s push-to-talk, hlasitost → poloměr hluku (šepot 3, řeč 10, křik 25 m).
- Smrt: mrtvý hráč převezme NPC z party, jinak sleduje; konec, když padne celá parta.
- Menu jen jako lobby. Testy na 2–4 hráčích.

### Přeživší (GDD „Přeživší“)
- Přeživší jako konkrétní lidé (věk, kondice, zkušenost), hodnota i cena.
- Parta hráči + NPC ≤ 4, obtížnost podle velikosti party.
- Přepínání postav v reálném čase.
- Povely: následuj (kopíruje chůzi a plížení), čekej / schovej se, prohledej, hlídej.
  Boj samy nezačínají, při odhalení utečou nebo se schovají.
- Role doma jen nad systémy hráče: hlídka, opravy barikád, jídlo a voda.
- Riziko přeživšího: hluk (panika, kašel), spotřeba, vlastní hlava.
- Smrt v sólu: hraje se dál za dalšího člena.
- Otevřené (`napady.md`): kde přeživší potkáš a jak je přesvědčíš.

### Vertical slice
- Jedna čtvrť ve finální grafice (konec výjimky „nejdřív zábava“): generátory budov
  (`rodinny_dum.py` existuje, dál garáž, kůlna, kiosk, obchod) a kulisy z návrhu budov (A3, A4).
- Parametrické generátory nábytku a drobností.
- Typové šablony interiérů: panelák, rodinný dům, obchod / trafika (ruční), hospoda.
- Zvuky, menu, gamepad a přemapování kláves (dnes NEROZHODNUTO).
- Uložení mezi dny; běh = město + výzva + seed, výzvy jako šablony nad daty.
- Kurátorovaná města s postupným odemykáním, velké mapy z dlaždic.
- Steam stránka, sbírání wishlistů, právní ověření ODbL před vydáním.
- Finální postavy a zombie: NEROZHODNUTO.

### Demo a early access
- Steam Next Fest demo, pak early access. Plán až podle výsledků vertical slice.

### Budoucnost (`napady.md`)
- Jakékoli město a vlastní adresa, sdílení map, kampaň s přenosem.
- Palné zbraně (hlasité, vzácné), skutečné hordy se simulací davu.
- Kažení jídla, nákaza v domě.

---

## 5. Průběžně (každý milník)

- **Testy:** `python tools/run_tests.py` zelené před každým commitem; nová čistá logika = test.
- **Commit + push** po každém kroku, riskantní věci ve větvi `exp/<téma>`.
- **Rozhodnutí** do `docs/decisions/log.md`, velká architektonická do ADR.
- **Bugy** do `docs/bugs.md`, před `/release` žádný otevřený „blokuje“.
- **Playtest poznámky:** F2 → `tools/export_playtest_notes.py` → `docs/playtests/`.
- **Review board:** `python tools/review_board.py` se screenshoty (F12), před prací na
  assetu `--summary`.
- **CHANGELOG** pod `[Unreleased]`, `/release` = bump verze, ✅ v roadmapě, tag.
- **Devlog:** `/devlog` návrh po každém vydání, publikuje jen režisér.
- **Tento plán** aktualizovat po `/verdikt` a `/release` (stav, odhady, řezy).
- **`/status`** pro rychlý přehled.

---

## 6. Otevřené otázky pro režiséra

1. ~~Playtest 0.1.0~~ **Rozhodnuto 2026-12-16:** pilot hraje režisér sám, kamarádi až v co-opu 0.2.0.
2. ~~**Smrt hráče:**~~ **Rozhodnuto 2026-12-16:** do 0.0.6. Původní otázka: chycení je od 0.0.3 jen zástupný stav a roadmapa smrt hráče do žádného
   milníku nezařazuje. Oblouk 0.1.0 ale končí „evakuací, nebo smrtí“. **Návrh:** zdraví
   a smrt hráče zařadit do specifikace 0.0.6 (GDD má zdraví mezi potřebami pilotu).
3. ~~**Rozdělit, nebo řezat?**~~ **Rozhodnuto 2026-12-16:** rozdělit 0.0.5 i 0.0.9. Původní otázka: Návrh 0.0.5a/b a 0.0.9a/b prodlouží pilot o ~2 týdny. Výchozí
   je řez rozsahu. Které z toho chceš?
4. ~~**Exteriéry v 0.0.4:**~~ **Rozhodnuto 2026-12-16:** jen kvádry. Původní otázka: všechno jako greybox extruze, nebo smí do města i existující modely
   paneláku a rodinného domu (vznikly před pravidlem „nejdřív zábava“)? Druhé vyžaduje tvoji
   výjimku v logu.
5. ~~**Noc v oblouku 0.1.0:**~~ **Rozhodnuto 2026-12-16:** ano, jedna krátká noc. Původní otázka: pilot je „první den“ a oblouk má 15–20 minut. Má obsahovat večer
   a noc obrany, nebo končí evakuací ještě za dne? Ovlivní, jak velké je 0.0.8.

### Nové otázky z revize 2026-12-16

U každé je doporučení producenta. Stačí odpovědět číslem a „ano“ nebo jinou variantou.
Otázky 6–15 je potřeba rozhodnout před specifikací milníku, který je uvedený v závorce.

6. **Časová osa oblouku** (před 0.0.6). Platí rozvrh 20 minut ze sekce 1 jako výchozí bod
   pro ladění: jedna výprava, jedna noc, fronta projde v noci jako jediný vrchol?
   **Doporučení:** ano.
7. **Pořadí milníků** (před 0.0.5). Plán testuje nejrizikovější věc pilotu (šíření a frontu)
   až v devátém týdnu z jedenácti a domov, noc i loot se do té doby hrají proti 1–3 ručně
   postaveným zombie, tedy bez tlaku. **Doporučení:** 0.0.4 → 0.0.5a → 0.0.9a → 0.0.5b →
   0.0.6 → 0.0.7 → 0.0.8 → 0.0.9b → 0.0.10. Délka stejná, mění se pořadí v roadmapě.
   Cena: fronta se poprvé hraje bez barikád a bez noci, obojí se doladí v 0.0.7 a 0.0.8.
8. **Zvuk** (před 0.0.4). Pilot je podle roadmapy němý (zvuky až ve vertical slice), ale
   pilíř 2 je strach z hluku a tón zakazuje ukazatele. Bez zvuku hráč neví, kdy sám dělá
   hluk, ani že za rohem něco je. **Doporučení:** zástupná zvuková vrstva ze syntézy
   (`synth.gd` z 0.0.3d): kroky podle režimu pohybu, zombie při změně stavu, páčení,
   bouchání do dveří, siréna. Asi 2 dny, žádné finální zvuky. Výjimku z roadmapy zapíšeš ty.
9. **Co hráč vidí uvnitř** (před 0.0.5a). Kamera shora dnes ukáže i zombie za zdí a za
   zavřenými dveřmi, GDD přitom říká „hráč ví jen to, co vidí a slyší“. **Doporučení:**
   místnost je vidět, jen když v ní hráč je nebo do ní vidí otevřenými dveřmi či oknem;
   venku zůstává pohled volný. Varianty: a) podle místností (doporučeno), b) kužel zraku
   i venku (dražší, mění pocit z celé hry), c) vidět vše (nejlevnější, schovávání ztratí napětí).
10. **Co hráče zabije** (před 0.0.6). Pravidlo světa: kousnutý se do 15 s promění, platí i pro
    hráče. Varianty: a) první chycení = kousnutí = konec běhu; b) první chycení = vytrhne se
    za cenu staminy a je zraněný (pomalejší, hlasitější), druhé chycení = kousnutí a konec;
    c) body zdraví a léčení. **Doporučení:** b. Dva stavy bez ukazatele zdraví, chyba se dá
    jednou přežít a pravidlo světa zůstane celé. Varianta c mu odporuje.
11. **Hlad v pilotu** (před 0.0.6). Ve dvaceti minutách nemůže být hlad zároveň pomalý
    a zároveň něco znamenat. **Doporučení:** v pilotu jen žízeň navázaná na výpadek vody
    (má signál i rozhodnutí), hlad až u delších běhů po 0.1.0.
12. **Co se v pilotu nosí domů** (před 0.0.6). **Doporučení:** 6–8 druhů věcí, každá odpovídá
    na jednu hrozbu oblouku: prkna a kladivo (barikáda), páčidlo (zamčené dveře), nádoba
    na vodu, baterka nebo svíčky, improvizovaná zbraň, věc na odlákání hlukem (hod; potvrdí
    se u G2), palivo do agregátu. Bez výroby. Chceš některou vyškrtnout nebo přidat?
13. **Jak hráč pozná, kde bydlí** (před 0.0.10). Na čerstvém seedu město nezná a šipky
    k cíli tón zakazuje. **Doporučení:** papírová mapa výřezu na klávesu, domov zakroužkovaný,
    bez značky polohy hráče; orientuje se podle ulic a výrazných budov.
14. **Evakuace** (před 0.0.10). Ví hráč od začátku kdy a kde (rozhlas při eskalaci)?
    **Doporučení:** ano, čas i místo zná a jsou na mapě; bez toho není co plánovat.
    Kdo to nestihne, hraje dál v padlém městě do smrti (konec „nestihl jsi“ bez černé obrazovky).
    Tím se uzavře i otevřený bod z `napady.md`.
15. **Okraj mapy** (před 0.0.4). Co je na hranici výřezu 400 × 400 m? **Doporučení:**
    karanténní uzávěra (zátarasy, za nimi město jen jako kulisa). Vysvětlí hranici i to, proč
    nejde prostě odejít pěšky, a dá směr evakuaci.
16. **Kolik sezení týdně** máš na hru reálně (schválení, hraní, verdikt)? Podle toho se
    přepočítá kalendář. **Doporučení k pravidlu:** nejvýš jeden milník čeká na tvoje hraní;
    tým mezitím připravuje specifikace a nástroje, ne další milník.
17. **Referenční počítač.** „Střední HW“ u G3–G5 není určený. Na čem měříme 60 FPS: na tvém
    počítači, nebo na konkrétní slabší sestavě?
18. **Kritéria G6.** Platí pět kritérií u 0.1.0 a strop „upravit = nejvýš 2 týdny a druhý
    playtest“? **Doporučení:** ano, pokračovat při aspoň 4 z 5.
