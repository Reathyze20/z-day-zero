# Vstupy pro Tripo Multiview

Tripo z celého turnaroundu (3 postavy vedle sebe) udělá **tři modely** (ověřeno na stavbaři
2026-12-18). Do Tripa proto dáváme **každý pohled zvlášť** v režimu Multiview.

## Co tu je

Výřezy z našich konceptů v `docs/references/*_turnaround_01.png` (čtverec, bílé pozadí, ~800 px):

| Soubor | Pohled | Slot v Tripu |
|---|---|---|
| `<postava>_front.png` | zepředu | Front |
| `<postava>_back.png` | zezadu | Back |
| `<postava>_side.png` | čistý profil z boku (`babicka_zdrava` z turnaroundu, ostatní z Midjourney, srovnané na čtverec ve stejném měřítku jako front) | podle směru, viz níže |

**Slot podle směru pohledu:** postava, která kouká **doleva** (v obrázku), ukazuje svůj levý bok a patří
do slotu **Left**. Postava, která kouká **doprava**, ukazuje pravý bok a patří do slotu **Right**. Profily
z Midjourney koukají doprava, i když prompt chce „facing left“, takže jdou do Right. Nezrcadlit (přehodily
by se tašky a jiné nesymetrické detaily). `stavbar_infikovany_side.png` kouká doprava, ale šel do Left.
To je nejspíš příčina otisku chrániče kolena na lokti u `stavbar_zombie_mv.glb`.

Prostřední pohled v turnaroundech je **tříčtvrteční**, ne profil, a pro Multiview se nehodí.
Profil z boku proto dogenerujeme v Midjourney (níže). Ve slotu Right nic nebude (postavy nejsou
symetrické, zrcadlení by přehodilo tašky a podobně).

Výřezy dělá skript `crop_views.py` (scratch, mimo repo). Postavy hledá podle sloupců, které nejsou
bílé. U `babicka_zdrava` byl potřeba vyšší práh, protože stíny na zemi spojují postavy.

## Midjourney: profil z boku

1. Nahraj `<postava>_front.png` do Midjourney a použij ho jako **Omni Reference** (`--oref`) a zároveň
   jako **Style Reference** (`--sref`).
2. Vlož prompt a za `[POPIS]` dosaď popis postavy z tabulky níže.
3. Vyber variantu, kde postava kouká **čistě doleva** (je vidět jen jedno oko a jedna ruka zakrývá
   tělo) a kde sedí oblečení a barvy. Udělej Upscale a ulož ji sem jako `<postava>_side.png`.

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: [POPIS], low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --oref <URL front> --ow 250 --sref <URL front> --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

- `--ow` (síla Omni Reference): 250 je střed. Když se oblečení liší od konceptu, zvyš na 400. Když
  postava odmítá stát z profilu, sniž na 150.
- `--oref` funguje ve verzi 7. Když máš jinou verzi, použij její obdobu „character reference“.
- Když Midjourney tvrdohlavě vrací tříčtvrteční pohled, přidej na začátek `side view, profile, 90 degrees,`.

### Popisy postav (`[POPIS]`)

| Postava | Popis |
|---|---|
| `stavbar_infikovany` | bulky middle-aged zombie construction worker, green-grey skin, grey moustache, bald, hunched, torn orange hi-vis vest with grey reflective stripes over a dark navy work jacket with lapels, light shirt, grey work trousers, ochre knee pads with straps, brown work boots, blood stains |
| `stavbar_zdravy` | bulky middle-aged construction worker, grey moustache, short grey hair, orange hi-vis vest with grey reflective stripes over a dark navy work jacket, grey work trousers with dark knee pads, brown work boots |
| `babicka_zdrava` | elderly woman, curly grey hair, glasses, light grey cardigan over an orange floral blouse, long brown skirt, beige socks, brown shoes |
| `babicka_infikovana` | elderly zombie woman, green-grey skin, messy grey hair, torn light cardigan over a floral blouse, long brown skirt, blood stains |
| `pokladni_zdrava` | young female supermarket cashier, blonde ponytail, red vest with name tag over white shirt, black trousers, black shoes |
| `pokladni_infikovana` | young zombie female supermarket cashier, green skin, messy blonde ponytail, torn red vest over dirty shirt, black trousers, blood stains |
| `postava_zdrava` | young man, dark short hair, light grey hoodie, blue jeans, white sneakers |
| `infikovany` | young zombie man, green-grey skin, dark messy hair, dirty light grey hoodie, torn blue jeans, sneakers, blood stains |
| `zachranarka_zdrava` | young female paramedic, dark hair in a bun, red paramedic jacket with reflective stripes, crossbody bag, dark trousers, black boots |
| `zachranarka_infikovana` | young zombie female paramedic, green-grey skin, messy dark hair, torn red paramedic jacket with reflective stripes, crossbody bag, dark trousers, black boots, blood stains |

Popisy jsou podle náhledů konceptů. Když něco nesedí, oprav to tady.

## Hotové prompty ke zkopírování

Ve webovém Midjourney přetáhni `<postava>_front.png` do pole promptu a v nabídce obrázku ho označ jako
**Omni Reference** i **Style Reference**, takže `--oref` a `--sref` se do textu psát nemusí. Pak vlož prompt.
`babicka_zdrava` tu chybí, protože profil už má.

**stavbar_infikovany** → ulož jako `stavbar_infikovany_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: bulky middle-aged zombie construction worker, green-grey skin, grey moustache, bald, hunched, torn orange hi-vis vest with grey reflective stripes over a dark navy work jacket with lapels, light shirt, grey work trousers, ochre knee pads with straps, brown work boots, blood stains, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**stavbar_zdravy** → ulož jako `stavbar_zdravy_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: bulky middle-aged construction worker, grey moustache, short grey hair, orange hi-vis vest with grey reflective stripes over a dark navy work jacket, grey work trousers with dark knee pads, brown work boots, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**babicka_infikovana** → ulož jako `babicka_infikovana_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: elderly zombie woman, green-grey skin, messy grey hair, torn light cardigan over a floral blouse, long brown skirt, blood stains, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**pokladni_zdrava** → ulož jako `pokladni_zdrava_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: young female supermarket cashier, blonde ponytail, red vest with name tag over white shirt, black trousers, black shoes, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**pokladni_infikovana** → ulož jako `pokladni_infikovana_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: young zombie female supermarket cashier, green skin, messy blonde ponytail, torn red vest over dirty shirt, black trousers, blood stains, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**postava_zdrava** → ulož jako `postava_zdrava_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: young man, dark short hair, light grey hoodie, blue jeans, white sneakers, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**infikovany** → ulož jako `infikovany_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: young zombie man, green-grey skin, dark messy hair, dirty light grey hoodie, torn blue jeans, sneakers, blood stains, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**zachranarka_zdrava** → ulož jako `zachranarka_zdrava_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: young female paramedic, dark hair in a bun, red paramedic jacket with reflective stripes, crossbody bag, dark trousers, black boots, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

**zachranarka_infikovana** → ulož jako `zachranarka_infikovana_side.png`

```
full body character, strict side profile view, facing left, orthographic view, same character as reference: young zombie female paramedic, green-grey skin, messy dark hair, torn red paramedic jacket with reflective stripes, crossbody bag, dark trousers, black boots, blood stains, low-poly faceted 3D game character, flat colored polygons, standing upright, arms hanging naturally at the sides, whole figure visible from head to feet, plain pure white background, even soft studio lighting, single character, centered --ow 250 --ar 2:3 --v 7 --no three-quarter view, perspective, cast shadow, ground shadow, multiple characters, text, turnaround sheet
```

## Tripo

Režim **Multiview**: Front = `_front.png`, Back = `_back.png`, Left = `_side.png`, Right nech prázdné.
Před exportem **počkej na dokončení textury**. Export: GLB, Pack UV vypnuté, velikost neměnit,
uložit jako `art/source/tripo/<postava>.glb` a zapsat do tabulky v `../README.md`.
