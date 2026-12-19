# Výstupy z Tripa (základní tvary postav a zombie)

Podle ADR 0002 (změna 2026-12-18) sem patří surové exporty z Tripa, vytvořené
**z našich konceptů** v `docs/references/`. Do hry se nedostávají přímo: tým je
zjednoduší na herní rozpočet, sjednotí fasety, převede barvy na paletu
a napojí na `zdz_rig`. Výsledek jde do hry jen přes pipeline.

- Název: `<postava>.glb`, např. `stavbar_zombie.glb`. Pokud to jde, exportuj
  i s texturou.
- K souboru připiš do tabulky níže, z jakého konceptu vznikl a kdy.
- `.glb` jde do gitu přes LFS. U velmi velkých souborů (stovky MB) se nejdřív
  domluvíme, jestli je nechat mimo git.

| Soubor | Koncept | Datum | Poznámka |
|---|---|---|---|
| `stavbar_zombie_mv.glb` | Multiview z `vstupy/stavbar_infikovany_{front,back,side}.png` | 2026-12-18 | Web Tripa, Smart Mesh, 5 279 tri, 1 mesh, textura JPEG 2k. Silueta sedí; vada textury: chránič kolena otištěný na zadní straně pravého lokte. Hlavní základ pro stavbaře. |
| `babicka_zdrava.glb` | Multiview z `vstupy/babicka_zdrava_{front,back,side}.png` (profil do slotu Left) | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, trojúhelníky, 5 039 tri, 1 mesh, textura JPEG, výška normalizovaná na 1 m, A-póza. Export z MCP má meshopt kompresi, uloženo po průchodu Blenderem bez ní. Silueta, svetr i halenka sedí. |
| `postava_zdrava.glb` | Multiview z `vstupy/postava_zdrava_{front,back}.png` (bez profilu) | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 765 tri. Mikina s kapsou a šňůrkami, džíny s ohrnutými nohavicemi, tenisky. |
| `babicka_infikovana.glb` | Multiview z `vstupy/babicka_infikovana_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 972 tri. Brýle, brož, roztrhaná sukně, jedna bosá noha sedí. |
| `pokladni_zdrava.glb` | Multiview z `vstupy/pokladni_zdrava_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 891 tri. Červená vesta se jmenovkou, culík, černé kalhoty. |
| `pokladni_infikovana.glb` | Multiview z `vstupy/pokladni_infikovana_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 974 tri. Silueta a roztržená nohavice sedí; bílé tričko vyšlo v textuře tmavé a špinavé. |
| `infikovany.glb` | Multiview z `vstupy/infikovany_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 5 212 tri. Mikina, roztržené džíny, tenisky sedí; mikina v textuře šedší než koncept. |
| `zachranarka_zdrava.glb` | Multiview z `vstupy/zachranarka_zdrava_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 838 tri. Bunda s reflexními pruhy, brašna přes rameno, holínky, drdol. |
| `zachranarka_infikovana.glb` | Multiview z `vstupy/zachranarka_infikovana_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 675 tri. Silueta, nášivka, popruh sedí; vada textury: černá skvrna na hrudi vpravo. |
| `stavbar_zdravy.glb` | Multiview z `vstupy/stavbar_zdravy_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 2 168 tri (méně než ostatní, ale silueta, vesta s pruhy, kolenice i obličej sedí). |
| `zbrush/muz_bunda/` | Multiview z `vstupy/muz_bunda_{front,back}.png` | 2026-12-19 | Quad OBJ pro ZBrush, 8 832 quadů. Muž v kožené bundě. |
| `zbrush/deda_dalekohled/` | Multiview z `vstupy/deda_dalekohled_{front,back}.png` | 2026-12-19 | Quad OBJ pro ZBrush, 9 181 quadů. Děda s dalekohledem a oranžovou vestou. |
| `zbrush/deda_plastenka/` | Multiview z `vstupy/deda_plastenka_{front,back}.png` | 2026-12-19 | Quad OBJ pro ZBrush, 7 973 quadů. Děda v oranžové pláštěnce a holínkách. |
| `zbrush/deda_vesta_a/` | Multiview z `vstupy/deda_vesta_a_{front,back}.png` | 2026-12-19 | Quad OBJ pro ZBrush, 9 308 quadů. Děda ve vestě, hnědá kostkovaná košile. |
| `zbrush/deda_vesta_b/` | Multiview z `vstupy/deda_vesta_b_{front,back}.png` | 2026-12-19 | Quad OBJ pro ZBrush, 9 068 quadů. Děda ve vestě, zelená kostkovaná košile. |

## Generování přes Tripo MCP (tým)

1. Pro každý pohled `tripo_create_image_upload_grant` (PNG, přesná velikost) a HTTP PUT na `upload_url`
   s hlavičkami z grantu. Podepsané URL nikam nezapisuj.
2. `tripo_multiview_to_model`: `family=smart_mesh`, `model_version=Nexus-v2.0-20260801`, `quad=false`,
   `texture=true`, `front` + `back` + profil do slotu podle směru pohledu (viz `vstupy/README.md`).
   Idempotency key `zdz-<postava>-mv-smart-v<n>`. Generování trvá kolem 40 s.
3. `tripo_export_model` (glb, `pack_uv=false`) → `tripo_get_model_export` → stáhnout.
4. Export má `EXT_meshopt_compression`. Projet Blenderem (import → export GLB), uložit sem jako
   `<postava>.glb` a zapsat do tabulky výše.

## Quad OBJ pro ZBrush (`zbrush/<postava>/`)

Varianta pro sochání: `quad=true`, `symmetry=true`, `face_limit=10000`, jen front + back,
key `zdz-<postava>-mv-smart-quad-v1`. Export OBJ (textura 2048, zip). Blender potom spojí díly
do jednoho objektu, otočí postavu z +X do −Y, nastaví výšku 1,8 m a chodidla na nulu, vycentruje
ji podle temene hlavy a uloží OBJ (Y nahoru) s `.mtl` a `Color.jpg`.

V ZBrushi: `Tool > Import` → `<postava>.obj`, vytáhnout na plátno, `T`. Barvy: `Texture > Import`
`Color.jpg`, `Flip V`, nastavit jako `Texture Map`, potom `Polypaint > Polypaint From Texture`.
Symetrie `X` (síť je zrcadlová jen z 30–77 %, takže před prací Dynamesh nebo ZRemesher se
symetrií). Další postup (polygroupy, člověk a zombie z jedné sítě, export) je v
`docs/pipeline-postavy.md`. Oficiální vstup s polygroupami `art/source/zbrush/<postava>_vstup.obj`
dělá `tools/zbrush_prep.py` (větev `exp/zbrush-predani`, v main zatím není).
