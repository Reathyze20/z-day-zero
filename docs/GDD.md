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
   z OpenStreetMap, první město Dobříš), takže místa jsou reálná a náhodné je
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

- Pohyb: chůze, sprint (stamina), plížení (tišší).
- Potřeby (pilot): hlad, žízeň, stamina, zdraví. Později: spánek, zranění, infekce.
- Inventář: omezený slotový / váhový (rozhodne se v pilotu).

## Pohled a styl

- Izometrická / top-down 3D kamera, low-poly, flat barvy z jedné palety.
- Kamera se otáčí po 90° (Q / R) s plynulým přechodem, zoom kolečkem myši.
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
- Do **každé** budovy jde vstoupit. Interiér má obecnou šablonu, typové šablony
  (panelák, rodinný dům, obchod / trafika, hospoda) ji později přepisují, ruční
  šablona má vždy přednost před generátorem.
- Interiér se vytváří jen v okolí hráče. Cíl je 60 FPS na středním počítači.
- Podrobnosti: [ADR 0003](decisions/0003-proceduralni-mesto-z-osm.md),
  [ADR 0004](decisions/0004-generovani-interioru.md).

## Co NEDĚLÁME (scope)

- Žádný obří svět v pilotu – jeden výřez města o pevné velikosti (~400 × 400 m)
  se seedem. Velké mapy jsou vize, ne pilot.
- Žádná generativní AI na viditelné assety (ADR 0002). „Generované“ v tomto
  GDD znamená procedurální algoritmus se seedem, ne AI.
- Žádné volné stavění od základů – jen barikády a úpravy existujících budov.
- Žádný multiplayer (aspoň do 1.0).
- Žádné vozidla v pilotu.

## Pilot (0.0.x → 0.1.0) – na co odpovídá

> **Je zábavné utíkat před rychlou zombií, schovávat se a vracet se domů s lootem?**

Rozsah pilotu je v [`roadmap.md`](roadmap.md).
