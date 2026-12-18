# Art style

## Základ

- **Low-poly, flat shading, žádné ručně malované textury.**
- Všechny modely používají **jednu sdílenou paletu** `art/palette/palette.png`
  (16×16 px políček). Barva plochy = UV souřadnice ukazující do středu políčka.
- Nové barvy přidávej do `art/palette/palette.json`, ne natvrdo do modelů.
  Pozice existujících barev neměň – posunul by se tím vzhled všech modelů.

## Vizuální cíl (kotva)

Kotva: `docs/references/00_style_anchor.png` (jen interní podklad). Izometrická
„miniatura“: tilt-shift (ostrý pás kolem hráče, rozmazané okraje), teplé nízké
slunce s dlouhými měkkými stíny, chladnější stíny, jemný bloom.

- **Prostředí je současnost** (po roce 2010), ne minulý režim: zateplené
  paneláky v pastelových barvách (okr, cihlová, modrošedá, zelená) s kontrastními
  barevnými výplněmi balkonů, moderní auta (jen statická kulisa, v pilotu nejezdí),
  stříšky nad vchody, cihlově oranžové komíny a strojovny na střeše.
- Fasáda se čte z výšky: panelové spáry, lodžie i na čelní straně, výrazná silueta střechy.
- Nastavení prostředí: `game/scenes/lookdev/` + preset `game/presets/lookdev.json` (F1).
- Kotva ukazuje i prvky mimo styl (auta z 80. let, policejní lada): berou se jen
  kompozice, světlo a barevnost, ne doba.

## Měřítko a orientace

- 1 jednotka = 1 metr. Hráč je vysoký 1,8 m.
- Osa nahoru: Blender `Z`, Godot `Y` (export glTF to převádí sám).
- Počátek (origin) modelu: na zemi, uprostřed půdorysu.
- Panelákové patro: 2,8 m. Okno: 1,5 × 1,5 m. Dveře: 1 × 2,1 m.

## Rozpočet polygonů (orientační)

| Typ | Trojúhelníky |
|---|---|
| Drobná rekvizita (konzerva, láhev) | < 100 |
| Nábytek, popelnice | < 500 |
| Auto | < 1 500 |
| Postava, zombie | < 4 000 (2026-12-18, ve hře rozhoduje silueta a čisté barevné plochy) |
| Budova | < 5 000 |

## Pojmenování

- Asset v `art/assets.toml`: `snake_case`, např. `panelak_8p`, `popelnice_zelena`.
- Výstup: `game/assets/models/<jmeno>.glb`.
- Ručně dělané zdroje: `art/source/<jmeno>.blend`.

## Generované vs. ruční

1. Co jde popsat parametry (budovy, ploty, regály, silnice), dělá **generátor** v Pythonu.
2. Co je organické nebo jedinečné (postavy, nábytek s charakterem), se **modeluje ručně** v Blenderu.
3. Generativní AI modely (Tripo apod.): u **postav a zombie** jako základní tvar z našich konceptů,
   vždy s úpravou týmem; jinak jen dočasné placeholdery `tmp_*` – viz ADR 0002 (změna 2026-12-18).
