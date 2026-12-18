# Architektura kódu Z Day Zero

Platí pro herní kód v `game/` (bez `addons/`). Pravidla, která jdou spolehlivě zkontrolovat strojem, hlídá
**strážce `[zdz-arch]`** (`tools/check_architecture.py`, spouští ho `python tools/run_tests.py`). Ostatní
pravidla hlídá code review (programátor sám, QA, producent).

Přednost má `CLAUDE.md`, `docs/GDD.md` a `docs/decisions/`. Tento dokument je rozvádí do pravidel pro kód.
Zdroje: `CLAUDE.md` (konvence), výtahy `docs/knowledge/godot-best-practices.md` a
`docs/knowledge/game-programming-patterns.md` (Nystrom; v hlavním repu), ADR 0006 (co-op v 0.2.0).

## Jak funguje strážce (ráčna)

- Starý dluh je zapsaný v `tools/architecture_baseline.json` (v gitu): pro každé pravidlo a soubor počet
  porušení. **Dluh smí jen klesat.** Když soubor přidá porušení, testy spadnou a hláška řekne co, kde
  (soubor:řádek), jaké pravidlo (§) a jak správně.
- **Nový soubor musí pravidla splnit úplně** (v baseline nemá žádný dluh).
- Když dluh klesne, strážce vyzve: `python tools/check_architecture.py --update-baseline`. Ten baseline
  jen **utahuje** (nikdy nepřidá ani nezvýší).
- **Zvýšení baseline jen ručně**, s řádkem v `docs/decisions/log.md` (co, proč, kdy se to splatí).
- Výjimka pro jeden řádek: `# arch-ok: <důvod>` na tom řádku nebo na samostatném řádku nad ním. **Důvod je
  povinný**, výjimka bez důvodu neplatí a sama je chybou. Počet výjimek se vypisuje při každém běhu.
- Strážce je čistý Python bez závislostí, běží pod 1 s. Testy: `tools/tests/test_check_architecture.py`.

## Mapa systémů

Komunikace: rodič volá dítě přímo (call down), dítě hlásí nahoru signálem (signal up), vzdálené systémy
spolu mluví jen přes sběrnici **`Events`** (`scripts/autoload/events.gd`, ~90 signálů).

| Systém | Scéna (uzel) | Čistá logika (testovaná) | Vlastní stav | Vysílá do Events | Poslouchá |
|---|---|---|---|---|---|
| Hráč | `scenes/player/player.gd` (`Player`) + děti `Melee`, `Needs`, `Inventory`, `PlayerGrapple` | `scripts/player/*` (player_motion, stamina, melee_logic, input_buffer, sprint_input), `scripts/loot/thirst.gd` | pohyb, výdrž, žízeň, inventář, ruka | `noise_emitted`, `player_stepped`, `player_vaulted`, `action_denied`, `item_*`, `melee_swing*` | `attempt_started`, `map_toggled`, `player_room_changed`, `press_resolved` |
| Zombie | `scenes/zombie/zombie.gd` (bez `class_name`) + `zombie_debug.gd`, `zombie_voice.gd` | `scripts/zombie/*` (zombie_brain, wander/hunt/noise_stop/peripheral_logic, zombie_body, ai_lod) | AI stav, cíl, bariéry, kousnutí | ~20: `zombie_alerted`, `zombie_hit`, `zombie_killed`, `player_grabbed`, `zombie_state_changed`, `noise_emitted` … | `noise_emitted`, `light_emitted` |
| Šíření nákazy | `scenes/level/spread_director.gd` | `scripts/spread/*` (spread_model, front_logic, tension_logic …) | zóny, fronta, napětí | `front_*`, `zone_state_changed`, `tension_*`, `intensity_*`, `broadcast_said`, `place_announced` | `noise_emitted`, `zombie_killed` |
| Domov | `scenes/home/home_stash.gd` | `scripts/home/stash_logic.gd` | uložené předměty | — | `item_dropped` |
| Proud a voda | `scenes/level/utility_director.gd` (`UtilityDirector`, skupina `utility_director`) | — | fáze proudu a vody po zónách | `power_phase_changed`, `water_changed` (zatím bez posluchače) | — |
| Den a noc | `scenes/daynight/day_night.gd` | `scripts/daynight/day_clock.gd` | čas dne | `day_phase_changed`, `daylight_changed` | — |
| Pokus (run) | `city_level` | — | start a konec pokusu | `attempt_started`, `attempt_finished` | — |
| Záznam pokusů | `run_recorder` | — | log pokusu | — | téměř vše (jen čte) |

Stav má vždy **jednoho vlastníka** (sloupec „Vlastní stav“). Ostatní ho čtou přes signál nebo přes typovanou
metodu vlastníka, nikdy si nedrží vlastní kopii.

## Pravidla

Sloupec „Hlídá“: **ano** = `[zdz-arch]` (s ráčnou), **review** = code review.

### §1 Statické typy všude — hlídá: ano (`untyped`)
Každá `var`, parametr i návratový typ (i u lambd) je typovaný. *Proč:* chyby najde Godot při načtení, ne hráč
za běhu; typy jsou zároveň dokumentace. *Zdroj:* CLAUDE.md, godot-best-practices „Statické typování“.
*Příklad:* `static func slot_pos(index: int, slots: int, origin: Vector3, dims: Vector3) -> Vector3`
(`scripts/home/stash_logic.gd`). Proměnné `for` cyklů se nehlídají.

### §2 Soubor do 600 řádků — hlídá: ano (`file-size`)
Nad 600 řádků se soubor nesmí dál zvětšovat (rezerva +20 ř. pro opravy). Řešení je vytáhnout čistou logiku
nebo komponentu, ne psát hustěji. *Proč:* AI i člověk velký soubor nepřečte celý a začne zasahovat naslepo.
*Zdroj:* náš doplněk (kniha číslo nedává); Nystrom „Component“ (oddělit domény). *Příklad:* `Needs`
(`scenes/player/needs.gd`) je dítě hráče s vlastní logikou v `scripts/loot/thirst.gd`, `player.gd` o žízni nic neví.

### §3 Call down, signal up — hlídá: ano (`parent-path`)
Žádné `get_node("../…")` ani `get_parent().get_parent()`. Rodič dítěti předá referenci (`@export`, setter,
při vytvoření), dítě hlásí nahoru signálem. *Proč:* scéna jde přesunout a testovat samostatně.
*Zdroj:* CLAUDE.md, godot-best-practices „Organizace scén“. *Příklad:* `Player._ready` vytváří `Needs` a předá
mu, co potřebuje; `zombie.gd` hlásí `risen` vlastním signálem.

### §4 Vzdálené systémy jen přes `Events`, každý signál má emitenta — hlídá: ano (`signal-not-emitted`)
Signál deklarovaný v `events.gd`, který nikdo nevysílá, je mrtvý kód nebo zapomenutý bug. *Proč:* posluchač
čeká na něco, co nikdy nepřijde, a nic nespadne. *Zdroj:* CLAUDE.md, Nystrom „Observer“. *Příklad:*
`Events.noise_emitted.emit(...)` v `scenes/building/door.gd`. Dřívější `finale_caption` (posluchač bez
emitenta) byl v 0.0.10 zrušen: titulky finále nese rozhlas a konec konečná obrazovka.

### §5 Vstup jen ve vstupní vrstvě — hlídá: ano (`input-outside-layer`)
`Input.*` se čte jen v `scripts/autoload/input_actions.gd` a v souborech `*_input.gd`. Ostatní dostávají
záměr (pohyb, útok, interakce) jako data nebo signál. Akce se definují v `InputActions.ACTIONS`.
*Proč:* co-op v 0.2.0 (ADR 0006) potřebuje dva hráče s různými ovladači; boti a testy pak hráče ovládají
bez klávesnice. *Zdroj:* CLAUDE.md, ADR 0006. *Příklad:* `scripts/player/sprint_input.gd`
(`tick(state, scheme, shift_down, …)` dostane stav kláves jako parametry a je testovaný).

### §6 Hráče a zombie hledá jedno místo — hlídá: ano (`group-query`)
Nové `get_nodes_in_group("zombie" | "player")`, `get_first_node_in_group(...)` ani `call_group(...)` mimo
povolené místo. *Proč:* `get_first_node_in_group("player")` tiše předpokládá jediného hráče a co-op rozbije;
rozptýlené dotazy jsou i výkonová past. *Zdroj:* Nystrom „Service Locator“ (jeden přístupový bod), ADR 0006.
*Jak:* jediné povolené místo je `scripts/level/actors.gd` (`class_name Actors`, jen `static func`, bez stavu
a bez autoloadu), strážce chytá i obejití přes `Actors.*_GROUP`. Smyčky: `for z in Actors.zombies(get_tree()):`,
`Actors.players(get_tree())`. Cíl podle polohy: `Actors.nearest_player(get_tree(), pos)` nebo
`nearest_player_distance(...)` (INF, když hráč není). `Actors.first_player(...)` jen pro místního hráče
(kamera, UI, ladění) s komentářem, že je dočasné do co-opu. V horké smyčce (každý snímek) iteruj `players()` sám, bez alokací.

### §7 Žádné volání metod textem — hlídá: ano (`dynamic-call`)
Ne `node.call("take_hit", …)`, `callv("…")` ani `has_method("…")`. Místo toho `class_name` + `as` a typované
volání, nebo signál. *Proč:* překlep v textu Godot neodhalí, volání tiše selže a refaktor ho nenajde.
*Zdroj:* godot-best-practices „Rozhraní v Godotu“. *Příklad:* `var pl := n as Player` a pak `pl.…`
(`scenes/daynight/day_night.gd`). `call_deferred` se nehlídá.

### §8 Nový autoload jen s rozhodnutím — hlídá: ano (`autoload`)
Povolené jsou `Events`, `InputActions` a `_mcp_game_helper` (ADR 0005). Další globální singleton jen se
zápisem do ADR nebo logu a ručním doplněním do baseline. *Proč:* globální stav svádí k provázání všeho se vším.
*Zdroj:* Nystrom „Singleton“, godot-best-practices „Autoloady versus běžné uzly“.

### §9 Čistá logika ve `static func` s testem — hlídá: review
Výpočty, stavové automaty a pravidla (šíření, výdrž, slyšení) patří do `scripts/<oblast>/*.gd` jako
`static func` a mají test v `game/tests/test_<oblast>.gd`. Uzel ve scéně jen sbírá vstupy a volá logiku.
*Zdroj:* CLAUDE.md. *Příklad:* `stash_logic.gd` + `tests/test_stash_logic.gd`; `ZombieBrain.can_hear(...)`.

### §10 Laditelné hodnoty jako `@export var tune_*` — hlídá: review
Ve skupině `tunable` (panel F1), naladěný preset v `game/presets/`. Žádná magická čísla v logice.
*Zdroj:* CLAUDE.md. *Příklad:* `@export var tune_walk_speed: float = 3.5` v `player.gd`.

### §11 Stav má jednoho vlastníka — hlídá: review
Každý údaj (výdrž, fáze proudu, stav zóny) mění jen jeden uzel (viz mapa). Ostatní ho čtou nebo dostanou
signálem. *Proč:* dvě kopie stavu se rozejdou a chyba se špatně hledá. *Zdroj:* Nystrom „Observer“, „Component“.

### §12 Ladění a UI odděleně od logiky — hlídá: review
Ladicí kreslení, texty a overlaye jsou ve vlastních souborech (`*_debug.gd`, UI scény) a logika o nich neví.
*Příklad:* `zombie_debug.gd`, `melee_debug.gd`. F1 a F2 jen v debug buildu (CLAUDE.md).

### §13 Komponenty střídmě — hlídá: review
Rozdělovat podle domén (smysly, pohyb, boj), ne na desítky mikrokomponent. Komponenta je dítě entity
s `class_name`, rodič ji volá přímo, ona hlásí signálem. *Zdroj:* Nystrom „Component“ (varování před
přehnanou modularitou). *Příklad:* `Needs`, `Inventory`, `PlayerGrapple` u hráče.

### §14 Optimalizace pozdě a s měřením — hlídá: review
Nejdřív čistý tvar, optimalizace až po ustálení návrhu a s měřením (FPS se zámkem, záznam pokusů) před a po.
*Zdroj:* Nystrom „Architektura a výkon“. Prototyp se nesmí stát produktem: kód „na zkoušku“ se buď uklidí, nebo zahodí.

### §15 Výjimka jen s důvodem — hlídá: ano (`arch-ok-reason`)
`# arch-ok: <proč je to tady v pořádku>`. Výjimka je pro skutečný okrajový případ (např. ladicí nástroj,
který opravdu potřebuje projít všechny zombie), ne pro obejití pravidla. QA kontroluje, že důvody dávají smysl.

## Jak přidat novou funkci

1. Přečti specifikaci v `docs/design/` a tuto mapu: kdo je vlastník stavu, který systém to bude dělat.
2. Čistou logiku napiš jako `static func` do `scripts/<oblast>/` a začni testem (červený → zelený).
3. Uzel ve scéně jen spojuje: vstup → logika → stav → signál. Když hlavní soubor entity přesahuje 600 ř.,
   přidej komponentu (dítě s `class_name`), ne další blok funkcí.
4. Vstup přes `InputActions.ACTIONS` a vstupní vrstvu (`*_input.gd`), ne `Input.` v herním objektu.
5. Vzdáleným systémům dej vědět novým signálem v `Events` a hned ho někde vysílej.
6. Na jiné uzly sahej přes typy (`class_name`, `as`), ne přes `.call("…")` a cesty `../`.
7. Laditelná čísla jako `@export var tune_*` ve skupině `tunable`; ladicí výpis do `*_debug.gd`.
8. `python tools/run_tests.py`: musí projít i `[zdz-arch]`. Když dluh klesl, spusť
   `python tools/check_architecture.py --update-baseline` a commitni baseline.
9. Kdyby bylo opravdu nutné pravidlo porušit: `# arch-ok: <důvod>`, nebo (u zvýšení baseline) zápis do logu.

## Varování Godotu (`project.godot`)

Zatím **nezapnutá**. Bez editoru se varování nevypisují (jdou jen do debuggeru editoru), takže by je testy
neověřily, a `unsafe_*` by kvůli dnešnímu dynamickému volání (~280 řádků) zahltila editor. Typy spolehlivě hlídá
`[zdz-arch]`. Plán: po kroku 1 úklidu ověřit v editoru `debug/gdscript/warnings/untyped_declaration=1`
(varování); pokud nehlásí stovky proměnných cyklů, zapnout. `unsafe_method_access` až po kroku 1 a 4.

## Dluh a pořadí úklidu (návrh ke schválení, zatím se NEDĚLÁ)

Stav baseline k 2026-12-18: 369 položek v 53 souborech, z toho 276 řádků volání textem, 53 dotazů na
skupiny, 25 čtení vstupu mimo vrstvu, 11 souborů přes 600 ř. (zombie 3907, melee 1650, spread_director 1418,
domov_bots 1125, player 1039, …). Odhady jsou v kolech práce AI týmu. Každý krok na vlastní větvi `exp/`.

1. **`class_name` pro zombie, melee a spread_director + typovaná volání** místo `.call("…")`.
   Cíl: dynamic-call ~276 → pod 100. 1–2 kola. Riziko nízké (stejné chování, jen typy).
   Ověření: testy, boti (`tests/domov_bots.gd`), pokles čísla v baseline.
2. **Jedno místo pro dotazy na hráče a zombie** (static pomocník, např. `scripts/level/actors.gd`, ne nový
   autoload; počítá s více hráči, převezme `_players` / `_nearest_player`). Cíl: group-query 53 → pod 10.
   1 kolo. Riziko nízké. Ověření: testy, smoke, co-op jako budoucí kontrola.
   *Hotovo 2026-12-18 (`exp/uklid-dotazy`): group-query 53 → 0, modul `Actors` (viz §6).*
3. **Vstupní vrstva `player_input.gd`** pro hráče a melee; interaktivní objekty (svítilna, kontejner,
   generátor) dostanou interakci od hráče místo čtení `Input`. Cíl: input-outside-layer 25 → ~0. ~2 kola.
   Riziko střední (pocit z ovládání). Ověření: testy, boti, zahrát si (F1/F2), záznam pokusů.
4. **`zombie.gd` na 3–4 komponenty** (střídmě): bariéry (dveře, okna, lezení, ~1200 ř.), procházení (~750),
   obrana (~350), kousač a aktivace (~350). Koordinátor `zombie.gd` pod ~1200 ř. 3–4 kola. Riziko vysoké
   (AI je jádro hry). Ověření: testy, boti a záznam pokusů před a po (`export_runs --analyze`), shodné metriky.
   Až po krocích 1–2 (typy a jedno místo dotazů rozdělení zjednoduší).
5. **`melee.gd` a `spread_director.gd`** stejným postupem (logika do `scripts/`, 1–2 komponenty). ~2 kola každý.

Po každém kroku: `--update-baseline` (ráčna utáhne), zápis do logu a CHANGELOGu.
