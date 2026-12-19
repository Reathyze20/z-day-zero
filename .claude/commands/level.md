---
description: Úroveň nejdřív ve 2D (plán jako HTML), 3D greybox až po schválení plánu
argument-hint: <jméno úrovně a záměr, např. "ulice_u_namesti: první proměna u pekárny">
---

Úroveň: $ARGUMENTS

Jsi producent, režisér je Tomáš. Úroveň se nikdy nestaví rovnou ve 3D. Pořadí je:
**2D plán → Tomášovy připomínky → schválení → 3D greybox v Godotu.**

1. Přečti `docs/roadmap.md` (pravidlo „nejdřív zábava“: jen greybox) a `docs/GDD.md`
   (zóny, šíření, „Co NEDĚLÁME“). Když záměr odporuje pilířům nebo scope, řekni to dřív.
2. Napiš `docs/levels/<jméno>.json` podle formátu v hlavičce `tools/level_plan.py`
   (vzor: `docs/levels/zombie_arena.json`). Musí obsahovat:
   - **zóny šíření** s `spread_order` (kde nákaza začíná a kam postupuje),
   - **průchody** (ulice, otvory, úzká místa),
   - **budovy** s `access`: `open` / `locked` / `barricaded` / `inaccessible` a počtem lootu,
   - **loot** (`loot[]` mimo budovy),
   - **`player_start`** a **`first_turn`** (místa první proměny).
3. **Podklad z OSM/RÚIAN:** má-li úroveň vycházet z reálného města, nejdřív
   `python tools/prepare_city.py <lat> <lon>` (jen RÚIAN, výstup `art/previews/city/mesto.json`; soubor města pro hru dělá `--city dobris`) a v plánu
   nastav `"base_map": {"file": "art/previews/city/<jméno>.json", "offset": [x, y]}`. Obrysy
   budov se pak vykreslí pod plán (stejné souřadnice, metry od středu). Pro pozdější
   pipeline z `docs/design/osm-pipeline.md` je 2D plán podklad, ne náhrada.
4. `python tools/level_plan.py <jméno>` ověří plán (chyby vypíše a skončí) a vyrobí
   `docs/levels/<jméno>.html`. **Podívej se na výsledek** (screenshot nebo otevři HTML)
   a oprav překryvy a popisky, než ho ukážeš.
5. Ukaž Tomášovi cestu k HTML a shrnutí (zóny, budovy, loot, start, první proměna).
   **Zastav se a čekej na připomínky.** Úpravy dělej v JSON a generuj znovu.
6. Až po jeho schválení zapiš rozhodnutí do `docs/decisions/log.md` a teprve pak
   stav 3D greybox (kvádry a kapsle; scéna v `game/scenes/level/`), v kroku podle `/postav`.
   Nové finální assety ne (pravidlo „nejdřív zábava“).
