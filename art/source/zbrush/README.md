# Postavy přes ZBrush: člověk a zombie z jedné sítě

Postup podle rozhodnutí 2026-12-19: Midjourney → Tripo (zdravý člověk) → ZBrush (Tomáš) →
generátor `zbrush_postava.py` → hra. Zombie vzniká ze **stejné sítě** jako člověk, proto mají
stejné pořadí vrcholů a stejné váhy kostí.

Body označené **(ověřit v pilotu)** jsem bez ZBrushe ověřit nemohl. Pilot je stavbař
(`stavbar_vstup.obj`). Co v pilotu zjistíš, oprav tady.

## Soubory v této složce

| Soubor | Kdo ho dělá | Do gitu |
|---|---|---|
| `prep.toml` | tým: díly oblečení a jejich barvy pro přípravu vstupu | ano |
| `<postava>_vstup.obj` | `tools/zbrush_prep.py` z Tripa: skupiny podle barev textury | ano |
| `<postava>_clovek.obj`, `<postava>_zombie.obj` | Tomáš, export ze ZBrushe | ano |
| `*.zpr`, `*.ztl` | Tomáš, pracovní soubory ZBrushe | **ne** (`.gitignore`), zálohuj mimo repo |

## 0. Vstup (tým, jednou na postavu)

```bash
python -I tools/zbrush_prep.py stavbar --preview
```

Z `art/source/tripo/<glb>` vznikne `<postava>_vstup.obj` a náhled
`art/previews/zbrush_<postava>_vstup.png`. Postava je otočená a změřená stejně jako ostatní
postavy (výška 1,8, chodidla na nule), díly oblečení jsou skupiny `g` a v `#MRGB` je barva
palety každého dílu. Osy OBJ jsou **Y nahoru, postava hledí do +Z**.

## 1. Import

1. ZBrush: `Tool > Import` → `<postava>_vstup.obj`, potom vytáhni postavu na plátno a stiskni `T` (Edit).
2. Skupiny z OBJ mají být polygroupy (`Shift+F` ukáže barevné skupiny), barvy dílů jsou polypaint
   (zapnutý `Colorize`). **(ověřit v pilotu:** jestli ZBrush načte `g` jako polygroupy
   a `#MRGB` jako polypaint; kdyby ne, `Preferences > ImportExport > Import Groups`.)
3. Postava musí stát nohama dolů a obličejem k tobě. Když leží nebo je obrácená:
   `Preferences > ImportExport`, přepínače os (Flip Y/Z), a import znovu **(ověřit v pilotu)**.

## 2. Dynamesh a úprava tvaru

1. `Tool > Geometry > DynaMesh`, **Resolution 256**, `Groups` vypnuté, `Polish` vypnutý.
   Síť z Tripa má díry a kusy přes sebe, Dynamesh z ní udělá jeden uzavřený kus.
2. Zkontroluj límec, prsty a mezeru mezi rukou a bokem. Když se slévají, vrať krok (`Ctrl+Z`)
   a zvyš na 384. Při vysokém rozlišení se ale ztrácí čas, pro fasetovaný styl stačí obrys.
   **(ověřit v pilotu:** které rozlišení stačí.)
3. Uprav tvar (siluetu, proporce, obličej). Detaily menší než ~2 cm se po ZRemesheru ztratí,
   vyplatí se jen to, co je vidět shora.
4. `Tool > Deformation > Unify` smíš použít, generátor stejně postaví člověka na 1,8 m.
   Po ZRemesheru už měřítko neměň.

## 3. Polygroupy = díly oblečení = barvy palety

Každý díl s vlastní barvou je jedna polygroup. Barvu určuje až mapování v `art/assets.toml`
(viz krok 7), ZBrush barvy neřeší.

1. Po Dynameshi se skupiny mohou rozpadnout. Obnovíš je z polypaintu:
   `Tool > Polygroups > From Polypaint` **(ověřit v pilotu)**.
2. Oprav hranice: maska (`Ctrl` + tah), potom `Ctrl+W` = nová polygroup z viditelného,
   případně `Tool > Polygroups > Group Visible`.
3. Přidej skupinu **očí** (dvě malé plochy vpředu na hlavě). U zombie budou zářit
   a generátor podle nich pozná, že postava hledí dopředu. Bez očí zombie neprojde.
4. Malé záměrné detaily (reflexní pruh, knoflík) jsou vlastní skupina. Musí ale přežít
   ZRemesher, takže aspoň ~2 cm široké.

ZBrush skupiny nepojmenovává jako my. Jména `g` v exportu se proto namapují v kroku 7
(`--groups` je navrhne podle polohy). Pořadí skupin nehraje roli.

## 4. ZRemesher (konečná topologie)

1. `Tool > Geometry > ZRemesher`: zapni **Keep Groups**, **Target Polygons Count 1.9**
   (asi 1 900 quadů, po triangulaci < 4 000 trojúhelníků), `Adapt` zapnutý.
2. Zkontroluj, že hranice skupin jsou rovné a oči jsou pořád dvě samostatné skupiny.
3. Když je výsledek moc hustý nebo řídký, vrať se a uprav cíl. Generátor se zastaví
   nad 4 000 trojúhelníků.

**Od teď se topologie nesmí změnit.** Žádný Dynamesh, ZRemesher, Divide, Delete Hidden,
Close Holes ani ZModeler na přidání nebo smazání ploch. Smí se jen hýbat vrcholy (štětce,
Move, Transpose) a měnit polygroupy. Jinak generátor odmítne dvojici souborů
(chyba „jiný počet vrcholů“ nebo „ploch člověka zombie nemá“).

`Ctrl+S` → `<postava>.zpr` (mimo git, záloha). Teď je čas na export člověka.

## 5. Export člověka

1. Subdivision level 1 (žádný Divide), všechny skupiny viditelné.
2. `Tool > Export`: **Qud** (quady), **Grp** zapnutý (polygroupy jako `g`), **Mrg** zapnutý
   (svařené vrcholy), `Txr` vypnutý. Měřítko (`Scale`) a posuny nech, jak je ZBrush nastavil
   při importu, ať export sedí na vstup **(ověřit v pilotu:** názvy přepínačů v naší verzi).
3. Ulož jako `art/source/zbrush/<postava>_clovek.obj`.

## 6. Zombie (vrstva nebo morph na téže síti)

1. `Tool > Layers > New` (nebo `Tool > Morph Target > StoreMT` před úpravou). Všechny změny
   tvaru zombie dělej ve vrstvě: shrbení hlavy, propadlé tváře, natržené kusy oblečení
   (jen tvarem, ne mazáním ploch). Vrstvu jde vypnout a vrátit se k člověku.
2. Velké změny pózy (paže dopředu, předklon) nedělej tvarem, ty jsou v animaci. Generátor
   odmítne vrchol posunutý víc než o 30 cm.
3. Roztržené oblečení, rány a zombie kůže jsou **nové polygroupy** (maska + `Ctrl+W`),
   třeba odhalená kůže pod roztrženým rukávem. Polygroupy nejsou ve vrstvě, proto člověka
   exportuj dřív (krok 5). Kdybys musel člověka exportovat znovu, vrať skupiny jako u člověka.
4. Export stejně jako v kroku 5 (vrstva zapnutá) → `art/source/zbrush/<postava>_zombie.obj`.
   ZBrush smí plochy v souboru přeřadit, generátor je spáruje. Pořadí **vrcholů** se ale
   měnit nesmí **(ověřit v pilotu**, že ZBrush s vrstvou zapisuje vrcholy ve stejném pořadí).
5. `Tool > Save As` → `<postava>.ztl` (mimo git).

## 7. Po exportu: mapování skupin a náhled

1. Návrh barev ke skupinám člověka podle polohy proti vstupu:

   ```bash
   python -I tools/zbrush_prep.py stavbar --groups art/source/zbrush/stavbar_clovek.obj
   ```

   Vypíše skupiny exportu, kam leží a jakému dílu vstupu odpovídají, a řádek `colors = {...}`.
   Skupiny pod 70 % a nové skupiny (oči) zkontroluj ručně. Stejně pusť i zombie soubor.
   Jeho nové skupiny (roztržené, rány) půjdou do `zombie_colors`.
2. Zapiš dva assety do `art/assets.toml` (jména u pilotu `stavbar_zb_*`, ať se nepřepíše
   současný `stavbar_zombie`; jestli ho nahradí, rozhodne režisér po pilotu):

   ```toml
   [[asset]]
   name = "stavbar_zb_clovek"
   generator = "zbrush_postava.py"
   params = { source = "stavbar", variant = "clovek", rig = "stavbar", colors = { Group1 = "kuze", Group2 = "bunda_modra", Group3 = "vesta_oranz", Group4 = "cerna" } }

   [[asset]]
   name = "stavbar_zb_zombie"
   generator = "zbrush_postava.py"
   params = { source = "stavbar", variant = "zombie", rig = "stavbar", eye_group = "Group4", colors = { Group1 = "kuze", Group2 = "bunda_modra", Group3 = "vesta_oranz", Group4 = "cerna" }, zombie_colors = { Group1 = "kuze_stavbar", Group5 = "krev", Group4 = "oci_zare" } }
   ```

   `colors` platí pro člověka i zombie, `zombie_colors` přepíše jen zombie. `eye_group` je
   jméno skupiny očí v exportu (výchozí `eyes`). Barvy jen jménem z `art/palette/palette.json`.
   Novou barvu přidej na konec palety.
3. Build a náhled:

   ```bash
   python tools/build_assets.py stavbar_zb_clovek --preview
   python tools/build_assets.py stavbar_zb_zombie --preview
   ```

   Náhledy jsou v `art/previews/<jméno>.png` (člověk v chůzi, zombie v šourání).

Generátor kontroluje a zastaví se s vysvětlením, když:
- člověk a zombie nemají stejnou síť;
- je model nad 4 000 trojúhelníků;
- některá skupina nemá barvu (vypíše ji s počtem ploch a výškou);
- zombie nemá oči, nebo oči nejsou vpředu nahoře (= špatné osy exportu);
- postava neleží svisle.

Výsledek se netrianguluje přes Decimate: quady se rozdělí kratší úhlopříčkou člověka
a stínování je fasetované.

## Ověřit v pilotu (souhrn)

- ZBrush načte `g` jako polygroupy a `#MRGB` jako polypaint; `From Polypaint` obnoví skupiny po Dynameshi.
- Rozlišení Dynameshe, aby se nesléval límec a prsty (výchozí odhad 256).
- Přepínače exportu (Qud, Grp, Mrg, Flip Y/Z, Scale) a jména skupin `g` v exportu.
- Vrstva / morph zachová pořadí vrcholů v exportu.
- Klouby kostry `rig = "stavbar"` jsou změřené na shrbeném zombie stavbaři z Tripa, ne na
  zdravém člověku. Na náhledu v pohybu zkontroluj ramena, lokty a kolena. Když se síť láme
  jinde než v kloubu, klouby se doladí v generátoru (tým).
- Čas: kolik trvá každý krok (to je hlavní výstup pilotu).
