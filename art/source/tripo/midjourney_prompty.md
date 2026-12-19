# Zadání pro agenta: koncepty zombie v Midjourney

Cíl: najít **různé siluety zombie** pro hru Z Day Zero (zombie survival shora, české městečko,
low-poly fasetový styl). Z vybraných konceptů pak tým udělá 3D modely v Tripu (zbývá ~2 000
kreditů, proto do Tripa půjdou jen nejlepší a navzájem nejodlišnější siluety).

Pracuje se ve **dvou fázích**. Fáze 1 je hotová (2026-12-19, výsledky v `docs/references/koncept_sestava_*`).
**Teď děláš jen fázi 2** (níže), fázi 1 už neopakuj.

## Pravidla (šetři úlohy)

- **Fáze 1 = přesně 4 úlohy** (prompty 1A, 1B, 2A, 2B níže), každá jednou. Nic negeneruj navíc,
  žádné variace, reroll ani upscale. Úloha s mřížkou 4 obrázků × 5 postav dá ~20 návrhů.
- Režim **Relax**, pokud ho účet má. Draft mode, pokud ho verze nabízí, se nepoužívá: kvalita
  musí stačit na posouzení siluety.
- **Style reference:** v každém promptu nahraď `<SREF>` adresou obrázku konceptu stavbaře.
  Na webu Midjourney je to úloha s Job ID `d0afc70a-a26d-43bf-853b-6a8e8ac40be9`. Když ji nenajdeš,
  nahraj jako style reference soubor `docs/references/stavbar_infikovany_turnaround_01.png`.
  Když nejde ani jedno, smaž `--sref <SREF>` a pokračuj.
- Prompt neupravuj. Když Midjourney prompt odmítne (moderace), napiš to do zprávy a pokračuj dalším.
- **Tripo nepoužívej.** Žádné kredity Tripa v této práci.

## Kam ukládat

- Všechny 4 obrázky každé mřížky ulož do `docs/references/` jako
  `koncept_sestava_<id>_<1-4>.png`, např. `koncept_sestava_1A_3.png`.
- Ukládej původní PNG z Midjourney (v metadatech je prompt a Job ID, nemazat je).
- Necommituj, nic jiného v repu neměň. Revizi uděláme my.

## Zpráva na konci

Tabulka: id promptu, Job ID, uložené soubory, poznámka (co se nepovedlo, např. postavy splynuly,
chybí pátá postava, je tam text). Max 10 řádků.

---

## Fáze 1: sestavy (prohledávání)

### 1A: parta stavbařů

```
low poly 3D character lineup, five different zombie construction workers standing side by side, front view, same scale, A-pose, empty hands, stylized low poly game character render from Blender, visible flat triangular facets, flat shaded polygons, solid color per face, no textures, realistic adult proportions, normal sized head, ashen grey-green skin, dark sunken eyes, hunched shoulders, each one a clearly different body type and outfit: short stocky man in a white hard hat and blue bib overalls, tall thin young man in a grey hoodie and yellow hi-vis vest, heavy man with a big belly in a dirty sleeveless undershirt and work trousers, old man in a knitted beanie and green work jacket with a tool belt, wiry man in an orange rain jacket and rubber boots, flat even studio lighting, pure white background --no text, logos, watermark, photorealistic, detailed textures, chibi, cartoon, gore, tools in hands, weapons --ar 16:9 --raw --v 9 --sref <SREF>
```

### 1B: parta stavbařů, jiné postavy

```
low poly 3D character lineup, five different zombie construction workers standing side by side, front view, same scale, A-pose, empty hands, stylized low poly game character render from Blender, visible flat triangular facets, flat shaded polygons, solid color per face, no textures, realistic adult proportions, normal sized head, ashen grey-green skin, dark sunken eyes, hunched shoulders, each one a clearly different body type and outfit: bald muscular welder in a leather apron with goggles on the forehead, skinny bricklayer in a folded newspaper hat and a stained white t-shirt, broad shouldered foreman in a red hard hat and a padded winter jacket, short young apprentice in a baseball cap and baggy cargo pants, tall gaunt man in a dusty grey work coat and a flat cap, flat even studio lighting, pure white background --no text, logos, watermark, photorealistic, detailed textures, chibi, cartoon, gore, tools in hands, weapons --ar 16:9 --raw --v 9 --sref <SREF>
```

### 2A: obyvatelé městečka

```
low poly 3D character lineup, five different zombie townspeople of a small Czech town standing side by side, front view, same scale, A-pose, empty hands, stylized low poly game character render from Blender, visible flat triangular facets, flat shaded polygons, solid color per face, no textures, realistic adult proportions, normal sized head, ashen grey-green skin, dark sunken eyes, hunched shoulders, each one a clearly different body type and outfit: old man in a shiny retro shell tracksuit, tall teenager in a puffy parka with the hood down, plump butcher in a white apron and rubber boots, thin office clerk in a cheap suit with a loose tie, postwoman in a uniform jacket with a shoulder bag, flat even studio lighting, pure white background --no text, logos, watermark, photorealistic, detailed textures, chibi, cartoon, gore, children, weapons --ar 16:9 --raw --v 9 --sref <SREF>
```

### 2B: obyvatelé městečka, jiné postavy

```
low poly 3D character lineup, five different zombie townspeople of a small Czech town standing side by side, front view, same scale, A-pose, empty hands, stylized low poly game character render from Blender, visible flat triangular facets, flat shaded polygons, solid color per face, no textures, realistic adult proportions, normal sized head, ashen grey-green skin, dark sunken eyes, hunched shoulders, each one a clearly different body type and outfit: heavy woman in a floral house dress and slippers, wiry old man in a fishing vest and a bucket hat, young woman in a long winter coat and a knitted scarf, bulky man in a leather jacket and jeans, nurse in a white uniform and white clogs, flat even studio lighting, pure white background --no text, logos, watermark, photorealistic, detailed textures, chibi, cartoon, gore, children, weapons --ar 16:9 --raw --v 9 --sref <SREF>
```

---

## Fáze 2: turnaround vybraných postav ve ZDRAVÉ verzi (dělat teď)

Režisér vybral ze sestav 8 postav (2026-12-19). Generují se jako **zdraví lidé**: z Tripa vznikne
zdravý model a zombie z něj udělá režisér v ZBrushi (stejná síť, jiné barvy a drobné úpravy tvaru).
Zombie koncepty ze sestav slouží jen jako předloha siluety.

Pravidla:

- **Přesně 8 úloh**, každá jednou, žádné variace, reroll ani upscale. Účet nemá Relax, jede se ve Fast.
- **Style reference:** nahraj jako style reference soubor `docs/references/stavbar_zdravy_turnaround_01.png`
  (zdravý stavbař, ne zombie koncept, jinak by táhl šedozelenou kůži). Když nejde, smaž `--sref <SREF>`.
- V promptu nahraď jen `<POPIS>` textem z tabulky, nic jiného neupravuj.
- Z mřížky 4 obrázků ulož **všechny 4** jako `docs/references/<id>_turnaround_0<1-4>.png`.
  Nejlepší vybereme při revizi.
- Tripo nepoužívej, necommituj, nic jiného v repu neměň.

| id | předloha ve sestavě | `<POPIS>` |
|---|---|---|
| `bricha_zdravy` | 1A, 3. postava | a heavy middle-aged man with a big belly in a sleeveless white undershirt and grey work trousers |
| `vousac_zdravy` | 1A, 4. postava | an old bearded man in a knitted beanie and a green work jacket with a tool belt |
| `plastenka_zdravy` | 1A, 5. postava | a wiry man in an orange rain jacket and rubber boots |
| `reznik_zdravy` | 2A, 3. postava | a plump butcher in a white apron over work clothes and rubber boots |
| `zena_saty_zdrava` | 2B, 1. postava | a heavy older woman in a floral house dress and slippers |
| `rybar_zdravy` | 2B, 2. postava | a wiry old man in a fishing vest and a bucket hat |
| `sestra_zdrava` | 2B, 5. postava | a nurse in a white uniform and white clogs |
| `kozena_bunda_zdravy` | 2B, 4. postava | a bulky man in a leather jacket and jeans |

```
low poly 3D character model sheet, stylized low poly game character render from Blender, visible flat triangular facets, flat shaded polygons, solid color per face, no textures, realistic adult proportions, normal sized head, ordinary healthy person from a small Czech town, <POPIS>, natural skin tone, clean undamaged clothes, neutral calm expression, upright relaxed posture, orthographic front view and back view side by side at the same scale, A-pose with arms slightly away from the body, empty hands, flat even studio lighting, no perspective, pure white background, turnaround reference for 3D modeling --no text, logos, watermark, photorealistic, realistic skin, fabric wrinkles, detailed textures, tilt-shift, blur, zombie, blood, wounds, torn clothes, side view --ar 16:9 --raw --v 9 --sref <SREF>
```

Zpráva na konci: tabulka id, Job ID, uložené soubory, poznámka (co nesedí: postava ve zombie
podobě, chybí zadní pohled, jiné oblečení než v popisu, šedé pozadí). Max 12 řádků.

Výřezy pohledů a Tripo dělá tým (viz `vstupy/README.md`), kredity Tripa hlásí předem.

## Podle čeho budeme revidovat (pro informaci)

- Silueta shora a ze 3/4: postava, pokrývka hlavy, tvar oblečení, co trčí z obrysu. Barvy ne,
  ty přebarvujeme v pipeline podle palety zdarma.
- Fasetový styl stejný jako u stavbaře, normální proporce, nic v rukou.
- Do Tripa jen navzájem odlišné siluety: z jednoho modelu uděláme barvami, měřítky kostí
  a kulháním několik lidí.
