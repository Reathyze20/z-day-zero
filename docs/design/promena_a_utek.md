# Proměna a útěk (milník 0.0.3c)

Kontrola: **KONFLIKT: ne.** Funkce podporuje pilíř 2 (strach z hluku, útěk, skrývání) a v malém i pilíř 1 (hráč vidí, jak se nákaza „blíží“). Je to greybox (kapsle, žádný nový model), takže neporušuje pravidlo „nejdřív zábava“. „Co NEDĚLÁME“ (obří svět, vozidla, multiplayer, generativní AI) se nedotýká, ADR 0002 a 0003 se nedotýká. Milník 0.0.3c je schválený (`log.md`, 2026-12-16). Proti `infikovany.md` se nic nepřepisuje: soused se po proměně chová jako základní zombie z 0.0.3.

Úprava podle režiséra (2026-12-16): proměna je **rychlá, ~15 s od kousnutí**, spouští ji **kousnutí**, ne nemoc. Film World War Z je jen vzor tempa a pocitu (šok, křeče, prudké vstání), nic z něj se nekopíruje.

## 1. Záměr

„Proměna a útok“ = milník 0.0.3c: na aréně z 0.0.3 zombie kousne neutrálního souseda, ten se za zhruba 15 s promění v zombii a hráč musí utéct nebo se skrýt. Režisér: „Přeměna má být podobná jako je ve World War Z, tedy rychlá asi během 15 sec od kousnutí.“ Testuje otázku pilotu: **Je zábavné utíkat před rychlou zombií a vidět souseda, jak se promění?**

## 2. Cíl pro hráče

- Hráč přijde k sousedovi, uvidí, jak ho kousne zombie, a **od té chvíle ví**, že za ~15 s přijde zombie. Napětí vzniká z odpočtu, ne ze zaskočení.
- Hráč se rozhoduje: dívat se a riskovat blízkost, nebo hned zmizet. Kdo se dívá, vidí proměnu, ale má kratší náskok.
- Po proměně je to honička z 0.0.3: hluk, ticho, příčka s průchodem, místnost s otvorem. Pocit: „viděl jsem to přicházet a stejně jsem to zvoral / zvládl jsem to“.
- Chycení je chyba hráče (zůstal moc blízko, sprintoval do slepé uličky), ne náhoda.

## 3. Pravidla

### Kousnutí (spouštěč)

**Návrh a doporučení:** kousnutí je **skriptovaná scénka**, ne simulace. Souseda kousne „kousač“, který se objeví, doběhne, kousne a hned zmizí (jako ve WWZ, zombie jde dál za dalšími). Kousač **není** plnohodnotná zombie: nemá smysly ani AI, hráče ignoruje a neublíží mu. Skutečná zombie na aréně je až proměněný soused, takže je pořád **jedna** (stejná férovost jako v 0.0.3).

Alternativy, které jsem zvážil a nedoporučuji: (a) zombie z arény je aktivní od začátku, jde k sousedovi a po kousnutí u něj zůstane: na aréně pak jsou dvě rychlé zombie a hráč s nimi nemá šanci; (b) totéž, ale zombie po kousnutí zmizí: pak je to to samé co skript, jen s AI navíc, kterou by bylo třeba hlídat (mohla by honit hráče cestou).

Stavy souseda: `HEALTHY`, `BITTEN`, `CONVULSING`, `COLLAPSED`, `TURNED`. Soused je kapsle **jiné barvy než hráč a zombie** (neutrální světle modrá), kousač je tmavě rudá kapsle. Žádný nový model.

1. Na startu scény stojí jeden soused na pozici `t_soused` z `docs/levels/zombie_arena.json` ([-9, -9]) ve stavu `HEALTHY`. Zombie z 0.0.3 (uzel `Zombie` v aréně) je na startu **neaktivní**: skrytá, bez fyziky a smyslů, mimo skupinu `zombie`. Kousač na startu neexistuje.
2. `HEALTHY`: soused stojí a když je hráč blíž než `tune_face_player_radius`, pomalu se k němu otáčí. Nechodí, nemluví, nic nedělá. Hráč ho nemůže zranit ani s ním interagovat.
3. Kousnutí se spustí, když platí jedno z: (a) hráč je blíž než `tune_trigger_radius`, mezi hráčem a sousedem není zeď (paprsek ve vrstvě zdí) **a** soused je v záběru kamery s rezervou 8 % od okraje obrazu (BUG-7), (b) od startu pokusu uplynulo `tune_start_delay` s (pojistka, aby test nečekal donekonečna).
4. Spuštěním se na pevném místě [-14, -14] (severozápadní roh severní zóny, ~7 m od souseda; souřadnici zapíše `/level` do plánu) objeví kousač a rychlostí `tune_biter_speed` běží po navigaci k sousedovi. Kousač hráči nic nedělá, nenarazí do něj a neblokuje ho.
5. Když kousač dorazí (≤ 1 m od souseda), soused přejde do `BITTEN` (okamžik kousnutí = čas 0 pro odpočet). Kousač stojí `tune_biter_linger` s a pak běží zpátky na místo, kde se objevil, a tam zmizí. Do `TURNED` ho nikdy nic neovlivní.
6. Kousnutí se nikdy neděje „mimo obraz“ bez šance ho vidět: v případě (a) je mezi hráčem a sousedem volný výhled a soused je v záběru kamery, v případě (b) ho hráč může minout (do měření se zapíše „neviděl“).

### Proměna souseda (~15 s)

7. Celý průběh od kousnutí do zombie, která se pohne, je součet čtyř fází (výchozí 2,0 + 9,5 + 2,5 + 1,0 = **15,0 s**), každá je `tune_*`:
   - `BITTEN` (šok, `tune_shock_time`): soused ztuhne, kapsle se prohne a krátce červeně zablýskne (0,15 s), pak zežloutne. Žádný pohyb z místa.
   - `CONVULSING` (křeče, `tune_convulsion_time`): kapsle se prudce třese (frekvence `tune_convulsion_rate`, výchylka `tune_convulsion_amplitude`), padá do podřepu (výška na polovinu) a barva plynule přechází do zelenošedé. Žádné potácení a chůze, soused zůstává na místě. Čitelné z kamery shora do ~2 s.
   - `COLLAPSED` (ztuhnutí, `tune_collapse_time`, nejméně 2,0 s): kapsle spadne **vodorovně na zem**, třesení zmizí, barva pulzuje tmavě. Je to poslední, nezaměnitelné varování („teď se to stane“).
   - Vstání (`tune_rise_time`): viz pravidlo 9.
8. `BITTEN` → `CONVULSING` → `COLLAPSED` → `TURNED` jdou za sebou, žádný stav se nepřeskakuje ani nezkracuje zvenčí. V okamžiku `TURNED` kapsle bíle zablýskne (0,15 s), soused zmizí a **aktivuje se zombie** na jeho místě.

### Zombie po proměně

9. Aktivovaná zombie stojí `tune_rise_time` s (rychle vstává, nehýbe se, nevidí), pak je **hned v plné rychlosti**: je-li hráč blíž než `tune_turn_aware_radius` a mezi ním a zombií není zeď, zombie přejde rovnou do `CHASE` s `burst` (`tune_burst_speed`, 6,0 m/s, 3 s) bez `tune_notice_time`. Je-li hráč v poloměru, ale za zdí, zombie přejde do `INVESTIGATE` na jeho pozici (tuší ho, nevidí; platí pravidlo 10 a úkryt je férový). Je-li hráč dál, začne ve `WANDER` na místě proměny. Dál platí všechna pravidla a `tune_*` z 0.0.3. Uzel se jmenuje `Zombie`, takže platí preset z F1.
10. Po proměně zombie slyší hluk a vidí hráče jen podle pravidel 0.0.3. Žádná zvláštní „všudypřítomnost“.
11. Soused, kousač ani zombie nezabíjejí hráče: chycení = existující `ATTACK` (znehybnění 2 s, čítač chycení, `Events.player_grabbed`), beze změny.

### Pokus (opakování pro playtest)

12. Jedno spuštění scény = série **pokusů**. Pokus začíná startem scény nebo resetem a končí jedním z výsledků:
    - `CAUGHT`: zombie chytila hráče (první `player_grabbed` po proměně),
    - `ESCAPED`: zombie byla po proměně v `CHASE` a pak se vrátila do `WANDER` (stopa zlomena),
    - `UNNOTICED`: od proměny uplynulo `tune_unnoticed_timeout` s a zombie nebyla ani jednou v `CHASE`.
13. Reset pokusu (klávesa `scenario_restart`, F4, jen debug build, přidat do `InputActions.ACTIONS`; funguje kdykoli, i uprostřed pokusu) vrátí souseda do `HEALTHY` na `t_soused`, zombii deaktivuje, kousače odstraní, hráče přesune na start [8, 12], doplní mu staminu a ukončí případné chycení. Pokus ukončený resetem uprostřed se do statistiky nepočítá.
14. Hra pokus **nerestartuje sama**. Po výsledku zůstane scéna běžet a F3 ukáže výsledek, dokud hráč neresetuje.

### Měření (pro verdikt)

15. Za každý pokus se zapíše: výsledek, vzdálenost hráče od souseda v okamžiku kousnutí, na začátku `COLLAPSED` a v okamžiku proměny, zda hráč **viděl kousnutí** (vzdálenost ≤ `tune_watch_radius`, bez zdi mezi nimi a soused v záběru kamery), zda **sledoval proměnu** (totéž v okamžiku `TURNED`), zda se v průběhu `CONVULSING` vzdálil o ≥ 3 m (= „utíkal předem“) a čas od proměny do prvního chycení / ztráty stopy.
16. F3 ukazuje: stav souseda (text nad ním, barva podle stavu), **odpočet od kousnutí** (uplynulý čas / celkem, např. „7,3 / 15,0 s“) a zbývající čas do vstání, kružnici `tune_trigger_radius` kolem souseda (jen v `HEALTHY`), čáru k hráči (zeleně = bez zdi, červeně = za zdí), vzdálenost hráče a souhrn pokusů (`CAUGHT / ESCAPED / UNNOTICED`, počty „viděl kousnutí“, „sledoval proměnu“ a „utíkal předem“).

### Čistá logika a komunikace

17. Rozhodování souseda je v `static func` (`game/scripts/neighbour/neighbour_brain.gd`), scéna jen čte svět a volá je (stejný vzor jako `zombie_brain.gd`).
18. Nové signály v `Events`: `neighbour_bitten(neighbour: Node3D, biter: Node3D)`, `neighbour_state_changed(neighbour: Node3D, old_state: int, new_state: int)`, `neighbour_turned(neighbour: Node3D, zombie: Node3D)` a `attempt_finished(index: int, outcome: int)`. Soused i kousač o hráči ví jen přes skupinu `player` (co-op friendly, žádné `get_node("../Player")`).

## 4. Laditelné hodnoty

Všechny jako `@export var tune_*` na uzlu souseda (skupina `tunable`, panel F1), preset do `game/presets/`. Zombie si ponechává vlastní `tune_*` z 0.0.3.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_trigger_radius` | 15 | m | 8–25 | Kousnutí nastane, i když je hráč dál; hráč je při proměně typicky dál a má víc času. |
| `tune_start_delay` | 60 | s | 20–180 | Pojistka čeká déle, než kousač přijde sám. |
| `tune_biter_speed` | 6,0 | m/s | 2–8 | Kousač doběhne dřív, hráč má méně času si scénky všimnout. |
| `tune_biter_linger` | 0,6 | s | 0–3 | Kousač u oběti stojí déle, kousnutí je čitelnější. |
| `tune_shock_time` | 2,0 | s | 1–4 | Delší šok po kousnutí, odpočet působí pomaleji. |
| `tune_convulsion_time` | 9,5 | s | 3–20 | Delší křeče, víc času se rozhodnout, ale napětí se může rozmělnit. |
| `tune_collapse_time` | 2,5 | s | 2–6 | Delší ležení před proměnou, hráč má jistotu, co přijde, a čas odejít. |
| `tune_rise_time` | 1,0 | s | 0,3–3 | Zombie vstává déle, bližší hráč má víc šancí. |
| `tune_convulsion_rate` | 10 | Hz | 4–16 | Křeče jsou rychlejší a divočejší. |
| `tune_convulsion_amplitude` | 0,25 | m | 0,05–0,6 | Soused se při křečích víc třese do stran. |
| `tune_face_player_radius` | 8 | m | 0–15 | Soused „sleduje“ hráče z větší dálky (čitelnější, že žije). |
| `tune_turn_aware_radius` | 12 | m | 0–20 | Zombie po vstání jde rovnou za hráčem (nebo za zdí šetřit) z větší dálky, těžší únik. |
| `tune_unnoticed_timeout` | 45 | s | 15–120 | Pokus „nezpozorován“ končí později. |
| `tune_watch_radius` | 18 | m | 8–30 | Do měření „viděl / sledoval“ se počítá i hráč z větší dálky (jen statistika). |

Kontrola: součet `tune_shock_time + tune_convulsion_time + tune_collapse_time + tune_rise_time` = **15 s** (rozumně 12–18 s), `tune_collapse_time ≥ 2 s` a součet varování (šok + křeče + ztuhnutí) ≥ 4 s. Hlídá test (sekce 7).

## 5. Mimo rozsah

- **Nákaza a kousnutí hráče** (zdraví, smrt, vlastní proměna hráče): mimo 0.0.3c, chycení zůstává zástupný stav z 0.0.3 (`infikovany.md`, sekce 5). **Rychlá proměna do ~15 s je ale od teď pravidlo světa**: až bude nákaza hráče, řídí se stejným tempem a stejnou strukturou fází (šok, křeče, ztuhnutí, vstání). Po schválení se zapíše do `log.md`.
- Víc sousedů, davy, šíření nákazy mezi zónami (0.0.9), spawn podle zón (0.0.4). Jedna proměna, jedna aréna, jedna skutečná zombie.
- Kousač jako plnohodnotná zombie, která hráče honí nebo zůstává na aréně: není. Je to skript, ne nepřítel.
- Interiéry, loot, hlad a žízeň, barikády, dveře (0.0.5 až 0.0.7). Žádné město.
- Nový model, animace, zvuk, částicové efekty, finální grafika (pravidlo „nejdřív zábava“). Vše je kapsle a barva, proměna je záblesk. (Zombie po proměně má model postavy z 0.0.3a, ten se jen používá, neupravuje.)
- Dialogy, žádost o pomoc, záchrana souseda, léčba, boj, zabití souseda nebo kousače, zbraně.
- Křik souseda jako zdroj hluku (`noise_emitted`): odloženo (P2).
- Procházení zombie mezi body zájmu (`zombie_prochazeni.md`, milník 0.0.3b, až po tomto). Zombie po proměně používá současné bloudění kolem `home`.
- Náhodné časy: 0.0.3c má pevné časy, aby šlo porovnat pokusy (jitter je P2).

## 6. Jak poznáme, že je to zábavné

Playtest: 5 pokusů za sebou, Tomáš (a ideálně 1–2 další lidé), F4 mezi pokusy. Otázka pilotu: „Je zábavné utíkat před rychlou zombií a vidět souseda, jak se promění?“

1. **Hráč se dívá.** Z 5 pokusů hráč kousnutí viděl aspoň ve 4 a proměnu „sledoval“ aspoň ve 3 (měření v pravidle 15) a při křečích nebo ztuhnutí se aspoň jednou zastaví nebo couvne, místo aby slepě utekl hned po kousnutí. Kdo uteče vždy předem, 15 s je buď zbytečně dlouhých, nebo nezajímavých.
2. **Napětí, ne frustrace.** Z 5 pokusů končí `CAUGHT` aspoň 1 a nejvýše 3 (0 = příliš snadné, 4–5 = příliš tvrdé), aspoň jeden končí `ESCAPED` díky úkrytu nebo tichu (příčka, místnost, plížení), ne jen sprintem.
3. **Je to spravedlivé.** Po chycení hráč řekne „to byla moje chyba“ (stál moc blízko, sprintoval hlučně, vběhl do slepé uličky), ne „nestihl jsem to vidět“. Zároveň po vstání reaguje (zrychlí, hledá úkryt) do ~2 s.
4. **Chce to znovu.** Hráč sám po prvním pokusu stiskne F4 aspoň jednou a zkusí jinou taktiku (jiná trasa, jiný úkryt, bližší pozorování).

Verdikt režiséra: zábavné / upravit / zahodit (roadmapa). Co ladit při špatném výsledku: příliš často `CAUGHT` = zvětšit `tune_trigger_radius`, `tune_convulsion_time` nebo `tune_rise_time`; příliš často `UNNOTICED` = zvětšit `tune_turn_aware_radius`.

## 7. Testy

Soubor `game/tests/test_neighbour.gd`, logika v `neighbour_brain.gd` (`extends RefCounted`, jen `static func`):

- `next_state(state, inputs) -> Dictionary`: každý přechod `HEALTHY` → `BITTEN` → `CONVULSING` → `COLLAPSED` → `TURNED`, žádné přeskočení stavu, `TURNED` je koncový, `HEALTHY` zůstane do kousnutí.
- `should_trigger_bite(player_dist, wall_between, in_view, elapsed, radius, delay) -> bool`: uvnitř poloměru bez zdi a v záběru = ano, za zdí = ne, mimo záběr = ne, mimo poloměr = ne, po `delay` = ano vždy.
- `in_view(screen_pos, behind, viewport_size, margin) -> bool`: promítnutý bod leží v obdélníku viewportu zmenšeném o rezervu, bod za kamerou nikdy.
- `bite_landed(biter_dist, reach) -> bool`: kousnutí nastane až při doběhnutí kousače do dosahu.
- `time_to_turn(state, state_time_left, convulsion_time, collapse_time) -> float`: odpočet pro F3 (v `BITTEN` zbytek + křeče + ztuhnutí, jinak odpovídající součet, po `TURNED` 0) a `time_since_bite(...)`.
- `total_time(shock, convulsion, collapse, rise) -> float`: výchozí hodnoty dávají 15,0 s a test hlídá rozmezí 12–18 s.
- `warning_is_fair(shock, convulsion, collapse) -> bool`: `collapse ≥ 2 s` a součet ≥ 4 s; test hlídá výchozí hodnoty.
- `convulsion_offset(t, amplitude, rate) -> Vector2`: výchylka je omezená amplitudou, nulová při nulové amplitudě nebo frekvenci.
- `rise_reaction(player_dist, wall_between, aware_radius) -> RiseReaction`: uvnitř poloměru (hranice včetně) bez zdi = `CHASE`, za zdí = `INVESTIGATE`, jinak `WANDER`.
- `evaluate_attempt(caught, was_chase, now_wander_after_chase, time_since_turn, timeout) -> int`: `CAUGHT` má přednost, `ESCAPED` jen po `CHASE`, `UNNOTICED` až po timeoutu bez `CHASE`, jinak „běží“.
- `watched(player_dist, wall_between, in_view, watch_radius) -> bool` (kousnutí i proměna) a `fled_early(dist_at_bite, dist_at_collapse, threshold) -> bool`.
- `summarize(attempts) -> Dictionary`: počty výsledků a „viděl kousnutí“ / „sledoval proměnu“ / „utíkal předem“ pro F3.

Scéna (běh kousače, třesení, překlopení kapsle, záblesk, aktivace zombie, zmizení kousače, reset, F3) se ověřuje ručně a screenshotem přes MCP. Ruční kontrola: z `t_soused` je vidět do 15 m bez zdi; průchod příčkou (x≈3) je od souseda ~13 m, ve spouštěcím poloměru, ale při výchozí kameře je soused ~80 px nad horním okrajem obrazu, takže se spustí až blíž (z měření ~6–9 m, BUG-7); kousač z [-14, -14] k sousedovi doběhne za ~1,2 s.

## 8. Rozsah a priority (max 1 týden)

**P1 (cca 4 až 5 dní, bez toho milník nemá smysl):**
- `neighbour_brain.gd` + testy, scéna souseda (kapsle, barvy, třesení, podřep, překlopení, záblesky), kousač (skriptovaná kapsle: doběhne po navigaci, kousne, odběhne, zmizí), spouštěč s paprskem, aktivace a reset zombie (uzel `Zombie` se nevytváří znovu, takže zůstanou hodnoty z F1), čítač pokusů a měření, F3, signály v `Events`, `tune_*` a preset, klávesa F4, řádek v `CHANGELOG.md`.

**P2 (1–2 dny, jen když zbyde čas):**
- Soused při kousnutí vykřikne: `noise_emitted` s poloměrem ~10 m (připraví půdu pro další zombie ve městě).
- Soused po kousnutí otočí hlavu / ruku k hráči (výzva o pomoc), jen vizuálně.
- Jitter časů fází (±15 %), aby pokusy nebyly stejné.
- Strojový řádek s výsledkem pokusu do F2 poznámek.

**Co vynechat, když se nestíhá:** nejdřív celé P2, pak `tune_face_player_radius` (soused se jen nehýbe), pak kategorii `UNNOTICED` (pokus pak končí jen `CAUGHT` / `ESCAPED`). Kousač nejde zjednodušit pod „objeví se, kousne, zmizí“, jinak by chyběl spouštěč.

## 9. Otevřené otázky pro režiséra

Jen záměr a pocit. Technické volby (struktura, názvy, signály, reset, souřadnice spawnu kousače) jsem rozhodl sám a zapíšu je do `log.md`. Tempo ~15 s a kousnutí jako spouštěč jsou už rozhodnuté (režisér, 2026-12-16).

1. **Kousnutí jako scénka.** Souseda kousne tmavě rudá kapsle (kousač), hned zase zmizí a zbyde jen jedna zombie, proměněný soused. Chceš to takto, nebo má kousající zombie zůstat u souseda a honit i tebe (pak jsou na aréně dvě zombie)? **Doporučuji scénku** (jedna zombie, spravedlivé, ve WWZ taky jdou dál).
2. **Tempo 15 s.** Rozdělení 2 + 9,5 + 2,5 + 1 s (šok, křeče, ztuhnutí, vstání). Je to dost dramatické, nebo moc dlouhé? **Doporučuji začít takto a po prvním zahrání ladit v F1**; kdyby se zdálo dlouhé, zkrátit křeče na 6 s.
3. **Má být soused po proměně hned smrtelná hrozba?** Zombie po vstání jde rovnou do honičky se sprintem, pokud je hráč do 12 m, jinak bloudí. **Doporučení se oproti první verzi změnilo:** dřív „zjistí polohu a jde se podívat“, teď „rovnou honí“, protože režisér chce rychlou proměnu a zombii hned v plné rychlosti. Férovost drží 15 s varování. Chceš takto, nebo mírněji?
4. **Má mít křik souseda při kousnutí hluk, který by přitáhl další zombie?** Na aréně je jediná zombie, takže to zatím nemá smysl, dává smysl až ve městě. **Doporučuji odložit** (P2).
5. **Chceš krátký text při konci pokusu** („Chycen / Utekl / Nezpozorován“) uprostřed obrazovky, nebo stačí F3? **Doporučuji jen F3** (greybox, nejdřív zábava).

## 10. Po schválení

Zapíše se do `docs/decisions/log.md`: specifikace schválena + úpravy Tomáše a **pravidlo světa „proměna po kousnutí trvá ~15 s“** (platí i pro budoucí nákazu hráče). Do plánu `docs/levels/zombie_arena.json` přibude místo `biter_spawn` [-14, -14] (přes `/level`, pozice `t_soused` a `player_start` sedí). Dál `/postav promena_a_utek`.
