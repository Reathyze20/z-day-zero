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
