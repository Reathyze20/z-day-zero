# Prohlídka Godot editoru na projektu Z Day Zero

Cca 1,5 až 2 hodiny, 12 kroků. Cíl: abys uměl **sám zkontrolovat práci AI týmu**, aniž bys
programoval. Každý krok má stejnou stavbu: **Udělej** (co máš udělat), **Uvidíš** (podle čeho poznáš,
že je to správně) a **Proč** (k čemu ti to je při kontrole).

Projdeme ji spolu: ty ovládáš editor, já říkám, co dál a co kde hledat. Když se něco liší od popisu,
napiš mi to a oprava patří do tohoto souboru.

## Příprava (5 minut)

1. V rootu projektu: `python tools/run_godot.py --editor` (nebo VS Code task „ZDZ: Open editor“).
   Otevře se projekt `game/`.
2. **Bezpečnost:** prohlídka nic nerozbije, ale kdyby ano, vrátíš to přes git.
   Před začátkem: `git switch -c exp/prohlidka`. Po konci buď `git restore .` a `git switch main`,
   nebo to nech být a větev smaž.
3. Nic z tohohle nemusíš ukládat. Když se Godot zeptá „Uložit změny?“, odpověz **Ne**.
   Výjimku uvedu u kroku, kde se ukládá záměrně.

Rozložení okna (v základu): vlevo nahoře **Scene** (strom uzlů), vlevo dole **FileSystem**,
uprostřed viewport s přepínačem **2D / 3D / Script / AssetLib** nahoře, vpravo **Inspector**,
dole panely **Output / Debugger / Audio / Animation** a vpravo nahoře tlačítka **Spustit**.

---

## Krok 1: Struktura projektu (FileSystem) · 10 min

**Udělej:** Ve FileSystem dole vlevo rozklikni `res://`. Projdi `scenes/`, `scripts/`,
`assets/models/`, `presets/`, `tests/`, `addons/`.

**Uvidíš:**
- `scenes/level/zombie_arena.tscn` (aréna, hlavní scéna), `scenes/player/`, `scenes/zombie/`,
  `scenes/debug/`, `scenes/lookdev/`.
- Vedle každé scény leží její skript (`player.tscn` + `player.gd`). Tak to má být (viz `CLAUDE.md`).
- `assets/models/*.glb`: generované modely. K nim jsou soubory `.import` (to je Godot, ne my).
- `tests/test_*.gd`: testy. `presets/`: uložené ladění z F1.

**Proč:** Když AI přidá soubor na divné místo (třeba model mimo `assets/models/`, skript daleko od scény),
poznáš to hned. Ručně nikdy neupravuj `assets/models/`, mění se jen generátor.

## Krok 2: Otevřít scénu a číst strom uzlů · 10 min

**Udělej:** Dvojklik na `scenes/level/zombie_arena.tscn`. Podívej se do **Scene** vlevo nahoře.

**Uvidíš** (kořen `Main`):
`WorldEnvironment`, `Sun`, `Arena`, `Player`, `Zombie`, `DebugOverlay`, `TuningPanel`,
`PlaytestNotesPanel`, `CameraRig`.
- Ikona **klapky** vedle `Player` a `Zombie` znamená, že jde o **instanci jiné scény**. Klikni na ni a otevře
  se `player.tscn` / `zombie.tscn`.
- Ikona **svitku** vedle uzlu = připojený skript.

**Proč:** Strom je „mapa hry“. Při kontrole se ptej: je tu uzel, který tu být nemá? Chybí něco, co AI
slíbila? Jsou věci ve správné scéně? Nová funkce se má dát najít v těchto místech, ne roztroušeně.

## Krok 3: Viewport 3D a pohyb po scéně · 10 min

**Udělej:** Přepni nahoře na **3D**. Pravé tlačítko myši + **WASD** = létání, kolečko = přiblížení,
**F** = zaměřit vybraný uzel. Klikni na `Player` ve stromu, pak na `Zombie`.

**Uvidíš:** Aréna 30 × 30 m (příčka s úzkým průchodem, místnost vlevo, sloupy a „auta“). Hráč dole (z = 12),
zombie nahoře (z = -11).
- Zdi a sloupy jsou kvádry (greybox, záměrně).
- V editoru uvidíš u postav jen **kapsle** (`Body`, `Nose`). Modely z 0.0.3a (`postava_hrac`, `zombie_zakladni`)
  se do `PlayerVisual` / `ZombieVisual` načtou **až za běhu hry** (komponenta `CharacterVisual`). Skutečný vzhled uvidíš po F5
  nebo v kroku 10 a 11.

**Proč:** Na rozložení scény se díváš očima: je aréna průchozí, jsou věci v měřítku? U greyboxu je to hlavní kontrola.

## Krok 4: Inspector (vlastnosti a `tune_*`) · 15 min

**Udělej:** Vyber uzel `Zombie` ve stromu. V **Inspectoru** vpravo najdi skupinu `Script Variables`.

**Uvidíš:** Číselné hodnoty `tune_wander_speed`, `tune_chase_speed`, `tune_burst_speed`, `tune_sense_*` a další.
Mají posuvníky s mezemi (min/max z `@export_range`). Změň `tune_chase_speed` třeba na 6 a spusť hru (krok 6).
Pak to **vrať** (Ctrl+Z) nebo nic neukládej.
- Stejné hodnoty jsou v uzlu `Player` (rychlosti, stamina, hluk) a v `CameraRig`.
- Záložka **Node** vedle Inspectoru (vpravo nahoře) ukazuje signály a **Groups**: `zombie`, `player`, `tunable`.

**Proč:** To je celé „ladění zábavy“. Číslo, které nevidíš v Inspectoru ani v F1, AI zřejmě zahrnula do kódu napevno,
a to je porušení pravidla v `CLAUDE.md`. Skupina `tunable` rozhoduje, co se objeví v panelu F1.

## Krok 5: Skripty (Script editor) a testy · 15 min

**Udělej:** Klikni na ikonu svitku u uzlu `Zombie` (nebo přepni nahoře na **Script**).
Otevři `scenes/zombie/zombie.gd`, pak `scripts/zombie/zombie_brain.gd`.

**Uvidíš:**
- `zombie_brain.gd` je „mozek“ jako čisté `static func` bez uzlů: stavy `WANDER, INVESTIGATE, CHASE, SEARCH, ATTACK`
  a rozhodovací funkce.
- `zombie.gd` je „tělo“: pohyb, zrak, sluch, které mozek volá.
- Statické typy všude (`var speed: float`, `func f(x: int) -> void`). Komentáře česky.
- Otevři `tests/test_zombie.gd`. Každá `test_*` metoda ověřuje jedno pravidlo mozku.

**Proč:** Nemusíš rozumět každému řádku. Kontroluj tři věci: (1) logika je v `static func` a má test, (2) hodnoty jsou `tune_*`,
(3) komunikace mezi systémy jde přes `Events` (`scripts/autoload/events.gd`: `noise_emitted`, `player_grabbed`, `zone_state_changed`),
ne přes dlouhé cesty typu `get_node("../../..")`.
Hledání v celém projektu: **Ctrl+Shift+F**.

## Krok 6: Spuštění hry a ovládání · 10 min

**Udělej:** Klávesa **F5** spustí projektovou hlavní scénu (aréna). **F6** spustí právě otevřenou scénu.
Hraj: **WASD** chůze, **Shift** sprint, **Ctrl** plížení, **Q / R** otočení kamery po 90°, myš míří postavu, kolečko zoom.
Zavření hry: **F8** (nebo zavři okno).

**Uvidíš:** Zombie bloudí. Když projdeš kolem ve sprintu, uslyší tě (hluk kroků 0 / 2 / 8 / 18 m) a vyrazí.
Když tě chytí, zástupný stav „chycení“ tě znehybní (rvačka přijde později).

**Proč:** Spuštění po každém kroku je jediný skutečný test zábavy. AI může mít zelené testy a přitom hra nevypadá dobře.

## Krok 7: Debug nástroje ve hře (F1, F2, F3) · 10 min

**Udělej:** Za běhu hry:
- **F3** zapne overlay: prstenec hluku, pruh staminy, u zombie stav nad hlavou, kužel vidění a `last_known`.
- **F1** otevře ladicí panel: posuvníky všech `tune_*`. Nahoře jde uložit preset do `game/presets/`.
- **F2** otevře pole na poznámku (hra se pozastaví). Enter ji uloží, Esc zavře.

**Uvidíš:** Změna posuvníku v F1 se projeví hned. Stav zombie v F3 přechází mezi `WANDER → INVESTIGATE → CHASE → SEARCH`.
Poznámky z F2 se ukládají do `user://playtest_notes.json`. Zpracuje je `/verdikt`.

**Proč:** Tohle jsou tvoje nástroje režiséra. Podle `docs/decisions/log.md` jsi dosud nezkusil uložení presetu v F1 a poznámky ve F2,
tak to teď udělej a řekni mi, jestli to funguje.

## Krok 8: Debugger, Output a chyby · 10 min

**Udělej:** Spusť hru (F5). Dole se objeví **Output** a **Debugger**. V Debuggeru projdi záložky:
**Stack Trace**, **Errors**, **Profiler**, **Visual Profiler**, **Monitors**.

**Uvidíš:**
- **Output** vypisuje hlášky skriptů a chyby (červená). Čistý start = žádná červená, žádné `SCRIPT ERROR`.
- **Errors** shromažďuje chyby a varování i za běhu.
- V **Scene** vlevo nahoře přibyly přepínače **Local / Remote**. **Remote** ukáže strom uzlů běžící hry
  (zombie se v něm hýbe, klikem vidíš její aktuální hodnoty v Inspectoru).
- Zkus **zarážku**: v Script editoru klikni vlevo od čísla řádku, objeví se červená tečka. Hra se na tom řádku zastaví.
  Tečku smaž dalším klikem. Pokračování: **F12** (nebo tlačítko Continue).

**Proč:** Jedna oranžová či červená řádka v Output je často první signál, že AI něco rozbila. Test runner (`python tools/run_tests.py`)
selže i na `SCRIPT ERROR`, ale ty to uvidíš dřív a přímo. Remote strom ti ukáže „co zombie právě dělá“ bez čtení kódu.

## Krok 9: Profiler a výkon · 10 min

**Udělej:** Za běhu hry v Debuggeru otevři **Monitors** (FPS, paměť, počet objektů, draw calls) a **Profiler**
(tlačítko **Start**, pak po pár sekundách **Stop**, a seřaď podle času).

**Uvidíš:** FPS aréna drží snadno 60. U profileru se podívej na řádky s největším časem. Většinou tam je fyzika
(`_physics_process`) a zombie zrak (paprsky).

**Proč:** Cíl pilotu je **60 FPS na středním HW** (roadmapa, interiéry). Až přibudou město a interiéry, tohle je způsob, jak
poznat, že nová funkce zpomaluje hru, dřív než to řekne playtester. Kdo nic neměří, hádá.

## Krok 10: Import modelů (.glb) · 15 min

**Udělej:** Ve FileSystem klikni na `assets/models/postava_hrac.glb`, pak vlevo nahoře vedle Sceny na záložku **Import**.
Dvojklik na `.glb` otevře náhled scény. Ve **Scene** rozbal uzly modelu.

**Uvidíš:**
- Záložka **Import**: „Import As: Scene“, `animation/import = true`, `animation/fps = 30`. Tlačítko **Reimport**.
- Struktura modelu: `Skeleton3D` se 16 kostmi, jeden mesh na kost (`mesh_<kost>`), `AnimationPlayer`
  s klipy `idle`, `sneak`, `walk`, `run` (u zombie `idle`, `shamble`, `run`).
- Rozbal `rodinny_dum_a.glb` a klikni na mesh: v Inspectoru je materiál s texturou `*_palette.png` (jedna paleta barev).
- Počet trojúhelníků ukáže pohled **View → Display Advanced → Information** (nebo v 3D viewportu menu **Perspective →
  Display Information**). Rozpočet: postavy < 2 000, panelák ≤ 5 000 (viz `docs/art-style.md`).

**Proč:** Modely se generují z Blenderu. Tady kontroluješ, že do hry dorazil model s kostrou, animacemi a rozpočtem,
tedy že pipeline nelže. Nikdy tu model neupravuj: změní se generátor v `art/blender/generators/`.

## Krok 11: Animace a postava ve hře · 10 min

**Udělej:** Model se do postavy vkládá až za běhu, takže v `player.tscn` animace v editoru neuvidíš. Dvě cesty:
- **Z modelu:** ve FileSystem dvojklik na `assets/models/postava_hrac.glb`, v dialogu zvol **Open Anyway**
  (jen prohlížení, nic neukládej). Ve Scene vyber uzel `AnimationPlayer`, dole se otevře panel **Animation**,
  vyber klip `walk` a stiskni přehrát. Pak totéž s `zombie_zakladni.glb` (`shamble`, `run`).
- **Za běhu:** spusť hru (F5), ve Scene přepni na **Remote** a rozbal `Player → Visual → PlayerVisual`.
  Uvidíš tam vložený model s kostrou a `AnimationPlayer`.

**Uvidíš:** Smyčková chůze, noha neklouže. Tempo klipu se ve hře mění podle skutečné rychlosti
(`scripts/anim/locomotion_anim.gd`).

**Proč:** Animace je rychlá kontrola kvality (nohy, hrbení zombie, plynulá smyčka). Tady ji vidíš bez spuštění hry
a můžeš říct „zombie se moc hrbí“ nebo „chůze je příliš rychlá“. Přesně takovou poznámku pak zapíšeš přes review board.

## Krok 12: godot-ai (MCP) a spolupráce s AI · 10 min

**Udělej:** Podívej se v editoru na dock **Godot AI** (plugin `addons/godot_ai`, ADR 0005) a v nabídce
**Project → Project Settings → Plugins**, že je zapnutý.

**Uvidíš:** Přes tento plugin může AI otevírat scény, vytvářet uzly, číst logy, pouštět hru a dělat screenshot editoru.
Změny, které AI udělá takto, se **ukážou v editoru živě**: ve Scene stromu, v Inspectoru a v souboru scény.

**Proč:** Díváš se tedy do téhož editoru jako AI. Když AI napíše „přidal jsem uzel X“, otevři Scene a ověř to (Ctrl+F v Scene).
Každou změnu scény navíc uvidíš v `git diff` jako text v `.tscn`.

---

## Rychlá kontrola práce AI za 5 minut (tahák)

1. `git status` a `git diff --stat`: sedí rozsah změn se zadáním? Nic navíc (hlavně v `game/assets/models/`)?
2. `python tools/run_tests.py`: zelené? V logu žádný `SCRIPT ERROR`?
3. Editor: Output po spuštění bez červené. Scene strom odpovídá slibu.
4. F5: hra se spustí, nová funkce je vidět (F3), čísla jdou ladit (F1).
5. Inspector: nové hodnoty jsou `tune_*` ve skupině `tunable`.
6. Review board (`python tools/review_board.py`): u assetů verdikt Schválit / Přepracovat.
7. `CHANGELOG.md` a `docs/decisions/log.md` mají zápis. Commit je po kroku.

## Klávesové zkratky

| Akce | Zkratka |
|---|---|
| Spustit projekt / spustit aktuální scénu | F5 / F6 |
| Zastavit hru | F8 |
| Uložit scénu | Ctrl+S |
| Vrátit krok | Ctrl+Z |
| Hledat v projektu | Ctrl+Shift+F |
| Rychle otevřít scénu / skript | Ctrl+Shift+O / Ctrl+Alt+O |
| Zaměřit vybraný uzel v 3D | F |
| Létání v 3D | pravé tlačítko myši + WASD |

## Slovníček

- **Uzel (Node)**: základní stavební kámen. **Scéna** = strom uzlů uložený do `.tscn`, jde ji vložit do jiné scény (instance).
- **Inspector**: vlastnosti vybraného uzlu. **Export** (`@export`) = vlastnost viditelná v Inspectoru.
- **Autoload**: skript, který se načte vždy a je dostupný odkudkoli (`InputActions`, `Events`).
- **Signál**: událost, na kterou se systémy přihlásí (`Events.noise_emitted`).
- **Skupina (group)**: štítek na uzlu (`tunable`, `player`, `zombie`) pro hromadné vyhledání.
- **greybox**: prototyp z kvádrů a kapslí, bez finální grafiky.
- **Navmesh**: plocha, po které zombie hledá cestu. Staví se při startu arény.
