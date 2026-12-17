# Den / noc (milník 0.0.8)

Stav: návrh ke schválení producentem (autonomní režim, log 2026-12-17). Větev `exp/den-noc`.

Navazuje na:
- `roadmap.md` řádek 0.0.8 a časovou osu oblouku v `plan-vyvoje.md` (soumrak 10–12 min, noc 12–16, svítání 16–19);
- `smysly.md` (zorné pole, ztmavení a stín za překážkami, zvuk): noc pracuje **uvnitř** této vrstvy, násobí její dosahy;
- `sireni.md` (fronta projde v noci, rytmus intenzity, oddech 30–45 s, výkon);
- `infikovany.md` pravidlo 23 a `zombie_prochazeni.md` (parametry pro noc jsou připravené);
- `plan-z-knih.md` §0.0.8 (noc zkracuje dohled, oddech po vrcholu, světlo čitelné z kamery, `concealment`);
- log 2026-12-16: „Co hráč vidí“ (svět viditelný celý, bez mlhy), pilot má jednu krátkou noc;
- 0.0.7 Domov (specifikace vzniká souběžně): jen háček, viz pravidlo 28.

## 1. Záměr

Cyklus dne a noci, v noci horší výhled a aktivnější zombie; rytmus den venku, noc obrany doma; v pilotu zrychlený čas, aby se krátká noc vešla do oblouku 0.1.0 (režisér, roadmapa 0.0.8).

## 2. Cíl pro hráče

- Hráč **vidí, že se stmívá**, a tím čte hodiny hry (pilíř 1). Soumrak je signál „vrať se“, ne příkaz.
- Venku za světla si věří, večer se rozhoduje: stihnout ještě jednu věc, nebo se vrátit. Ve tmě vidí postavy jen nablízko, o to víc poslouchá.
- Svítit je **rozhodnutí**: baterka mu vrátí dohled, ale prozradí ho. Tma je jeho skrýš i jeho slabina.
- Noc doma je napětí z očekávání (princip 2): za oknem šedomodrá tma, zvenku šouchání fronty. Ráno úleva.
- Emoce: očekávání a zranitelnost, pak úleva. Lidská hodnota: bezpečí proti ohrožení, znalost proti nejistotě.

## 3. Pravidla

### A. Hodiny a fáze

1. `DayClock` (čisté `static func`) počítá `daylight(t)` v rozmezí 0 (noc) až 1 (den) jako funkci času běhu `t` (s). Je to deterministické a bez stavu: do `tune_dusk_start_s` platí 1, dalších `tune_dusk_len_s` plynule (smoothstep) klesá k 0, `tune_night_len_s` platí 0, dalších `tune_dawn_len_s` plynule roste k 1, potom 1.
2. Fáze: `DEN`, `SOUMRAK`, `NOC`, `SVÍTÁNÍ` se určují z časových hranic (ne z prahu `daylight`) a v čase se nikdy nevrací. Test: pro `t` od 0 do 1500 s v kroku 1 s je pořadí fází neklesající.
3. Výchozí čísla odpovídají ose oblouku: den 0–600 s, soumrak 600–720, noc 720–960, svítání 960–1140. Test s výstupem `sim_spread`: **první slyšitelný zvuk fronty padne do soumraku a vstup fronty do hráčovy zóny do plné noci**.
4. Čas běží jen za běhu hry. Žádný spánek ani přeskočení noci (log 2026-12-16), žádné hodiny ve hře (GDD „žádné berličky“). Čas je vidět jen v F3.
5. Hra vysílá `Events.day_phase_changed(phase)` při změně fáze a `Events.daylight_changed(value)` nejvýš 10× za sekundu a jen při změně o ≥ 0,01. Ostatní systémy čtou jen tyto signály, nikdy čas přímo.
6. Hodiny jdou s šířením: při `tune_clock_follows_spread` = 1 se všechny časy dělí `tune_spread_speed` (dvojnásobné šíření = dvojnásobně rychlý den), takže noc a fronta zůstanou sladěné.
7. `tune_clock_start_s` posune počáteční čas (modifikátor „start v noci“ z GDD). Výchozí 0.
8. F6 skok („soumrak“, „noc“, „svítání“) přenastaví čas a vyšle signály. Kdo skočí, dostane stejný stav jako při běžném přechodu (test).

### B. Vzhled (levně)

9. Ztmavení se dělá jen **hodnotami**: barva a síla `DirectionalLight3D`, barva a síla ambientního světla a barva pozadí se prolínají podle `n = 1 − daylight`. Žádný nový postprocess, shader, mlha ani vinětace, žádné nové stíny.
10. **Noc je tlumená šedomodrá, ne černá** (režisér): výchozí `tune_night_light_color` `#3A4660`, `tune_night_ambient_color` `#2C3650`. Jas osvětlení nikdy neklesne pod `tune_night_min_luma` (0,28 denního). Test: pro všechna `t` je vypočtený jas ≥ minimum. Odstín je sdílená konstanta s ostatními ztmavovacími prvky Smyslů (F3, duch).
11. Svět zůstává vidět celý (GDD): ulice a budovy zvenku jsou v noci čitelné. Kontrola: noční screenshot, 1. percentil jasu ≥ 0,12 (nástroj `capture`).
12. Soumrak má krátký teplý nádech uprostřed (`tune_dusk_warm_color`), aby šel přechod poznat okem. Je to jen další bod barevného prolnutí.
13. Hráčova postava má slabou emisi `tune_player_glow` (0,15), aby ji hráč v noci nikdy neztratil z kamery.

### C. Dohled hráče (násobič nad Smysly)

14. `view_range_factor(daylight) = lerp(1, tune_night_view_factor, n)` násobí `tune_view_range` a `tune_view_peripheral_range` ze `smysly.md`. Úhly a `tune_view_sense_radius` se nemění. Funkce se předává parametrem (přesně jak to `smysly.md` §5 připravil).
15. Postava v **osvětlené oblasti** se posuzuje s faktorem 1 (plný denní dosah): v kuželu baterky, v kaluži pouliční lampy, v dosahu rozsvíceného okna. Test: `effective_view_range(base, factor, lit)`.
16. Světlo nikdy nezruší pravidlo volného výhledu (zeď, auto, zavřené dveře) ani zorný úhel, jen dosah.

### D. Skrytost (`concealment`, jedno číslo 0 až 1)

17. Skrytost hráče: `c = n × (tune_conceal_dark + tune_conceal_still · stojí_nebo_plíží)`, zastropovaná na 1. Ve dne je `c = 0`, takže denní chování zombie se nemění. Když je hráč ve světle (pravidlo 15), `c = 0`.
18. Zombie vidí hráče na dosah `base_sight × (1 − tune_conceal_effect · c)`. Zorný úhel, blízký smysl (dotek) a sluch se nemění: tma nedává hráči neviditelnost, jen zkracuje dosah.
19. Objekty ve skupině `hide_spot` smějí mít meta `concealment` (0–1). Stojí-li hráč do 1 m, `c = max(c, spot)`. Pilot: čte se, ale vyrábí se jen jeden greybox exemplář pro test; skříně a křoví přijdou s interiéry a lootem.
20. Test matice: den (n = 0) → `c = 0` při všech pozicích a rychlostech; noc stojící → nejvyšší; noc ve světle → 0; všechny hodnoty v 0 až 1.

### E. Aktivita zombie

21. `activity(daylight)` plynule násobí bloudění: rychlost bloudění × `tune_night_wander_speed` (1,25), šance na pauzu × `tune_night_pause` (0,5). Zombie je tedy v noci víc na cestě a méně stojí. Použije se parametr z `zombie_prochazeni.md`, žádná nová logika stavů.
22. **Noc nepřidává zombie ani je nezrychluje v honičce.** Rychlost honičky, výpad, dosah slyšení a cílové počty zón (`sireni.md` 18) na `daylight` nezávisejí. Test: stejný seed a čas dá stejné cílové počty ve dne i v noci (princip 16, L4D: tempo, ne obtížnost).

### F. Světlo hráče a světlo jako podnět

23. **Baterka** je malá věc (loot z 0.0.6; do té doby greybox předmět v domově). Zapíná se akcí `light_toggle` (nová akce v `InputActions`, volnou klávesu zvolí tým). **Nezabírá ruku**: svítí z opasku, hráč může držet zbraň (zjednodušení pilotu, viz kap. 11).
24. Světlo baterky je jediný `SpotLight3D` **bez stínů**, míří podle `view_yaw`, úhel `tune_flashlight_angle` (50°), dosah `tune_flashlight_range` (12 m). „Osvětlená oblast“ (pravidlo 15) je bod uvnitř kuželu a dosahu s volným výhledem (čistá funkce `in_flashlight`, test).
25. Baterie: zapnutá spotřebuje `1 / tune_flashlight_battery_s` za sekundu. Pod 15 % bliká (vizuál, náhodné vypnutí na 0,3 s ze seedu). Na 0 zhasne. V pilotu bez dobíjení (náhradní baterie jsou loot, nepovinné).
26. **Světlo láká.** Zapnutá baterka v noci (`n ≥ tune_light_night_min` 0,3) vysílá `Events.light_emitted(pos, radius, source)` 2× za sekundu, `radius` = `tune_light_lure_radius` (14 m). Zombie v dosahu s volným výhledem přejde do INVESTIGATE na místo světla stejnou cestou jako u hluku. **Světlo nikdy samo nespustí CHASE**: ta platí jen pro zombii, která hráče sama vidí (a hráč ve světle má `c = 0`). Ve dne světlo neláká.
27. **Rozsvícené okno** (stropní světlo domova, háček z 0.0.9b a 0.0.7) láká stejně s dosahem `tune_light_lure_radius_window` (10 m), dokud je světlo zapnuté a okno není zakryté ani zatlučené. Pilot 0.0.8: jen greybox okno s příznaky v skupině `light_source` (`on`, `covered`, `radius`) a vypínač E u dveří.
28. **Háček pro 0.0.7** („barikády ničí jen zombie přilákané hlukem nebo světlem“): zombie nese pole `lure_source` (`NONE`, `NOISE`, `LIGHT`), které 0.0.8 zapisuje při přechodu do INVESTIGATE z hluku nebo ze světla a maže při návratu do bloudění. 0.0.7 čte jen toto pole, nic dalšího o světle neví.
29. **Pouliční lampy** jsou statické: emisní kvádr a plochý poloprůhledný disk „kaluž světla“ (`tune_lamp_pool_radius` 5 m) bez reálného světla. Kaluž je osvětlená oblast (pravidlo 15), ale **nelákají** (zombie je znají). Výměna: ve světle hráč vidí dál, ale zombie vidí jeho (`c = 0`).
30. Rozpočet reálných světel: nejvýš `tune_max_real_lights` (2, baterka a jedno stropní u hráče, bez stínů). Cokoli dalšího (okna, lampy, jiné domy) je emisní plocha.

### G. Ladění a záznam

31. F3 ukáže čas `t`, fázi, `daylight`, `view_range_factor`, `activity`, `c` hráče, kužel baterky a kaluže lamp. Postava skrytá noční ztrátou dosahu má v F3 důvod `TMA` (doplňuje `ÚHEL`, `DOSAH`, `ZEĎ` ze `smysly.md` 23).
32. `RunRecorder` zapisuje `phase_changed`, `light_toggle` (zap / vyp, `n`), `lure` (zdroj `LIGHT`, zombie, vzdálenost) a k události `grab` pole `daylight`, `lit`, `concealment`. Pro dosah prvního zahlédnutí platí `view_enter` ze `smysly.md` 24. FPS 1% low se zapisuje po fázích.

## 4. Laditelná čísla

`@export var tune_*` na uzlu `DayNight` (skupina `tunable`, F1). Hlavní tři nahoře: `tune_dusk_start_s`, `tune_night_view_factor`, `tune_conceal_effect`.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_dusk_start_s` | 600 | s | 300–1200 | Den trvá déle, víc času na výpravu. |
| `tune_dusk_len_s` | 120 | s | 30–300 | Soumrak je delší, víc varování a víc času na návrat. |
| `tune_night_len_s` | 240 | s | 120–480 | Noc je delší, déle bez výhledu; dlouhá noc bez děje je nuda. |
| `tune_dawn_len_s` | 180 | s | 30–300 | Svítání je delší, úleva přijde později. |
| `tune_clock_follows_spread` | 1 | 0 / 1 | 0–1 | 1: hodiny jedou s rychlostí šíření. |
| `tune_clock_start_s` | 0 | s | 0–1200 | Hra začne v pozdějším čase (např. v noci). |
| `tune_night_light_color` | `#3A4660` | barva | šedomodrá škála | Jiný odstín noci. |
| `tune_night_ambient_color` | `#2C3650` | barva | šedomodrá škála | Jiný odstín ambientu. |
| `tune_night_min_luma` | 0,28 | × dne | 0,15–0,6 | Noc je světlejší a čitelnější, méně strašidelná. |
| `tune_dusk_warm_color` | `#B8774A` | barva | teplá škála | Výraznější západ slunce. |
| `tune_player_glow` | 0,15 | emise | 0–0,5 | Hráč se v noci víc odlišuje od okolí. |
| `tune_night_view_factor` | 0,6 | × | 0,3–1,0 | Hráč v noci vidí postavy dál, noc je lehčí (1,0 = bez efektu). |
| `tune_conceal_dark` | 0,35 | c | 0–0,6 | Hráč je ve tmě hůř vidět zombiím i při chůzi. |
| `tune_conceal_still` | 0,2 | c | 0–0,4 | Stání a plížení je ve tmě silnější skrýš. |
| `tune_conceal_effect` | 0,8 | × | 0–1 | Skrytost zkracuje dosah zraku zombie víc. |
| `tune_night_wander_speed` | 1,25 | × | 1,0–1,6 | Zombie v noci víc chodí a víc potkávají. |
| `tune_night_pause` | 0,5 | × | 0,2–1,0 | Zombie v noci méně stojí (menší = aktivnější). |
| `tune_flashlight_angle` | 50 | ° | 30–80 | Širší kužel, víc osvětleno a víc vidět. |
| `tune_flashlight_range` | 12 | m | 6–20 | Baterka vidí dál, hráč se víc zbavuje noci. |
| `tune_flashlight_battery_s` | 150 | s | 60–400 | Baterka vydrží déle, světlo je levnější rozhodnutí. |
| `tune_light_lure_radius` | 14 | m | 6–30 | Baterka láká z větší dálky, cena světla roste. |
| `tune_light_lure_radius_window` | 10 | m | 4–20 | Rozsvícené okno láká z větší dálky. |
| `tune_light_night_min` | 0,3 | n | 0–0,6 | Světlo láká už v soumraku (nižší = dřív). |
| `tune_lamp_pool_radius` | 5 | m | 2–10 | Kaluž lampy je větší, víc bezpečného zraku a víc odhalení. |
| `tune_max_real_lights` | 2 | ks | 1–4 | Víc reálných světel, víc práce GPU. |

Test vztahů: `0 < tune_night_view_factor ≤ 1`, `tune_night_min_luma > 0`, `tune_conceal_effect ≤ 1`, `tune_conceal_dark + tune_conceal_still ≤ 1`, `tune_night_pause ≤ 1`, součet délek fází ≤ 1500 s.

## 5. Mimo rozsah

- Spánek, přeskočení noci, vícedenní běh a hlad (GDD „Co NEDĚLÁME“, pilot 1 den).
- Počasí, měsíc, hvězdy, stíny z baterky a lamp, mlha, vinětace, noční vidění, minimapa (levnost, GDD „žádné berličky“, „žádná mlha“).
- Reálná světla na lampách a oknech (jen emisní plochy), globální osvětlení, bake světla.
- Stropní světlo domova, proud a vypínače jako systém (0.0.9b). Teď jen greybox okno a vypínač pro pravidlo 27.
- Barikády a jejich výdrž (0.0.7), 0.0.8 dodává jen pole `lure_source`.
- Zvuky noci (cvrčci, ambient): větev `exp/zvuky`, zástupné syntetické zvuky platí.
- Noční zombie jiného druhu, víc zombií v noci, rychlejší honička v noci (princip 16).
- Hodiny ve hře, mapa s časem, hráčův deník.
- Nové finální modely lamp, baterky a oken (pravidlo „nejdřív zábava“): vše greybox.

## 6. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií, schovávat se a vracet se domů s lootem?“ Tady: **dává rytmus den venku / noc doma tempo a je noc napínavá, ne nečitelná ani nudná?**

Záznam pokusů (`export_runs --analyze`) a boti (`bot_runner`, seedy 1–5, `tune_spread_speed` 2,0):

1. **Rytmus.** Aspoň ve 3 ze 4 hraní je hráč v domově do konce soumraku (nikdo ho k tomu nenutí, jen soumrak a fronta), a bot „Domov“ stihne návrat při výpravě do 150 m.
2. **Noc venku je riziko, ne zákaz.** Medián vzdálenosti prvního zahlédnutí zombie v noci bez světla je **55–70 %** denní (`view_enter`). Úspěšnost útěku v noci se od dne nezhorší o víc než 1 z 5. Slepých chycení (`seen_ago` i `heard_ago` > 3 s) je v noci nejvýš 1 z 10, ve botech 0.
3. **Světlo je rozhodnutí.** Bot s baterkou vidí postavy v kuželu na 100 % dosahu a přiláká (`lure` zdroj `LIGHT`) aspoň **2× víc** zombií do INVESTIGATE než tentýž bot bez světla. Režisér aspoň jednou baterku zapne a aspoň jednou vypne, a umí říct proč.
4. **Čitelnost, ne černo.** Noční screenshot má 1. percentil jasu ≥ 0,12. Režisér řekne, že v žádné chvíli „nevěděl, kde je“ ani nezapnul F3 jen kvůli tmě.
5. **Nuda ne.** Za 4 minuty plné noci doma zazní aspoň 3 slyšitelné události mimo fronty (`heard`) a po vrcholu intenzity následuje aspoň **30 s oddechu** (graf intenzity, zdroj `sireni.md` 40) aspoň ve 4 z 5 běhů.
6. **Výkon.** 1% low FPS v noci při 30 aktivních zombiích a zapnuté baterce ≥ 50 na vývojovém PC; rozdíl proti dni nejvýš 3 FPS (bot B3 ze `sireni.md` v noci).
7. **Časová osa.** Fronta vstoupí do hráčovy zóny v plné noci a zvuk fronty je slyšet už v soumraku (test se `sim_spread`, pravidlo 3).

Po hraní režiséra (F2): „Kdy ses naposledy báli tmy a proč? Viděl jsi, nebo jsi jen tušil?“ „Svítil jsi? Litoval jsi toho?“ „Byla noc dlouhá, nebo krátká?“

**Naslepo (princip 25):** varianta N1 (výchozí) a N2 (`tune_night_view_factor` 0,8, `tune_conceal_dark` 0,2), režisér řekne, která drží napětí a je fér.

## 7. Rozsah a kroky (do 1 týdne, greybox)

Hratelná verze po každém kroku.

| Den | Krok | Hotovo, když |
|---|---|---|
| 1 | `DayClock`, fáze, signály, F6 skok, F3 řádek. Světlo, ambient a pozadí podle `daylight`, barvy a test minima jasu. | Testy hodin a fází zelené (pravidla 1–8, 10), noc je vidět, šedomodrá, ne černá; screenshot den / soumrak / noc / svítání. |
| 2 | `view_range_factor`, `concealment`, `activity` jako `static func` s testy a napojení na Smysly, zombii a procházení. | Testy pravidel 14–22, 17–20 zelené; F3 ukazuje `TMA`. |
| 3 | Baterka (spot bez stínů, baterie), `light_emitted`, pole `lure_source`, kaluže lamp, greybox okno s vypínačem. | Světlo láká INVESTIGATE, nikdy CHASE; test `in_flashlight` a lure zelené. |
| 4 | Záznam, boti (noc venku, doma, výkon), preset, hraní režiséra, `/verdikt`. | Kritéria 1–7 změřená. |

**Škrtá se (v tomto pořadí), když se nestíhá:** 1. teplý soumrak, 2. blikání baterky a vybíjení, 3. pouliční lampy, 4. rozsvícené okno (zůstane jen pole `lure_source` z hluku), 5. `hide_spot`, 6. `tune_player_glow`.
**Neškrtá se:** hodiny a fáze, šedomodré ztmavení s minimem jasu, `view_range_factor`, `concealment`, aktivita, baterka s lákáním, F3 a záznam, měření FPS.

## 8. Rizika

- **Tma je nečitelná** (hlavní riziko, plán): proto minimum jasu, emise hráče, svět viditelný celý, zástupně `TMA` v F3 a čitelný kužel světla z kamery (princip 9).
- **Noc je nuda:** obsah dodá fronta (pravidlo 3) a aktivnější bloudění; měří kritérium 5.
- **Světlo je past bez varování:** lákání funguje jen v noci a světlo se rozhoduje hráč; zvýšení dosahu lákání je v F1.
- **Výkon:** žádný postprocess, jedno stínově nulové světlo; kaluže jsou ploché plochy; kritérium 6.
- **Souběh s 0.0.7:** jediné rozhraní je pole `lure_source` a skupina `light_source`.

## 9. Technické poznámky (rozhodnuto týmem, zapsat do logu při stavbě)

- `game/scripts/daynight/day_clock.gd` (`class_name DayClock`, čisté `static func`: `daylight`, `phase`, `view_range_factor`, `conceal`, `sight_factor`, `activity`, `in_flashlight`, `effective_view_range`) a testy `test_day_night.gd`. Uzel `DayNight` drží čas, vysílá signály a řídí `WorldEnvironment` a `DirectionalLight3D` jen změnou hodnot.
- Zrak zombie používá funkci `effective_sight(base, c)`; úhel a doteky se nemění. Hráčův dosah u `ViewField` je `effective_view_range`.
- Světlo jako podnět sdílí cestu hluku (`Events.noise_emitted` s `source`), jen s `source = LIGHT` a vlastním poloměrem (princip 15: hluk zombií se nepřenáší, světlo také ne).
- Kaluž lampy je `MeshInstance3D` s `unshaded`, alfa 0,25, bez stínu; seznam kaluží se prohledává jen u kandidátů zorného pole.
- Barvy greyboxu jsou konstanty v kódu; nová barva do `palette.json` se přidává jen, když jde do assetu (na konec).
- Preset `den_noc` v `game/presets/`; F6 skoky v menu plochy a arény.

## 10. Kompromisy a nejlevnější test

**Cena:** malý systém (4 dny), ale široké napojení: Smysly, zombie, F3, zvuk, domov. Hráč se učí tři věci (tma zkracuje dohled, světlo láká, tma skrývá), žádný nový ovládací prvek kromě `light_toggle`. Největší cena je riziko nečitelné tmy, proto je minimum jasu v testech.

**Nejlevnější test (půl dne):** jen krok 1 + `view_range_factor` bez baterky a bez skrytosti, na aréně se skokem F6 do noci. Otázka: „Dává ti ztráta dohledu strach, nebo jen otravu?“ Když otrava, ladí se tma a čitelnost (`tune_night_min_luma`, `tune_night_view_factor`), ne zbytek. Pak přidat baterku.

**Hodnota:** posouvá napětí a bezpečí; hráč se poprvé rozhoduje o světle, ne jen o hluku (principy 2, 16).

## 11. Soulad s knihami

| Princip / doporučení | Jak specifikace plní (nebo proč se odchyluje) |
|---|---|
| 2: očekávání je polovina strachu | Soumrak a zvuk fronty v soumraku jako předzvěst noci, kritérium 7. |
| 5, 9: signály čitelné z kamery, žádné skryté prahy | Kužel a kaluže světla jsou vidět na zemi, `TMA` v F3, tma spojitá křivka; žádné hodiny ve hře (GDD berličky). |
| 13, 15: hráč čte změny chování, hluk se nepřenáší | `lure_source` jen z hluku a světla; zvuk fronty a světlo zombie nic nestrhává (26). |
| 16 a L4D kap. 2, 4: noc zkracuje dohled, tempo ne obtížnost, oddech 30–45 s | Pravidlo 22 (počty ani honička se nemění), `view_range_factor`, kritérium 5 měří oddech. |
| 17: příběh ze systémů | Světlo prozradí okno, tma umožní proklouznout; nic skriptovaného. |
| 24: spravedlnost, ne slepá chycení | Blízký smysl zombie i sluch zůstávají; kritérium 2 měří slepá chycení v noci. |
| 25: naslepo A / B | Varianty N1 a N2. |
| AI for Games kap. 12: `concealment` 0–1 pro skrýše a noc | Pravidla 17–20, jedno číslo pro tmu i skrýš (řeší plán-z-knih 0.0.8). |
| Millington (kap. 10): smysl má dosah a světlo mění viditelnost | Zrak zombie × `1 − effect · c`, světlo ruší faktor dosahu hráče. |
| Level Up: místo a rytmus tvoří napětí | Rytmus den / noc podle osy; noc nenutí, jen sráží dohled a láká světlem. |
| Odchylka: baterka nezabírá ruku | Pilot: jeden předmět v ruce je boj a přenášení (GDD „Vzít jde, co člověk unese“); baterka je malá, opasková. Důvod: jinak by se hráč musel rozhodovat mezi nožem a zrakem a pilot ověřuje jen světlo. Vrátit se po 0.1.0. |
| Odchylka: zrak hráče je ve tmě horší než zrak zombie | Přijato ze `smysly.md` 11 (hráč zrakově slabší, zvuk vyrovnává); měří kritérium 2. |
| Odchylka: čas je zrychlený a lineární po úsecích, ne reálný | Pilot má 1 noc v 20 minutách; reálný den (GDD 20–30 min) až po 0.1.0, parametry `tune_*` ho pokryjí. |

## 12. Otevřené otázky pro režiséra

1. **Smí hráč v noci ven?** Návrh: ano, bez zákazu, jen s rizikem (dohled 0,6, aktivnější zombie, světlo láká). Doporučení: ano, zákaz by byl berlička a rozpor s „svět jako sada nástrojů“.
2. **Má mít hráč baterku?** Návrh: ano, malý předmět v lootu, který vrátí dohled za cenu odhalení. Doporučení: ano, jinak v noci není rozhodnutí o světle.
3. **Jak tmavá má noc být?** Návrh: šedomodrá s minimem 28 % denního jasu, tedy čitelná, ale zřetelně tmavší (po schválení se ladí v F1 podle screenshotů). Doporučení: nechat výchozí, doladit po prvním hraní.
