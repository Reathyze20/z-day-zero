# Reference

Obrázky, podle kterých posuzujeme vzhled generovaných modelů. Jsou to **jen interní
podklad**: do hry nejdou a necommitují se jako assety (autorská práva zůstávají jejich
autorům). Čte je `asset-reviewer`.

## Pojmenování

`<asset nebo kategorie>_<popis>.jpg`, malá písmena bez diakritiky, slova spojená `-`.

| Soubor | Význam |
|---|---|
| `panelak_fasada-zepredu.jpg` | reference konkrétního assetu (`panelak_8p` → `panelak`) |
| `panelak_strecha-kominy.jpg` | detail téhož assetu |
| `popelnice_zelena-detail.jpg` | jiný asset |
| `00_style_anchor.png` | vizuální kotva celé hry (platí pro všechny assety i prostředí) |
| `obecne_low-poly-styl.jpg` | kategorie (styl, paleta, měřítko), platí pro všechny |

Reviewer hledá reference podle prefixu: první část jména assetu před `_` + prefix `obecne_`.
Např. pro `panelak_8p` bere `panelak_*` a `obecne_*`.

### Aktuální mapování (concepty z Midjourney mají vlastní jména)

Dokud se soubory nepřejmenují, platí tato mapa. Kdo reviewera volá, **předá mu prefixy
v zadání** (`/asset`, tech-artist, producent):

| Asset | Reference |
|---|---|
| `panelak_*`, `kiosk_*`, `obchod_*`, zastávka, hřiště | `sidliste_*`, `00_style_anchor.png` |
| `rodinny_dum_*`, `garaz_*`, `kulna_*`, ploty, stromy, zahrady | `domy_*`, `00_style_anchor.png` |
| cokoli | `reathyze_*` (originální výstupy z Midjourney, širší záběry) |

## Pravidla

- Formát JPG, nejdelší strana do ~1600 px.
- Jeden obrázek = jeden záměr (fasáda, střecha, detail), ne koláž.
- Žádná reference není povinná: když chybí, reviewer posuzuje jen podle `docs/art-style.md`.
