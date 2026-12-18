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
| `stavbar_zombie_mv.glb` | Multiview z `vstupy/stavbar_infikovany_{front,back,side}.png` | 2026-12-18 | Web Tripa, Smart Mesh, 5 279 tri, 1 mesh, textura JPEG 2k. Silueta sedí; vada textury: chránič kolena otištěný na zadní straně pravého lokte. Tvar (Smart Mesh) je hrbolatý a na 2–4k nečitelný, proto se z něj berou jen barvy: `stavbar_zombie_mv.npz` (barvy textury v 7 bodech na plochu). Tvar stavbaře je z `part_1`. |
| `stavbar_zombie.glb` (mimo git, 120 MB) | `docs/references/stavbar_infikovany_turnaround_01.png` | 2026-12-18 | 3 figury bez barev a UV, použita přední (`part_1`); zdroj do gitu `stavbar_zombie_base.npz` přes `art/blender/setup/prep_tripo.py` |
| `babicka_zdrava.glb` | Multiview z `vstupy/babicka_zdrava_{front,back,side}.png` (profil do slotu Left) | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, trojúhelníky, 5 039 tri, 1 mesh, textura JPEG, výška normalizovaná na 1 m, A-póza. Export z MCP má meshopt kompresi, uloženo po průchodu Blenderem bez ní. Silueta, svetr i halenka sedí. |
| `postava_zdrava.glb` | Multiview z `vstupy/postava_zdrava_{front,back}.png` (bez profilu) | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 765 tri. Mikina s kapsou a šňůrkami, džíny s ohrnutými nohavicemi, tenisky. |
| `babicka_infikovana.glb` | Multiview z `vstupy/babicka_infikovana_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 972 tri. Brýle, brož, roztrhaná sukně, jedna bosá noha sedí. |
| `pokladni_zdrava.glb` | Multiview z `vstupy/pokladni_zdrava_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 891 tri. Červená vesta se jmenovkou, culík, černé kalhoty. |
| `pokladni_infikovana.glb` | Multiview z `vstupy/pokladni_infikovana_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 974 tri. Silueta a roztržená nohavice sedí; bílé tričko vyšlo v textuře tmavé a špinavé. |
| `infikovany.glb` | Multiview z `vstupy/infikovany_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 5 212 tri. Mikina, roztržené džíny, tenisky sedí; mikina v textuře šedší než koncept. |
| `zachranarka_zdrava.glb` | Multiview z `vstupy/zachranarka_zdrava_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 838 tri. Bunda s reflexními pruhy, brašna přes rameno, holínky, drdol. |
| `zachranarka_infikovana.glb` | Multiview z `vstupy/zachranarka_infikovana_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 4 675 tri. Silueta, nášivka, popruh sedí; vada textury: černá skvrna na hrudi vpravo. |
| `stavbar_zdravy.glb` | Multiview z `vstupy/stavbar_zdravy_{front,back}.png` | 2026-12-18 | Tripo MCP, Smart Mesh Nexus v2, 2 168 tri (méně než ostatní, ale silueta, vesta s pruhy, kolenice i obličej sedí). |

## Ruční přemalba barev

Když automatika obarví něco špatně (flek, chybějící detail), přemaluje se ručně. Maluje se klíč barvy na plochách zdroje, ne bitmapa, a generátor ho při každém buildu použije místo automatiky.

1. `python tools/paint_asset.py stavbar_zombie`: poprvé připraví `stavbar_zombie_paint.blend` (mimo git) a otevře ho v Blenderu.
2. Vertex Paint (Ctrl+Tab), maska ploch, výběr ploch (klik, B, C, L), barva z palety v panelu Tool, Shift+K vyplní výběr.
   Tah štětcem jde taky, mezibarvy se při uložení přichytí k nejbližší barvě postavy.
3. Ctrl+S v Blenderu, pak `python tools/paint_asset.py stavbar_zombie --save`, výsledek je `stavbar_zombie_paint.npz` (do gitu).
4. `python tools/build_assets.py stavbar_zombie --preview`.

Plocha natřená zpátky barvou automatiky se z přemalby vyřadí. `--reset` připraví .blend znovu z aktuálních barev. Když se změní zdroj tvaru (`*_base.npz`), stará přemalba nesedí a build ohlásí chybu.

## Generování přes Tripo MCP (tým)

1. Pro každý pohled `tripo_create_image_upload_grant` (PNG, přesná velikost) a HTTP PUT na `upload_url`
   s hlavičkami z grantu. Podepsané URL nikam nezapisuj.
2. `tripo_multiview_to_model`: `family=smart_mesh`, `model_version=Nexus-v2.0-20260801`, `quad=false`,
   `texture=true`, `front` + `back` + profil do slotu podle směru pohledu (viz `vstupy/README.md`).
   Idempotency key `zdz-<postava>-mv-smart-v<n>`. Generování trvá kolem 40 s.
3. `tripo_export_model` (glb, `pack_uv=false`) → `tripo_get_model_export` → stáhnout.
4. Export má `EXT_meshopt_compression`. Projet Blenderem (import → export GLB), uložit sem jako
   `<postava>.glb` a zapsat do tabulky výše.
