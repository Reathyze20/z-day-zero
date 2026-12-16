# Z Day Zero – Game Design Document

> Živý dokument. Když se něco změní, uprav ho tady, ne jen v hlavě.

## Vize (jedna věta)

Zažij první dny zombie apokalypsy v malém českém městě a přežij, zatímco
se nákaza šíří ulici po ulici kolem tebe.

### Tón: survival, zábavný, ale uvěřitelný

Realismus znamená, že pravidla světa dávají smysl a činy mají důsledky. Neznamená to
realistickou grafiku (ta zůstává low-poly podle `art-style.md`) ani simulaci kvůli simulaci.

- **Důsledky:** zranění, hlad, žízeň a únava omezují schopnosti, nejsou jen čísla.
  Smrt je konec (podrobnosti rozhodne specifikace smrti hráče).
- **Nedostatek:** jídlo, léky a materiál docházejí, každý výlet ven je riziko a rozhodnutí.
- **Uvěřitelný svět:** lidé i zombie se chovají věrohodně, jejich pravidla jsou pevná
  a čitelná. Hráč chápe, proč ho něco chytilo.
- **Žádné herní berličky:** žádné šipky k cíli, ukazatele zombie přes zdi ani magické
  léčení. Hráč ví jen to, co vidí a slyší. (F1–F4 jsou ladicí nástroje, ne hra.)
- **Když se realismus bije se zábavou, vyhrává zábava.** Zábava ale vzniká z napětí
  a rozhodování, ne z odpouštění chyb.

### Tvoje město, tvůj dům

Cíl po pilotu: hru jde postavit pro **jakékoli české město, i větší**. Hráč si vybere
město a začne u své adresy, takže pozná svůj dům, ulici a hospodu za rohem. Proto musí
budovy sedět (půdorys, počet pater, typ podle RÚIAN). Pilot zůstává v Dobříši, ale
pipeline se od začátku staví tak, aby město bylo jen parametr. Velká města umožní
dlaždice, streaming, slučování budov a zjednodušená simulace daleko od hráče
(kamera shora ukazuje jen okolí). Low-poly k tomu dává výkonovou rezervu.

### Svět jako sada nástrojů (simulace, ne skript)

Hráč řeší problémy tím, co svět reálně nabízí, a hra mu v tom nebrání. Na jednu
situaci má být víc řešení (zablokovat dveře skříní, zatlouct je, utéct oknem,
odlákat hlukem) a hráč nad nimi přemýšlí.

- **Bohaté interiéry:** byty a obchody jsou plné low-poly věcí, ne prázdné krabice.
  Do 0.1.0 greybox kvádry, potom pár parametrických generátorů nábytku a drobností.
- **Vzít jde, co člověk unese.** Kam se věc dostane, určí její velikost a hmotnost:
  malá → batoh (sloty), velká (židle, televize) → jen do rukou a jen jedna, zpomalí
  tě; těžká (skříň, lednice) → jde jen tlačit nebo táhnout.
- **Užitek plyne z fyzikálních vlastností**, ne z ruční nálepky: boj, barikáda i hluk
  se počítají z hmotnosti, materiálu a tvaru. Vzít jde skoro všechno, ale k boji
  nebo do barikády se hodí jen málo věcí (polštář nic, skříň před dveřmi hodně).
- **Barikády ze světa:** odtlačit nábytek před dveře, zatlouct okna, zablokovat
  průchod. Hra nemá „povolená místa“ pro barikádu, platí fyzika a výdrž.
- Při sporu se zábavou vyhrává zábava (viz Tón): žádné počítání kil v tabulce.

## Design pilíře

Každá funkce musí podporovat aspoň jeden pilíř. Když nepodporuje žádný, nedělá se.

1. **Šíření je hodiny hry.** Svět se mění v reálném čase: nejdřív to vypadá jako
   běžný den, pak zprávy, policie, evakuace, padající čtvrti. Hráč vidí, jak se
   to blíží.
2. **Rychlí infikovaní = strach z hluku.** Zombie jsou rychlé a agresivní,
   bojovat s víc než jednou je sebevražda. Hlavní nástroje jsou skrývání,
   ticho, útěk a barikády.
3. **Domov, který si vybojuješ.** Nestavíš z ničeho – zabereš existující byt,
   dům nebo obchod, zatlučeš okna, posuneš skříně, zapojíš agregát.
4. **Známé místo.** Paneláky, trafika, nádraží, hospoda, chatová oblast.
   Hráč z Česka to pozná, cizinec to vnímá jako svěží prostředí. Každá hra se
   odehrává ve **výřezu skutečného českého města** (půdorysy budov a ulice
   z OpenStreetMap, první město Dobříš; skutečné lokace podle OSM / RÚIAN), takže místa jsou reálná a náhodné je
   jen to, kam hráče seed zasadí.

## Hlavní smyčka

```
Průzkum → Loot → Návrat domů → Barikády / výroba → Přežít noc → (nákaza postoupí) → znovu
```

- **Průzkum:** vybíráš, kam jít. Čím dál od domova a čím později, tím víc
  infikovaných.
- **Loot:** jídlo, voda, léky, nářadí, materiál na barikády.
- **Domov:** barikádování existujících budov, sklad, spaní.
- **Noc:** infikovaní jsou aktivnější, slyší víc.

## Začátek hry

Záměr režiséra (2026-12-16):

- Hráč začíná **ve svém bytě**, v paneláku nebo v rodinném domě (podle seedu, na typu nezáleží).
- Hra začne **výstražnou zprávou z televize** (pilíř 1: běžný den → zprávy → chaos).
- Byt **není vybavený jako ve skutečnosti** (to by bylo příliš silné), ale má **pár věcí,
  kterými se dá bránit** (např. kuchyňský nůž, pánev). Lepší věci je potřeba najít venku.
- Zařazení: byt jako start s interiéry (0.0.5), vybavení bytu s lootem (0.0.6),
  televizní zpráva jako první událost šíření (0.0.9). Obrana předměty: `design/obrana.md`.

## Šíření nákazy (core systém)

- Město je rozdělené na **zóny**. V pilotu mřížka 2 × 2 (po ~200 m) nad
  výřezem, místo vypuknutí nákazy určuje seed (obvykle okraj mapy). Zóny podle
  ulic a čtvrtí až po pilotu.
- Každá zóna má stav: `klid → nervozita → chaos → padlá`.
- Nákaza se šíří mezi sousedními zónami podle hustoty obyvatel a času.
- Stav zóny ovlivňuje: počet infikovaných, NPC (utíkají / rabují),
  dostupnost lootu, události (policejní zátarasy, evakuační bod, požár).
- Rychlost šíření je hlavní knoflík obtížnosti.

## Infikovaní

- **Smysly:** sluch (hluk = hlavní spouštěč), zrak (kužel, horší v noci).
- **Stavy:** bloudí → slyšel něco (jde zkontrolovat) → vidí cíl (sprint) → útok.
- Rychlejší než hráč při sprintu na krátkou dobu, ale rychle ztrácejí stopu,
  když nevidí ani neslyší.
- Bouchají do barikád; barikády mají výdrž.

## Hráč

- Pohyb: chůze, sprint (stamina), plížení (tišší). Sprint i plížení se drží
  (Shift, Ctrl), plížení má přednost.
- **Stamina** 100: sprint ubírá 25/s, obnova 15/s s prodlevou 1 s, po vyčerpání
  se sprint zamkne, dokud stamina nevystoupá na 30. Plížení je náročné: ubírá
  3/s, při něm se stamina neobnovuje a po vyčerpání se zamkne do 30 – hráč musí
  střídat plížení a odpočinek (skrýš). Všechno jsou `@export` hodnoty k ladění.
- **Hluk** se vysílá po jednotlivých krocích (`Events.noise_emitted`):
  ve stoje 0 m, plížení 2 m (krok každých ~0,8 s), chůze 8 m (~0,55 s),
  sprint 18 m (~0,32 s). V co-opu přibude hlas (viz Co-op).
- Potřeby (pilot): hlad, žízeň, stamina, zdraví. Později: spánek, zranění, infekce.
- Inventář: **slotový**, 8 slotů v pilotu (rozhodnuto 2026-12-16). Batoh váhu nesčítá;
  velká věc jde jen do rukou a zpomalí, těžká jen tlačit (viz Svět jako sada nástrojů).

## Pohled a styl

- Izometrická / top-down 3D kamera, low-poly, flat barvy z jedné palety.
- Kamera se otáčí po 90° (Q / R) s plynulým přechodem (~0,25 s), zoom kolečkem
  myši. Pohyb sleduje aktuální (animované) natočení kamery, další krok se přijme
  až po dokončení předchozího.
- F3 zapíná debug: prstenec hluku při každém kroku a pruh staminy.
- Zdi mezi kamerou a hráčem se proříznou výřezem (dithering shader) a patra
  nad hráčem se skryjí, aby hráč nikdy neztratil postavu z pohledu.
- Viz [`art-style.md`](art-style.md).

## Mapa a seed

- Každá hra má **seed** (např. `CZ-4F9K2`), který je vidět a jde zadat.
  Stejný seed = stejná mapa, takže jde chyby reprodukovat a testovat.
- Seed určuje **výřez města, interiéry, loot a průběh nákazy**. Exteriéry
  (půdorysy, ulice) jsou z reálných dat.
- Pilot: výřez ~400 × 400 m. Dlouhodobá vize jsou velké mapy, proto se mapa
  dělí na dlaždice od začátku.
- Do **každé** budovy jde vstoupit, ale některé dveře jsou zamčené (v paneláku většina
  bytů) a jdou **vypáčit s hlukem**, který přitahuje zombie. Viz
  [budovy-a-interiery.md](design/budovy-a-interiery.md). Interiér má obecnou šablonu, typové šablony
  (panelák, rodinný dům, obchod / trafika, hospoda) ji později přepisují, ruční
  šablona má vždy přednost před generátorem.
- Interiér se vytváří jen v okolí hráče. Cíl je 60 FPS na středním počítači.
- Podrobnosti: [ADR 0003](decisions/0003-proceduralni-mesto-z-osm.md),
  [ADR 0004](decisions/0004-generovani-interioru.md).

## Co-op (cíl verze 0.2.0)

- Pilot (0.0.x → 0.1.0) je single-player, ale kód se píše co-op friendly: vstup
  přes akce, hluk přes `Events`, hráč není globální singleton.
- 0.2.0: **2 až 4 hráči**, autoritativní host (listen server) řídí zombie, zóny
  a loot, klienti posílají vstup. Mapa se nesynchronizuje, každý ji vygeneruje
  ze sdíleného seedu. Synchronizují se hráči, zombie, dveře, barikády a loot.
- Připojení: ENet pro vývoj a LAN, **Steam networking** pro skutečné hraní.
- **Hlasový chat** s push-to-talk (mikrofon se nezapne bez něj). Hlasitost určuje
  poloměr hluku (orientačně šepot 3 m, řeč 10 m, křik 25 m).
- Smrt: mrtvý hráč sleduje spoluhráče, bez oživení, hra končí, když zemřou všichni.
- Podmínka: 0.2.0 se dělá, jen když playtest 0.1.0 řekne „pokračovat“.
- Podrobnosti: [ADR 0006](decisions/0006-co-op.md).

## Co NEDĚLÁME (scope)

- Žádný obří svět v pilotu – jeden výřez města o pevné velikosti (~400 × 400 m)
  se seedem. Velké mapy jsou vize, ne pilot.
- Žádná generativní AI na viditelné assety (ADR 0002). „Generované“ v tomto
  GDD znamená procedurální algoritmus se seedem, ne AI.
- Žádné volné stavění od základů – jen barikády a úpravy existujících budov.
- Žádný multiplayer v pilotu. Co-op je cíl verze 0.2.0, ne až 1.0.
- Žádné vozidla v pilotu.

## Pilot (0.0.x → 0.1.0) – na co odpovídá

> **Je zábavné utíkat před rychlou zombií, schovávat se a vracet se domů s lootem?**

Rozsah pilotu je v [`roadmap.md`](roadmap.md).
