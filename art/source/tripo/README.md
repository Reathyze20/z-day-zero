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

## Pohyby (`motion/`)

Surové klipy z Tripo text-to-motion. Jen kostra, bez sítě. Do hry jdou až po převodu na `zdz_rig`
(`motion_clips` v `art/assets.toml`). `stavbar_tripo_motion.glb` je z webu Tripa a má kostru Mixamo
(`mixamorig:*`). Klipy `zombie_*.glb` jsou z Tripo MCP a mají **vlastní kostru Tripa** (30 uzlů:
`Hips, Spine1, Spine2, Chest, Neck1, Neck2, Head, Jaw, …, LeftArm, LeftForeArm, LeftHand, LeftLeg,
LeftShin, LeftFoot, LeftToeBase, …`), jednu animaci pojmenovanou celým zadáním a 60 kanálů.
Zadání jsou obecná pro všechny zombie, bez kulhání. Povahu typu (kulhání stavbaře) přidá převod nebo hra.

| Soubor | Klip | Délka | Smyčka | Datum | Poznámka |
|---|---|---|---|---|---|
| `stavbar_tripo_motion.glb` | `walk_tripo`, `run_tripo` | | ano | 2026-12-19 | Web Tripa, kostra Mixamo, se sítí stavbaře |
| `zombie_idle.glb` | stání, přešlapování | 5,97 s | ano | 2026-12-19 | Tripo: „Hunched Zombie Idle“ |
| `zombie_look_around.glb` | rozhlížení | 5,97 s | ano | 2026-12-19 | „Hunched Zombie Searching“, otáčí hlavou a trupem, nohy na místě |
| `zombie_sniff.glb` | slídění (pomalá chůze za hlukem, větří) | 5,97 s | ano | 2026-12-19 | „Creeping Forward and Sniffing“, kořen jde dopředu |
| `zombie_bump.glb` | naražení do překážky | 2,97 s | ne | 2026-12-19 | „Zombie Walking Into Wall“, náraz, krok zpět, vrávorání |
| `zombie_lunge.glb` | výpad (v3) | 2,97 s | ne | 2026-12-19 | „Zombie Shuffling and Attacking“, zadání v3 (šouravý nájezd, pak výpad); schválil režisér 2026-12-19. Ve hře začíná i končí v průchozí póze `run_tripo` |
| `zombie_attack.glb` | útok na blízko | 2,97 s | ne | 2026-12-19 | „Zombie Swiping and Biting“. **Nepoužitý**: vyřazen z `motion_set` (soubor zůstává), výpad ho nahrazuje |
| `zombie_grab.glb` | držení oběti (v2) | 3,97 s | ano | 2026-12-19 | „Hungry Zombie Biting“, stojí, pěsti před hrudí, kouše; schválil režisér 2026-12-19. Navazuje přechod `grab_in_tripo` (průchozí póza `run_tripo` → začátek držení) |
| `zombie_feed.glb` | žraní na zemi | 5,97 s | ano | 2026-12-19 | „Feeding on a Body“, klečí nad tělem |

Generování: `tripo_text_to_motion` (jeden úsek, 2–6 s, idempotency key `zdz-zombie-motion-<klip>-v<n>`),
pak `tripo_get_motion_asset` → `download_url`. Úlohy po jedné (limit souběhu). Cena podle dokumentace
Tripa 20 kreditů za klip, generuje se jen po souhlasu režiséra. Podepsané URL nikam nezapisuj.
