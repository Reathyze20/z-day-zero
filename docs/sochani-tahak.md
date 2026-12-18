# Sochání v Blenderu: tahák na jednu stránku

Tomáš jen sochá. Všechno ostatní (topologie, UV, kostra, váhy, export do hry) dělá tým skriptem.

## Start

1. Otevři `art/templates/sochani_muz.blend` (1,8 m) nebo `sochani_zena.blend` (1,64 m).
2. **Hned ulož pod novým jménem** (Ctrl+Shift+S) do `art/source/sochy/<postava>.blend`.
3. Šablona se otevře rovnou v režimu sochání, symetrie X je zapnutá.

Vpravo stojí `Telo` (to sochej), vlevo `Fasety_nahled`, živý náhled low-poly vzhledu
(~3 000 trojúhelníků). Po každém tahu se sám přepočítá. Vlevo vedle sochy je měřítko po 10 cm.

## Pohled (pero)

| Akce | Ovládání |
|---|---|
| otáčet | **Alt + tah perem** (nebo tah za kolečko os vpravo nahoře) |
| posouvat | Shift + Alt + tah |
| zoom | Ctrl + Alt + tah, nebo kolečko myši |
| zaměřit na model | Numpad `.` (View → Frame Selected) |
| pohled zepředu / z boku | Numpad 1 / Numpad 3 (Ctrl = z druhé strany) |
| **jak to vypadá ve hře** | Numpad 0 = herní kamera 18 m; jiná kamera: vyber ji v Outlineru a Ctrl+Numpad 0 |

Otáčí se kolem místa posledního tahu, zoom míří k peru (nastaveno v předvolbách).

## Štětec

| Akce | Ovládání |
|---|---|
| velikost / síla | **F** / **Shift+F**, táhni a klikni |
| obrácený tah (ubrat) | podrž **Ctrl** |
| vyhladit | podrž **Shift** |
| zpět / znovu | Ctrl+Z / Ctrl+Shift+Z (64 kroků) |
| klidnější čára | Nástroj vpravo → Stroke → **Stabilize Stroke** |
| přepočítat síť (jako DynaMesh) | **Ctrl+R** (hustota 1 cm) |

Štětce vybíráš v pruhu štětců nahoře nebo v panelu vlevo.

## ZBrush → Blender

| ZBrush | Blender |
|---|---|
| Move | Grab (Elastic Grab, Snake Hook) |
| Standard | Draw |
| ClayBuildup | Clay Strips |
| DamStandard | Draw Sharp, Crease |
| hPolish, TrimDynamic | **Flatten, Scrape, Fill** (hlavní štětce pro fasety) |
| ClipCurve, TrimCurve | Box Trim, Line Project |
| DynaMesh | Voxel Remesh (Ctrl+R) |
| Mask + Extract | Mask štětec → Mask → **Mask Extract** (oblečení z těla) |
| Decimation Master | dělá tým; náhled = `Fasety_nahled` |

## Jak sochat pro náš styl

- Ve hře má postava 40–190 px. Rozhoduje **silueta a velké plochy**, ne póry a vrásky.
- Kontroluj `Fasety_nahled` a herní kameru (Numpad 0) častěji než detail zblízka.
- Fasety dělej plochými štětci (Flatten, Scrape, Box Trim). Jemné rýhy v náhledu zmizí.
- Oblečení: namaluj masku na těle → Mask Extract → tloušťka 1–2 cm → dál sochej jako nový díl.
- A-pózu neměň (ruce od těla, nohy rovně), jinak nesedne kostra.

## Hotovo? Řekni týmu

Ulož `.blend` a napiš „socha <postava> hotová“. Tým udělá low-poly verzi, barvy, kostru a import do hry
a vrátí náhled ze hry.

Nech Blender otevřený: přes Blender MCP (ADR 0007) tým sochu uvidí přímo v tvém okně, vyfotí ji
z herní kamery a ukáže ti výsledek. Upravuje jen kopii, tvoje socha zůstane, jak jsi ji uložil.

## Nastavení tabletu

Blender už je nastavený skriptem `art/blender/setup/tablet_prefs.py` (Alt+pero otáčí, Auto Depth,
zoom k peru, 64 kroků zpět, zálohy). Ručně zbývá ovladač Wacom:

- **Spodní tlačítko pera** = Middle Click (otáčení, v Blenderu podrž a táhni), **horní** = Right Click.
- **Mapování**: jen na monitor s Blenderem, zapnout „Force Proportions“ (jinak je kruh na tabletu elipsa).
- **Windows Ink**: když ťuknutí s podržením otevírá kontextové menu, vypni v nastavení Windows
  „Pero a Windows Ink → stisknutí a podržení pro pravé kliknutí“. Když přítlak nefunguje vůbec,
  v Blenderu přepni Edit → Preferences → Input → Tablet API na **Wintab**.
- **Ovladač pro Intuos Pro PTH-651** (1. generace z roku 2013): nejnovější ovladač Wacom ho už
  nepodporuje. Nejdřív odinstaluj současný ovladač Wacom, pak nainstaluj starší verzi
  ze stránky podpory Wacom (*Legacy drivers*). Wacom pro tento model uvádí **6.4.4-3**,
  uživatelé hlásí funkční i **6.4.9**. Pak zakaž automatickou aktualizaci ovladače, jinak se
  přepíše na novou verzi a tablet zase přestane fungovat.
- **ExpressKeys** (8 tlačítek vedle kolečka, shora dolů):

  | Tlačítko | Akce | Proč |
  |---|---|---|
  | 1 | Ctrl+Z | zpět |
  | 2 | Ctrl+Shift+Z | znovu |
  | 3 | Shift (podržet) | vyhlazování |
  | 4 | Ctrl (podržet) | obrácený štětec |
  | 5 | F | velikost štětce |
  | 6 | Shift+F | síla štětce |
  | 7 | Numpad 0 | herní kamera |
  | 8 | Ctrl+R | Remesh |

- **Touch Ring** (dotykové kolečko): režim 1 = zoom (Ctrl+Alt + tah perem tím odpadne),
  režim 2 = velikost štětce (klávesy `[` a `]`). Dotykové ovládání plochy (Touch) vypni, jinak
  ruka položená na tabletu posouvá kurzor.
- **Ověř přítlak**: štětec Draw a tah od jemného ke silnému. Čára se musí rozšiřovat.
  Když ne, zapni u štětce ikonu přítlaku vedle Radius a Strength.
