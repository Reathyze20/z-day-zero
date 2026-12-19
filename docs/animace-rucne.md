# Ruční animace: kulhavá chůze stavbaře

Cíl: tvoje vlastní chůze `walk_rucni` na stavbaři. Porovnáš ji s procedurální `walk` (LIMP)
a s Tripo chůzí. Rig a scénu staví skripty, animuješ jen ty. Blender 5.3.

## 1. Otevření

```bash
python tools/anim_scene.py              # poprvé scénu připraví, pak už ji jen otevře
python tools/anim_scene.py --reset      # scéna znovu od nuly (stará se uloží do *_zaloha.blend)
python tools/anim_scene.py --refs       # znovu načíst reference (po buildu nebo sloučení Tripa)
```

Scéna je `art/source/anim/stavbar_walk.blend`. Vpravo je panel **ZDZ** (klávesa N, záložka ZDZ).
Ve scéně je i text `NAVOD` (editor Text), stručná verze tohoto návodu.

Pohled funguje jako v ZBrushi: Alt+levé tlačítko otáčí, Shift+Alt+levé posouvá, Ctrl+Alt+levé
zoomuje.

## 2. Ovladače

Klikni na tvar, G posune, R otočí, Alt+G / Alt+R vrátí do klidu.

| Tvar | Ovladač | Co dělá |
|---|---|---|
| žlutý kruh na zemi | `CTRL_root` | kořen, **jede sám** rychlostí z panelu, nesahej na něj |
| žlutý obdélník | `CTRL_body` | tělo a pánev: výška (propad, houpání), náklon, kroucení |
| modrá / červená stopa | `CTRL_foot_l` / `_r` | chodidlo, noha za ním jde sama (IK) |
| oválek u špičky | `CTRL_toe_l` / `_r` | odval přes špičku: R X záporně zvedne patu |
| kosočtverec před kolenem | `CTRL_knee_l` / `_r` | kam míří koleno |
| zelené kroužky | trup, hlava, ruce | jen otáčení (FK) |

Modrá je levá strana, červená pravá. **Chodidla jsou ve světě**, ne pod kořenem. Když noha
stojí na zemi, nehýbej s ní, tělo nad ní odjede samo. Tak chodidlo neklouže.

## 3. Klíčování cyklu

Smyčka je **dvojkrok**, výchozí 52 snímků (0,87 s) při 1 m/s, stejně jako procedurální `walk`.
Snímky jdou od 0 do 51. Snímek 52 je zase snímek 0, Ctrl+S ho dorovná sám (u chodidel o dvojkrok
dál). Délku a rychlost změníš v panelu v sekci **Krok** a tlačítkem *Nastavit krok*.

1. Jdi na snímek a nastav pózu. Pak klikni **Klíč celé pózy**: klíčuje všechny ovladače najednou.
   Klávesa I klíčuje jen vybrané.
2. Klíčové pózy pro levou nohu (první půlka, snímky 0–25):
   - **kontakt** (0): levá pata dopadá vpředu, pravá noha vzadu na špičce,
   - **dole** (~6): váha na levé, tělo nejníž, koleno pokrčené,
   - **průchod** (~13): pravá noha prochází kolem levé, tělo stoupá,
   - **nahoře** (~19): tělo nejvýš, levá pata se zvedá (odval `CTRL_toe`).
3. **Zrcadlit 1. půlku** zkopíruje pózy zrcadlově do druhé půlky (snímky 26–51).
   **Zrcadlit snímek** zrcadlí jen aktuální snímek.
4. **Kulhání**: zrcadlení dá souměrnou chůzi, kulhání uděláš až potom. Pravou nohu přepiš ve druhé
   půlce: kratší a nižší krok, delší stání, víc do strany, tělo na ní víc padá. Procedurální
   reference kulhá na pravou nohu taky, můžeš se podle ní řídit.
5. Časování doladíš v Dope Sheetu (posun klíčů) a v Graph Editoru (křivky).

## 4. Kontrola

- **Kamera** v panelu: *Hra* (pohled ze hry, 18 m), *Hra 40 m* (nejdál, kam hra oddálí),
  *Bok* (ortho z boku s pravítkem po 0,25 m), *Volně*.
- **Mřížka** na zemi má krok 0,25 m, silnější čáry po 1 m. Chodidlo na zemi musí stát na místě,
  nesmí po mřížce ujíždět. Nejlíp to uvidíš z pohledu *Hra* nebo přímo shora (numerická 7).
- **Zkontrolovat klouzání** zapeče smyčku na zkoušku a vypíše:
  - klouzání chodidel v cm (do 1 cm je v pořádku, nad 1 cm „KLOUŽE“ a u které kosti a snímků),
  - šev smyčky (skok mezi koncem a začátkem, má být blízko 0),
  - fázi průchodu.

  Úmyslné šoupání nohy po zemi (kulhavá noha) kontrola taky označí jako klouzání. Pokud ho chceš,
  ignoruj to.
- **Reference** vlevo jdou souběžně se stavbařem: modrá průhledná je procedurální `walk`, oranžová
  Tripo chůze (dokud klip `walk_tripo` v modelu není, stojí na jejím místě jen popisek).
  *Schovat reference* je vypne, šipka vedle je načte znovu z aktuálního modelu.

## 5. Do hry

**Ctrl+S** (nebo *Uložit do hry* v panelu) uloží scénu, uzavře smyčku a zapeče klip na 16 herních
kostí do `art/source/anim/stavbar_walk_rucni.json`. Pak na pozadí postaví stavbaře
(`stavbar_zombie.glb` s klipem `walk_rucni`) a náhled. Stav se ukáže dole v panelu. Terminál
není potřeba. Bez Blenderu to jde i z příkazové řádky:

```bash
python tools/anim_scene.py --bake       # jen zapéct JSON
python tools/anim_scene.py --build      # zapéct a postavit model s náhledem
```

Klip ve hře zatím nikdo nepřehrává, napojení do Godotu přijde po porovnání tří chůzí.

## 6. Útok (jednorázový klip)

Útok, výpad a podobné pohyby se nesmyčkují, takže mají vlastní scénu. Zdroj chůze se nemění.

```bash
python tools/anim_scene.py --clip lunge --frames 36     # 36 snímků = 0,6 s při 60 FPS
```

Vznikne `art/source/anim/stavbar_lunge.blend`, výstup po uložení je `stavbar_lunge_rucni.json`
(klip `lunge_rucni`, ve hře `loop = false`). Scéna nemá reference a kořen stojí (rychlost 0):
tělo posouváš ovladačem `CTRL_body` a chodidly. Snímek 0 i poslední snímek jsou předvyplněné
klidovou pózou stavbaře (idle), takže útok na ni navazuje a z ní se vrací.

Doporučené klíčové pózy pro 36 snímků (poměr 60 / 40: příprava je delší než samotný úder):

| Snímek | Póza |
|---|---|
| 0 | klid (hotovo) |
| 10 | příprava: přikrčení, váha dozadu |
| 21 | nápřah: nejhlubší příprava, ruce zvednuté |
| 26 | zásah: natažení, chodidlo vpředu, tělo se vrhne dopředu |
| 35 | návrat do klidu (hotovo, stejné jako snímek 0) |

Délku změníš tlačítkem *Délka klipu* v panelu (nový konec je kopie klidu). Panel místo švu
smyčky hlásí skok proti klidu na začátku a na konci a klouzání chodidel (stojící chodidlo se
nesmí posouvat po zemi). **Ctrl+S** klip zapéče a postaví model stejně jako u chůze.
