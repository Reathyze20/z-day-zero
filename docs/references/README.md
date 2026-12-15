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

## Pravidla

- Formát JPG, nejdelší strana do ~1600 px.
- Jeden obrázek = jeden záměr (fasáda, střecha, detail), ne koláž.
- Žádná reference není povinná: když chybí, reviewer posuzuje jen podle `docs/art-style.md`.
