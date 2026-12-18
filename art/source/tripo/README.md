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

## Generování přes Tripo MCP (tým)

1. Pro každý pohled `tripo_create_image_upload_grant` (PNG, přesná velikost) a HTTP PUT na `upload_url`
   s hlavičkami z grantu. Podepsané URL nikam nezapisuj.
2. `tripo_multiview_to_model`: `family=smart_mesh`, `model_version=Nexus-v2.0-20260801`, `quad=false`,
   `texture=true`, `front` + `back` + profil do slotu podle směru pohledu (viz `vstupy/README.md`).
   Idempotency key `zdz-<postava>-mv-smart-v<n>`. Generování trvá kolem 40 s.
3. `tripo_export_model` (glb, `pack_uv=false`) → `tripo_get_model_export` → stáhnout.
4. Export má `EXT_meshopt_compression`. Projet Blenderem (import → export GLB), uložit sem jako
   `<postava>.glb` a zapsat do tabulky výše.
