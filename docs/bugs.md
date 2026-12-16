# Bugy

## BUG-1: Panel ladění F1 přetéká okno, spodní posuvníky a „Uložit preset“ jsou nedostupné  [opraveno: posuvníky ve ScrollContaineru, tlačítko Uložit preset mimo scroll]
- Verze / milník: 0.0.2 (vyvíjí se 0.0.3 Infikovaný)
- Kroky: 1. Spustit `zombie_arena.tscn`. 2. Stisknout F1.
- Očekávání: Všechny `tune_*` (hráč, zombie, kamera) se dají ovládat a uložit preset.
- Skutečnost: Panel má výšku 1683 px v okně 900 px (`get_ui_elements`); od `Zombie.tune_sight_range` níž nejsou vidět a tlačítko „Uložit preset“ (y = 1637) je mimo obrazovku. Panel nemá scroll. Po přidání 22 hodnot zombie je panel prakticky nepoužitelný.
- Závažnost: vadí

## BUG-2: Hlavní scéna se při `project_run mode=main` spustila jako stará `main.tscn`  [otevřený]
- Verze / milník: 0.0.3
- Kroky: 1. `project_run` s výchozím `mode=main`.
- Očekávání: Spustí se aréna (`project.godot`: `run/main_scene="res://scenes/level/zombie_arena.tscn"`).
- Skutečnost: Spustila se `res://scenes/main/main.tscn` (bez zombie); `editor_state.current_scene` také ukazuje `main.tscn`. Pravděpodobně editor nenačetl změnu `project.godot` (nutné restartovat/znovu načíst projekt). Přes `mode=custom` aréna běží. Prověřit, že export / `tools/run_godot.py` aréna spouští správně.
- Závažnost: kosmetika

## BUG-3: GDScript varování (shadowing) v nových skriptech  [opraveno: shadowing odstraněn]
- Verze / milník: 0.0.3
- Kroky: 1. Otevřít projekt v editoru, `logs_read source=editor`.
- Očekávání: Bez varování.
- Skutečnost: `zombie.gd:166` lokální `visible` stíní `Node3D.visible`; `zombie.gd:189` parametr `position` stíní `Node3D.position`; `zombie_debug.gd:132` lokální `show` stíní metodu `Node3D.show`. Plus starší `tuning_panel.gd:117` ternární operátor s nekompatibilními typy.
- Závažnost: kosmetika

## BUG-4: Po uvolnění z chycení stojící hráč je chycen dokola  [opraveno: výchozí tune_post_grab_daze 2,0 s (minimum pro plížení 1,875 s, test)]
- Verze / milník: 0.0.3
- Kroky: 1. Nechat se chytit. 2. Po uvolnění (2 s) zůstat stát / jít pomalu (plížení).
- Očekávání: Po uvolnění má hráč realistickou šanci utéct (pravidlo 13: zombie přejde do SEARCH).
- Skutečnost: Zombie po `tune_post_grab_daze` (1,5 s, není ve specifikaci) stojí na hráči (`last_known` = jeho pozice, `tune_sense_radius` 1,5 m) a chytí ho znovu: čítač chycení vzrostl na 11 za cca 30 s. Plížením (1,6 m/s) se za 1,5 s uteče jen 2,4 m, což je uvnitř blízkého smyslu. Pro režiséra k posouzení; k úvaze je odstrčení hráče/zombie při uvolnění, nebo delší daze. `tune_post_grab_daze` chybí ve specifikaci (tabulka sekce 4).
- Závažnost: vadí

## BUG-5: Varování GDScriptu v tuning_panel.gd:122 trvá (ternární operátor int/float)  [otevřený]
- Verze / milník: 0.0.3a (VERSION 0.0.2)
- Kroky: 1. Otevřít projekt v editoru, `logs_read source=editor`.
- Očekávání: Bez varování (BUG-3 je označen jako opravený).
- Skutečnost: `GDScript::reload: Values of the ternary operator are not mutually compatible` v `res://scenes/debug/tuning_panel.gd` řádek 122 (`int(v) if ... else v`). Zbytek BUG-3 (shadowing) se neobjevil.
- Závažnost: kosmetika

## BUG-6: Hráč a zombie se v 3/4 pohledu hůř rozlišují (stejné oblečení)  [upraveno v kole 2, čeká na ověření hrou]
- Verze / milník: 0.0.3a
- Kroky: 1. Spustit arénu, dojít k zombie na pár metrů, screenshot z výchozí kamery (s F3 i bez).
- Očekávání: Spec sekce 6 bod 1/4: zombie poznatelná do 2 s a na 14 m od hráče.
- Skutečnost: Oba mají šedou mikinu, džíny a tmavé vlasy; rozdíl je jen drobná zelená kůže (ruce, hlava) pár pixelů na screenshotu 1000 px. Na 14 m nelze z MCP screenshotu spolehlivě posoudit; k posouzení člověkem.
- Závažnost: vadí (předběžně, ověřit hraním)
- Poznámka producenta: po kole 2 má zombie zelenošedou mikinu, tmavší džíny, odkrytou zelenou šíji a temeno, velké dlaně a větší krev; nutno posoudit v kameře hry.

## BUG-7: Kousnutí se při výchozí kameře může spustit mimo obraz a F3 ho přesto zapíše jako „viděl“  [opraveno v 843dff8: spouštěč i „viděl“ / „sledoval“ vyžadují souseda v záběru kamery s rezervou 8 % (`NeighbourBrain.in_view`, test); z průchodu se kousnutí spustí až blíž, ~6–9 m]
- Verze / milník: 0.0.3c P1 (VERSION 0.0.2, větev exp/promena-a-utek, 4c56ecf)
- Kroky: 1. Spustit arénu s výchozí kamerou (`camera_rig.gd`: distance 18 m, pitch 55°, yaw 45°, fov 40°, okno 1600×900). 2. Dojít ze startu [8, 12] do průchodu v příčce (x≈3, z≈−4) a zastavit se. 3. Spouštěč (a) platí (soused 13 m, bez zdi), kousač za ~1,1 s kousne.
- Očekávání: Pravidlo 6: „Kousnutí se nikdy neděje mimo obraz bez šance ho vidět“. Měření „viděl kousnutí“ (pravidlo 15, kritérium playtestu 1) odpovídá tomu, co hráč viděl na obrazovce.
- Skutečnost: Spouštěč i „viděl“ zkoumají jen vzdálenost (≤ 15 m, resp. ≤ 18 m) a paprsek bez zdi (`neighbour.gd` `_should_trigger`, `turn_scenario.gd` `_on_bitten`), ne záběr kamery. Výpočet z parametrů kamery: horní okraj obrazu je na zemi ~10,7 m před hráčem (směr SZ), soused z průchodu leží ~12,0 m vpřed a ~5 m bokem, tedy ~1,3 m za horním okrajem. Kousač z [−14, −14] je ~19 m vpřed. Když hráč v průchodu stojí, kousnutí proběhne mimo obraz a F3 zapíše „viděl“. Do severní zóny se jde jen tímto průchodem, takže to není okrajový případ. Hodnota je spočtená, screenshotem neověřená (MCP neběžel). Specifikace v sekci 7 průchod ve 13 m výslovně počítá jako uvnitř poloměru, je to tedy rozpor mezi specifikací a kamerou. Rozhodnout musí designér: menší `tune_trigger_radius`, kontrola záběru kamery, nebo jiná pozice souseda či kamery.
- Závažnost: vadí
