# Návrh: budovy, objekty a interiéry

**Stav:** návrh k odsouhlasení, nic se neimplementuje. První generátor (rodinný dům)
se staví až po schválení. Navazuje na [ADR 0003](../decisions/0003-proceduralni-mesto-z-osm.md),
[ADR 0004](../decisions/0004-generovani-interioru.md) a plán
[osm-pipeline.md](osm-pipeline.md). Styl určuje [art-style.md](../art-style.md).

## Záměr

Postavit celé město z kotvy a conceptů (`docs/references/`: `00_style_anchor`, `domy_*`,
`sidliste_*`) **bez modelování budovy po budově**: z malé sady parametrických generátorů,
sad dílů a pravidel, která Godot skládá podle seedu a OSM půdorysů. Do budov jde vstoupit
(matice přístupnosti níže) a interiér se napojí na loot.

## Cíl pro hráče

Hráč vidí město, které působí jako skutečné a každá ulice vypadá trochu jinak (barvy,
střechy, ploty, zahrádky), a může do většiny budov vejít. Paneláky jsou labyrint
schodišť a zamčených dveří (vypáčení dělá hluk), rodinné domy jsou bezpečnější a menší
úlovky, garáže a kůlny jsou rychlé „dej a běž“ zastávky.

## Mimo rozsah (pilot)

- Žádný volný editor budov ani stavění od základů (GDD).
- Žádné sklepy, půdy, výtahy, střešní vstupy, zahradní domky s interiérem delším než jedna místnost.
- Auta jsou statická kulisa (GDD), bez interiéru.
- Hospoda, škola, průmyslové haly: jen obecná šablona (ADR 0004), typové šablony až po pilotu.

---

## 1. Analýza referencí: co se opakuje

Z conceptů plyne, že město se skládá z těchto skupin. „Varianty“ jsou **různé sítě**
(mesh) v pilotu, barvy a drobnosti jdou navíc ze seedu a z palety.

### 1.1 Budovy

| Typ | Co se opakuje na conceptech | Zdroj | Parametry | Varianty (pilot) | Tris cíl |
|---|---|---|---|---|---|
| **Panelák** | pastelové zateplené fasády, panelové spáry, barevné lodžie, stříška nad vchodem, 1–2 oranžové strojovny, zalomené sestavy (`sidliste_03`) | generátor `panelak.py` (**existuje**) | `floors`, `sections`, `section_colors`, `balcony_colors`, `balcony_front` | 3 (4p, 8p, 12p věžák); zalomený „L“ až po pilotu | ≤ 5 000 (8p byl naposledy 4 094, **look-dev úpravy je nutné přeměřit**) |
| **Rodinný dům** | sedlová / valbová střecha, vikýř, cihlový sokl nebo cihlová fasáda, přístavek s garáží, komín, červená / oranžová / hnědá / šedá krytina | generátor `rodinny_dum.py` (**nový, první k postavení**) | šířka, hloubka, podlaží (1 / 1+podkroví / 2), tvar střechy, garáž (ne / přístavek), vikýř, barvy fasády a střechy | 6 (viz 2.3), barvy ze seedu | ≤ 2 500 |
| **Garáž** (samostatná / řadová) | plochá nebo pultová střecha, plechová vrata, u domů i na ulici | generátor `garaz.py` | šířka (1× / 2× vrata), barva vrat, střecha | 2 | ≤ 600 |
| **Kůlna / dílna / skleník** | malé dřevěné nebo plechové stavby v zahradách | generátor `kulna.py` | rozměr, materiál (dřevo / plech / sklo), střecha | 3 | ≤ 300 |
| **Trafika / kiosk** | oranžová bouda s výlohou a stříškou u zastávky | generátor `kiosk.py` | šířka, barva, nápis (plocha s barvou) | 1 | ≤ 800 |
| **Obchod / samoobsluha** | nízký pavilon s výlohou, často na okraji sídliště | generátor `obchod.py` (exteriér), **interiér ručně** | šířka, hloubka, výloha | 1 | ≤ 2 000 |
| **Obecná budova** (vše ostatní z OSM) | neznámý typ, nepravidelný půdorys | **Godot za běhu**: extruze polygonu + střecha podle `roof:shape` (osm-pipeline §3) | barva ze seedu | 1 pravidlo | podle půdorysu, ≤ 5 000 |

Odhad, kolik čeho v Dobříši opravdu je, **dělat nebudu z očí**: v 0.0.4 `prepare_city.py`
vypíše histogram typů (`classify`) a podle něj se upraví počty variant výše.

### 1.2 Objekty a kulisa

| Objekt | Zdroj | Varianty (pilot) | Tris | Poznámka |
|---|---|---|---|---|
| **Plot** (dřevěný, drátěný, zídka) | modul segmentu v Blenderu, Godot ho řadí po hranách parcely a **instancuje** (`MultiMesh`) | 3 | ≤ 24 / segment | v pilotu fungují jako překážky bez ničení |
| **Živý plot** | modul | 1 | ≤ 60 / segment | z Blenderu, zelená z palety |
| **Strom** (listnatý, jehličnan) | generátor `strom.py` | 4 (3 podzimní barvy + jehličnan) | ≤ 300 | `MultiMesh`, stromy z OSM `natural=tree` + náhodné doplnění v zahradách |
| **Záhon / zahrádka** | generátor, plochý dílek | 2 | ≤ 50 | kotva pro budoucí „jídlo ze zahrádky“ (otázka 3) |
| **Trampolína, houpačky, skluzavka, pískoviště** | prop sada `hriste.py` | 4 kusy | ≤ 300 | `sidliste_*` i `domy_*` je mají všude |
| **Zastávka (přístřešek)** | generátor | 1 | ≤ 300 | |
| **Auto** (statické) | generátor `auto.py` | 3 typy × barvy ze seedu | ≤ 1 500 (art-style) | cílově ~1 200 |
| **Autobus** (statický) | `auto.py` | 1 | **mimo tabulku art-style, navrhuji ≤ 2 000** | až po pilotu, pokud zbyde čas |
| **Lampa, lavička, popelnice, kontejner** | prop sada `mestsky_mobilar.py` | po 1–2 | ≤ 100–500 | `MultiMesh` |
| **Silnice, chodníky, čáry, parkování** | **Godot** z OSM vrstev | n/a | z polygonů | materiál z palety, ne z Blenderu |

### 1.3 Princip „bez modelování po budově“

1. **Blender** vyrobí typové sady a varianty (generátory, parametry v `assets.toml`).
2. **Godot** vybere variantu podle `classify()` a seedu, **zarovná ji na obdélník**
   (otočení podle nejdelší hrany, měřítko ±15 %, jinak spadne do obecné extruze).
   Obdélník je důležitý i pro interiér: typové šablony se navrhují pro obdélník,
   ADR 0004 zjednodušení půdorysu už počítá.
3. **Barvy a drobnosti** (střecha, fasáda, plot, strom) volí seed z palety.
   Nové barvy jdou na konec `palette.json`.

---

## 2. Interiéry

### 2.1 Matice přístupnosti

Upřesnění ADR 0004 („do každé budovy jde vstoupit“): vstoupit jde vždy, ale někde až po
vypáčení. Stav dveří určuje čistá funkce `door_state(seed, building_id, door_id, type)`,
takže stejný seed = stejné zamčené dveře (nutné pro co-op, kde se mapa negeneruje na hostu).

| Typ | Vchod / vstup | Vnitřní dveře | Interiér |
|---|---|---|---|
| **Panelák** | vchod do každé sekce **vždy otevřený** | schodiště vždy průchozí; v sekci **2–3 byty otevřené** (náhodně přes patra, seed), zbytek **zamčený, jde vypáčit** | schodiště + byty; zamčený byt se generuje až po vypáčení |
| **Rodinný dům** | **vždy** (otevřené nebo prasklé dveře) | všechny otevřené | celý dům, 1–2 podlaží (+ podkroví jako patro) |
| **Obchod / trafika** | **vždy** (rozbitá výloha) | n/a | **ruční** šablona (viz 2.4) |
| **Garáž / kůlna** | **vždy** (boční dveře; vrata jsou jen kulisa) | n/a | **jedna místnost** |
| **Ostatní (obecná šablona)** | vždy | n/a | podle plochy (ADR 0004) |

**Vypáčení dveří** (výchozí hodnoty, laditelné `tune_*`, ladí se při playtestu):

| Hodnota | Výchozí | Význam |
|---|---|---|
| `tune_pry_time` | 4 s | jak dlouho hráč drží akci u zamčených dveří |
| `tune_pry_noise_radius` | 15 m | hluk během páčení (`Events.noise_emitted`, každou 1 s) |
| `tune_pry_break_noise_radius` | 22 m | jednorázový hluk při prasknutí dveří |

Hluk jde přes existující `Events.noise_emitted`, takže zombie z milníku 0.0.3 na něj
reagují bez nového kódu. Páčidlo jako nástroj (rychlejší a tišší) je až milník 0.0.6.

### 2.2 Panelák: typizované dispozice

Z dnešního generátoru plyne **sekce široká 13,2 m a hluboká 11 m** (3 sekce = 39,7 m)
s **2,4 m širokým schodišťovým jádrem uprostřed**. Na každé straně jádra je tedy blok
asi 5,4 × 11 m (~59 m²). Tím pádem se **byty dělají v bloku**:

| Šablona bloku (podlaží, 1 strana jádra) | Obsah | Plocha |
|---|---|---|
| **P1 – 3+1** | předsíň, obývák, 2 ložnice, kuchyň, bytové jádro (koupelna + WC), lodžie | ~59 m² |
| **P2 – 2+1** | předsíň, obývák, ložnice, kuchyň, bytové jádro, lodžie | ~59 m² |
| **P3 – 2× 1+1** | blok rozdělený napříč na dva byty: obývák/ložnice, kuchyňský kout, bytové jádro, lodžie | 2 × ~29 m² |

- Dispozice jsou **data, ne BSP** (typizované byty jsou pevné): seznam místností s obdélníky,
  dveřmi a typem místnosti. Každá šablona jde **zrcadlit** (levá / pravá strana jádra).
- Seed vybere šablonu bloku pro každou sekci a patro; sousední patra se opakují (jako v reálu),
  takže paneláky vypadají typově, ale ne identicky.
- **Upozornění:** rozměry vycházejí z dnešního generátoru, **ne z ověřených typových řad**
  (T06B apod.). Realistické poměry doladíme podle conceptů a playtestu, ne podle norem.
- Schodiště: jedno schodišťové jádro na sekci, schody z Blender sady (rampy po podlažích).
- Zamčený byt: dveře se vykreslí vždy, místnosti se vytvoří až po vypáčení (úspora).

### 2.3 Rodinné domy: 4–5 šablon (+ garáž)

Šablony jsou pro obdélníky ~8–12 × 8–10 m, vždy se schodištěm u vstupu.

| Šablona | Podlaží | Přízemí | Patro / podkroví |
|---|---|---|---|
| **D1 – bungalov** | 1 | předsíň, obývák s kuchyní, 2 ložnice, koupelna | – |
| **D2 – patrový, sedlová střecha** | 2 | předsíň, obývák, kuchyň, WC, schody | 3 ložnice, koupelna |
| **D3 – s garáží** | 2 | předsíň, obývák, kuchyň, WC, **garáž** (jedna místnost, vlastní loot) | 2 ložnice, koupelna |
| **D4 – podkroví** | 1 + podkroví | předsíň, obývák, kuchyň, ložnice, koupelna | podkroví: 2 pokoje (šikmé stropy zjednodušit na plochý) |
| **D5 – L / se zimní zahradou** (až po pilotu) | 1–2 | předsíň, obývák, kuchyň, zimní zahrada, WC | ložnice, koupelna |

Pilot: **D1, D2, D3** (D4 jen když zbude čas). Mesh variant je 6 (kombinace tvaru střechy a
přístavku), šablon interiéru 3–4, párují se tak, aby půdorys seděl.

### 2.4 Obchod, trafika a obecná šablona

- **Obchod / trafika: ruční šablona** složená v editoru z dílů (regály, pult, lednice),
  jedna šablona obchodu, jedna miniaturní pro trafiku. Ruční má přednost (ADR 0004).
- **Garáž / kůlna:** jedna místnost, obecná šablona (police, stůl, bedny), bez BSP.
- **Cokoli jiného:** obecná šablona z ADR 0004 (malá stavba = jedna místnost, větší =
  chodba + místnosti).

### 2.5 Nábytek podle typu místnosti

Nábytek je **jeden Blender generátor** `nabytek.py` s parametrem `type` (< 500 tris, ideálně
< 300). Pilot: ~14 kusů.

| Místnost | Nábytek | Loot sloty |
|---|---|---|
| Obývák | gauč, stolek, TV stolek, regál | 1 (regál) |
| Ložnice | postel, skříň, noční stolek | 2 (skříň, noční stolek) |
| Kuchyň | linka (dřez + sporák), lednice, stůl, židle | 2 (lednice, linka) |
| Koupelna / WC | vana, WC, umyvadlo, zrcadlová skříňka | 1 (skříňka) |
| Předsíň | botník, věšák | 1 (botník) |
| Garáž / kůlna | police, pracovní stůl, bedna | 2–3 |
| Obchod (ruční) | regály, pult, lednice | 4–6 |

Nábytek se umísťuje **pravidly na stěny** (rohy, podél stěny, nikdy do dveří). Funkce
`place_furniture(room_type, room_rect, doors, seed)` je čistá a testovatelná.

### 2.6 Napojení na loot (kontrakt, implementace je 0.0.6)

- Každý kus nábytku má 0–3 **loot sloty**. Seed + `osm_id` budovy + index slotu určuje obsah,
  takže loot je deterministický (co-op).
- Tabulka `loot_table[typ_budovy][typ_místnosti]` s váhami kategorií z GDD (jídlo, voda, léky,
  nářadí, materiál na barikády). Obecná výchozí řádka pro neznámé kombinace.
- **Zóny z GDD** (2×2) mění dostupnost: bohatší zóna = víc slotů se naplní.
- Příklady (orientační, ladí se): kuchyň = jídlo, voda; koupelna = léky; garáž / kůlna =
  nářadí, materiál na barikády; obchod = jídlo, voda, hodně slotů; ložnice = léky, oblečení.
- Zamčené byty mají **o něco bohatší loot** než otevřené, ať se hluk vyplatí
  (hodnotu ověří playtest).

---

## 3. Technika: exteriér, který interiér unese

### 3.1 Generátor exteriéru vyrábí části + data

Dnešní `Builder` dělá **jeden mesh**. Rozšíří se o **části** (`b.part("Floor_3")`):

- každé podlaží je samostatný objekt `Floor_0 … Floor_n` (zdi, okna, balkony tohoto podlaží),
- `Roof` je samostatný objekt (atika, strojovny, komíny, střecha),
- přízemí nese i sokl a stříšku nad vchodem,
- výstup `.glb` má jeden kořen s těmito dětmi, **počet trojúhelníků se nemění**.

**Metadata** (kde jsou dveře, výšky podlaží) se zapisují do souboru vedle modelu
`<asset>.meta.json`, ne do glTF extras. Důvod: soubor je deterministický, snadno
testovatelný (`static func` parser + test) a nezávisí na tom, jak Godot importuje extras.
Technická volba, zapíše se do `docs/decisions/log.md`.

```json
{
  "asset": "rodinny_dum_a",
  "footprint": { "width": 9.0, "depth": 8.0 },
  "floor_height": 2.8,
  "floors": 2,
  "base_y": 0.0,
  "doors": [
    { "id": "front", "kind": "entrance", "floor": 0, "pos": [0.0, -4.0], "facing": "-y", "width": 1.0 },
    { "id": "garage", "kind": "garage_side", "floor": 0, "pos": [4.5, 1.0], "facing": "+x", "width": 0.9 }
  ],
  "stair_core": { "pos": [-1.5, 0.5], "size": [2.4, 4.0] },
  "roof": { "shape": "gabled", "ridge_axis": "x" }
}
```

U paneláku je v `doors` vchod každé sekce a v `stair_core` schodiště; byty dopočítá
interiérový generátor ze šablon bloku (2.2).

### 3.2 Průhled (cutaway) v Godotu

Čistá logika (testy):

- `floor_index(player_y, base_y, floor_height, floors) -> int`
- `visible_parts(inside: bool, player_floor: int, floors: int) -> Array[bool]`:
  venku vše viditelné; **uvnitř** je `Roof` skrytá a `Floor_i` pro `i > player_floor` skrytá.
- `is_inside(player_pos, footprint)`: bod v polygonu, ne fyzická oblast, ať funguje i u zarovnaných
  půdorysů.

Chování:

1. Hráč překročí dveřní trigger do budovy → `inside = true` → plynulé zmizení střechy a vyšších
   pater (dither přechod ~0,25 s, stejný shader jako u stěn z ADR 0004).
2. Hráč jde po schodech → `player_floor` se změní → viditelné patro se přepne.
3. Stěny mezi kamerou a hráčem se prořezávají dither shaderem (ADR 0004), otáčení kamery Q/R tím
   pádem nic nerozbije.
4. Venku se vše vrátí, **a to jen pro budovu, ve které hráč je**. Sousední budovy se nemění.

**Životní cyklus interiéru:** vytvoří se, když je hráč blíž než ~25 m od dveří, a zahodí se
za ~40 m (hystereze). V jednu chvíli jsou tedy interiéry jen několika nejbližších budov
(ADR 0004: 60 FPS).

**Riziko:** exteriér paneláku se teď skládá z ~9 objektů (8 pater + střecha). Pro ~150 budov
je to ~1 350 volání vykreslení, což by mělo střední PC zvládnout, ale **ověří se měřením
v prototypu**. Záloha: vzdálené budovy se nahradí jedním sloučeným meshem (LOD), části se
použijí jen v okolí hráče.

---

## 4. Pořadí práce a odhad

Odhady jsou v **pracovních dnech týmu** (včetně testů a review náhledů), orientačně **±40 %**.
Největší riziko jsou vizuální smyčky (náhled → úpravy) a výkon interiérů. Milník trvá max
1 týden (pravidla týmu), proto je práce rozdělena na týdenní kroky.

### 4.1 Minimum pro pilot 0.1.0

| Krok | Co | Dny |
|---|---|---|
| **A1** | `Builder.part`, metadata `.meta.json`, převod paneláku na části (**předpoklad pro rodinný dům**) | 1,5 |
| **A2** | **`rodinny_dum.py`** (první generátor): 6 variant, náhledy 2×2, review | 2,5 |
| **A3** | `garaz.py`, `kulna.py`, `kiosk.py` | 1,5 |
| **A4** | objekty: plot, živý plot, strom (4), auto (3), lampa, lavička, popelnice, hřiště | 3 |
| **B** | obecná extruze + zarovnání na obdélník (patří do 0.0.4, viz osm-pipeline) | podle 0.0.4 |
| **C1** | interiérový builder z obdélníku (podlahy, zdi, dveře, kolize), životní cyklus | 4 |
| **C2** | cutaway (části, dither, podlaží) | 1,5 |
| **C3** | panelák: schodiště + P1–P3, zrcadlení, výběr podle seedu | 3 |
| **C4** | rodinné domy: D1–D3, garáž jako místnost | 2 |
| **C5** | nábytek (14 kusů) + pravidla umístění | 2,5 |
| **C6** | dveře: stavy, `door_state`, vypáčení s hlukem | 1,5 |
| **D** | loot sloty a tabulky, napojení nábytku (0.0.6) | 4,5 |
| | **Součet bez B** | **~28 dní ≈ 6 týdnových kroků** |

Doporučené členění do milníků: **A1–A3** (týden, vedle 0.0.2 / 0.0.3), **A4** (půl týdne),
**0.0.4 Město** (zahrnuje B), **0.0.5a** (C1, C2, C6), **0.0.5b** (C3, C4, C5), **0.0.6** (D).

### 4.2 Až po pilotu

- Rodinný dům D4 a D5, zalomené paneláky (L), další barevná schémata.
- Ruční šablony: další obchody, hospoda, škola; typové šablony pro průmysl.
- Sklepy, půdy, výtahy, zahradní domky s více místnostmi.
- Autobus, vozidla jako překážky, zahrádky jako zdroj jídla.
- Offline optimalizace: LOD exteriérů, sloučení vzdálených budov.

---

## Jak poznáme, že je to zábavné (kritéria pro playtest)

1. Hráč **sám od sebe vybírá**, kam jít: „otevřený byt v paneláku, nebo vypáčit zamčený?“
2. Vypáčení dveří je **volba s rizikem** (zombie přijdou na hluk), ne nutnost.
3. Rodinný dům cítí jako **klidnější** místo než panelák; garáž jako **rychlá zastávka**.
4. Při vstupu do budovy je **čitelné**, kde hráč je (patra se skryjí, hráč se neztratí).
5. Dvě ulice vedle sebe vypadají **odlišně** (barvy střech, ploty, stromy).

## Otevřené otázky pro režiséra

Technická rozhodnutí (formát metadat, životní cyklus interiéru, instancování) dělá tým
a zapíše je. Vaše role je záměr a pocit:

1. **Zamčené byty:** je pro tebe 4 s a hluk 15 m dobrý začátek? (laditelné v F1, ale začínáme
   odtud)
2. **Rozsah interiérů v pilotu:** souhlasíš, že v pilotu mají vybavený interiér jen **panelák,
   rodinný dům, garáž/kůlna a jeden obchod/trafika** a vše ostatní obecnou prázdnější šablonu?
3. **Zahrádky a záhony** z conceptů: **jen dekorace**, nebo mají být zdrojem jídla (venku, bez
   vstupu do budovy)? Doporučuji dekorace v pilotu, jídlo později.
4. **Pořadí:** souhlasíš, že **rodinný dům (A1 + A2) jde jako první**, nezávisle na 0.0.2
   a 0.0.3, protože je to čistě grafický úkol v pipeline?

## Po schválení

1. Zápis rozhodnutí do `docs/decisions/log.md`.
2. Aktualizace ADR 0004 (sekce „Aktualizace“: matice přístupnosti, vypáčení) a GDD
   (zamčené dveře a hluk).
3. `/postav` na A1 → A2. Tvůj verdikt k prvnímu náhledu rodinného domu je první kontrola
   směru.
