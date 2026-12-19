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

<!-- Čísla BUG-13 až BUG-15 jsou z 0.0.3c (exp/promena-a-utek), 0.0.3d (exp/obrana) pokračuje od BUG-16. -->

## BUG-16: Plížení zezadu: zombie si hráče všimne dřív, než nůž, kladivo nebo pánev zasáhne; bonus × 2 jde dostat jen latí a páčidlem  [opravený: ověřeno QA kolo 2 (bf9c7a3), × 2 nožem, kladivem i pánví jde ve většině zásahů; nižší úspěšnost než ve specifikaci viz BUG-21]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, 7f2de65)
- Kroky: 1. Zombie stojí ve WANDER zády k hráči (headless, rychlost procházení 0). 2. Hráč se plíží (1,6 m/s) zezadu ze 4 m přímo k ní s předmětem v ruce. 3. Klikne útok ve vzdálenosti d = 0,9–2,6 m (krok 0,1 m). Jednou se při kliknutí zastaví, podruhé jde dál.
- Očekávání: Pravidlo 18 a sekce 5: zásah nic netušící zombie má × 2 („odměna za plížení“), nůž je „zbraň na plížení“, páčidlo zezadu dá 94 HP.
- Skutečnost: Blízký smysl z 0.0.3b (`tune_sense_radius` 1,5 m, `infikovany.md` pravidlo 20) hráče „vidí“ i za zády. Zombie si ho všimne po `tune_notice_time` 0,35 s od vstupu do 1,5 m a na ≤ 1,0 m ho hned chytí. Nůž (dosah 1,0 m), kladivo (1,03) a pánev (1,15): ve 108 bězích (3 předměty × 18 vzdáleností × 2 způsoby) ani jeden zásah × 2. Výsledek byl vždy máchnutí vedle, chycení před úderem, nebo zásah bez bonusu (nůž 18,9, pánev 10,1) a hned potom chycení. Když hráč dojde na dosah nože a zastaví se, je chycen dřív, než úder dopadne: cesta z 1,5 na 1,0 m trvá 0,31 s, k tomu 0,28 s do zásahu, to je víc než 0,35 s. Páčidlo se zastavením nedá × 2 nikdy (dosah 1,45 < 1,5 m a čas do zásahu 0,37 > 0,35 s, při d 1,5 jen 47,2). Bonus (94,4) dá jen při kliknutí za chůze na 1,6–1,9 m, tedy v okně asi 0,2 s. Lať dá × 2 (24,3) při kliknutí na 1,6–2,2 m. Rozhodne designér: blízký smysl při plížení, reakční doba, nebo text o noži.
- Závažnost: vadí
- Oprava (kolo 1): plížícího se hráče (`current_mode` SNEAK) cítí blízký smysl jen do `tune_close_sense_sneak` 0,8 m (`Brain.close_sense_radius`, test), chůze a sprint dál 1,5 m. Nic netušící do konce reakční doby už platilo (zombie během `notice_progress` zůstává ve WANDER), nově to hlídá test. Měření (headless, zombie natočená zády po celou dobu, kroky plížení zapnuté, scénář výše d 0,5–1,6 m, × 2 / zásahů): nůž 12/14 (zastavení × 2 na 0,8–1,0 m, dál 0,8–1,6), kladivo 12/14, pánev 13/15, láhev 13/13, odstrčení 15/15, lať 9/20, páčidlo 7/19 (jen za chůze, viz níže); dřív s 1,5 m nůž 0/15, kladivo 1/16, pánev 1/18. Zbývá k rozhodnutí (producent/designér): a) hráč, který se zastaví, je IDLE, ne SNEAK, takže na něj platí zase 1,5 m; páčidlo (0,37 s do zásahu > 0,35 s reakce) při zastavení × 2 nedá. b) Ve skutečné hře zombie ve WANDER slyší krok plížení (2 m, každých 0,8 s) a v pásmu vyrušení do 3,2 m (`tune_distant_noise_factor` 1,6) se ke kroku otočí, uvidí hráče (zrak při plížení 7 m) a za 0,35 s honí: s rozhlížením a vyrušením zapnutým je × 2 při plížení zezadu 0 u všech předmětů. Bez kroků to platí jako výše.
- Oprava (kolo 2, rozhodnutí producenta): a) vzdálené otočení za zvukem spouští jen hluk s poloměrem ≥ `tune_glance_min_radius` 3,0 m (`Wander.glance_noise`, test), takže krok plížení (2 m) zombii mimo slyšení neotočí, chůze (8 m) a sprint ano; testy GLANCE z 0.0.3b používají hluk 8 m a drží beze změny. b) Hráč, který stojí a drží plížení, se pro blízký smysl počítá jako plížící (`Player.sneak_held`, `Player.sneak_stance`, test), hluk stání zůstává 0. Měření v reálné hře (headless, hráč ovládaný přes `Input` jako klávesnicí: kroky, režim, zrychlení; zombie ve WANDER s výchozím laděním, rozhlížení i otočení za zvukem zapnuté, nic nepřipnuté; hráč se plíží zezadu ze 4,0 / 4,3 / 4,6 m, klikne na d 0,7–1,6 m, jednou se zastaví s drženým Ctrl, jednou jde dál; 2 sady po 60 pokusech na předmět, × 2 / zásahů): nůž 98/104, kladivo 95/107, pánev 93/110, páčidlo 79/115, láhev 94/102. Vědomé zásahy (× 1) jsou hlavně kliknutí na 0,7 m (hráč vešel do 0,8 m) a u páčidla 0,7–0,9 m (zombie uslyší krok do 2 m, otočí se při prověřování a uvidí hráče). Chycení před úderem 0. Kontrola měřidla se starým chováním (otočení za každý hluk, blízký smysl 1,5 m): nůž 0/58, kladivo 0/58, pánev 0/57, páčidlo 1/57, láhev 0/56.
- Ověření (QA kolo 2, bf9c7a3, headless, izolovaná kopie): a) Reálná hra: zombie ve WANDER s výchozím laděním (procházení, rozhlížení, otočení za zvukem), náhodné místo a chvíle; hráč přes `Input` (zrychlení, kroky, natočení podle pohybu) se plíží ze 4,0 / 4,3 / 4,6 m za směrem pohledu, sleduje zombii a klikne na náhodném d 0,7–1,6 m, náhodně se zastaví s drženým Ctrl, nebo jde dál. × 2 / zásahů: nůž 93/136 (68 %), kladivo 89/133 (67 %), pánev 97/148 (66 %), páčidlo 54/78 (69 %), láhev 37/58 (64 %); dvě sady po 80 kliknutích u nože, kladiva a pánve, jedna u páčidla a láhve. Chycení před úderem 0–2 z 80. Příčiny × 1 (nůž, kladivo, pánev, 73 případů): zombie uslyšela krok plížení do 2 m, šla v INVESTIGATE ke zdroji a narazila do hráče (min. vzdálenost 0,67 m) nebo ho uviděla: 55; otočila se při procházení a uviděla ho: 17; blízký smysl bez předchozího prověřování: 1. b) Otočení za zvukem (zombie kouká pryč od hráče): chůze 10 a 11 m ano, sprint 20 m ano, krok plížení 2,9 a 3,2 m ne. Kontrola měřidla s `tune_glance_min_radius` 0 (chování 0.0.3b): krok plížení 2,9 m otočí. c) Stání za zády 2 s: s Ctrl na 0,85 / 1,0 / 1,2 / 1,4 / 1,6 m si nevšimne, na 0,7 m za 0,33 s. Bez Ctrl si všimne na 0,7–1,4 m za 0,33 s, na 1,6 m ne. d) Pilíř 2 drží: největší zásah × 2 je páčidlo 94,4, zabití jednou ranou 0 ze všech pokusů.

## BUG-17: Proti běžící zombii zasáhne odstrčení, nůž, láhev, kladivo nebo kýbl jen při kliknutí v okně 1–2 snímků  [opravený: ověřeno QA kolo 2 (bf9c7a3), okno 417–633 ms u všech předmětů i odstrčení]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, 7f2de65)
- Kroky: 1. Hráč stojí natočený k zombii, předmět v ruce nebo prázdné ruce. 2. Zombie v CHASE vyběhne z 6 m, jednou s burstem (6 m/s), jednou bez něj (4,5 m/s). 3. Hráč klikne jednou, když je zombie ve vzdálenosti d (0,8–4,0 m po 0,1 m; při 6 m/s je to krok 1 snímek).
- Očekávání: Sekce 2: „Bránit se jde vždycky“, „hráč v nouzi sáhne po tom, co leží nejblíž“. Tabulka: `tune_shove_reach` = „odstrčení dosáhne dřív, než zombie chytí“.
- Skutečnost: Zombie chytí okamžitě na 1,0 m, bez nápřahu. Okno je proto jen (dosah − 1,0) / rychlost zombie a hráč musí kliknout s předstihem celého času do zásahu (při d asi 2,3–3,8 m). Počet hodnot d, při kterých zásah přijde dřív než chycení (burst / bez burstu): nůž 1 / 1 (asi 17 / 22 ms), láhev 1 / 0, kladivo 2 / 1, kýbl 2 / 1, odstrčení 2 / 2 (33 / 44 ms), pánev 3 / 3 (50 / 67 ms), páčidlo 6 / 5 (100 / 111 ms), židle ≥ 3 / 7 (≥ 50 / 156 ms, měřeno jen do 4 m), lať ≥ 10 / 10 (≥ 167 / 222 ms). Po zásahu nožem zombie chytí za 0,08 s (zapotácení 0,09 s), po kladivu za 0,52 s. Opakované klikání od 4 m: pánev, kladivo, nůž, páčidlo, lať i odstrčení skončí prvním chycením po 0,53 s bez jediného zásahu, protože máchnutí naprázdno spotřebuje cyklus. Před chycením trefila jen židle. Pravidlo 13 platí: láhev trefila na 0,95 m ve snímku, kdy by zombie chytila. Jestli je to záměr („riskantní tanec“), potvrdí hraní.
- Závažnost: vadí
- Oprava (kolo 1): zombie v dosahu chycení nejdřív 0,4 s dělá výpad (`tune_grab_windup`; dál běží za hráčem, `Visual` se předklání a natahuje dopředu, F3 „VÝPAD x.xx s“), chytí na konci jen hráče do `tune_attack_distance` + `tune_grab_lunge_reach` (1,0 + 0,3 m), zapotácení výpad zruší (`Brain.lunge_step`, test). Okno kliknutí jedním úderem, hráč stojí, zombie z 6 m (burst / bez burstu, ms): odstrčení 450 / 450, nůž 433 / 433, kladivo 433 / 433, kýbl 433 / 433, láhev 417 / 417, pánev 417 / 417, lať 400 / 400, páčidlo 367 / 367, židle 283 / 283. Stejný postroj s `tune_grab_windup` 0 (staré chování): 33 / 33, 17 / 17, 17 / 17, 17 / 17, 0 / 0, 33 / 50, 150 / 217, 83 / 117, 117 / 150. Chycení dál funguje: stojící hráč za 1,25 s (bez burstu 1,53), couvání plížením 1,57 (2,15), chůzí 2,42 (5,43); sprint (6,5 m/s) zombie nedožene.
- Ověření (QA kolo 2, bf9c7a3): hráč stojí, zombie z 6 m, jedno kliknutí ve snímku k vůči začátku výpadu (k −45 až +29). Kolik kliknutí trefí dřív, než chytí (burst / bez burstu, ms): nůž 433 / 433, láhev 433 / 417, kladivo 450 / 433, kýbl 450 / 433, pánev 467 / 467, odstrčení 450 / 450, páčidlo 517 / 533, židle 533 / 567, lať 583 / 633. Okna jsou souvislá. Proti specifikaci (0,28–0,45 s) vychází u páčidla, židle a latě víc, protože počítám i kliknutí, která trefí ještě před začátkem výpadu. Každý zásah ve výpadu ho zrušil (zbývající výpad 0, zombie zapotácená). Po zásahu chytí znovu za 0,50 s (nůž) až 2,8 s (pánev). Bez kliknutí začne výpad na 0,80 m (burst) / 0,90 m (bez burstu) a chycení přijde 0,42 s po dosahu. Ucuknutí na konci výpadu (zombie stojí): na 1,00 / 1,20 / 1,28 m chycen, na 1,32 / 1,40 / 1,80 m ne. Regrese: CAUGHT za 2,0 s od proměny (dřív 1,6 s, rozdíl je výpad), KILLED 2,7 s, ESCAPED 9,6 s, UNNOTICED 15,0 s, F4 uprostřed pokusu pokus zahodí; strojové řádky v `playtest_notes.json`.

## BUG-18: Upuštěný předmět u zdi skončí ve zdi a jde sebrat i z druhé strany příčky  [opravený: ověřeno QA kolo 2 (bf9c7a3)]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, 7f2de65)
- Kroky: 1. Hráč s latí stojí čelem k obvodové zdi (x 14,65) a stiskne G. 2. Totéž u příčky z = −4, z jižní strany (hráč z −3,45). 3. Hráč přejde na sever od příčky (z −4,6) a stiskne E.
- Očekávání: Pravidlo 7: předmět leží „k nohám“ na zemi v aréně. Sebrat ho jde jen ze strany, kde leží (stejně jako úder nejde přes zeď, pravidlo 12).
- Skutečnost: Předmět se položí 0,5 m před hráče bez kontroly zdi. Lať skončí na x 15,15 (líc zdi je na 15,0), u příčky na z −3,95 (uvnitř příčky −4,2 až −3,8). Ze severní strany příčky se ukáže popisek „E: vzít“ a sebrání proběhne (`held` = lať), takže předmět jde protáhnout zdí. Výměna přes E pokládá stejně. `_find_candidate` paprsek na zeď nemá.
- Závažnost: vadí
- Oprava (kolo 1): upuštění zkusí bod 0,5 m před hráčem, pak nohy, pak 0,25 / 0,5 / 0,75 m za zády a vezme první, kam nevede zeď a kde kvádr předmětu neprotíná zeď (`MeleeLogic.drop_candidates` + `pick_drop_point`, test); jinak nohy. Výměna přes E používá totéž. Sebrat jde jen předmět s volným paprskem od hráče (`choose_pickup` s `blocked`, test), takže přes příčku se popisek neukáže.
- Ověření (QA kolo 2, bf9c7a3): G s latí, páčidlem, židlí a nožem čelem k obvodu (V, S), k příčce z jihu, ze severu a šikmo 45°, do rohu a ke stěně místnosti zvenku: dotaz kvádrem předmětu na vrstvu zdí nenašel překryv v žádném z 28 případů. Lať u příčky z jihu leží z −3,80 až −2,60 (líc −3,80), u obvodu x 14,63–14,67 (k nohám). Výměna E (lať za kýbl) v 5 polohách u zdi: lať nikdy ve zdi. Lať a nůž položené u příčky z jihu: ze severu (z −4,60, tři natočení) kandidát nic, popisek skrytý, E nic nesebere; ze stejné strany sebrání jde. Všech 8 předmětů na výchozích místech jde sebrat, lať těsně u obvodu taky.

## BUG-19: F3 kužel úderu se u opakovaného stejného úderu nezobrazí  [opravený: ověřeno QA kolo 2 (bf9c7a3)]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, 7f2de65)
- Kroky: 1. Zapnout F3. 2. Hráč stojí s nožem a třikrát máchne naprázdno stejným směrem, mezi údery počká na konec cyklu.
- Očekávání: Pravidlo 33: kužel a dosah se ukážou při každém úderu.
- Skutečnost: Kužel 0,33 s po kliknutí: u 1. úderu viditelný, u 2. a 3. ne. `melee_debug.gd` porovnává `last_swing != _shown` podle hodnoty a slovník je při stejném místě, natočení a výsledku pokaždé stejný (`age` je vždy 0,0).
- Závažnost: kosmetika
- Oprava (kolo 1): `Melee.last_swing` nese pořadové číslo úderu `id`, `melee_debug.gd` ukáže kužel, když se číslo změní.
- Ověření (QA kolo 2, bf9c7a3): F3 zapnuté, 4 stejné údery nožem a 4 odstrčení naprázdno, kužel 0,33 s po kliknutí viditelný pokaždé (8/8).

## BUG-20: Tabulka v sekci 5 nesedí s výpočtem u kýblu a nože  [opravený: ověřeno QA kolo 2 (bf9c7a3)]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, 7f2de65)
- Kroky: 1. `WeaponStats.compute` pro `data/items/bucket.tres` a `data/items/knife.tres` s výchozími `tune_*`.
- Očekávání: Tabulka v sekci 5: kýbl 77 zásahů k zabití, nůž výdrž 64.
- Skutečnost: Kýbl má poškození 1,2967, tedy 78 zásahů (tabulka počítala se zaokrouhleným 1,3). Nůž má výdrž 63, F3 ukáže 63/63. Ostatní hodnoty všech 8 předmětů i odstrčení sedí. Opravit tabulku, nebo vzorec, podle záměru.
- Závažnost: kosmetika
- Oprava (kolo 1): tabulka v sekci 5 opravena (kýbl 78 zásahů, nůž výdrž 63), vzorec beze změny. Sekce 3 a 4 doplněny o výpad (pravidlo 13a) a blízký smysl při plížení, odstavec „Čtení“ o změřená okna.
- Ověření (QA kolo 2, bf9c7a3): `WeaponStats.compute` dává kýbl 1,2967 a 78 zásahů, nůž výdrž 63. Tabulka v sekci 5 má 78 a 63, ostatní hodnoty všech 8 předmětů sedí.

## BUG-21: Úspěšnost × 2 při plížení zezadu v reálné hře je nižší, než uvádí specifikace  [otevřený]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, bf9c7a3)
- Kroky: 1. Zombie ve WANDER s výchozím laděním, náhodné místo a chvíle. 2. Hráč (přes `Input`, s kroky a zrychlením) se s předmětem plíží zezadu ze 4,0–4,6 m a jde za zombií, která dál prochází. 3. Klikne na náhodném d 0,7–1,6 m, náhodně se zastaví s Ctrl, nebo jde dál. 4. Spočítá zásahy × 2 a × 1.
- Očekávání: `obrana.md` sekce 5 „Čtení“ a BUG-16 kolo 2: × 2 / zásahů nůž 98/104, kladivo 95/107, pánev 93/110, páčidlo 79/115, láhev 94/102 (85–95 %). Vědomé zásahy hlavně při kliknutí na 0,7 m.
- Skutečnost: nůž 93/136 (68 %), kladivo 89/133 (67 %), pánev 97/148 (66 %), páčidlo 54/78 (69 %), láhev 37/58 (64 %). Vědomé zásahy nejsou hlavně kliknutí na 0,7 m. Ve 3/4 případů zombie uslyší krok plížení do 2 m (krok každých 0,8 s, zombie jde 1 m/s, hráč ji dohání jen 0,6 m/s, takže v pásmu 2 m udělá obvykle 2 kroky). Pak jde v INVESTIGATE přímo ke zdroji, narazí do hráče (0,67 m, uvnitř blízkého smyslu 0,8 m) nebo ho uvidí a během reakční doby přejde do CHASE. Zbytek: zombie se při procházení otočí a hráče uvidí. Mechanika odpovídá rozhodnutí producenta („uvnitř 2 m krok normálně slyší, zamýšlené riziko“). Rozdíl je nejspíš v metodice: zombie, která jde, a ne stojí, a místo, odkud se hráč blíží. Čísla ve specifikaci ale pocit z plížení nadhodnocují.
- Závažnost: kosmetika (dokumentace). Jestli je ~2/3 úspěšnost dost na „odměnu za plížení“, rozhodne režisér hraním. Podle toho buď opravit čísla v „Čtení“, nebo ladit (`tune_close_sense_sneak`, interval či poloměr kroku plížení).
- Poznámka (kolo boje 12, BUG-25): bot O7 se správně drženým Ctrl zasáhne nic netušící zombii páčidlem v prvním zásahu ve ~40 % pokusů (4/9, 7/18). Krok plížení jde ladit v F1 (`tune_sneak_step_noise`, Player), čísla v „Čtení“ obrany se zatím nemění. Rozhodne režisér hraním.

## BUG-22: Úder přerušený chycením se nepočítá do „úderů“, poměr zásahů pak vychází přehnaně  [opravený: ověřeno QA 2026-12-16 (e0773c8) ve hře: úder zrušený chycením je v záznamu `swing_int`, F3 hráče ukazuje „zásahy 0/29, přerušeno 1“, údery se počítají při zahájení (29 × `swing_start`); řádek [auto] v F2 má „přerušeno n“]
- Verze / milník: 0.0.3d Obrana kolo 2A (VERSION 0.0.2, větev exp/obrana, 6cb785b)
- Kroky: 1. Hráč s židlí (nebo páčidlem) stojí, zombie ho honí (CHASE). 2. Hráč klikne, když je zombie zhruba na dosah (dosah −0,3 až +0,5 m). 3. Zombie dokončí výpad a hráče chytí dřív, než nastane `hit_time` úderu. 4. Podívej se na F3 („zásahy x/y“) a na řádek pokusu v F2.
- Očekávání: Kritérium 1 v 11.7 („poměr zásahů k úderům ≥ 50 %“) má ukázat, jak často kliknutí skončí zásahem. Úder, na který hráč klikl a zaplatil staminu (`_start_swing` ji strhne hned), ale zásah nikdy nenastal, by se měl započítat jako úder bez zásahu, nebo aspoň zvlášť („přerušeno chycením“).
- Skutečnost: `Melee.swings` i `Events.melee_swing`, který počítá `TurnScenario`, se zvyšují až v `_resolve_hit`. Úder zrušený v `_cancel_action()` (chycení, pravidlo 16) se tedy neobjeví nikde. Měřil jsem to botem v hlavní scéně: 40 kliknutí na honící zombii, výchozí ladění. Židle: F3 ukazuje 16/16 = 100 %, ale 24 kliknutí ze 40 skončilo chycením bez úderu. Páčidlo: 28/28 = 100 %, ztraceno 12. Nůž: 29/31, ztraceno 9. Stejně se počítalo už ve v0.0.2 (baseline 2/16), takže chyba nevznikla v kole 2A. Jen může zkreslit verdikt kritéria 1.
- Závažnost: vadí (měření pro verdikt playtestu, hra sama funguje)
- Oprava: úder se počítá v okamžiku zahájení (stamina strhnutá): `Melee.swings` a nový signál `Events.melee_swing_started`, ze kterého `TurnScenario` počítá údery a použité předměty. `Events.melee_swing` dál přichází až při zásahu (naprázdno i zásah) a počítají se z něj jen zásahy, hluk zásahu a „bojoval“. Úder zrušený chycením před zásahem (`MeleeLogic.swing_interrupted`, test) zvýší `Melee.interrupted` a pošle `Events.melee_swing_interrupted`. F3 ukazuje „zásahy x/y (z %), přerušeno n“ u hráče i v pokusu a souhrnu (`NeighbourBrain.summarize`, test), řádek „[auto]“ F2 má „přerušeno n“ (test). Hluk, stamina ani chování úderu se nemění.

## BUG-23: Hledání po chycení nenajde hráče, který stojí volně 0,7 m od středu  [opravený: ověřeno QA 2026-12-16 (exp/obrana, 70b484f): bot S4g 5 opakování, 29 hledání, 24× nalezen, 0× konec hledání do WANDER u hráče (4 WANDER jen při resetu na konci bota), S3 3/3 nalezen]
- Verze / milník: 0.0.3d Obrana, zombie_honicka P1 + P2 (VERSION 0.0.2, větev exp/obrana, e0773c8, kód beze změny od 38da030)
- Kroky: 1. Aréna (`zombie_arena.tscn`), F3. Nech se kousnutým sousedem chytit na volné ploše (sloup (−2, −9) z východu, hráč (−0,6; −8,9), nebo roh u (14,7; −13,7)). 2. Po uvolnění stůj bez pohybu a bez Ctrl. 3. Sleduj SEARCH v F3 a záznam `user://runs/` (zombie `sees`, `state`).
- Očekávání: Kritérium 3a (spec §6): neschovaný hráč stojí volně do 5 m od středu hledání a aspoň z jednoho bodu na něj není zeď. Zombie ho během SEARCH najde v ≥ 80 % pokusů. Nenalezení má jít vysvětlit smysly.
- Skutečnost: Nalezen ve 22 z 29 hledání po chycení (76 %). 7× zombie hledala celých 18,0 s a odešla do WANDER, přestože hráč stál 0,7 m od středu a 2–4 m od ní, bez zdi mezi nimi (`sees` = 0 celou dobu). `analyze_runs` to hlásí 7× jako „konec hledání u hráče“ (2,9–4,2 m od zombie). Časy: 107,5–125,5 / 159,3–177,4 / 197,0–215,1 / 223,8–241,9 / 333,2–351,2 (zombie 1) a 358,0–376,0 / 396,5–414,5 (zombie z F5), záznam `2026-12-16_16-11-09.jsonl`, rozbor `C:/Users/reath/AppData/Local/Temp/zdz_qa/2026-12-16_16-11-09.md`. Pravděpodobná příčina: po chycení chybí směr útěku (pravidlo 13), body jsou rozložené kolem středu a zombie se na bodech rozhlíží od své chůze, tedy směrem ven. Ke středu, kde hráč stojí, se znovu nepodívá. Úhel mezi pohledem a hráčem byl 48–179°, většinou přes 90°. V rohu (14,7; −13,7) byly dosažitelné jen 2 body (F3 „HLEDÁ 2/2“). Zombie z F5 pak 11 s stála na jednom místě 3,1 m od hráče, rozhlížela se (pravidlo 18) a neviděla ho. Hráč z toho má pocit „stála vedle mě a nevšimla si“. Nedá se to vysvětlit smyslem, protože hráč nebyl schovaný. Bot S4 `stand_open` do SEARCH vůbec nedojde, kritérium 3a tak jinde měřené není. Poznámky: schválené periferní vidění (log 2026-12-16) vidí jen hráče v pohybu, stojícího ne, takže tohle nevyřeší. Bod 5 verdiktu po playtestu 3 (chycení = konec pokusu) případ po chycení nejspíš odstraní. Pak zůstane otázka, jestli platí 3a pro hledání bez směru útěku.
- Závažnost: vadí

- Oprava (kolo boje 12): hledání bez směru útěku (pravidlo 13, typicky po chycení) přidá na každém bodě i při rozhlížení po posledním bodu na konec jeden pohled zpět ke středu hledání, ve středu samém otočení za záda (`Hunt.with_center_look`, test; `docs/design/zombie_honicka.md` pravidlo 16a). Pohled míří jen na `last_known`, ne na hráče, pravidlo 20 a pilíř 2 platí. Nový bot S4g `stand_after_grab` (chycení z 0.0.3 přes `grab_ends_attempt: false`, hráč stojí u sloupu (−0,6; −8,9)), 10 opakování: před opravou 30 hledání, nalezen 18×, 3× konec hledání do WANDER u hráče (86 % z ukončených), po opravě 55 hledání, nalezen 48×, 0× WANDER (100 %); zbytek hledání běžel při konci limitu. V aréně chycení teď drží do resetu (obrana 12.5), takže hledání po chycení nastane jen mimo arénový scénář.

## BUG-24: Varování GDScriptu při načtení projektu (stínění a typy) v nových i starších skriptech  [opravený: ověřeno QA 2026-12-16 (exp/obrana, 70b484f) v editoru: žádné z 15 míst se už nehlásí, zbývá `tuning_panel.gd:122` (BUG-5) a nové `reach_arc.gd:74`, viz BUG-26]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, e0773c8)
- Kroky: 1. Otevři projekt v editoru a spusť arénu. 2. `logs_read source=editor` (nebo panel Debugger / Výstup).
- Očekávání: Bez varování. BUG-3 (stínění) je označený jako opravený.
- Skutečnost: 15 varování `GDScript::reload` (bez `tuning_panel.gd:122`, to je BUG-5). Nové z honičky: `zombie.gd:1020` proměnná `snapped` má jméno vestavěné funkce, `zombie.gd:1255` proměnná `path` je deklarovaná níž v nadřazeném bloku, `zombie.gd:1555` ternární operátor s nekompatibilními typy. Stínění (stejný druh jako BUG-3): `pickup_item.gd:147` lokální `basis` stíní `Node3D.basis`, `wander_logic.gd:113` parametr `path_length` stíní funkci, `neighbour_brain.gd:50` a `:154` parametr `in_view` stíní funkci. Ternární operátor: `capture_hotkey.gd:62`, `run_record.gd:44, 65, 66, 68`, `run_recorder.gd:143, 185, 290`. `SCRIPT ERROR` v logu hry ani v botech není.
- Závažnost: kosmetika
- Oprava (kolo boje 12): `zombie.gd` `snapped` → `on_mesh`, vnitřní `path` v cyklu POI → `poi_path`, `move_target` bez ternárního operátoru; `pickup_item.gd` `basis` → `rest_basis`; `wander_logic.gd` parametr `path_length` → `leg_length`; `neighbour_brain.gd` parametr `in_view` → `on_screen` (2×); `capture_hotkey.gd` `String(scene.name)`; `run_record.gd` a `run_recorder.gd` místo `x if c else null` nová `RunRecord.opt(present, value)` (test). Ověřeno jen čtením kódu a testy: headless Godot varování `GDScript::reload` nevypisuje, editor se v tomto kole nespouštěl. `tuning_panel.gd:122` (BUG-5) beze změny.

## BUG-25: Bot P1 `sneak_behind` nesplní cíl „neodhalí do 1 m“: zombie si plížícího hráče všimne na 1,3–1,5 m  [opravený: ověřeno QA 2026-12-16 (exp/obrana, 70b484f): bot O7 3 opakování, první zásah nic netušící zombie v 1/3 pokusů se zásahem (cíl ≥ 1/4), reference 2026-12-16_1700 5/19]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, e0773c8)
- Kroky: 1. `python tools/bot_runs.py --scenario P1 --repeat 3` (nebo celý běh). 2. Podívej se na sloupec „všimla si“ a do `sneak_behind.jsonl`.
- Očekávání: Cíl scénáře P1 (katalog botů): plížícího se hráče zezadu zombie neodhalí do 1 m.
- Skutečnost: Odhalen ve 3/3 na 1,3 m (medián; v základu 15:42 5/5 na 1,4 m). Ze záznamu: krok plížení (`noise` r 2,0 m) uslyší zombie ve WANDER na 1,34–1,54 m, přejde do INVESTIGATE, dojde ke zdroji a hráče uvidí nebo chytí (např. seed 1001: INVESTIGATE na 1,54 m, SEARCH 0,83 m, CHASE 0,8 m, chycení). Ve hře přes MCP to spolehlivě zopakovat nejde (latence nástroje). Bot ale hraje skutečnou hru přes `Input`, takže výsledek platí. Mechanismus odpovídá rozhodnutí producenta u BUG-21 („uvnitř 2 m krok normálně slyší, zamýšlené riziko“). Cíl P1 tedy odporuje platnému návrhu: buď opravit cíl scénáře na ~2 m, nebo ladit krok plížení (poloměr, interval). Rozhodne designér nebo producent spolu s BUG-21.
- Závažnost: kosmetika (měřidlo a dokumentace, hra se chová podle rozhodnutí)
- Oprava (kolo boje 12): 0 % nic netušících zásahů v O7 nezpůsoboval hlavně sluch. Bot v kroku `fight` při zastavení a úderu pouštěl Ctrl, hráč tak přestal být plížící a blízký smysl (360°) se zvětšil z `tune_close_sense_sneak` 0,8 na `tune_sense_radius` 1,5 m. Zombie ho na 1,22 m hned ucítila (záznam: `stand`, `sees` 1, úhel za zády 150–180°). Bot teď s `"mode": "sneak"` drží Ctrl i ve stoje a při úderu (jako opatrný hráč, pravidlo BUG-16 kolo 2). Poloměr kroku plížení je nově `Player.tune_sneak_step_noise` (výchozí 2,0 m z GDD, `Footsteps.radius`, test). Bot O7 (první zásah nic netušící zombie / pokusy se zásahem): bez úpravy bota 0/8 i při 1,0 m; s úpravou 2,0 m 4/9, 1,8 m 7/18, 1,5 m 8/8, 1,0 m 8/8. Výchozí 2,0 m zůstává: zezadu to vychází zhruba ve 40 % pokusů a krok uvnitř 2 m je dál zamýšlené riziko. Pod ~1,5 m by plížení zezadu vycházelo skoro vždy. Cíl P1 v `docs/playtests/scenare.md` je teď „odhalen nejdál na 2 m“ (starý cíl 1 m odporoval rozhodnutí u BUG-21). O7 má cíl „první zásah nic netušící zombie aspoň v 1/4 pokusů“. P2 (chůze) odhalí na 3,4 m, dřív než plížení (1,4 m). Pilíř 2 se nemění.

## BUG-26: Nové varování GDScriptu `reach_arc.gd:74`: parametr `ready` stíní signál `Node.ready`  [opravený: ověřeno QA 2026-12-16 (exp/obrana, 32d03ac): `godot --headless -d --check-only -s res://scenes/player/reach_arc.gd` bez varování, kontrola naprázdno `tuning_panel.gd` varování :122 vypíše; ve Výstupu editoru řádek ještě visí z běhu spuštěného před sloučením (17:20), po novém spuštění hry má zmizet]
- Verze / milník: 0.0.3d Obrana, sekce 12 (VERSION 0.0.2, větev exp/obrana, 70b484f; vzniklo v 72a419a „připravený úder“)
- Kroky: 1. Otevři worktree v editoru a spusť arénu. 2. `logs_read source=editor` nebo panel Debugger, záložka Chyby.
- Očekávání: Kromě `tuning_panel.gd:122` (BUG-5) žádné varování (cíl opravy BUG-24).
- Skutečnost: `res://scenes/player/reach_arc.gd:74` `GDScript::reload: The local function parameter "ready" is shadowing an already-declared signal in the base class "Node".` Řádek `func set_state(in_reach: bool, ready: bool) -> void:`. Stejný druh chyby jako BUG-3 a BUG-24. `SCRIPT ERROR` v logu hry ani v botech není.
- Závažnost: kosmetika

## BUG-27: Chycení zombií z F5 před proměnou souseda pokus neukončí: „CHYCEN“ svítí, pokus dál „běží“  [opravený: ověřeno QA 2026-12-16 (exp/obrana, 32d03ac) headless skriptem v aréně: F4, F5 po 1 s, hráč stojí, chycení `DebugZombie` v 10,9 s bez proměny souseda → `attempt_finished` CAUGHT ve stejném snímku, F3 „Pokus 1: CAUGHT“, souhrn „CAUGHT 1“, v záznamu `grab` a hned `{"k":"outcome","outcome":"CAUGHT"}`; ve hře (F3, `user://runs`) neověřeno, režisér hrál]
- Verze / milník: 0.0.3d Obrana, sekce 12.5, pravidlo 96 (VERSION 0.0.2, větev exp/obrana, 70b484f)
- Kroky: 1. Aréna, F3, F4 (nový pokus). 2. Dřív, než se soused promění (do ~75 s), stiskni F5 a nech se zombií z F5 chytit. 3. Sleduj F3 a záznam `user://runs/`.
- Očekávání: Pravidlo 96: v arénovém scénáři chycení ukončí pokus (výsledek `CAUGHT`), hráč je držený do F4.
- Skutečnost: Nápis „CHYCEN – F4 / Shift+F4“ se ukáže a hráč je držený, ale `outcome` se nezapíše a F3 ukazuje „Pokus N: běží“. Ve hře 2× (záznam `2026-12-16_17-06-19.jsonl`: pokus 2 `grab` v 202,1 s bez `outcome`, pak F4 = „přerušen resetem, nepočítá se“; pokus 4 `grab` v 584,6 s bez `outcome`). `TurnScenario._on_player_grabbed` nastaví `_caught` jen při `_turned`. Když hráč zůstane držený, soused se později promění a pokus nejspíš skončí jiným výsledkem (např. `UNNOTICED`), i když hráč celou dobu visel v zombii. Do záznamu pokusů se pak dostane nepravdivý výsledek. Týká se jen ladicí zombie z F5 před proměnou.
- Závažnost: kosmetika (jen při ladění přes F5)

## BUG-28: Škubnutí hlavou při signálu pozornosti zrychlí CHASE, zaražení hráči čas nepřidá  [opravený, čeká na ověření ve hře: 52fb0d1, signál → CHASE 0,38 → 0,55 s, P6a beze změny 0,35 s]
- Verze / milník: 0.0.3d Obrana, periferní vidění sekce 3F, pravidla 27 a 28 (VERSION 0.0.2, větev exp/obrana, 32d03ac)
- Kroky: 1. `python tools/bot_runs.py --scenario P6d,P6l --repeat 3 --out <složka>`. 2. Totéž s `--tune tune_alert_freeze=0`, `--tune tune_alert_head_speed=4` a `=25`. 3. V záznamech změř čas od prvního `glimpse` / `alert` k přechodu do CHASE.
- Očekávání: Pravidlo 27: „Doba [zaražení] se připočítá na začátek ohlédnutí / cesty k hluku, nezkracuje reakci hráče.“ Testy 3F: „signál nezrychlí CHASE“ (pilíř). Odhad v sekci B: od prvního pohybu v pásmu do CHASE ≈ 1 + 0,3 + 0,35 ≈ 1,65 s.
- Skutečnost: Doba od signálu do CHASE (3 semínka, deterministické): hluk P6l: se signálem 0,39–0,40 s, se zaražením vypnutým 0,45–0,46 s, hlava 4 rad/s 0,52 s, 25 rad/s 0,37 s. Zahlédnutí P6d: se signálem 0,38 s, bez zaražení 0,38–0,40 s, hlava 4 rad/s 0,45–0,47 s, 25 rad/s 0,36–0,37 s. U hluku tedy signál CHASE zrychlí o ~0,06 s. U zahlédnutí zaražení 0,2 s hráči nepřidá nic. Příčina: během zaražení se hlava otočí ke zdroji rychlostí `tune_alert_head_speed` (12 rad/s), `view_yaw` (tělo + hlava) dostane zdroj do středního kužele za méně než 0,1 s a `tune_notice_time` 0,35 s běží už během zaražení. Tělo zůstane stát (yaw 0,0 v 1,72 a 1,82 s, záznam P6d pokus 1), takže ohlédnutí je v časovači opravdu posunuté, ale na okno hráče to vliv nemá. Od startu P6d je CHASE za 1,5 s, ne 1,65 s. Kritérium „CHASE do 2,2 s“ splněné je, pilíř „signál nezrychlí CHASE“ ne. Jednotkový test `test_alert_freeze_only_adds_to_look_back` hlídá jen součet časovačů, ne střední kužel během zaražení.
- Závažnost: vadí (rozdíl je malý, ale porušuje výslovné pravidlo 27 a pilíř v sekci 3F). Rozhodne designér: buď hlava během zaražení nesmí dostat zdroj do středu dřív než bez signálu, nebo `notice` během zaražení neběží, nebo se pravidlo 27 a odhad v sekci B upraví podle naměřeného stavu.

## BUG-29: Varování GDScriptu `bot_runner.gd:359`: proměnná `me` je deklarovaná níž v nadřazeném bloku  [opravený: 9b5db9b, `--check-only` bez varování]
- Verze / milník: 0.0.3d Obrana (VERSION 0.0.2, větev exp/obrana, 32d03ac; vzniklo v 92b8eb0)
- Kroky: 1. `godot --headless -d --path game --check-only -s res://tests/bot_runner.gd < /dev/null`.
- Očekávání: Bez varování (cíl BUG-24).
- Skutečnost: `WARNING: The variable "me" is declared below in the parent block.` `at: GDScript::reload (res://tests/bot_runner.gd:359)`. V kroku `fight` je `var me` uvnitř `if _st.has("click_at")` a znovu na ř. 369 v těle funkce. Stejný druh jako `zombie.gd:1255` v BUG-24. Editor ho nehlásí, protože hra `bot_runner.gd` nenačítá. Proto ho kontrola BUG-24 v editoru nenašla.
- Závažnost: kosmetika (jen nástroj pro boty, hra se nemění)

## BUG-30: Nové varování GDScriptu `playground_spawn.gd:12`: parametr `seed` stíní vestavěnou funkci  [opravený: ověřeno QA 2026-12-16 (exp/obrana, fab9aae) v editoru: po spuštění hřiště a F6 arény hlásí `logs_read source=editor` jen `tuning_panel.gd:122` (BUG-5); řádek `playground_spawn.gd:12` visel v záložce Chyby jen z běhu před sloučením]
- Verze / milník: 0.0.3d Obrana, kolo 2B (VERSION 0.0.2, větev exp/obrana, 2305448 / bc794b7; vzniklo v 7b1eae8)
- Kroky: 1. Ve worktree s otevřeným editorem spusť hru (hlavní scéna i aréna přes F6). 2. `logs_read source=editor` nebo panel Debugger, záložka Chyby.
- Očekávání: Kromě `tuning_panel.gd:122` (BUG-5) žádné varování (cíl BUG-24).
- Skutečnost: `res://scripts/level/playground_spawn.gd:12` `GDScript::reload: The function parameter "seed" has the same name as a built-in function.` Řádek `static func pick_spawn_points(seed: int, ...)`. Stejný druh chyby jako BUG-26 a BUG-29. Nové soubory kola 2B (aim_indicator.gd, aim_logic.gd, melee.gd, zombie.gd, bot_runner.gd, run_recorder.gd) varování nemají, `SCRIPT ERROR` v logu hry není.
- Závažnost: kosmetika

## BUG-31: F3 nad zombií nerozliší podražení (nohy) a sražení (hlava)  [opravený: ověřeno QA 2026-12-16 (exp/obrana, fab9aae) jen kódem a testem: `_knock_down(zone)` uloží `_down_zone` pro podražení kopnutím i sražení hlavou, `zombie_debug.gd:484` píše `Melee.down_text` (fáze padá / leží / vstává), `melee.gd:844` přidá `down_word` jen při `knocked`, `test_down_text` zelený. Ve hře přes MCP zombii nepodrazil (prodleva), nápis nad ležící zombií ať potvrdí režisér při hraní]
- Verze / milník: 0.0.3d Obrana, kolo 2B, pravidlo 100 (VERSION 0.0.2, větev exp/obrana, 2305448 / bc794b7)
- Kroky: 1. Aréna, F3. 2. Páčidlem podraz zombii do nohou a po vstání a odolnosti ji sraz ranou do hlavy. 3. Sleduj popisek nad zombií a spodní text hráče.
- Očekávání: Pravidlo 100: „Měření a F3 rozliší ‚podražení‘ (nohy) a ‚sražení‘ (hlava).“
- Skutečnost: Měření to rozliší (horní text F3 „podraž. N, sraž. N“, `zone` v události `hit`). Popisek nad zombií (`zombie_debug.gd` `_health_line`) ukáže v obou případech jen „LEŽÍ x s“. Název zóny („HLAVA“ / „NOHY“) svítí jen 1 s, ležení trvá 3,25 s a vstávání 1 s, takže většinu doby, kdy zombie leží, nejde poznat, čím spadla. Spodní text hráče („ZÁSAH HLAVA …“, `melee.gd:827`) neříká, jestli rána srazila. Zjištěno ze statické kontroly kódu. Ve hře jsem zásah kvůli prodlevě MCP (3–5 s) nestihl, hráče zombie z F5 třikrát chytila dřív.
- Závažnost: kosmetika (jen ladicí zobrazení)

## BUG-32: F3 hráče: pruh staminy je pod spodním okrajem okna 1600 × 900  [otevřený]
- Verze / milník: 0.0.3d Obrana, sekce 14 (VERSION 0.0.2, větev exp/obrana, fab9aae; stav i před sekcí 14, 4. řádek F3 měl kolo 2B „míření“)
- Kroky: 1. Spusť hru ve výchozím okně 1600 × 900 (`project.godot`). 2. F3. 3. Podívej se na spodní levý roh, nebo `game_manage get_ui_elements`.
- Očekávání: Pod textem F3 hráče je vidět pruh staminy (`debug_overlay.gd`, `_bar`).
- Skutečnost: `VBoxContainer` má pevnou pozici `Vector2(16, 800)`. Text hráče má 4 řádky (101 px), takže `ProgressBar` leží na y 905–923, mimo okno 900 px. Na screenshotu `docs/review/screenshots/qa_2c_napruh_plny.png` je poslední řádek „nápřah do hlavy: 1.38 s NABÍJÍ 100 %“ u spodní hrany a pruh není vidět. Během nápřahu a kopnutí (stamina 12 a víc) tak hráč v F3 nevidí, kolik staminy mu zbývá.
- Závažnost: kosmetika (jen ladicí F3)

## BUG-33: Zombie se ve hře vrací k minutému rohu cesty, boti návraty nemají  [opravený (metrika, ne pravidlo 93): krok 3 0.0.3e, H1 18/20 a H7 20/20 beze změny, návrat 0]
- Verze / milník: 0.0.3e Tělo a útěk, pravidlo 93 (VERSION 0.0.2, větev exp/feel-podle-knih, 2cfb109)
- Kroky: 1. Hřiště (`playground.tscn`), nech se honit kolem zdí a rohů. 2. Záznam `runs/2026-12-17_12-26-14.jsonl`, události `wp_return`.
- Očekávání: Po pravidle 93 se zombie k odškrtnutému rohu nevrací (boti H1 a H7: 0 návratů ve 20 bězích).
- Skutečnost: Režisér při hraní: 6× `wp_return`, z toho v pokusu 5 zombie 1 čtyřikrát za 12 s (t 257,9; 266,4; 268,3; 270,2; souřadnice v záznamu), zombie 3 jednou, v pokusu 1 zombie 2 jednou. Hráč to nehlásil. Hřiště má jiné rohy než scénáře botů (zdi 0,4 m, sloupy 1 × 1 m). Ověřit, jestli jde o skutečný návrat, nebo o legitimní novou cestu, když hráč oběhne roh dokola.
- Závažnost: vadí (kroužení u rohu kazí honičku, pilíř 1)
- Rozbor (programátor 2026-12-17, poloha hráče a zombie ze záznamu po 0,1 s): **žádný z 6 případů není návrat podle pravidla 93**, všechny jsou nová cesta s legitimní příčinou, kterou metrika nerozlišila:
  - 4× (pokus 5, zombie 1, t 257,9; 266,4; 268,3; 270,2): vždy 0,6 s po odstrčení holýma rukama (`hit` dmg 0, zapotácení 0,6 s, odhoz 1,2 m). Zombie roh minula, rána ji odhodila 1,2–1,3 m zpátky za něj (např. 265,72 x −7,71 → roh −7,5 → zásah 265,78 → odhoz na −8,64) a po konci zapotácení vede nová cesta k hráči přes stejný roh. Fyzicky správně, hráč ji tam sám vrátil. Boti H1 a H7 neudeří, proto 0.
  - 1× (pokus 5, zombie 3, t 255,3): o 0,1 s dřív přechod CHASE → SEARCH („ztratila“), cíl se přesunul na poslední známé místo za zombií (−3,02; 4,8), cesta tam vede přes roh, který minula při honičce.
  - 1× (pokus 1, zombie 2, t 19,1): hráč oběhl konec zdi (x −9…−5, z −8) a předpovězený bod (pravidlo 14) přeskočil na druhou stranu zdi (z −8,4); navmesh vybral cestu zpět kolem západního konce. Nový cíl za překážkou, ne minutý roh; nadbíhání se nevyplo správně, paprsek od hráče k předpovědi zeď nekříží (pravidlo 81).
- Oprava metriky: odhoz zásahem, sražení, začátek přelézání a změna stavu zombie zneplatní dřív odškrtnuté rohy (`Hunt.prune_ticked(..., since)`, `Zombie._ticked_since`, test `test_prune_ticked_forgets_corners_before_displacement`). Ze 6 případů by zůstal jen poslední (přeskok cíle za konec zdi). Chování zombie se nemění, boti H1 18/20 (medián 6,3 s) a H7 20/20 (3,8 s, návrat 0) jako před opravou (`runs/bots/2026-12-17_0.0.3e-krok3/bug33/`).

## BUG-34: Dokročení (pravidlo 102) projde jinou zombií, která stojí v cestě  [otevřený]
- Verze / milník: 0.0.3e Tělo a útěk, pravidlo 102 (VERSION 0.0.2, větev exp/feel-podle-knih, e7be019)
- Kroky: 1. Aréna (`zombie_arena.tscn`), dvě stojící zombie, hráč s nožem (dosah 1,0 m). 2. Zasáhni zombii A do trupu (nesrazí, odhodí ji). 3. A je 1,9 m od hráče, zombie B stojí 1,05 m přímo na spojnici hráč–A (nebo šikmo 0,95 / 0,45 m). 4. Do 0,5 s klikni znovu na A. Ověřeno headless skriptem (Godot editor neběžel), ne rukou.
- Očekávání: Kontrolní seznam programátora ke 102: „u zdi nebo u jiné zombie se krok zastaví, nic neprojde“. Specifikace říká „nenaráží do ní“ jen o zasažené zombii.
- Skutečnost: Plán dokročení 0,45 m a hráč ujde celých 0,45 m. Nejmenší vzdálenost středů hráč–B je 0,67 m (přímo) a 0,683 m (šikmo), součet poloměrů kapslí je 0,70 m, takže kapsle se o ~0,03 m překryjí. Ránu pak dostane B, ne A, na kterou dokročení mířilo. Malý průnik je jen proto, že B ránu odhodí (posun B ~0,08 m). U nízké překážky ve vrstvě 1 se krok zastaví správně (posun 0,05 m, průnik 0). Příčina: `move_and_collide(follow)` v `player.gd` používá masku hráče 1, zombie jsou ve vrstvě 4 a hráč je fyzicky necítí (záměr z logu 2026-12-15, „hráče zombie fyzicky neblokuje“). Dokročení tak jinou zombii nevidí. Řešení vybere tým (např. dokročení zastavit u kterékoli zombie blíž než dosah, nebo tvarový dotaz s maskou 4).
- Závažnost: kosmetika (průnik je pár cm a ránu stejně dostane bližší zombie, ve skupině ale dokročení míří ke vzdálenější zombii skrz bližší)

## BUG-35: Otočení kamery Q/R stočí běh postavy, i když hráč drží pořád stejnou klávesu  [opravený]
- Verze / milník: 0.0.3e Tělo a útěk (VERSION 0.0.2, větev exp/feel-podle-knih, d289ce7). Ověřeno jen čtením kódu (Godot a testy se nespouštěly), podezření z dřívějšího hraní.
- Kroky: 1. Hřiště nebo aréna, drž W (běh dopředu, klidně se Shiftem). 2. Bez puštění W stiskni Q nebo R.
- Očekávání: Postava dál běží stejným směrem ve světě, dokud hráč nezmění nebo nepustí klávesu. Specifikace (`telo_a_utek.md` 66/67, `obrana.md`) ani log rozhodnutí neříká, že se má směr běhu měnit s kamerou; log 2026-12-15 (řádek 20) naopak chce natočení postavy „nezávislé na otočení kamery Q/R“. Uprostřed útěku otočka kamery nesmí poslat hráče jinam (pilíř honička / útěk).
- Skutečnost: Směr běhu se během otočky plynule stočí o 90° (za `tune_rotate_duration` 0,25 s) a postava pak běží „nahoru po obrazovce“ v novém natočení, tedy po oblouku do strany. Při útěku vběhne do zdi nebo k zombii, aniž by hráč pohnul prstem.
- Příčina (kód):
  - `game/scenes/main/camera_rig.gd:53` volá `_sync_target_yaw()` každý snímek a `:182–184` zapíše hráči `camera_yaw = deg_to_rad(yaw_degrees)`, tedy **animované** natočení, které `_rotate_toward_target` (`:172–178`) mění během otočky.
  - `game/scenes/player/player.gd:240–245` `_input_direction()` každý fyzikální snímek přepočítá klávesy přes `camera_relative(input, camera_yaw)` (`:743–745`) a výsledek jde rovnou do pohybu (`:192`, `:200`). Komentář u `_sync_target_yaw` („Hráč podle aktuálního natočení kamery určuje, kam je dopředu“) to dělá vědomě, ale nikde to není rozhodnuté ani pokryté testem (`test_camera_rig.gd` `camera_yaw` nezkouší).
- Návrh (rozhodne tým / designér): při Q/R zamknout úhel pohybu na stav před otočkou, dokud je držený vstup stejný; při změně nebo puštění kláves převzít aktuální úhel kamery. Čistá `static func` na výběr úhlu + test.
- Závažnost: vadí (mění směr útěku bez vstupu hráče)

### BUG-36 – Šíření: kritéria G5 ve městě (B1 průchod, B2, B4, zvuk → průchod) nesplněna ani po kole 2 [vadí, otevřený]
- Kroky: `python tools/spread_bots.py` (seedy 1–5), scénář B2 na `sireni_plocha`.
- Očekávání: hluk hráče odláká z fronty ≥ 3 členy (sireni.md G5).
- Skutečnost: po seedech 0, 2, 1, 0, 5 odlákaných; ve frontě je jako uzlů jen 2–17 zombií. Přeměřit na městě 0.0.4b (log 2026-12-17).
- 2026-12-17 pilot, město (`docs/playtests/sireni_boti_mesto.md`): B2 odlákáno 0 na všech 5 seedech, uzlů nejvýš 1. Příčina: zóny města 2 × 2 jsou velké a kvóta zóny = cíl × podíl plochy v aktivní oblasti (50 m). Padlá zóna má cíl jen ~7 zombií (kapacita z bytů × podíl padlé 0,5), v kruhu 50 m z toho zbude 1. Fronta vstoupí do zóny startu a padne, ale k domovu hráče se nepřiblíží (trasa míří na střed zóny), takže „průchod“ nenastane. B1 „přežil 5/5“ jen proto, že kolem nikdo nebyl. Je to otázka návrhu (hustota a trasa fronty ve městě), ne kódu.
- 2026-12-17 po doplňku 15 (hustota, kotva, trasa po ulicích; `sireni.md` kap. 14 „Stav po doplňku 15“): fronta už k domovu dojde. Město: odlákáno po seedech 1, 6, 6, 2, 3, plocha 10, 10, 9, 9, 8. Platný (≥ 8 členů fronty uzlem v chvíli hluku) je ale jen 1 běh z 5 na městě i na ploše (uzlů fronty ve 40 m 5–8), kritérium „3 ve 4 z 5 platných“ tak nesplněno. Hluk tedy táhne; chybí uzly u hlavy. Otázka pro návrháře: snížit podmínku platnosti (např. ≥ 5 uzlů), nebo víc členů jako uzly u hlavy. Regrese B2 na ploše před tímto zápisem neplatila (bot stál v bodě 0,0, opraveno).
- 2026-12-18 kolo 2, poslední (rozhodnutí producenta c9e57a3; `sireni.md` kap. 14 „Stav po kole 2“, tabulky `docs/playtests/sireni_boti_mesto.md` a `sireni_boti.md`). Zůstává **otevřené**:
  - B2 platnost nově „≥ 8 členů fronty v dosahu hluku“: město 1 platný z 5 (členů v dosahu 5, 5, 6, 7, 8; odlákáno 1, 6, 6, 1, 3), plocha 1 z 5 (5–8 členů, odlákáno 6–9). Kde je členů dost, hluk odláká; fronta u hlavy jich má většinou míň než 8.
  - B1 průchod město 2 z 5: v průběhu se zdrojem z_1_0 (seedy 1, 4, 5) jde hlava 20,6 m od úkrytu, `tune_front_pass_dist` je 20 m, takže stav u ulice ani průchod nenastane. B1 přežil 4 z 5, pravidlo „zpět na 30 m“ se proto nespustilo. Plocha 3 z 5 (seedy 1, 4: nejbližší člen 37 m, hlava 17 m).
  - Zvuk → průchod město 176–181 s (cíl ≤ 180 s, 4 ze 7 běhů s průchodem mají 181 s). Plocha 87–106 s ok.
  - B4 kruh 50 m: město 1 z 5 (chaos 1,6–3,8 při cíli 4,4 ± 1, padlá 2,6–6,5 při cíli 7,4 ± 1), plocha 0 z 5 (padlá 1,5–3,5, cíl 6,2 ± 1). Příčina je strukturální: po stropu bonusu a odchodu přebytku drží kruh jen rezidenty padlé zóny hráče a ta kruh nepokrývá (plocha: kvóta zóny hráče z_1_0 je 3, sousední zóny nepadly nebo mají kvótu 0). Před kolem 2 padlou zvedal bonus z nevypuštěných členů fronty (město 9,9–14,7, plocha 3,4–8,6). Otázka pro návrháře: počítat cíl B4 jen z padlé plochy v kruhu, nebo plnit kruh i ze sousedních zón.
  - Seedy: město má jen 2 různá pořadí pádu zón (zdroj z_1_0 nebo z_0_1). 5 seedů jsou 2 nezávislé průběhy (1 = 4 = 5, 2 = 3), víc jich mapa 2 × 2 nedá.

### BUG-37 – Šíření: špičky fyzikálního kroku při 30 zombiích [vadí, LOD AI, body hledání a přepočet cesty honičky hotové; AI v honičce zblízka 3,0–3,8 ms za krok, otevřený]
- Kroky: `game/tests/spread_perf.gd` na `sireni_plocha`, 30 zombií, okenní běh 60 s (commit 0ea169f).
- Očekávání: čas AI ≤ 3 ms, bez záškubů (G5).
- Skutečnost: fyzika + AI průměr 4,65 ms, p99 81 ms (podezření: hledání cest najednou). 1% low FPS 53,4 drží. Izolovat AI profilerem a rozložit dotazy na cesty po snímcích; přeměřit na městě 0.0.4b.
- 2026-12-17 pilot (`docs/playtests/sireni_vykon_mesto.md`): na městě potvrzeno, p99 38 ms (plocha 10,6 ms). Příčina: úsek bloudění se ptá `map_get_path` na každé POI zóny, na městě 6,8 ms za úsek. Oprava: fronta cest `tune_paths_per_frame` (4 dotazy na snímek pro všechny zombie, `WanderLogic.take_path_slots` + test). Přeměřeno výhradně: p99 na městě 16,2 ms (dřív 38), plocha 7,5 ms (dřív 10,6). Zbývá průměr: 30 zombií na městě přidá ~8,4 ms fyzikálního kroku (cíl AI ≤ 3 ms), 1% low FPS 42,6 při 30 zombiích, ale 47,0 i u prázdného města (vykreslování nebo časování, ne AI).
- 2026-12-17 pilot, výhradní měření (zámek, `spread_perf.gd` s `--vsync=off`, `--walk`, `--ring`, úseky `PerfProbe`), RTX 4070 SUPER:
  - Prázdné město, hráč chodí: vsync vypnutý 954 FPS průměr, 1% low 421 FPS, nejhorší snímek 3,5 ms, 0 nových pipeline; s vsync 60 FPS, 1% low 45,6, ale nejhorší snímek 24,4 ms a 0 snímků nad 33,4 ms. **1% low 47 je artefakt vsync** (měřená délka snímku kolísá kolem 16,7 ms podle toho, kdy čeká swap), ne zmeškané snímky. Metodika G3 (vsync off) je pro srovnání správná.
  - „AI přidá 8,4 ms“: `TIME_PHYSICS_PROCESS` je nejhorší fyzikální krok za poslední sekundu, ne průměr. Skutečný průměr skriptů fyziky (značky první/poslední uzel): 30 zombií kolem hráče 4,5 ms za krok, z toho zombie 128 µs × 30 = 3,8 ms; 30 vzdálených bloudících 3,4 ms, zombie 87 µs × 30 = 2,6 ms.
  - Oprava: LOD AI (`AiLod.think_now`, `tune_ai_lod_every` 3, `tune_ai_lod_radius` 35 m): klidná bloudící zombie dál než 35 m od hráčů přemýšlí každý 3. krok (sloty rozložené), mezi tím jen jde. 30 vzdálených: skripty fyziky 3,4 → 2,2 ms za krok, zombie 2,6 → 1,4 ms. V doslechu a dohledu beze změny.
  - Otevřené: zombie zblízka (v měření hráč zemře, pak žerou a hledají) 3,8 ms za krok (cíl 3 ms). Největší úsek je časovače stavu a poslední známé místo (`_tick_state_timers` + `_update_last_known`, 1,4 ms za krok, příčina uvnitř nezjištěna, podezřelý `_advance_path` a `_clip_aim`). Špičky dělají dotazy `map_get_path` na navmesh města (0,45 ms za dotaz): body hledání najednou až 6,7 ms, úsek bloudění až 3,5 ms. Návrh: body hledání přes frontu cest; mění načasování v dohledu, potřebuje souhlas designéra. Měření s živým hráčem v honičce chybí (harness nemá nesmrtelnost).
- 2026-12-17 pilot, body hledání (rozhodnutí producenta: smějí se zpozdit nejvýš o 0,1 s, honička a výpad ne). Metodika: výhradní běh se zámkem (0 jiných Godotů), okenní `spread_perf.gd -- --scene=city --vsync=off --walk --immortal --seed=1..3`, 30 zombií kolem chodícího hráče, 60 s po 5 s zahřátí; čísla jsou průměry úseků `PerfProbe` (µs na volání, ms za fyzikální krok = ms na snímek × FPS / 60), ne `TIME_PHYSICS_PROCESS` (to je nejhorší krok za sekundu). `--immortal` ukončí každou rvačku vyproštěním, takže zombie honí dál živého hráče. Mikroměření navmeshe města (headless): `map_get_closest_point` 262 µs, krátká `map_get_path` ~660 µs.
  - Oprava: kandidáti hledání se zvlášť nepřichytávají (dřív 9× `map_get_closest_point`), platnost dává konec cesty (`HuntLogic.search_path_length`), cesty se rozloží rovnoměrně do 0,1 s (`HuntLogic.search_paths_now`, 2 + 1 + … za snímek) a zaberou sloty fronty cest. Testy v `test_zombie_hunt.gd`.
  - Výběr bodů hledání: před 6,4–8,2 ms na volání, nejhůř 8,5–9,8 ms → po 0,76–0,89 ms, nejhůř 2,3–3,1 ms (3 + 3 běhy).
  - Honička zblízka (po, 88–110 rvaček za minutu): skripty fyziky 6,8–7,7 ms za krok, zombie 5,3–6,3 ms za krok (313–350 µs na volání), cíl 3 ms nesplněn. Největší úsek je přepočet cesty honičky `_ensure_path` (každý krok, kdy se předpověď hráče posune o > 1 cm, nová `map_get_path`, 0,44 ms): 2,0–2,5 ms za krok. Před změnou při slabší honičce (8–75 rvaček) zombie 3,4–4,9 ms za krok, rozdíl dělá množství honičky, ne oprava.
  - Návrh (potřebuje návrháře, mění honičku): přepočítat cestu honičky jen když se cíl posune o víc než ~1 m nebo po ~0,1 s, a když zombie hráče vidí přímo (`Hunt.path_bends` = rovně), jen posunout konec cesty bez dotazu. Jednorázová špička 19 ms v `z_brain` (1 z 3 běhů) zůstává nevysvětlená (podezření `_detour_to_barrier`, víc cest k zavřeným dveřím).
  - Jeden okenní běh z 16 skončil bez výsledku (bez výpisu, timeout 300 s); stejný seed znovu proběhl, příčinu jsem nenašel.
- 2026-12-18 kolo 2: honička přepočítá cestu, až když se cíl posune o víc než 1 m, nebo po 0,1 s (`HuntLogic.chase_repath_due`, rozhodnutí producenta c9e57a3). Výhradní měření stejnou metodikou (zámek, 0 jiných Godotů, `spread_perf.gd -- --scene=city --vsync=off --walk --immortal --seed=1..3`), před = zombie.gd z c9e57a3:
  - zombie za krok: před 4,41 / 3,93 / 5,67 ms (49 / 22 / 93 rvaček), po 3,77 / 2,97 / 3,04 ms (90 / 12 / 49 rvaček);
  - cesta honičky `_ensure_path` za krok: před 1,22 / 0,66 / 2,10 ms, po 0,37 / 0,08 / 0,22 ms (0,44 ms na dotaz beze změny, dotazů 3–8× méně);
  - skripty fyziky za krok: před 5,57 / 5,00 / 7,19 ms, po 5,31 / 3,84 / 4,25 ms;
  - FPS 466 / 498 / 468 → 576 / 564 / 592, 1% low 79 / 82 / 85 → 111 / 121 / 114, snímek p99 11,7 / 11,1 / 10,9 → 8,1 / 7,2 / 7,9 ms, nejhorší snímek 21,3 / 37,7 / 15,5 → 12,9 / 30,2 / 15,4 ms.
  - Zůstává **otevřené**: cíl AI ≤ 3 ms za krok v honičce zblízka splněn jen v 1 ze 3 běhů (2,97 ms), zbylé 3,04 a 3,77 ms. Největší zbylý úsek je `z_brain` (1,2–2,4 ms za krok), nejhorší jednotlivé volání dál až 11 ms (podezření `_detour_to_barrier`, nevysvětleno). Další krok bez změny chování: posunout konec cesty bez dotazu, když zombie hráče vidí přímo (`Hunt.path_bends`), to potřebuje souhlas návrháře.

## BUG-38: Ulice interiérů při každém startu vypíše varování navmesh agent_radius  [otevřený]
- Verze / milník: pilot, větev exp/pilot, dc9bb8b (headless QA)
- Kroky: 1. `godot --headless --path game res://scenes/building/interior_street.tscn --quit-after 400` (totéž v `interior_bots.gd`).
- Očekávání: log bez varování.
- Skutečnost: `WARNING: Property agent_radius is ceiled to cell_size voxel units and loses precision.` (nav_mesh_generator_3d.cpp:373, backtrace `interior_street.gd:70 build`). Kouřový test projde, protože hlídá jen ERROR. Poloměr se zaokrouhlí nahoru na násobek `cell_size`, takže navmesh je trochu užší, než se čeká (vliv na průchod dveřmi nezjištěn, boti I1–I4 prošli).
- Závažnost: kosmetika

### BUG-39 – Domov D4: kritérium „≥ 3 zabité po jedné“ neprojde [opraveno 2026-12-18, D4 5/5]
- Kroky: `domov_bots.gd --scenario=D4 --repeat=5` (záznam `reg_D4.log`: zabité po jedné 0/1/1/1/0).
- Skutečnost: ostatní kontroly procházejí; v každém běhu se bot s latí nechá chytit 2–3× a zemře, takže stihne 0–1 zabití (lať 4 zásahy ≈ 2,6 s na zombii). Chycení z výpadu (dosah 1,0 + 0,3 m) vítězí nad dosahem laťi (log 2026-12-17, O1l 20/20).
- Opravy 2026-12-18 (neověřeno, bez Godotu): (a) čekající zombie u barikády nesleduje stopu, (d) hláška „Blokováno“ u zaseklých dveří.
- Přeměřeno 2026-12-18: po opravě dosahu chycení v otvoru (0,6 m) chycení 0, ale stále 1 zabití ve všech 5 bězích. Příčina: lať se zlomí po 7 zásazích (1. zombie 4, 2. zombie jen 3), bot pak holýma rukama (poškození 0) odstrkuje držitele tokenu 85 s; fronta za ním čeká ve slotu (hypotéza „ztratí zájem“ vyvrácena tracem). Oprava v botu: 3 náhradní latě za hráčem, sebrání přes E. Výsledek D4 5/5 (4 zabité po jedné v každém běhu, chycení 0, smrtí 0, max uvnitř 1); D1 5/5, D2 5/5 (povolení 35,7–58,4 s), D3 2/2, D5/DZ/DP 1/1.

## BUG-40: Bot D3 občas selže na stejném seedu (nedeterminismus startu)  [otevřený]
- **Kroky:** `domov_bots.gd -- --scenario=D3 --seed=1000` headless `--fixed-fps 60`, opakovaně (po sloučení exp/domov do exp/pilot).
- **Očekávání:** 0 úderů do domova (hráč potichu uvnitř, žádné zombie neopustí WANDER), stejný výsledek při stejném seedu.
- **Skutečnost:** 1 z 8 běhů: 4 údery od jedné přilákané zombie (každý s platným podnětem „ano“, hluků 0); dalších 7 běhů 0 úderů. Na exp/domov 2/2.
- **Hypotéza (neověřeno):** časování navigace nebo fyziky při startu; světlo ani sjednocení `lure_source` to být nemůže (ulice interiérů nemá DayNight).

## BUG-41: Náraz ve tmě nefunguje u kontejnerů (popelnice, skříně), jen u tlačitelného nábytku  [známé omezení, otevřený]
- Verze / milník: 0.0.9b
- Příčina: `LootContainer` je `Node3D` bez kolize (greybox kvádr). `Player._check_dark_bump` čte `get_slide_collision`, takže bez tělesa se o kontejner nic nezaznamená. Pushable je `CharacterBody3D` ve vrstvě světa.
- Proč ne rovnou: přidat `StaticBody3D` znamená, že kontejner začne blokovat hráče i zombie, ale navmesh (zdrojová geometrie `zombie_arena`, `interior_street`, `sireni_plocha`) o něm neví; zombie by se o něj zasekávaly a kontejnery rozložené ze seedu (`LootField`) mohou stát ve dveřích nebo na startu. Vyžaduje zahrnout těleso do navmesh a ověřit průchody botem.
- Návrh: těleso ve vrstvě světa se skupinou `bump_prop` na tělese, přidat do zdrojové geometrie navmesh, ověřit boty H/D/S. Samostatný krok.
- Závažnost: kosmetika

## BUG-42: Evakuace a první proměna ignorují tune_spread_speed (časy „osa“ se nedělí)  [opraveno]
- Verze / milník: 0.0.10
- Kroky: 1. Načíst `city_spread.tscn` (preset `mesto_sireni.json` nastavuje `tune_spread_speed` 2.0). 2. Sledovat `Evacuation` (OPEN pojistka, DEPARTED) a `FirstTurn` (pojistka proměny).
- Očekávání: Spec (kap. 4) uvádí časy „osa“ dělené `tune_spread_speed`; při rychlosti 2,0 má pojistka OPEN přijít v ~540 s, DEPARTED po ~75 s od OPEN, pojistka první proměny po 120 s. DayClock už rychlostí násobený je.
- Skutečnost: (ověřeno čtením kódu, dynamicky nepotvrzeno) `evacuation.gd:67` předává do `Fl.evac_next` reálné `model["t"]` a nedělené `tune_evac_open_latest_s` 1080 / `tune_evac_wait_s` 150. `first_turn.gd` počítá `since` proti `tune_first_turn_timeout_s` taky bez dělení. Hodiny dne a evakuace se tak rozejdou: OPEN přijde až v reálných 18 min, zatímco DayClock jede 2x. Stejně `Dispensary` porovnává reálné časy pádu zóny s `tune_opportunity_close_target_s` (osa 570).
- Závažnost: vadí
- Oprava (producent, 2026-12-18): `SpreadModel.axis_time(model, speed)` = reálné `t` × `tune_spread_speed` (stejně jako `DayClock.clock_time`). Evakuace a první proměna porovnávají osu s osou, `Fl.fall_times(…, axis_scale)` převádí časy pádu pro výdejnu. Testy `test_axis_time_scales_model_time_by_spread_speed`, `test_fall_times_on_axis_scale_with_spread_speed`.

## BUG-43: SpreadDirector._places se nečistí při načtení dalšího seedu  [otevřený]
- Verze / milník: 0.0.10
- Kroky: 1. Dohrát seed, na kterém rozhlas ohlásil výdejnu / evakuaci. 2. Konečná obrazovka, „Další seed“ na seed bez výdejny nebo bez průchodu (okrajové, v 24 měřených seedech výdejna chyběla 0x, CZ-00007 má jen fallback průchod).
- Očekávání: Popisek a poloha místa z minulého seedu se zahodí.
- Skutečnost: (z čtení kódu, nepotvrzeno) `Dispensary._select` při prázdném `pick` a `Evacuation._sync` při prázdném `gate` končí bez `set_place`, takže rozhlas i mapa mohou ukázat místo z předchozího seedu.
- Závažnost: kosmetika

## BUG-44: V sevření hráč neví, co mačkat (útok se zahazuje)  [otevřený]
- Verze / milník: 0.0.10 (hřiště pohybu, záznam `runs/2026-12-18_13-09-05.jsonl`)
- Kroky: 1. Nechat se chytit zombií (sevření, `st` grabbed). 2. Mačkat útok, jako by šlo bojovat dál.
- Očekávání: Hráč pozná, že v sevření platí jiné ovládání (rvačka při chycení), nebo útok udělá něco viditelného.
- Skutečnost: Za 403 s se 28 stisků útoku během sevření zahodilo bez odezvy; k tomu 6 stisků přeskoku během zámku přeskoku (0,6–0,8 s). Hráč dostává ticho místo informace, co hra dovolí.
- Závažnost: vadí (pilíř „hráč musí chápat, co hra dovolí a co neodpustí“). Řešení až po verdiktu pohybu, nejspíš nápověda v sevření nebo zpětná vazba na zahozený stisk.

## Poznámky QA 0.0.10 (bez čísla)
- `SpreadDirector.adopt/unadopt` nemá vlastní test. `unadopt` vrací zombie do poolu jen při `pool.size() > 1`; `max_active` roste o adoptované. Zatím nevadí, doporučuji doplnit test.
- Soubor `VERSION` v pilotu obsahuje 0.0.2 (nesedí s 0.0.10), ověřit, zda je to záměr.
- Průchod evakuace: 175–291 m od domova na 42 ze 43 měřených seedů, CZ-00007 fallback 109 m.

## BUG-45: Po opětovném načtení scény (F4, přepnutí scénáře) sypou záznamník a strhnutí SCRIPT ERROR  [opravený, ověřeno QA 2026-12-18 na 39689f7: 3 načtení zivy_roh za sebou s vyslanými `zombie_pulled`, `zombie_fell`, `zombie_irritated`, `zombie_shoved` i přirozenými (24 strhnutí), v logu 0 chyb `zombie_id` / `Lambda capture`. Původně upraveno: de25117 (exp/zivy-okoli), `LiveWorldRecord.link` odpojí lambdy při `tree_exiting` záznamníku, test `test_live_world_listener_disconnects_when_recorder_leaves_tree`. Lambdy v `run_recorder.gd` vznikají v instanci, vlastní je záznamník a Godot je odpojí sám.]
- Verze / milník: 0.0.11 (integrace `exp/zivy-svet`, 5707e81)
- Kroky: 1. Načíst `zivy_roh.tscn` (nebo kteroukoli scénu s `RunRecorder`). 2. Znovu ji načíst (F4 = `reload_current_scene`, přepnutí scénáře klávesou). 3. Rozhonit zombie, aby došlo ke strhnutí (`Events.zombie_pulled`).
- Očekávání: Spojení signálů starého záznamníku zaniknou s jeho scénou, nová scéna běží bez chyb.
- Skutečnost: (naměřeno headless během 3 načtení po sobě) lambdy v `game/scenes/debug/run_recorder_live_world.gd` (`connect_events`) se připojují na autoload `Events` a drží uvolněný `rec`. Při dalším `zombie_pulled` (zakládá se i u `zombie_irritated`, `zombie_fell`, `zombie_body_tripped`, `zombie_shoved`, `noise_via_passage`) vzniká po každém předchozím načtení jedna chyba: `SCRIPT ERROR: Invalid call. Nonexistent function 'zombie_id' in base 'Nil'` (run_recorder_live_world.gd:19) a `ERROR: Lambda capture at index 0 was freed`. Při jediném načtení bez restartu 0 chyb. Ve hře to znamená spam chyb v debug buildu po F4, a hlavně rozbitý zápis pádů a strhnutí do záznamu nové scény ne (nový záznamník píše), ale u kruhu chyb je hluk v logu a při `--headless` skriptech může běh končit chybou. Stejný vzor (lambda na `Events` bez odpojení v `_exit_tree`) je i v `run_recorder.gd` u starších signálů.
- Návrh: odpojit v `_exit_tree` (uložit `Callable`y), nebo připojovat metody s `CONNECT_REFERENCE_COUNTED`/kontrolou `is_instance_valid(rec)`.
- Závažnost: vadí (jen debug a testování, F4 se používá často)

## BUG-46: Pes se v pilotním městě nikdy nepostaví (v 17 seedech 0 psů)  [opravený, ověřeno QA 2026-12-18 na b4f4c37: 17 z 17 QA seedů a 54 z 60 prvních seedů má psa; bez psa CZ-0000F, CZ-00013, CZ-00018, CZ-0001K, CZ-0001N, CZ-0001S (zbytkové omezení, pravidlo 25 říká „až 1“)]
- Verze / milník: 0.0.11 (část D, větev exp/zivy-okoli, 39689f7)
- Kroky: 1. Načíst `city_spread.tscn` (spread_mode). 2. Postupně `load_seed` na CZ-7K3QX, CZ-00001, CZ-00007, CZ-12345, CZ-ABCDE, CZ-00002 až CZ-0000E (17 seedů). 3. Hledat uzly `DogSpot%d` pod `Built`.
- Očekávání: Spec D (pravidlo 25) a CHANGELOG: pilotní město má za plotem u trasy start–domov psa (`SpotPicker`, až 1).
- Skutečnost: `DogSpot1` neexistuje v žádném ze 17 seedů. Auta jsou (0 až 2 na seed, CZ-12345 a CZ-00003 žádné). Příčina (naměřeno na 3 seedech): plán města má jen 2 až 4 kvádry `fence` na celý výřez a žádný neleží do 15 m od trasy, takže `SpotPicker` nemá z čeho vybrat. Pes tak ve skutečné hře (město) nehraje, existuje jen v Živém rohu.
- Závažnost: vadí (část D slibuje psa v pilotu, v pilotu není; chybí i kontrola v testech nad skutečným městem)
- Návrh: pes u jiného typu hranice dvora (zeď `wall` kolem obytné budovy, branka), nebo uvolnit `MAX_FROM_ROUTE` pro plot, nebo rozhodnout, že pes ve městě chybí a zapsat do logu.

## BUG-47: Dveře budov ve městě se špatně otevírají a zavírají  [otevřený]
- Verze / milník: 0.0.2 (0.0.12 kousek 1, vstup do budov)
- Kroky: 1. `city_spread.tscn` (pilot). 2. Dojít k budově a opakovaně otevřít a zavřít dveře (E). (Režisér 2026-12-19, F2 t 476 s, `runs/2026-12-19_13-39-25`.)
- Očekávání: Dveře jdou otevřít i zavřít napoprvé, i v honičce.
- Skutečnost: „Dveře se blbě otevírají a zavírají.“ Záznam dveře nezapisuje, příčina neznámá. Hypotézy k ověření v QA: dosah `tune_door_reach` 1,5 m je na dveře interiéru ve městě malý, nebo hráč stojí v `tune_door_block_radius` 0,8 m a dveře ho blokují, nebo E vybere jiný cíl (předmět, druhé dveře). Přidat do RunRecorderu `door_toggle` (pokus, výsledek, důvod nezdaru).
- Závažnost: vadí

## BUG-48: Zombie za zavřenými dveřmi rychle vzdá bouchání a jde k druhému, otevřenému vchodu  [otevřený]
- Verze / milník: 0.0.2 (0.0.12 kousek 1)
- Kroky: 1. Nechat se honit, vběhnout do budovy se dvěma vchody. 2. Zavřít dveře za sebou, druhé nechat otevřené. (Režisér 2026-12-19, F2 t 512 s a 558 s.)
- Očekávání: Pilíř 2, zombie je agresivní, ne chytrá: buší do dveří, za kterými hráč zmizel, a druhý vchod najde jen náhodou, sluchem nebo zrakem.
- Skutečnost: Po `tune_door_bang_time` (6 s) bouchání skončí a navigace přes `NavigationLink3D` pošle zombii „automaticky“ k otevřeným dveřím. Působí to jako plánování.
- Závažnost: vadí

