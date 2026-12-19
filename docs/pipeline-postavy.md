# Pipeline postav: člověk a jeho zombie

Platí od 2026-12-19 (rozhodnutí v `docs/decisions/log.md`). Navazuje na `art-style.md`,
ADR 0002 (změna 2026-12-18) a `docs/design/animace.md`.

## Základní pravidlo: jedna postava = dva modely

Každý obyvatel města existuje dvakrát: **před proměnou** (člověk) a **po proměně** (zombie).
Hra potřebuje obě verze: lidé utíkají při eskalaci, soused se před hráčem promění,
a hráč sám je člověk, který se po kousnutí promění taky.

| | Člověk (`<postava>_clovek`) | Zombie (`<postava>_zombie`) |
|---|---|---|
| Odkud | Tripo ze zdravého konceptu | stejná síť upravená v ZBrushi |
| Síť | po ZRemesheru pevná topologie | **stejné vrcholy ve stejném pořadí** |
| Kostra a váhy | `zdz_rig` | stejné (sdílí je s člověkem) |
| Barvy | polygroupy = barvy palety | přebarvené plochy (kůže, roztržené oblečení), oči |
| Tvar | zdravý postoj | změny tvaru jako vrstva (Layer/Morph) |
| Animace | sada člověka | sada zombie |

Proč stejná topologie:
- váhy kostí se dělají jednou a platí pro obě verze;
- build to vynucuje: když se počet nebo pořadí vrcholů liší, skončí chybou;
- proměna ve hře může plynule přejít z člověka na zombie (viz níže);
- z jedné generace v Tripu vzniknou dva modely, kredity se platí jednou.

## Linka A: model

1. **Koncept** zdravé verze (Midjourney, fáze 2: 8 postav).
2. **Tripo**: z konceptu model člověka. Jen na placeném plánu a jako **private** model (licence).
   Kolik kreditů to stojí, se hlásí předem a dávku schvaluje režisér.
3. **Příprava pro ZBrush**: `python tools/zbrush_prep.py` → `art/source/zbrush/<postava>_vstup.obj`
   (polygroupy a barvy z palety). Postup je v `art/source/zbrush/README.md`.
4. **ZBrush (režisér)**: Dynamesh → úprava → polygroupy podle dílů oblečení → ZRemesher s Keep Groups
   (~1 900 quadů) → export `<postava>_clovek.obj`.
5. **Zombie v ZBrushi (režisér)**: na STEJNÉ síti, už bez změny topologie. Přebarvení ploch,
   úpravy tvaru ve vrstvě → export `<postava>_zombie.obj`.
6. **Build**: generátor `zbrush_postava` udělá z obou OBJ `.glb` se `zdz_rig`, váhami a očima
   (zelená záře jen u zombie) → náhled → verdikt v review boardu.

Textury ani UV nejsou potřeba. Barva = barva plochy z palety (fasetovaný styl).

## Linka B: animace

Animace se nedělají pro postavu, ale pro **kostru `zdz_rig`**. Každý klip tedy funguje na všech
postavách. Postavy se mezi sebou liší měřítky kostí a variantami chůze (kulhání), ne vlastními klipy.

**Základní sadu dostane každá postava automaticky při buildu**, nikdo ji neanimuje ručně pro každou
postavu zvlášť. Generátor `zbrush_postava` (`add_clips`) připojí:
- k `<postava>_clovek`: `idle`, `walk`, `run`, `sneak` (sdílené s hráčem, `postava_hrac.gait_clips`);
- k `<postava>_zombie`: celou sadu zombie (`zdz_rig.add_zombie_clips`), včetně pádů, zapotácení
  a vstávání. Postava s vlastní chůzí (stavbař a kulhání) si přidá jen parametry, ne nové klipy.

Plná sada, ke které se míří:

| Sada člověka | Sada zombie |
|---|---|
| `idle`, `walk`, `run` (panický útěk), `sneak` (hráč) | `idle`, `shamble`, `chase`, `burst` |
| ohlédnutí, zakopnutí, pád při kousnutí | výpad a chycení, krmení |
| ležení při proměně (záchvaty) | zapotácení, pád z více směrů, vstávání |

**Proměna** je most mezi sadami: člověk padne (klip člověka), leží a třese se, pak vstane už jako
zombie (vstávání zombie). Výměna modelu proběhne, když postava leží na zemi.
Protože obě verze mají stejné vrcholy, jde místo výměny použít i plynulý přechod tvaru (blend shape).
Barvy přechodem neprojdou, ty se vymění najednou. Technickou volbu dělá tým až při stavbě proměny.

Odkud se klipy berou:
- **Tripo text-to-motion** (Mixamo kostra) → retarget na `zdz_rig` nástrojem z větve
  `exp/retarget-mixamo`. Běžný pohyb člověka zvládá Tripo dobře sám, protože je trénovaný na běžném
  mocapu. U zombie musí prompt začínat „Zombie walk.“ a přehánět úhly.
- **Ruční klíčování** (režisér se učí animovat) v Blenderu přes ovládací rig nad `zdz_rig`.
- **Procedurální** klipy z generátoru (`GaitSpec`, `zdz_rig.py`). Dnes je jich většina.

Všechny klipy musí splnit pravidla 38–58 z `docs/design/animace.md`: navazování ve styčných pózách,
klouzání chodidla ≤ 0,15 m na krok a kontrolu švů v `check_characters.py`.

## Pojmenování

- Modely: `<postava>_clovek.glb`, `<postava>_zombie.glb`. Pilot se stavbařem: `stavbar_zb_*`.
- Zdroje: `art/source/tripo/` (koncepty, raw glb mimo git), `art/source/zbrush/` (OBJ vstupy a exporty),
  `art/source/tripo/motion/` (zdrojové klipy z Tripa).
- Klipy: jméno podle akce, zdroj v příponě jen u srovnávacích pokusů (`walk_tripo`).

## Licence

- Z Tripa se do hry dostane jen to, co vzniklo na placeném plánu jako private model.
- Zombie verze je odvozená z modelu člověka, licence se tedy řídí původním modelem z Tripa.
- Než se koupí plán, ověřit podmínky v tripo3d.ai/terms (sekce 5.2) a zjistit, na jakém plánu
  vznikly dosavadní modely.
