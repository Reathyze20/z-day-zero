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

## BUG-8: Zombie z místa proměny nechodí na východ a jihovýchod arény, kritérium pokrytí (≥ 7/9 sektorů za 5 min) neplní  [upraveno, čeká na ověření: na aréně je domov procházení střed arény (`fixed_wander_home`), simulační test startuje z (−9, −9) s délkami cest kolem zdí]
- Verze / milník: 0.0.3b Procházení (VERSION 0.0.2, větev exp/promena-a-utek, necommitnutý strom nad 207e81d)
- Kroky: 1. Aréna, zombie aktivovaná na místě souseda (−9, −9) jako po proměně (`neighbour.gd` → `zombie.activate(_home…)`), bez hráče. 2. 5 min procházení, F3 / `wander_stats()`. (Ověřeno headless: celá scéna `zombie_arena.tscn`, `--fixed-fps 60`, 7 běhů; MCP editor neběžel.)
- Očekávání: Spec sekce 6, kritérium 1: za 2 min ≥ 4/9 a za 5 min ≥ 7/9 sektorů, včetně místnosti a průchodu.
- Skutečnost: Sektory za 5 min 6, 6, 6, 6, 5, 5, 7 (≥ 7 jen 1/7 běhů); za 2 min jednou jen 3. Body (12, 12), (11, 1) a (6,5; 7,5) leží 22–30 m od domova (−9, −9), tedy za `tune_wander_radius` 20 m (pravidlo 2), a nejsou nikdy kandidáty. Sektor 8 (JV, včetně startu hráče [8, 12] a auta) a sektor 5 (V) zombie prakticky nenavštíví. Výběr úseků nad skutečnou navmesh arény, 40 seedů: domov (−9, −9) → ≥ 7 sektorů 19/40, sektory 5 a 8 0/40, POI 6, 9, 12 0 návštěv. Ani ze starého startu (0, −11) se nikdy nevybere (12, 12) a (−12, 8) (25,9 a 22,5 m od domova). `test_simulated_wander_covers_arena_and_varies_directions` počítá se startem (0, −11) a délkou cesty = vzdušná čára × 1,15, proto prochází. Rozhodnout musí designér: větší `tune_wander_radius`, jiné POI, nebo jiné kritérium pro arénu s proměnou (a jestli je jihovýchod jako „bezpečný start“ záměr).
- Závažnost: vadí

## BUG-9: Po návratu ze SEARCH zombie nejdřív 2 s „vyrušeně“ kouká ke starému hluku z doby před honičkou  [upraveno, čeká na ověření: odchod z WANDER maže `_glance_requested` i `_bias_left` (test)]
- Verze / milník: 0.0.3b Procházení (VERSION 0.0.2, necommitnutý strom nad 207e81d)
- Kroky: 1. Zombie ve WANDER vidí hráče (běží reakční doba). 2. Ve stejné chvíli přijde hluk v pásmu „tuší“ (např. chůze 10 m daleko bez zdi). 3. Zombie přejde do CHASE → ATTACK → SEARCH → WANDER.
- Očekávání: Vyrušení patří jen do WANDER (pravidla 20–21); po SEARCH platí pravidlo 10 (pauza 0 a první úsek k nejbližšímu POI), žádný starý podnět.
- Skutečnost: `_maybe_glance` nastaví `_glance_requested = true`, ale `_wander_move` ho při viděném hráči (`target != null`) nezpracuje a `_enter_state` ho nemaže. Po návratu do WANDER je první podstav `GLANCE` (ověřeno headless: podstavy po návratu `["GLANCE", "WALK"]`) – zombie 2 s stojí a kouká k místu hluku z doby před honičkou a znovu se zapne `_bias_*` k tomuto místu.
- Závažnost: kosmetika

## BUG-10: Při zaoblování rohu se zombie otírá o hranu průchodu v příčce a o sloup (−2, −9)  [otevřený]
- Verze / milník: 0.0.3b Procházení (VERSION 0.0.2, necommitnutý strom nad 207e81d)
- Kroky: 1. Procházení 5 min (headless, 7 běhů). 2. Sledovat kolize `move_and_slide` se svislými stěnami při WALK/BACK.
- Očekávání: Pravidlo 13–14: plynulá chůze, změna rychlosti nejvýš `tune_wander_accel` (2 m/s²), rohy zaoblené bez kontaktu se zdí.
- Skutečnost: Ve 4 ze 7 běhů 17–34 snímků s kolizí, vždy na konvexních rozích: konce příčky v průchodu (2,34; −3,74) a (3,79; −4,48) a roh sloupu (−1,3; −9,8). Kapsle (r 0,35 m) se dotkne rohu, protože předhled 0,8 m řeže roh cesty a navmesh má rezervu jen 0,5 m. Rychlost skočí o 0,1–0,2 m/s za snímek (až 12 m/s²). K zaseknutí nedošlo (0 zaseknutí, 0 stání > 5 s), vizuálně jde jen o škrtnutí; ověřit okem, jestli to vypadá jako drhnutí.
- Závažnost: kosmetika

## BUG-11: Při nízké `tune_wander_turn_speed` souvislé stání přesáhne `tune_wander_pause_max` + 2 s (pravidlo 19)  [upraveno, čeká na ověření: `Wander.pause_hard_cap` odečte nejhorší otočení na místě a rozjezd (test pro rychlost otáčení 1-6)]
- Verze / milník: 0.0.3b Procházení (VERSION 0.0.2, necommitnutý strom nad 207e81d)
- Kroky: 1. V F1 nastavit `Zombie.tune_wander_turn_speed` na 1,0 (spodní mez rozsahu ve specifikaci i `@export_range`). 2. 5 min procházení, F3 „stání max“.
- Očekávání: Pravidlo 19: stání nikdy nepřesáhne `tune_wander_pause_max` + 2 s = 5 s.
- Skutečnost: Nejdelší stání 4,6 / 5,1 / 5,5 s (3 běhy headless). Pauza smí trvat až max + 0,5 s a pak se zombie otáčí na místě až o 180°; komentář u `Wander.TURN_IN_PLACE_WORST` počítá s nejnižší rychlostí otáčení 2,5 rad/s, rozsah ale povoluje 1,0. Při výchozích hodnotách je stání 2,7–3,8 s, v pořádku.
- Závažnost: kosmetika

## BUG-12: Kritéria 2 a 4 na hraně: málo stání a občas 3 návštěvy téhož POI v 6 úsecích  [upraveno, čeká na ověření: pauza 2,5-4,5 s v 90 %, tvrdé pravidlo „ne 3× v 6 úsecích“ ve `choose_leg` (test)]
- Verze / milník: 0.0.3b Procházení (VERSION 0.0.2, necommitnutý strom nad 207e81d)
- Kroky: 1. 5 min procházení s výchozími `tune_*` (headless, 7 běhů, domov (−9, −9)).
- Očekávání: Kritérium 2: podíl stání 15–40 %. Kritérium 4: ≤ 2 návštěvy téhož POI v 6 po sobě jdoucích úsecích.
- Skutečnost: Podíl stání 14,4 / 17,3 / 13,5 / 13,8 / 15,7 / 16,9 / 15,9 % (3/7 pod 15 %). Okna 6 úseků s 3 návštěvami téhož POI ve 2/7 bězích (2 a 4 okna, např. 14, 13, 14, 13, 8, 13 – návrat a pak znovu). Simulační test toleruje až 5 % takových oken (sám hlásí 9/273), specifikace to bere absolutně. Spíš k ladění (`tune_pause_chance`, `tune_backtrack_chance`, `tune_memory_floor`) nebo úpravě kritéria designérem.
- Závažnost: kosmetika

## BUG-13: Pokus skončí ESCAPED v okamžiku proměny, dřív než zombie ze souseda vstane; její následné chycení se už nezapíše  [upraveno, čeká na ověření: evaluate_attempt čeká na vstání (`settled`), test `test_evaluate_attempt_waits_for_rise`; headless: chycení 1,35 s po proměně = CAUGHT.]
- Verze / milník: 0.0.3c Proměna a útěk, varianta A (VERSION 0.0.2, 003b615)
- Kroky: 1. Vyrušit žeroucího kousače (blízkost, nebo chůzí ve 3 m), utéct (např. do místnosti), kousač po SEARCH přejde do WANDER ještě před proměnou (headless: WANDER v 10,4 s, proměna v 15,6 s). 2. Počkat na `TURNED`. 3. Během vstávání (1 s) stát do 12 m od souseda bez zdi.
- Očekávání: Pravidlo 16: ESCAPED, až se po CHASE „všechny aktivní zombie vrátily do WANDER“. Zombie z proměny teprve vstává (pravidlo 9: po vstání může jít rovnou do CHASE), takže pokus má běžet dál, a když ho chytí, je to CAUGHT (pravidlo 11/16: kterákoli zombie po kousnutí).
- Skutečnost: `attempt_finished ESCAPED` padne ve stejném snímku jako `TURNED` (zombie `rise_left=1,00`, stav WANDER z `_reset_brain`), čas „od proměny do výsledku“ 0,0 s. Za 1 s zombie vstane do CHASE a za 0,8 s hráče chytí (`player_grabbed by Zombie`), výsledek zůstane ESCAPED. Příčina: `turn_scenario.gd` `_zombies()` počítá vstávající zombie (`active`, `state == WANDER`, ne `scripted`) jako klidnou. Stejně v běhu s vyrušením hlukem (chůze). Zkresluje počty CAUGHT/ESCAPED pro kritérium 3.
- Závažnost: vadí

## BUG-14: Skriptovaný kousač se zasekne o hráče, který mu stojí v cestě (příchod i odchod)  [upraveno, čeká na ověření: skriptovaný kousač bez vrstvy i masky, výška bez gravitace, test `test_scripted_collision`; headless: hráč na (−11,3; −11,3) i (−12; −12) příchod ani odchod nezastaví, F4 vrstvy obnoví.]
- Verze / milník: 0.0.3c Proměna a útěk, varianta A (VERSION 0.0.2, 003b615)
- Kroky: 1. Stát na spojnici místa objevení [−14, −14] a souseda [−9, −9], např. na (−11,3; −11,3) (kousnutí se spustí, soused je v záběru). 2. Nehýbat se. 3. Varianta: po `TURNED` se postavit do cesty odcházejícímu kousači.
- Očekávání: Pravidlo 4: ve skriptovaném režimu kousač hráče ignoruje a „nenarazí do něj“ (komentář v `zombie.gd`: „hráč jí neblokuje cestu“). Pravidlo 14: nevyrušený kousač doběhne na místo objevení a zmizí.
- Skutečnost: Kousač stojí u hráče na (−11,81; −11,81) tak dlouho, dokud hráč neodejde (headless 4,5 s, s hráčem na místě do konce běhu 40 s se kousnutí nestalo vůbec). Při odchodu totéž: 4 s po proměně je kousač stále `active`, viditelný, `scripted`, ve skupině `zombie`, `biter_left` nepřijde. Dokud tam stojí, `_zombies()` ho bere jako „neklidného“ a ESCAPED nemůže nastat. Příčina: `appear_scripted` / `_set_scripted` vypnou jen `collision_layer`, `collision_mask` zůstává 1, a hráč je ve vrstvě 1.
- Závažnost: vadí

## BUG-15: Plížící se hráč před žeroucím kousačem ve 2,5–2,8 m je viděn, ačkoli pravidlo 15 slibuje průchod od 2,5 m  [upraveno: rozhodnutí producenta: čísla beze změny, pravidlo 15 ve specifikaci upřesněno (zepředu 2,8 m, ze strany a zezadu 2,5 m).]
- Verze / milník: 0.0.3c Proměna a útěk, varianta A (VERSION 0.0.2, 003b615)
- Kroky: 1. Nechat kousače žrát. 2. V plížení (bez pohybu i s pohybem) stát 2,7 m před ním (ve směru k sousedovi, v kuželu zraku).
- Očekávání: Pravidlo 15: výchozí hodnoty dovolí projít v plížení ve vzdálenosti ≥ `tune_feed_disturb_distance` (2,5 m); kružnice v F3 ukazuje právě 2,5 m.
- Skutečnost: Vyrušen zrakem (cause 1) za 0,33 s, CHASE. Dosah zraku při krmení v plížení je 14 × 0,5 × 0,4 = 2,8 m (pravidlo 12), tedy víc než 2,5 m z pravidla 15. Za zády ve 2,6 m s hlukem plížení 2 m vyrušen není (v pořádku), v plížení 4 m před ním také ne. Kód odpovídá pravidlu 12, rozpor je mezi čísly ve specifikaci; F3 kreslí kužel jen pro chůzi (5,6 m), užší kužel pro plížení nevidět. Rozhodnout designér (např. `tune_feed_sight_factor` 0,35, nebo upravit pravidlo 15).
- Závažnost: kosmetika
