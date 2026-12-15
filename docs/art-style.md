# Art style

## Základ

- **Low-poly, flat shading, žádné ručně malované textury.**
- Všechny modely používají **jednu sdílenou paletu** `art/palette/palette.png`
  (16×16 px políček). Barva plochy = UV souřadnice ukazující do středu políčka.
- Nové barvy přidávej do `art/palette/palette.json`, ne natvrdo do modelů.
  Pozice existujících barev neměň – posunul by se tím vzhled všech modelů.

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
| Postava | < 2 000 |
| Budova | < 5 000 |

## Pojmenování

- Asset v `art/assets.toml`: `snake_case`, např. `panelak_8p`, `popelnice_zelena`.
- Výstup: `game/assets/models/<jmeno>.glb`.
- Ručně dělané zdroje: `art/source/<jmeno>.blend`.

## Generované vs. ruční

1. Co jde popsat parametry (budovy, ploty, regály, silnice), dělá **generátor** v Pythonu.
2. Co je organické nebo jedinečné (postavy, nábytek s charakterem), se **modeluje ručně** v Blenderu.
3. Generativní AI modely (Tripo apod.) jen jako dočasné placeholdery – viz ADR 0002.
