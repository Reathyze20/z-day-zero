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
„Doplněno revizí“. Režisér týž den rozhodl otázky 6–15 a 18 (sekce 6, log): nové pořadí
stavby, časová osa oblouku, zástupný zvuk, zorné pole, zranění a smrt, pilot bez hladu,
seznam věcí, papírová mapa, evakuace, karanténní uzávěra a kritéria G6. Roadmapa a GDD jsou
podle toho upravené. Týž den rozhodl i 9a, 16, 17 a 19: pohled za myší, 0.0.4 rozdělené na
0.0.4a Smysly a 0.0.4b Město, hra je volnočasová aktivita bez termínu, výkon se měří i na
slabším stroji. Sekce 6 nemá otevřené otázky.

---

## 1. Přehled

| Fáze | Milník | Délka (odhad) | Kumulativně | Rozhodovací bod na konci |
|---|---|---|---|---|
| A | Dokončit 0.0.3 (0.0.3b, c, d → release) | 1–1,5 týdne | ~1,5 | **G1** verdikt 0.0.3c + b, **G2** verdikt obrany |
| B | 0.0.4a Smysly: zvuk a zorné pole | do 3 dnů | ~2 | verdikt „napínavé a spravedlivé?“ |
| B | 0.0.4b Procedurální město | 1 týden | ~3 | **G3** zátěžový test Dobříše |
| B | 0.0.5a Interiéry: budovy a průhled | 1–1,5 týdne | ~4,5 | – |
| B | 0.0.9a Šíření: zóny a fronta | 1 týden | ~5,5 | **G5** fronta je čitelná a výkon drží |
| B | 0.0.5b Interiéry: vybavení | 1 týden | ~6,5 | **G4** 60 FPS s interiéry |
| B | 0.0.6 Loot, žízeň, zranění a smrt | 1 týden | ~7,5 | – |
| B | 0.0.7 Domov | 1 týden | ~8,5 | – |
| B | 0.0.8 Den / noc | 0,5–1 týden | ~9,5 | – |
| B | 0.0.9b Šíření: proud a voda | 0,5–1 týden | ~10 | – |
| B | 0.0.10 Start a finále | 1 týden | ~11 | – |
| B | 0.1.0 Pilot playtest | 0,5–1 týden | **~12** | **G6** pokračovat / upravit / zahodit |
| C | 0.2.0 Co-op, Přeživší, Vertical slice, Demo | až po G6 | – | – |

Řádky jsou v **pořadí stavby** (režisér 2026-12-16), čísla verzí se nemění: šíření a fronta
(0.0.9a) se staví hned po budovách, aby se nejrizikovější část pilotu hrála v polovině,
a loot, domov i noc se pak ladily proti skutečnému tlaku.

**Pilot celkem: odhad 11–12 týdnů práce týmu** (původně 10–11; přibyl zvuk, zorné pole, okna,
zombie v budovách a stav budov, ubyl hlad). Režisér 2026-12-16 rozdělil 0.0.5 a 0.0.9 na dva
milníky (precedens 0.0.3a–d), každý z nich dál platí „max 1 týden, zmenšit, neprodlužovat“.
Verze se vydává po druhé části (0.0.5 po 0.0.5b, 0.0.9 po 0.0.9b).

**Na čem odhad stojí (revize):** dny v plánu jsou dny týmu. Podle gitu ale 0.0.2 až 0.0.3d
kolo 2A vznikly za dva dny (15.–16. 12.) a na hraní režiséra čekají čtyři milníky najednou.
Kalendář pilotu tedy neurčuje programátor, ale počet sezení režiséra: každý milník chce 3–4
(schválení specifikace, případně 2D plán, hraní, verdikt), celý pilot 30–40. **Otázka 16
(režisér 2026-12-16):** do Nového roku má režisér volno a hra je volnočasová aktivita: žádný
termín, sezení podle chuti. Kalendář se proto nepočítá, týdny v tabulce jsou práce týmu.
Po Novém roce se tempo ověří znovu. **Pravidlo (režisér 2026-12-16):** na hraní čeká
nejvýš jeden milník; tým mezitím připravuje specifikace a nástroje, ne další milník.

### Závislosti

```mermaid
graph LR
  B3c["0.0.3c + 0.0.3b<br/>hraní a verdikt (G1)"] --> M3[merge do main]
  D3["0.0.3d kolo 2<br/>verdikt (G2)"] --> M3
  M3 --> R3[release 0.0.3]
  R3 --> C4a["0.0.4a Smysly<br/>zvuk a zorné pole"]
  C4a --> C4["0.0.4b Město (G3)"]
  C4 --> C5a[0.0.5a Budovy a průhled]
  C5a --> C9a["0.0.9a Zóny a fronta (G5)"]
  C9a --> C5b["0.0.5b Vybavení (G4)"]
  C5b --> C6[0.0.6 Loot, žízeň, zranění a smrt]
  C6 --> C7[0.0.7 Domov]
  C9a --> C7
  C7 --> C8[0.0.8 Den / noc]
  C8 --> C9b[0.0.9b Proud a voda]
  C9b --> C10[0.0.10 Start a finále]
  B3c --> C10
  C10 --> P1["0.1.0 Playtest (G6)"]
  P1 -->|pokračovat| CO[0.2.0 Co-op]
  CO --> PR[Přeživší]
  CO --> VS[Vertical slice]
  VS --> DM[Demo / early access]
```

Proč takhle: 0.0.9a potřebuje jen zóny (0.0.4) a budovy, do kterých se dá schovat a ze kterých
je vidět ven (0.0.5a). Vlna v úzkém místě (0.0.7) naopak potřebuje chování víc zombie
z 0.0.9a. Fronta proti barikádám se doladí v 0.0.7, světlo jako podnět v 0.0.8. 0.0.9b
potřebuje patra (0.0.5) a noc (0.0.8). 0.0.10 znovu použije proměnu souseda z 0.0.3c
a příležitosti mizí s pádem zóny (0.0.9a).

### Rozhodovací body (gate)

- **G1 – verdikt 0.0.3c + b:** „zábavné / upravit / zahodit“. Při „zahodit“ se město
  nezačíná, nejdřív `/vize` o jádru hry. Je to nejrizikovější otázka pilotu.
- **G2 – verdikt obrany:** obrana nezabila strach ze zombie (pilíř 2). Rozhodne i o
  samostatné specifikaci házení věcí (log 2026-12-16).
- **G3 – po 0.0.4b:** zátěžový test celé Dobříše (FPS, paměť) a aspoň 3 hratelné seedy.
  Když výkon nestačí, LOD a slučování budov se přesunou dřív. **(revize)** Měří se i 30 zombie
  s plnou AI na navmeshi výřezu: o navigaci se rozhoduje tady, v 0.0.9a by bylo pozdě.
- **G4 – po 0.0.5b:** 60 FPS na středním HW s interiéry a čitelný průhled do budov. **(revize)**
  Zombie dojde za hráčem dveřmi i do patra (ověřit už u verdiktu 0.0.5a) a stav budovy
  přežije zahození interiéru. Kde se měří (otázka 17): průběžně na vývojovém počítači proti
  120 FPS, jednou na integrované grafice jako dolní mez a před G4 na starším počítači,
  který má režisér k dispozici.
- **G5 – po 0.0.9a:** hráč vidí frontu přicházet (z ulice i oknem) a dá se přečkat; 20–30
  zombie drží FPS. Hraje se ještě bez barikád, noci a lootu, verdikt se ptá jen na frontu.
- **G6 – playtest 0.1.0:** hraje režisér sám, rozhodnutí pokračovat / upravit / zahodit. Bez
  „pokračovat“ se Fáze C nezačíná.

### Jak se dělá každý milník (společný tok)

1. Větev `exp/<téma>`. 2. `/zadani` → specifikace v `docs/design/` → schválení režisérem.
3. Kde je mapa, `/level` (2D plán) a schválení před 3D. 4. `/postav`: malé kroky, test
červený → zelený, commit + push po každém kroku. 5. QA (testy, hra přes MCP, `docs/bugs.md`).
6. Režisér hraje (F1 ladění, F2 poznámky, F3 overlay, F12 snímek). 7. `/verdikt`, kolo oprav.
8. `CHANGELOG.md`, merge do `main`, `/release`, `/devlog` návrh. V krocích níže se tyto
body opakují zkráceně.

### Časová osa oblouku (schváleno režisérem 2026-12-16)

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
výprava je jedna; hlad se za 20 minut neprojeví, proto v pilotu není.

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

### 0.0.4a Smysly: zvuk a zorné pole

**Otázka / cíl:** je útěk napínavý a spravedlivý, když hráč za zády nic nevidí a co nevidí,
jen slyší? Vlastní krátký milník (režisér 2026-12-16, otázka 19) na stávající aréně, do 3 dnů.
Verze se nevydává zvlášť, 0.0.4 vyjde po 0.0.4b.

**Závisí na:** release 0.0.3 (míření ke kurzoru a `synth.gd` z 0.0.3d, procházení z 0.0.3b).
Na městě nezávisí.

**Kroky:**
1. `/zadani` smysly: směr pohledu, zorné pole hráče, zástupné zvuky. Schválení. (designér, režisér)
2. **Pohled za myší (režisér 2026-12-16, otázka 9a, varianta b):** postava se dívá ke kurzoru
   (převzít z 0.0.3d), pohyb zůstává na klávesách. Ohlédnutí stojí rychlost: čím víc se pohled
   odklání od směru pohybu, tím pomaleji postava jde (`tune_*`, např. do 90° beze ztráty,
   pozpátku ~70 %), a k tomu nevidí, kam běží. Zpomalení jako `static func` + test. ~0,5 dne.
   (programátor)
3. **Zorné pole (režisér 2026-12-16):** svět je vidět celý a bez mlhy, postavy (zombie, lidé)
   jen tam, kam postava hráče vidí: přímo a periferně, s volným výhledem. Za zády nevidí nic.
   Technicky stejná čistá funkce jako zrak zombie (`ZombieBrain.can_see`, úhel + dosah + zeď),
   takže platí „vidím ji, když by ona mohla vidět mě“; postava mimo zorné pole plynule zmizí,
   bez značky poslední polohy. `tune_view_half_angle`, `tune_view_peripheral_angle`,
   `tune_view_sense_radius` (výchozí 0 = za zády opravdu nic, jde zvednout v F1 při hraní).
   F3 ukáže zorné pole a skryté postavy. ~1,5 dne. (programátor)
4. **Zvuk (režisér 2026-12-16, výjimka z „zvuky až ve vertical slice“):** zástupná vrstva
   ze syntézy (`synth.gd` z 0.0.3d), žádné nahrávky. Kroky hráče a zombie podle režimu pohybu,
   zombie při změně stavu, později páčení, bouchání a siréna u svých milníků. Zvuk je
   prostorový (odkud a jak daleko), protože nese všechno, co hráč nevidí. ~1 den (zbytek
   ve 0.0.4b na městě). (programátor)
5. QA, hraní režiséra (útěk z 0.0.3c znovu, se zorným polem a zvuky), `/verdikt`.
   (QA, režisér, producent)

**Hotovo, když:** zombie mimo zorné pole nejsou vidět, zvuk prozradí směr a vzdálenost,
ohlédnutí zpomalí, F3 ukáže zorné pole. Testy: zorné pole hráče, zpomalení podle úhlu.
Režisér řekne verdikt „napínavé a spravedlivé / upravit / zahodit“.

**Rizika:** „zabila mě zombie, kterou jsem neviděl ani neslyšel“ je frustrace, ne napětí.
Páky: hlasitost a dosah kroků zombie, `tune_view_sense_radius`, šířka periferie.

**Co vynechat, když se nestíhá:** zvuky změny stavu zombie (jen kroky); plynulé mizení
(okamžité).

### 0.0.4b Procedurální město

**Otázka / cíl:** dá se z reálných dat postavit výřez Dobříše, ve kterém se dá hrát, a je
město od začátku jen parametr? Bez toho pilíř 4 (známé místo) neexistuje.

**Závisí na:** 0.0.4a (smysly platí i ve městě). Podklady: [ADR 0003](decisions/0003-proceduralni-mesto-z-osm.md),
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
- **Okraj výřezu (režisér 2026-12-16): karanténní uzávěra.** Zátarasy na ulicích, za nimi
  okolní město jako statické kvádry bez interiérů (zátěžový test je stejně staví).
- **Zvuk a zorné pole** jsou z 0.0.4a. Tady jen zvuk prostředí města (zátarasy, auta
  při nárazu) a ověření, že zorné pole s budovami a ploty drží výkon (G3).
- **Rozsah:** město samo je plný týden; zvuk a zorné pole se proto oddělily do 0.0.4a
  (režisér 2026-12-16, otázka 19).

### 0.0.5a + 0.0.5b Interiéry

**Otázka / cíl:** dá se vejít do každé budovy a v interiéru se hráč neztratí? Interiéry jsou
místo, kde se schovává, hledá loot a kde bude domov (pilíř 3).

**Závisí na:** 0.0.4b. Podklady: [ADR 0004](decisions/0004-generovani-interioru.md) včetně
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

**Doplněno revizí (2026-12-16).** Do 0.0.5a patří všechno, co potřebuje fronta v 0.0.9a
(schovat se, zavřít, vidět ven, zombie jde dovnitř); rozbíjení oken a stav budovy jdou do 0.0.5b:
- **Okna:** v 0.0.5a otvory ve vnějších zdech, kterými prochází zrak (hráč vidí frontu
  na ulici, zombie vidí dovnitř), pohyb ne. V 0.0.5b stav celé / rozbité, v přízemí po rozbití
  průchozí pro hráče i zombie (jinak by zatloukání v 0.0.7 nemělo smysl). Kroky okna neměly
  a stojí na nich 0.0.7 (zatloukání), 0.0.8 (světlo v okně) i útěk oknem.
- **Zombie v budově:** navigační síť interiéru vzniká s interiérem (zkusit ji složit přímo
  z obdélníků místností místo pečení z geometrie, ověřit první den), napojení ve dveřích
  a na schodech. `zombie_prochazeni.md` chození do budov do 0.0.5 slibuje, kroky ho neměly.
  Bez toho je každá budova tři milníky dokonale bezpečná.
- **Dveře a zombie do 0.0.7:** hráč dveře zavírá (`interact`), zavřené blokují pohyb i zrak
  a tlumí hluk jako zeď; zombie, která za nimi hráče ztratí, prohledává okolí. Bouchání
  a výdrž až 0.0.7, vypáčené dveře tam dostanou nižší výdrž (páčení má důsledek i pro úkryt).
- **Stav budovy přežije zahození interiéru (0.0.5b):** změny proti seedu (dveře, od 0.0.6 loot
  a položené věci, od 0.0.7 nábytek a barikády) drží rozdílový stav budovy, test „zahodit →
  vytvořit → stejný stav“. Stejný rozdíl později synchronizuje co-op a ukládá hru. Domov
  hráče se nezahazuje nikdy. Zombie v zahazovaném interiéru se uspí a vrátí s ním (test).
- **Co je vidět uvnitř (režisér 2026-12-16, 0.0.5a):** budovy zvenku jsou vidět vždy, dovnitř
  ne. Místnost se ukáže, až když v ní postava je; do sousední vidí otevřenými dveřmi nebo
  oknem jen to, kam dohlédne (výklad producenta, specifikace ho potvrdí). Postavy uvnitř
  se řídí zorným polem z 0.0.4a. Průhled z kroku 4 se tím zužuje na místnost hráče, test
  `visible_rooms(player_room, open_doors)`.
- **Rozsah:** 0.0.5a je nejplnější milník pilotu (odhad 7–8 dní práce). Když se nevejde
  do týdne, odkládá se v tomto pořadí: hladký přechod průhledu (okamžité skrytí), schody
  jako jedna rampa na budovu, vypáčení do 0.0.5b. 0.0.5b má s okny a stavem budovy ~4 dny.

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

**Doplněno revizí a rozhodnuto režisérem (2026-12-16):**
- **Hlad v pilotu není** (mění krok 5): jen žízeň navázaná na výpadek vody, pití z `ItemData`.
  Hlad přijde s běhy na víc dní po 0.1.0.
- **Zranění a smrt** (mění krok 8): první chycení = hráč se vytrhne za cenu staminy a je
  zraněný (pomalejší, hlasitější), druhé chycení = kousnutí, do ~15 s proměna a konec běhu.
  Žádný ukazatel zdraví, žádné léčení v pilotu. Čistá logika stavů `zdravý → zraněný →
  kousnutý → konec` jako `static func` + testy, proměna znovu použije časy souseda z 0.0.3c.
- **Věci pilotu:** prkna a kladivo (barikáda), páčidlo (zamčené dveře), nádoba na vodu,
  baterka nebo svíčky, improvizovaná zbraň, věc na odlákání hlukem (hod), palivo do agregátu.
  Každá odpovídá na jednu hrozbu oblouku, bez výroby. Tabulky lootu se staví kolem nich.
- **Odlákání hlukem:** hod = hluk v místě dopadu, věci už existují. Zařadí se sem, když G2
  házení potvrdí. Bez něj má hráč proti frontě z nástrojů GDD jen ticho.
- **Rozsah:** bez hladu a s jednodušší smrtí ~6–7 dní práce. Řez v tomto pořadí: hod, páčidlo
  jako nástroj, velké věci v rukou.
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
- **Krok 6 už má na čem stát:** vyhýbání a zácpy víc zombie dodá 0.0.9a, které se podle
  nového pořadí staví dřív. V 0.0.7 se poprvé hraje fronta proti barikádě: do kroků přibývá
  „fronta zkouší barikády v cestě, přilákaná hlukem a světlem“ a verdikt se ptá i na to.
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
- **Noc zkracuje i dohled hráče:** postavy jsou v noci vidět jen na krátkou vzdálenost nebo
  ve světle (násobič dosahu zorného pole z 0.0.4a). Tma tak nemusí být černá obrazovka,
  svět zůstává čitelný a nejistota je v tom, kdo v něm je.

### 0.0.9a + 0.0.9b Šíření

**Otázka / cíl:** vidí hráč, jak se nákaza blíží, a dělá kvůli tomu rozhodnutí? Pilíř 1
„šíření je hodiny hry“ a důvod jít ven (GDD „Proč jít ven“). **Nejrizikovější milník pilotu.**

**Závisí na:** 0.0.9a jen na 0.0.4a (zvuk, zorné pole), 0.0.4b (zóny) a 0.0.5a (budovy, dveře, okna,
zombie uvnitř); staví se hned po 0.0.5a (režisér 2026-12-16). 0.0.9b na 0.0.5 (patra kvůli
vodě) a 0.0.8 (světlo, noc), staví se po 0.0.8.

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
- **Fronta a zorné pole:** „hráč ji vidí přicházet“ teď znamená, že se musí dívat jejím
  směrem nebo ji slyšet. Fronta proto potřebuje hlasitý zástupný zvuk, slyšitelný přes zónu.
- **První hraní je bez barikád, noci a lootu** (cena nového pořadí): hráč frontu přečkává
  v budově za zavřenými dveřmi a u okna. Barikády přibudou v 0.0.7, noc a světlo v 0.0.8.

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

**Doplněno revizí a rozhodnuto režisérem (2026-12-16):**
- **Papírová mapa** výřezu na klávesu: domov zakroužkovaný, místo evakuace vyznačené,
  bez značky polohy hráče. Kreslení znovu použije podklad z `level_plan`. (~1 den)
- **Evakuace:** čas a místo oznámí rozhlas při eskalaci a jsou na mapě. Kdo to nestihne,
  hraje dál v padlém městě až do smrti, hra mu to řekne jen odjezdem.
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
- **Kritéria G6 předem** (schváleno režisérem 2026-12-16, „pokračovat“ při aspoň 4 z 5),
  ať na konci nerozhoduje úleva, že je hotovo:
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

### Rozhodnuto po revizi 2026-12-16

Režisér odpověděl „podle doporučení“, u otázky 9 vlastní variantou. Zdůvodnění je v logu.

6. ~~Časová osa oblouku~~ **Rozhodnuto:** platí rozvrh 20 minut ze sekce 1 (jedna výprava,
   jedna noc, fronta projde v noci jako jediný vrchol).
7. ~~Pořadí milníků~~ **Rozhodnuto:** 0.0.4 → 0.0.5a → 0.0.9a → 0.0.5b → 0.0.6 → 0.0.7 →
   0.0.8 → 0.0.9b → 0.0.10. První fronta se hraje bez barikád a noci.
8. ~~Zvuk~~ **Rozhodnuto:** zástupná zvuková vrstva ze syntézy od 0.0.4, výjimka z „zvuky až
   ve vertical slice“ (finální zvuky tam zůstávají).
9. ~~Co hráč vidí~~ **Rozhodnuto (varianta režiséra):** svět a budovy zvenku jsou vidět vždy
   a bez mlhy. Do místnosti je vidět, až když v ní postava je. Postavy (zombie, lidé) jsou
   vidět jen v zorném poli, přímo a periferně; za zády hráč nevidí nic, i když tam zombie jsou.
10. ~~Co hráče zabije~~ **Rozhodnuto:** první chycení = vytrhne se za staminu a je zraněný,
    druhé = kousnutí, do ~15 s proměna a konec běhu. Bez ukazatele zdraví a bez léčení.
11. ~~Hlad v pilotu~~ **Rozhodnuto:** není, jen žízeň navázaná na výpadek vody.
12. ~~Co se nosí domů~~ **Rozhodnuto:** prkna a kladivo, páčidlo, nádoba na vodu, baterka
    nebo svíčky, improvizovaná zbraň, věc na odlákání (hod, potvrdí se u G2), palivo. Bez výroby.
13. ~~Jak hráč pozná, kde bydlí~~ **Rozhodnuto:** papírová mapa výřezu, domov zakroužkovaný,
    bez značky polohy hráče.
14. ~~Evakuace~~ **Rozhodnuto:** čas a místo zná hráč od eskalace (rozhlas) a má je na mapě.
    Kdo to nestihne, hraje dál v padlém městě do smrti.
15. ~~Okraj mapy~~ **Rozhodnuto:** karanténní uzávěra, za ní město jen jako kulisa.
18. ~~Kritéria G6~~ **Rozhodnuto:** pět kritérií u 0.1.0, „pokračovat“ při aspoň 4 z 5,
    „upravit“ nejvýš 2 týdny a druhý playtest.

9a. ~~Kam se postava dívá~~ **Rozhodnuto:** b) pohled za kurzorem myši, pohyb na klávesách.
    Ohlédnutí stojí rychlost (čím víc pohled proti směru pohybu, tím pomaleji) a hráč při
    něm nevidí, kam běží. Míra zpomalení je laditelná a ověří ji verdikt 0.0.4a.
16. ~~Kolik sezení týdně~~ **Rozhodnuto:** do Nového roku volno, hra je volnočasová aktivita
    bez termínu. Kalendář se nepočítá, po Novém roce se tempo ověří znovu.
17. ~~Referenční počítač~~ **Rozhodnuto:** průběžně vývojový počítač proti 120 FPS, jednou
    integrovaná grafika jako dolní mez, před G4 měření na starším počítači, který má režisér
    k dispozici.
19. ~~0.0.4a Smysly jako vlastní milník~~ **Rozhodnuto:** ano, 0.0.4a Smysly na aréně
    (do 3 dnů, vlastní hraní a verdikt), potom 0.0.4b Město.

### Otevřené

Žádné. Nové otázky přinese až hraní G1 a G2.
