# ADR 0003: Procedurální město z dat OpenStreetMap

- **Stav:** přijato
- **Datum:** 2026-12-15

## Kontext

Hra má mít vysokou znovuhratelnost: každá hra jiná mapa, bez ručního stavění
levelů. Zároveň pilíř 4 („Známé místo“) chce rozpoznatelná česká místa. Dlouhodobá
vize jsou velké mapy, pilot je malý.

## Rozhodnutí

- **Exteriéry jsou ze skutečných dat OpenStreetMap** (půdorysy budov, ulice,
  typy budov z OSM tagů). Hra generuje budovy z polygonů.
- **Seed určuje výřez, interiéry, loot a průběh nákazy.** Stejný seed dává
  stejnou mapu (testovatelné, reprodukovatelné). „Generované“ je algoritmus,
  ne generativní AI (viz ADR 0002).
- **Data se předzpracují offline** nástrojem v `tools/` a uloží jako kompaktní
  soubor **celého města**. Ve hře se z něj za běhu vybírá výřez podle seedu.
  Hra nestahuje nic z internetu a nepotřebuje knihovny na zpracování OSM.
- **První město: Dobříš.** Další města až po playtestu 0.1.0.
- **Výřez v pilotu ~400 × 400 m**, rozdělený na zóny 2 × 2. Velikost je
  konstanta. Mapa je dělená na dlaždice už od začátku, aby šla později zvětšit.
- **Seed je viditelný a zadatelný** (např. `CZ-4F9K2`).
- **Atribuce:** do kreditů patří „© přispěvatelé OpenStreetMap“ (licence ODbL).

## Důsledky

- Nový milník 0.0.4 „Procedurální město“ (viz roadmapa), zařazený až po
  prvním ověření zombie (0.0.3).
- Layout města není pod naší kontrolou, takže některé výřezy budou nezábavné.
  Seedy se musí dát vyřadit a ladit.
- Vývojové knihovny na OSM (např. `osmium`, `shapely`) jsou jen v `tools/`.
