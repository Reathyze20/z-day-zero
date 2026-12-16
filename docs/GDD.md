# Z Day Zero – Game Design Document

> Živý dokument. Když se něco změní, uprav ho tady, ne jen v hlavě.

## Vize (jedna věta)

Zažij první dny zombie apokalypsy v malém českém městě a přežij, zatímco
se nákaza šíří ulici po ulici kolem tebe.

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

## Boj a kosení

Záměr režiséra (2026-12-16):

- Bránit se jde čímkoliv po ruce, ale obrana je **nouzová** (pilíř 2): v otevřeném prostoru je
  víc než jedna zombie vždy sebevražda. Rána míří do hlavy, trupu nebo nohou (viz `design/obrana.md`).
- **Kosení zombií je odměna, kterou si hráč vybojuje**, ne výchozí stav: přípravou, výbavou
  a hlavně **místem**. V úzkém místě (dveře, okno, schody, plot, barikáda) lezou zombie po jedné
  a hráč zvládne celou vlnu.
- Kosení má cenu: hluk boje přivolá další, vlna roste, barikáda slábne a nakonec je potřeba utéct.
  Strach zůstává.
- V pilotu se kosení jako cíl nedělá (pilot ověřuje útěk a schovávání). Dovednosti, lepší zbraně
  a obtížnost jsou v `napady.md`.

## Infikovaní

- **Smysly:** sluch (hluk = hlavní spouštěč), zrak (kužel, horší v noci).
- **Stavy:** bloudí → slyšel něco (jde zkontrolovat) → vidí cíl (sprint) → útok.
- Rychlejší než hráč při sprintu na krátkou dobu, ale rychle ztrácejí stopu,
  když nevidí ani neslyší.
- Bouchají do barikád; barikády mají výdrž.

## Hráč

- Pohyb: chůze, sprint (stamina), plížení (tišší). Od 0.0.3e navíc vytrvalý běh
  (viz Pohyb a útěk). Sprint i plížení se drží
  (Shift, Ctrl), plížení má přednost.
- **Stamina** 100: sprint ubírá 25/s, obnova 15/s s prodlevou 1 s, po vyčerpání
  se sprint zamkne, dokud stamina nevystoupá na 30. Plížení je náročné: ubírá
  3/s, při něm se stamina neobnovuje a po vyčerpání se zamkne do 30 – hráč musí
  střídat plížení a odpočinek (skrýš). Všechno jsou `@export` hodnoty k ladění.
- **Hluk** se vysílá po jednotlivých krocích (`Events.noise_emitted`):
  ve stoje 0 m, plížení 2 m (krok každých ~0,8 s), chůze 8 m (~0,55 s),
  sprint 18 m (~0,32 s). V co-opu přibude hlas (viz Co-op).
- Potřeby (pilot): hlad, žízeň, stamina, zdraví. Později: spánek, zranění, infekce.
- Inventář: **slotový**, 8 slotů v pilotu (rozhodnuto 2026-12-16). Váha se nepoužívá.

## Pohyb a útěk

Záměr režiséra (2026-12-16, diskuze `/vize` o přirozeném pohybu):

- **Novinka hry: útěk je souboj prostředí s tělem zombie.** Neutíká se rychlostí, ale
  rytmem a místem: ploty, auta, dveře, úzké průchody. Zombie je rychlá na rovině, ale
  její tělo má setrvačnost a na překážkách platí.
- **Zombie, která hráče vidí, je agresivní, ne chytrá.** Jde nejkratší cestou, překážku
  přeleze (neobchází ji), nefintuje. Předbíhání ve směru hráčova běhu zůstává (instinkt).
  Když hráče ztratí, hledá vytrvale.
- **Tělo zombie je čitelné:** setrvačnost a přeběhnutí v zatáčce, ohlášený výpad, po přelezení
  riziko pádu (asi 1 s), buší do zavřených dveří, kulhá po zásahu do nohou.
- **Hráč reaguje okamžitě** (rozjezd i zastavení zhruba za 0,1 s). Realismus a únava se
  projeví na akcích (míření, přeskok, odstrčení), ne na ovládání.
- **Tři rychlosti:** chůze (3,5 m/s, hluk 8 m), běh (~4,5 m/s, ~12 m, vytrvalý),
  sprint (6,5 m/s, 18 m, krátký a drahý). Honička má trvat 20–60 s.
- **Kontextové akce:** přeskok nízké překážky (zvýrazněná hrana, jen v pohybu k ní, stojí hluk,
  staminu a chvilku zranitelnosti), zabouchnutí dveří, odstrčení ramenem v běhu a sprintu.
- **Filtr na nápady k pohybu:** akce musí být reálná a zároveň pomáhat útěku nebo schovávání.
- Animace, motion matching, IK a ragdoll se v pilotu nedělají. Z izometrie se čte hlavně dráha
  těla a do 0.1.0 platí greybox.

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
