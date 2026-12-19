# Licence dat měst (ODbL, CC BY 4.0)

Soubory `game/data/cities/*.city.json.gz` vyrábí `tools/prepare_city.py` z těchto zdrojů:

- **OpenStreetMap**: budovy, ulice, bariéry, plochy, vchody a body zájmu.
  © přispěvatelé OpenStreetMap, licence [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
  Soubor města je odvozená databáze (Derivative Database) a šíří se pod ODbL. Každý prvek nese
  `osm_id` (typ a id prvku OSM, např. `w123456`), takže jde dohledat zdroj.
- **RÚIAN** (ČÚZK): počet podlaží, počet bytů a způsob využití budov.
  © ČÚZK, licence [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Budova nese `ruian` (kód stavebního objektu).

Úpravy: půdorysy zjednodušené na pravé úhly, malé stavby vynechané, souřadnice v metrech od středu
města. Hra ukazuje „© přispěvatelé OpenStreetMap“ v rohu obrazovky po celou hru.

| Město | Název | Budov | Staženo |
|---|---|---|---|
| `dobris` | Dobříš | 3115 | 2026-12-17 |
