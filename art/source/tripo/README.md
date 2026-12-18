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
| `stavbar_zombie.glb` (mimo git, 120 MB) | `docs/references/stavbar_infikovany_turnaround_01.png` | 2026-12-18 | 3 figury bez barev a UV, použita přední (`part_1`); zdroj do gitu `stavbar_zombie_base.npz` přes `art/blender/setup/prep_tripo.py` |
