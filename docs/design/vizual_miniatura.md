# Plán: vizuální milník „živá miniatura“ (po 0.1.0)

> **Stav:** plán na později, neschválený ke stavbě. Platí pravidlo „nejdřív zábava“: do 0.1.0
> nic z toho nevzniká. Až milník přijde, projde normálně `/zadani` → schválení → `/postav`.
> Vznik: rozhovor s režisérem 2026-12-18.

## Cíl

Hra má i v low-poly působit živě, ne jednoduše: jako nasvícená malovaná miniatura městečka.
Reference (interní, nálada): `docs/references/00_style_anchor.png`,
`miniatura_vesnice_01.png` (světlo, hustota, barevnost), `miniatura_promena_01.png`
(postava a fáze proměny). Bere se světlo, kompozice, hustota a čitelnost, ne fotorealismus.

## Z čeho se ten dojem skládá (a kdo ho dělá)

| Vrstva | Podíl dojmu | Kdo | Odhad |
|---|---|---|---|
| 1. Světlo a kamera | ~40 % | tým (kód) | 1–2 kola |
| 2. Povrch materiálů | ~25 % | tým (shader + generátory) | 2–3 kola |
| 3. Hustota a vrstvení | ~25 % | tým (generátory + pravidla) | 10–15 kol |
| 4. Postavy | ~10 % plochy, hodně citu | režisér (ZBrush) + tým | tým 3–5 kol + ruční práce |

Pořadí kroků = pořadí v tabulce: nejvíc efektu za nejmíň práce napřed, ruční práce nakonec.
Každý krok končí screenshotem ze **stejné kamery a místa** vedle reference na review boardu
a verdiktem Schválit / Přepracovat.

## 1. Světlo a kamera

- `DirectionalLight3D` nízko (elevace ~20–30°), teplá barva, měkké stíny (úhlová velikost
  slunce / rozmazání stínu), stíny dlouhé.
- `Environment`: chladnější ambient z nebe (stíny do modra), SSAO (tma v koutech a spárách),
  případně SSIL, jemný glow (bloom), tonemapping, barevné doladění přes LUT. LUT generuje
  skript z parametrů (žádný ručně malovaný soubor).
- Lehký teplý opar do dálky (depth fog).
- **Tilt-shift** jako vlastní post-process (CompositorEffect nebo celoobrazovkový shader):
  rozmazání podle vzdálenosti od pásu kolem hráče na obrazovce, ne podle hloubky.
  **Pravidlo čitelnosti:** dolní a boční okraje, odkud přibíhají zombie, zůstávají čitelné;
  blur hlavně nahoře (daleko). Ověřit A/B nebo botem, že hráč zombii u okraje vidí stejně brzy.
- Noc: miniatura v noci = jiná nálada (měsíc studeně, baterka a okna teple). Den/noc
  z `den_noc.md` musí fungovat s oběma.
- Vše jako `tune_*` v presetu `game/presets/lookdev.json` (F1), přenést z look-dev scény do města.

## 2. Povrch materiálů (bez ručně malovaných textur)

Jeden sdílený shader „miniatura“ pro prostředí:

- Základní barva dál z palety (UV do políčka), ať zůstane jednotný styl.
- **Detail povrchu procedurálně:** vzory tašek, cihel, omítky, asfaltu, trávy a dřeva jako
  šum / vzor v shaderu (world-space nebo triplanar, `NoiseTexture2D` generovaná Godotem),
  žádný ručně malovaný soubor.
- **Vertex colors z generátoru** (`Builder` v `art/blender/lib/zdz_common.py`):
  R = zapečené AO (tma ve spárách), G = odřené hrany (zakřivení), B = typ vzoru povrchu.
  V Blenderu to umí upéct skript (dirty vertex colors / bake), Tomáš Blender neotevírá.
- **Odstín podle seedu:** každá instance domu, plotu nebo stromu dostane malý posun odstínu
  a světlosti (instance uniform / custom data), ať dvě stejné budovy nevypadají jako kopie.
- Vítr: jemné pohupování korun stromů a keřů ve vertex shaderu (levné, hodně „živé“).

**Potřebuje rozhodnutí režiséra:** `art-style.md` teď říká „flat shading, žádné ručně malované
textury“. Procedurální detail povrchu a zapečené AO je potřeba výslovně povolit.

## 3. Hustota a vrstvení

Městečko působí živě díky stovkám drobností. Katalog ~40–60 typů, každý jako generátor
(parametry + varianty), rozpočty trojúhelníků podle `art-style.md`:

- Zahrada a dvůr: ploty (laťkový, pletivo, zděný), branky, živé ploty, záhony, skleník,
  kůlna, houpačka, trampolína, sušák na prádlo, kompost, sudy na vodu.
- Ulice: lampy, sloupy, dopravní značky, lavičky, popelnice a kontejnery, zastávka,
  zaparkovaná auta (varianty), obrubníky, kanály, poštovní schránky.
- Dům: vikýře, komíny, satelity, okapy, schody, stříšky, truhlíky, rolety.
- Zeleň: stromy (shluky low-poly koule/kužele, podzimní odstíny), keře, tráva v trsech, listí.
- Stopy událostí (navazuje na šíření): opuštěná auta s otevřenými dveřmi, rozházené věci,
  rozbitá okna, zatlučené dveře, kde zóna padla brzy, víc.

Rozmístění: tabulky „co kam patří“ podle typu místa (panelák / rodinný dům / obchod / ulice)
s vahami, seed losuje jen uvnitř pravidel. Odvozené seedy (hlavní seed + systém + id budovy),
ať změna jednoho systému nepřehází ostatní. Kontrola po generování: průchody, dosažitelnost
domova, nic ve dveřích (poučení z BUG-41).

Výkon: stejné věci přes `MultiMesh`, viditelnostní dosahy a LOD, interiéry jen u hráče.
Po každém kroku výhradní měření FPS (D6) včetně noci s baterkou; cíl a minimální HW určí
režisér před startem milníku.

## 4. Postavy

Ve výchozí kameře má postava ~85 px: čte se silueta, postoj, barva kůže, roztrhané oblečení
a pohyb, ne obličej.

- **Stavebnice:** pár typů těl (muž, žena, starší) + sada oblečení (mikina, bunda, plášť,
  montérky, reflexní vesta…). Základ v ZBrushu dělá režisér, rig, váhy, export a varianty tým
  skriptem. Postup Tripo → ZBrush → tým čeká na zápis do ADR 0002.
- **Fáze proměny** (reference `miniatura_promena_01.png`): zdravý → poraněný (obvaz) →
  krize (chytá se za hlavu, potácí se) → proměna (shrbení, šedá kůže) → infikovaný (výpad,
  skok). Dělá se kombinací:
  - póz a animací (tým),
  - parametru materiálu „nákaza 0–1“: odstín kůže, žilky, krev (tým, shader),
  - variant oblečení roztržené / celé (výměna dílu stavebnice).
  Navazuje na `infikovany.md` a `promena_a_utek.md`; fáze musí být čitelné i z výšky.
- Barvy postav: polypaint ze ZBrushe zapečený do malé textury (atlas). **Potřebuje stejné
  rozhodnutí jako bod 2** (povolit texturu u postav).

## Rozhodnutí, která režisér udělá před startem

1. Úprava `art-style.md`: povolit procedurální detail povrchu, zapečené AO a texturu u postav.
2. Zápis postupu postav (Tripo → ZBrush → tým) do ADR 0002.
3. Výkonový cíl (FPS, minimální HW).
4. Pořadí: celý milník najednou, nebo světlo hned po 0.1.0 a zbytek průběžně.

## Rizika

- **Čitelnost vs. krása:** tilt-shift, opar a hustota propů nesmí schovat zombie (pilíř 2).
  Každý krok ověřit hraním, ne jen screenshotem.
- **Výkon:** stovky propů + měkké stíny + post-process ve velkém městě.
- **Jednotnost:** jedna paleta, jeden shader, jedno světlo; nic „odjinud“.
- **Ruční práce** u postav je úzké hrdlo: stavebnice místo unikátních postav.


## Nástroje a pluginy (kandidáti, neschváleno)

Rozhodne se po look-dev pokusu (log 2026-12-18). Každý plugin jen se schválením režiséra a ADR.

| Vrstva | Kandidát | Licence | Poznámka |
|---|---|---|---|
| hustota | [ProtonScatter](https://github.com/HungryProton/scatter) | MIT | editorový nástroj, vhodný na ověření hustoty v look-dev; rozmístění ze seedu za běhu vlastní |
| hustota | [ScatterShot](https://godotengine.org/asset-library/asset/4566) | viz stránka | alternativa |
| povrch | [Material Maker](https://www.materialmaker.org/) | MIT | procedurální materiály, vypéct do textur |
| post-process | [tilt-shift CC0](https://godotshaders.com/shader/tilt-shift-shader-minimal/), [Color Grading](https://store.godotengine.org/asset/rytelier/color-grading/), [GD Grader](https://bittwo.itch.io/gd-grader) | CC0 / viz stránka | jen jako vzor, vlastní shader je levný |
| obsah | Synty POLYGON (placené), Quaternius, Kenney (CC0) | různé | jen obecné drobnosti, přebarvit do palety; riziko „generického“ vzhledu, mění `art-style.md` |
| postavy | – | – | žádný plugin, ZBrush + stavebnice těl |
