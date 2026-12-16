# Plán: pipeline OSM / RÚIAN → Blender → Godot

**Stav:** jen plán, nic se neimplementuje. Realizace patří do milníku 0.0.4
(viz [ADR 0003](../decisions/0003-proceduralni-mesto-z-osm.md)). Před implementací
ho schválí režisér.

## Cíl

Z reálných dat Dobříše postavit hratelný výřez ~400 × 400 m (2 × 2 zóny), který
vypadá jako kotva (`docs/references/00_style_anchor.png`): současné české městečko,
barevné paneláky, rodinné domy, obchody. Stejný seed = stejná mapa.

## 1. Zdroje dat

| Zdroj | Co z něj bereme | Licence |
|---|---|---|
| **OSM přes Overpass API** | půdorysy budov (`building=*`, `building:levels`, `height`, `roof:shape`), ulice (`highway=*`, šířka, `lanes`), chodníky, parkoviště, zeleň (`landuse`, `natural`), vodní plochy | ODbL |
| **RÚIAN (ČÚZK, otevřená data / VFR)** | typ budovy, počet podlaží, způsob využití, rok dokončení, pro budovy, kde OSM tagy chybí | CC BY 4.0 |
| **DMR 5G (ČÚZK)** | výškopis, jen pokud se ukáže, že terén není plochý (Dobříš má svahy) | CC BY 4.0 |

- Stažení je **jednorázové a offline** (nástroj v `tools/`, ne ve hře). Hra nic
  nestahuje (ADR 0003). Surová data se do gitu neukládají, jen skript a zdrojový extrakt
  (bounding box Dobříše + datum stažení).
- Spárování RÚIAN ↔ OSM: podle překryvu polygonů (centroid RÚIAN budovy uvnitř OSM
  polygonu). Neuspěje-li, platí OSM tagy, jinak odhad (viz tabulka níže).

## 2. Formát

Nástroj `tools/prepare_city.py` (knihovny `osmium`/`shapely` jen tady) vyrobí
**jeden kompaktní soubor města**, např. `game/data/cities/dobris.zdzcity`:

- souřadnice v **metrech od středu města** (projekce S-JTSK nebo lokální UTM 33N, jednotná),
- **dlaždice** (např. 100 × 100 m) kvůli pozdějšímu zvětšování map,
- vrstvy: `buildings` (polygon, patra, výška, typ, `source`), `roads` (polyline, třída,
  šířka), `areas` (park, parkoviště, voda), `props` (lampy, stromy z `natural=tree`),
- každý prvek nese stabilní `osm_id` (kvůli seedům a ladění),
- binární nebo komprimovaný JSON/`PackedByteArray` v `.res`; volba formátu se dělá
  s ohledem na rychlost načtení a testovatelnost (`static func` parser + test).

Samostatná vrstva **patch** (`dobris.patch.json`, viz bod 5) se k datům přikládá za běhu.

## 3. Mapování typů budov na generátory

Rozhoduje čistá `static func classify(building) -> StringName` (testovatelná):

| Podmínka (OSM + RÚIAN) | Generátor / šablona |
|---|---|
| `apartments`/`residential`, ≥ 4 patra, půdorys obdélník ≥ 30 m dlouhý | `panelak.py` (parametry z délky → `sections`, z pater → `floors`) |
| ≥ 8 pater, úzký půdorys | `panelak_12p_vezak` varianta |
| `house`/`detached`, ≤ 3 patra, půdorys < 200 m² | `rodinny_dum.py` (nový generátor) |
| `retail`/`shop`/`kiosk` | `obchod.py`, `trafika` |
| `industrial`/`garage`/`garages` | `garaz.py` / obecná hala |
| ostatní nebo neznámé | **obecná extruze polygonu** (zeď + střecha podle `roof:shape`, barva z palety podle seedu) |

- Panelák se z půdorysu nedělá libovolně: polygon se **vloží do nejbližšího modulu**
  (délka = násobek sekce 10 + 2,4 m, tolerance ±15 %). Mimo toleranci → obecná extruze.
- Barvy (panel, akcent, výplně balkonů) vybírá **seed** z palety, aby se sousedé lišili.
- Blender generuje jen **typové moduly** (fasáda, střecha, balkon, stříška). Rozmístění
  a skládání z polygonů dělá Godot za běhu (ADR 0003). Offline bake celého města do
  jednoho .glb nedává smysl (velikost, žádná znovupoužitelnost).

## 4. Licence ODbL

- **Atribuce:** „© přispěvatelé OpenStreetMap“ v kreditech a v nabídce hry (viditelně,
  s odkazem na openstreetmap.org/copyright). RÚIAN a DMR: „Zdroj: ČÚZK“.
- **Soubor města je odvozená databáze** (Derivative Database). Musí zůstat pod ODbL,
  tj. kdo ho dostane (včetně hráčů v distribuci hry), smí ho dál používat za stejných
  podmínek a my musíme na požádání poskytnout zdrojový extrakt + skript. Praktické
  řešení: soubor města držet **jako oddělený datový soubor** a mít v repozitáři
  `tools/prepare_city.py` + `docs/licenses/odbl.md`.
- **Hra jako celek je „Produced Work“** (obrazovky, vyrenderované budovy), na které se
  share-alike nevztahuje, ale povinnost atribuce platí. Hranici mezi „produced work“
  a „derivative database“ je rozumné **před vydáním na Steamu právně ověřit**.
- **Nemíchat** ODbL data s daty pod jinou licencí do jednoho souboru. Naše patch
  vrstva (bod 5) je samostatná. Kombinace s RÚIAN (CC BY 4.0) je slučitelná
  s atribucí.
- Seed je jen číslo, žádná licenční povinnost.

## 5. Úpravy pro hratelnost

- **Nic se nepřepisuje v OSM datech.** Úpravy jsou samostatná **patch vrstva** vedle
  zdroje (JSON: `osm_id` → override, přidané / odebrané prvky).
- Typy úprav: odstranit nepoužitelnou budovu, přidat průchod mezi domy, rozšířit úzkou
  uličku, přepsat typ budovy, označit „zakázaný výřez“ (nezábavný seed).
- Automatická pravidla při stavbě výřezu (deterministická podle seedu): min. šířka
  průchodu ≥ 1,5 m, žádné slepé zóny bez únikové cesty, dostatek budov k vstupu
  (milník 0.0.5), parkující auta jen na `parking` a podél ulic.
- Seedy s nezábavným layoutem se vyřazují seznamem (ADR 0003).
- **Dobře testovatelné:** klasifikace, výběr výřezu podle seedu, aplikace patche, kontrola
  průchodnosti (flood fill na gridu) = `static func` + testy.

## 6. Navrhované kroky implementace (až v 0.0.4)

1. `tools/prepare_city.py`: Overpass dotaz → soubor města, test na malém výřezu.
2. Parser v Godotu (`static func`) + test (stejný seed = stejný výřez).
3. Obecná extruze polygonů + ulice; zóny 2 × 2.
4. `classify` a napojení generátorů (panelák, rodinný dům, obchod).
5. Patch vrstva + kontrola průchodnosti.
6. Atribuce v kreditech.

## Otevřené otázky pro režiséra

- ~~Věrnost mapě, nebo hratelnost?~~ **Rozhodnuto 2026-12-16:** obojí, ale **hratelnost má
  přednost**. Rozpoznatelné orientační body (náměstí, kostel, hlavní ulice) se drží věrně,
  jinde smí patch úpravy udělat výraznější, aby šlo projít.
- ~~Stačí v pilotu jen Dobříš a jedna stylová sada budov?~~ **Rozhodnuto 2026-12-16:** ano.
