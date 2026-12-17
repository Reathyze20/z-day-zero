# Šíření: zóny a fronta (milník 0.0.9a)

Stav: návrh ke schválení producentem (autonomní režim, log 2026-12-17). Brána **G5**.

Navazuje na:
- `infikovany.md`, `zombie_prochazeni.md`, `rvacka_pri_chyceni.md`;
- `plan-vyvoje.md` §0.0.9a;
- log 2026-12-16: eskalace je stav startovní zóny, spawn nikdy v záběru a v domově;
- log 2026-12-17: mix rychlostí;
- `plan-z-knih.md` §0.0.9: hystereze, test spawnu, graf intenzity, simulace mimo hru, princip 15;
- `mesto.md` §6 (schválený formát zón).

Šíření se celé vyvine a otestuje **bez města** na greybox ploše. Rozhraní ke městu popisuje kap. 10.

---

## 1. Záměr

„Zóny se nakazí v čase z místa daného seedem, podle stavu zóny se objevují zombie, a když zóna padne,
táhne z ní fronta nákazy do sousední: horda, kterou hráč vidí a slyší přicházet a kterou přečká.“

## 2. Cíl pro hráče

Hráč čte město jako hodiny. Slyší rozhlas, potom sirény, potom ticho, a ví, kolik času mu zbývá
(pilíř 1). Pak přijde jediná velká chvíle běhu. Z konce ulice je slyšet šoupání a sténání. Oknem
jsou vidět první postavy. Hráč se rozhoduje: zavřít se, utéct, nebo hordu odlákat hlukem.
Fronta přejde a nechá za sebou ticho a pár zbloudilých. Hráč žije dál.

- **Emoce:** očekávání (dread) dlouho před střetem (principy 2 a 16), vrchol při průchodu, potom úleva.
  Strach z hluku (pilíř 2): ve frontě je víc než jedna rychlá zombie, takže každý zvuk může být konec.
- **Lidská hodnota:** bezpečí proti ohrožení. Domov je místo, kde se dá přečkat.

## 3. Pravidla

### 3.1 Graf zón a míra nákazy

1. Šíření pracuje nad grafem zón (`ZoneGraph`, kap. 10). Každá zóna má `id` (`StringName`),
   `polygon`, `center`, `neighbors` a kapacitu. Kapacita je počet zombií v padlé zóně a šíření ji
   odvodí z `dwellings`. Geometrie se čte **jen z polygonu**, tvar zóny nic nepředpokládá.
2. Každá zóna má míru nákazy `p` od 0 do 1. Míra **nikdy neklesá**.
3. Seed vybere zónu vypuknutí (zdroj) z kandidátů. Kandidát je zóna, jejíž polygon se dotýká okraje
   výřezu, není startovní zónou hráče a sousedí s ní. Stejný seed dá vždy stejný zdroj.
4. Zdroj startuje na hodnotě `tune_seed_start` a roste o `tune_spread_rate` za minutu.
5. Ostatní zóny rostou o `tune_spread_neighbour × součet p sousedů` za minutu.
6. Obě rychlosti násobí `tune_spread_speed`. Je to **hlavní knoflík obtížnosti**: hodnota 2,0 zkrátí
   celou osu na polovinu.
7. Zóna, která není zdrojem, vyroste sama nejvýš do `tune_spread_cap`. Padne teprve ve chvíli, kdy do
   ní vstoupí fronta. Horda se přelévá, nevzniká z ničeho. Pojistka pro zóny, kam fronta nedojde: padnou
   po `tune_fall_timeout_s` na stropu.
8. Stav zóny jde `klid → nervozita → chaos → padlá`. O stupeň výš se posune, až když `p` přesáhne práh
   stavu (`tune_th_nervous`, `tune_th_chaos`, `tune_th_fallen`) o pásmo hystereze `tune_state_band`.
9. Stav se nikdy nevrací. Mezi dvěma změnami uplyne aspoň `tune_signal_min_s`, takže stav ani signály
   neblikají a nepřeskakují. Jediná výjimka je vstup fronty: zóna, do které fronta vstoupí, padne hned.
10. Změnu stavu oznámí `Events.zone_state_changed(zone_id, new_state)` (signál už existuje). Stav drží
    šíření, město ho nezná.
11. Simulace tiká po `tune_spread_tick_s` a pro daný seed a čas je deterministická. S výchozími hodnotami
    vyjde osa z roadmapy:
    - startovní zóna je v nervozitě do 1. minuty a v chaosu kolem 3. minuty;
    - zdroj padne kolem 9. minuty;
    - fronta projde hráčovou ulicí mezi 12. a 16. minutou;
    - do 19. minuty padne všechno.

### 3.2 Signály stavů ve hře (ne jen v F3)

12. **Klid:** běžný ruch, civilisté chodí, ambient bez sirén.
13. **Nervozita:** v zóně hráče hraje rozhlas, tedy syntetická znělka a titulek. Šablona je „cvičení
    Civilní obrany“ se jménem města. Civilisté spěchají pryč od zdroje.
14. **Chaos:** sirény (zástupný zvuk) a křik ze směru nejbližší padlé nebo chaotické zóny. Rozhlas mluví
    o „poplašných zprávách nepřátelských vysílačů“. Civilisté běží.
15. **Padlá:** sirény a rozhlas zmlknou. Jednou za běh se ozve dech v mikrofonu, pak je ticho a v zóně
    jsou jen zombie.
16. Signály sousední zóny jsou slyšet tlumeně a z jejího směru. Rozhlas ohlásí, odkud fronta jde, podle
    gradientu `p`.
17. Rozhlas promluví jen při změně stavu zóny hráče, nejvýš jednou za `tune_broadcast_gap_s`.

### 3.3 Počet zombií, aktivní oblast a spawn

18. Cílový počet zombií v zóně je `kapacita × podíl stavu`. Podíl je 0 v klidu, `tune_share_nervous`
    v nervozitě, `tune_share_chaos` v chaosu a `tune_share_fallen` v padlé zóně. Fronta se počítá zvlášť.
19. Jako uzly (scény) existují jen zombie v **aktivní oblasti**, tedy v kruhu `tune_active_radius` kolem
    hráče. Mimo ni je zombie jen číslo v zóně.
20. Kolik uzlů zóna dostane: cílový počet zóny krát podíl plochy jejího polygonu, který leží v aktivní
    oblasti, zaokrouhleno.
21. Uzlů nikdy není víc než `tune_max_active`. Když je rozpočet plný, přednost má fronta, pak zombie
    v CHASE a INVESTIGATE, pak nejbližší rezidenti. Nejvzdálenější rezidenti, které hráč nevidí,
    se vrátí do čísel.
22. Nová zombie se **nikdy** neobjeví:
    - v zorném poli hráče (výseč kamery);
    - v aktivním okruhu na místě, kam hráč přímo vidí;
    - uvnitř domova (skupina `safe_home`);
    - blíž než `tune_spawn_min_dist`.

    Rozhoduje o tom `static func SpawnBudget.is_valid_spawn(...)` s vlastním testem.
23. Zombie se objevují u budov své zóny, tedy u dveří ve skupině `zombie_spawn`, a když dveře nejsou, na
    hraně budovy z `building_ids`. Dál u POI se stejným `zone_id` a na okraji aktivní oblasti. Nikdy
    uprostřed volného prostoru.
24. Uzel se vrátí do čísel, až když je dál než `tune_active_radius + tune_active_hysteresis`, hráč ho
    nevidí a není v CHASE ani INVESTIGATE.
25. Domov procházení zombie je zóna, ve které vznikla (`mesto.md` pravidlo 31). U zombie, kterou nechala
    fronta, je to zóna, kde odpadla. Vybírá si jen POI se stejným `zone_id`.
26. Každá nová zombie je s pravděpodobností `tune_slow_share` pomalá (log 2026-12-17). Pomalá zombie
    honí rychlostí `tune_slow_chase_speed`, tedy pomaleji, než hráč jde. V greyboxu se pozná na první
    pohled: kapsle je nakloněná a tmavší.
27. Civilista, kterého dostihne zombie, se promění (logika souseda z 0.0.3c). Civilisté jsou v aktivní
    oblasti nejvýš `tune_civilians_max` a jen v klidu, nervozitě a chaosu.

### 3.4 Fronta nákazy

28. Když zóna padne, vyrazí z ní po `tune_front_gather_s` fronta o velikosti `tune_front_size` zombií.
    Míří k nepadlému sousedovi s nejvyšší `p`. Při shodě rozhoduje pořadí ze seedu.
29. V pilotu je vždy **jen jedna fronta**. Je to vlna, která jde zónu po zóně: do které vstoupí, ta padne.
    Pak pokračuje k dalšímu nepadlému sousedovi, a když už žádný není, rozplyne se. Hráč, který zůstane
    ve své zóně, ji zažije **jednou**.
30. Hlava fronty jde tempem `tune_front_speed`, tedy chůzí, ne během. Trasa vede po navmeshi od `center`
    zóny přes střed sdílené hrany polygonů k `center` cíle. Volitelné `front_routes` (hlavní ulice) má
    přednost, pokud ji plán úrovně dodá.
31. Členové fronty dostávají jen **cíl bloudění**: pozici hlavy s osobním odsazením v šířce
    `tune_front_width`, osobním zpožděním a osobní rychlostí ±5 %.
32. Hluk má přednost. Člen, který uslyší hluk, jde do INVESTIGATE podle beze změny platných pravidel
    zombie. Do CHASE jde jen zombie, která hráče sama vidí. Pronásledování se neřetězí.
33. Každý herní hluk nese `source` (`Brain.NoiseSource`). Hluk zombií (boj, rvačka, fronta) se tlumí po
    generacích podle pravidla 87. Nikdy nespustí CHASE a nikdy nestrhne frontu ani rezidenty.
34. Kdo z fronty odpadl (INVESTIGATE, CHASE, zablokovaná cesta), vrátí se do ní, je-li hlava blíž než
    `tune_front_rejoin_dist`. Jinak zůstane jako rezident zóny, kde je.
35a. **Domov bez dveří:** cíle bloudění ani cíle členů fronty nikdy neleží v obdélníku `safe_home`
    (`FrontLogic.keep_out`, filtr POI v zombii). Dovnitř vejde zombie jen v honičce, tedy když hráče vidí nebo slyší.
    Tichý hráč doma přečká frontu i bez dveří; dveře a barikády patří do 0.0.5a / 0.0.7.
35. **Horda roste jen hlukem hráče a bariér** (rozbité sklo, vyražené dveře). Rezident, kterého takový
    hluk dostane do INVESTIGATE a který skončí blíž než `tune_front_pull_radius` od hlavy, se k frontě
    přidá. Velikost fronty omezuje `tune_max_active`.
36. Při průchodu každou zónou nechá fronta podíl `tune_front_drop_share` členů jako rezidenty.
37. Fronta má jeden hlasitý zástupný zvuk (šoupání, sténání) v těžišti členů. Je slyšet do
    `tune_front_audio_radius`, tedy přes celou zónu. Je to **jen zvuk pro hráče, ne herní hluk**,
    takže zombie neláká.
38. Členové fronty nevznikají z ničeho za hráčem. Jako uzly se objevují jen na trase za hlavou, na okraji
    aktivní oblasti a mimo zorné pole.

### 3.5 Rytmus intenzity (tempo, ne obtížnost)

39. Hra sleduje intenzitu hráče od 0 do 1. Roste, když hráče něco honí, chytí (rvačka) nebo zraní, a když
    je zombie blíž než 10 m. Klesá jen v klidu, nikdy během útoku.
40. Fáze jdou v kruhu **náběh → vrchol → doznění → oddech**:
    - vrchol začne, když intenzita přesáhne `tune_peak_threshold`;
    - doznění trvá, dokud intenzita neklesne pod `tune_calm_threshold`;
    - oddech trvá `tune_relax_s` (30–45 s).
41. V oddechu v aktivní oblasti nevzniká žádná nová zombie. Doplňuje se jen v náběhu, a to nejvýš
    na cílový počet zóny.
42. Fronta je plánovaný vrchol **mimo tempo**. Když je hlava blíž než `tune_front_warn_dist`, běžné
    doplňování se zastaví. Po průchodu fronty následuje dlouhý oddech `tune_relax_after_front_s`.

### 3.6 Padlá zóna pro hráče uvnitř

43. Padlá zóna je přežitelná potichu. S výchozím podílem bývají v aktivní oblasti 2–4 rezidenti, je tam
    ticho a bloudí se. Hluk je tam dražší než kdekoli jinde. Záměr ověřuje otázka 1 v kap. 12.

### 3.7 F3, záznam a simulace mimo hru

44. F3 kreslí polygon každé zóny barvou stavu. U každé zóny ukazuje:
    - `p` v %;
    - cílový počet / počet uzlů;
    - šipku a pozici hlavy fronty;
    - fázi rytmu a intenzitu;
    - rozpočet (uzly / `tune_max_active`).
45. Záznam pokusů ukládá intenzitu každou sekundu. `python tools/export_runs.py --intensity` z něj
    nakreslí HTML graf intenzity s fázemi, vrcholy, délkou oddechu, změnami stavů zón a průchodem fronty.
46. `python tools/sim_spread.py --seeds 1-10 [--preset sireni_plocha]` spustí stejnou čistou logiku
    (`SpreadModel`, `FrontLogic`) headless, bez scény a bez zombií. Vyrobí `docs/sim/sireni.html`:
    - `p` a stav každé zóny v čase;
    - trasu a čas fronty;
    - milníky osy proti oknům z pravidla 11.

    Tempo se ladí tady, dřív než se hraje.

## 4. Laditelná čísla

Všechny hodnoty jsou `@export var tune_*` na uzlu `SpreadDirector` ve skupině `tunable`. Výchozí hodnoty
platí pro plnou 20minutovou osu a pilotní výřez 2 × 2 zóny (~200 m). Pro greybox plochu je preset
`game/presets/sireni_plocha`.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_spread_speed` | 1,0 | × | 0,5–3 | Celá osa běží rychleji a hra je těžší (hlavní knoflík). |
| `tune_spread_rate` | 0,05 | p/min | 0,02–0,15 | Zdroj padne dřív a fronta vyrazí dřív. |
| `tune_spread_neighbour` | 0,2 | p/min na p souseda | 0,05–0,5 | Okolní zóny přejdou do nervozity a chaosu dřív. |
| `tune_seed_start` | 0,35 | p | 0,1–0,6 | Zdroj je od začátku dál a start je ostřejší. |
| `tune_spread_cap` | 0,75 | p | 0,6–0,79 | Zóna bez fronty se víc přiblíží pádu. |
| `tune_fall_timeout_s` | 240 | s | 60–600 | Zóny mimo trasu fronty padají později. |
| `tune_th_nervous` / `_chaos` / `_fallen` | 0,05 / 0,3 / 0,8 | p | 0,02–0,2 / 0,2–0,5 / 0,7–0,95 | Daný stav přijde později. |
| `tune_state_band` | 0,02 | p | 0–0,05 | Stav se posune o chvíli později a s větší jistotou. |
| `tune_signal_min_s` | 20 | s | 10–60 | Signály jednoho stavu vydrží déle, než přijde další. |
| `tune_spread_tick_s` | 1,0 | s | 0,5–5 | Méně výpočtu, ale hrubší skoky `p`. |
| `tune_capacity_per_dwelling` | 0,05 | zombií / byt | 0,02–0,2 | Padlá zóna je hustší (víc rezidentů ve všech stavech). |
| `tune_capacity_min` / `_max` | 6 / 40 | zombií | 0–10 / 20–80 | Řídké, nebo naopak husté zóny mají víc zombií. |
| `tune_share_nervous` / `_chaos` / `_fallen` | 0,0 / 0,25 / 0,5 | podíl kapacity | 0–0,1 / 0,1–0,5 / 0,2–1 | V daném stavu je víc rezidentů. |
| `tune_active_radius` | 50 | m | 30–90 | Víc uzlů najednou, víc výkonu, méně objevování. |
| `tune_active_hysteresis` | 10 | m | 5–25 | Méně mizení a vzniku na okraji, zato víc uzlů. |
| `tune_max_active` | 30 | zombií | 15–40 | Větší horda najednou a vyšší cena za snímek. |
| `tune_spawn_min_dist` | 20 | m | 12–40 | Nové zombie vznikají dál a méně překvapí. |
| `tune_slow_share` | 0,2 | podíl | 0–0,5 | Víc pomalých zombií, hra je snesitelnější. |
| `tune_slow_chase_speed` | 2,5 | m/s | 1,5–3,4 | Pomalá zombie snáz dožene hráče, který jde. |
| `tune_civilians_max` | 2 | osob | 0–4 | Víc lidí jako signál a víc proměn před očima. |
| `tune_front_gather_s` | 90 | s | 0–180 | Fronta vyrazí později a po pádu zóny je víc času. |
| `tune_front_size` | 14 | zombií | 6–24 | Fronta je hustší a hůř se přečkává. |
| `tune_front_speed` | 1,0 | m/s | 0,7–1,6 | Fronta přijde dřív a projde rychleji. |
| `tune_front_width` | 8 | m | 4–16 | Fronta zaplní celou ulici a hůř se obchází. |
| `tune_front_pull_radius` | 15 | m | 0–30 | Hluk hráče přivede hordě víc členů (0 = pevná velikost). |
| `tune_front_rejoin_dist` | 25 | m | 10–50 | Odlákaní se častěji vracejí a fronta drží pohromadě. |
| `tune_front_drop_share` | 0,3 | podíl | 0–0,6 | Po průchodu zůstane v ulici víc zombií. |
| `tune_front_audio_radius` | 120 | m | 60–200 | Fronta je slyšet dřív a předzvěst je delší. |
| `tune_front_warn_dist` | 80 | m | 40–150 | Běžné doplňování se zastaví dřív. |
| `tune_peak_threshold` / `tune_calm_threshold` | 0,7 / 0,25 | intenzita | 0,5–0,9 / 0,1–0,4 | Vrchol přijde později, doznění skončí dřív. |
| `tune_relax_s` | 35 | s | 30–45 | Po vrcholu je delší klid a tempo je nižší. |
| `tune_relax_after_front_s` | 60 | s | 30–120 | Úleva po průchodu fronty trvá déle. |
| `tune_broadcast_gap_s` | 45 | s | 20–120 | Rozhlas mluví méně často. |
| `tune_detail_radius` | 25 | m | 15–40 | Víc zombií rozhoduje každý snímek, vyšší cena. |
| `tune_far_think_interval` | 0,3 | s | 0,2–0,5 | Vzdálené zombie reagují později a stojí méně. |
| `tune_paths_per_frame` | 4 | cest | 2–8 | Fronta rychleji přepočítává cesty, ale dráž. |

## 5. Co se tím přepisuje

- **Procházení:** domov zombie je zóna vzniku (`mesto.md` 31). Fronta mění jen cíl bloudění,
  stavy zombie zůstávají.
- **Hluk:** pravidlo 87 (hluk zombie nikdy nespustí CHASE, útlum podle zdroje) teď platí i pro frontu.
  Hluk boje hordu nestrhává.
- **Rvačka:** druhá zombie během rvačky znamená smrt. Ve frontě je tedy chycení téměř jistá smrt.
  Je to záměr: fronta se přečkává, ne přebojovává.
- **F3:** přibude vrstva zón (log 2026-12-16). Hranice a id zón kreslí město (`mesto.md` 39),
  stav a `p` doplní šíření.
- **Aréna a test_ulice:** beze změny. Šíření běží jen ve scénách se `SpreadDirector`.

## 6. Mimo rozsah

- Noc, barikády a loot podle stavu zóny (0.0.10 a dál).
- Proud a voda (0.0.9b). Tma v padlé zóně je v 0.0.9a jen ztlumený ambient.
- Vyrušení zombie jinou zombií (řetězení). Plán ho dovoluje vynechat, pravidlo 87, princip 15
  a `ai-for-games` ho podmiňují schválením. Nestaví se.
- Víc front najednou, fronty ze dvou stran, hordy ve stovkách (GDD „Co NEDĚLÁME“, `napady.md`).
- Interiéry a uspávání zombie v budovách. Je tu jen háček (kap. 10), staví se v 0.0.5a.
- Hluková a čichová mapa (kandidát v `napady.md`).
- Hráč šíření nemůže zastavit ani vrátit (`p` nikdy neklesá).
- Finální zvuky a grafika (pravidlo „nejdřív zábava“). Zvuky jsou `tmp_` (log, větev `exp/zvuky`).

## 7. Jak poznáme, že je to zábavné (G5)

Otázka pilotu: **dá se fronta vidět přicházet, dá se přečkat a je její průchod vrchol, ne čekání?**
Hraje se bez barikád, noci a lootu. Přečkává se v budově za zavřenými dveřmi a u okna.

1. **Předzvěst.** Od prvního slyšitelného zvuku fronty do vstupu hlavy do hráčovy ulice uplyne aspoň
   20 s (záznam `front_heard_at` → `front_at_street`). Hráč aspoň jednou dá najevo, že ví, odkud
   fronta jde: podívá se oknem, řekne „jdou“ nebo zamkne.
2. **Dá se přečkat.** Bot B1 přežije průchod aspoň ve 4 z 5 seedů. Tomáš aspoň jednou přečká bez boje.
3. **Vrchol a oddech, ne čekání.**
   - Od prvního zvuku do průchodu fronty uplynou nejvýš 3 minuty.
   - Graf intenzity ukáže po každém běžném vrcholu aspoň 30 s oddechu bez spawnu, aspoň ve 4 z 5 pokusů.
   - Na otázku „Co byla nejsilnější chvíle?“ zazní fronta.
4. **Výkon.** Při 30 aktivních zombiích je 1% low FPS aspoň 50 a AI zabere nejvýš 3 ms na snímek (bot B3).

**Boti** (`bot_runner`, seedy 1–5, `tune_spread_speed` 2,0):

| Bot | Co dělá | Cíl |
|---|---|---|
| B1 Přečkej | Od 4. minuty stojí v domě za zavřenými dveřmi. | Přežít. |
| B2 Hlučný | Když je hlava 40 m daleko, rozbije sklo v jiné budově. | Odlákat aspoň 3 členy fronty. |
| B3 Výkon | Během průchodu běží ulicí proti frontě. | Změřit FPS a ms AI. |
| B4 Osa | Jen pozoruje. | Milníky v oknech pravidla 11, porovnat se `sim_spread`. |

**Čočky po hraní:**

- Očekávání: věděl jsi, co přijde?
- Úleva: co bylo po průchodu?
- Čitelnost: poznal jsi stav zóny bez F3?

## 8. Kroky stavby (1 týden)

| Den | Krok | Hotovo, když |
|---|---|---|
| 1 | `ZoneGraph`, `SpreadModel`, `FrontLogic` jako static funkce s testy. `tools/sim_spread.py` s HTML osou. Měření výkonu: 30 zombií. | Testy osy, monotónnosti a hystereze jsou zelené, HTML ukazuje osu v oknech, FPS je změřené. |
| 2 | Greybox plocha, F3 vrstva, `SpawnBudget`, mix rychlostí. | Testy spawnu a rozpočtu jsou zelené. |
| 3 | Fronta ve scéně a F6 scénář „fronta za 60 s“. | Fronta projde ulicí a zóna padne. |
| 4 | Rytmus intenzity, `export_runs --intensity`, signály stavů, civilisté. | Oddech bez spawnu je otestovaný, graf se vykreslí, rozhlas mluví. |
| 5 | Růst hordy hlukem hráče a bariér, boti B1–B4, preset, playtest G5. | Kritéria z kap. 7 jsou změřená. |

**Greybox plocha `sireni_plocha`** (plán `docs/levels/sireni_plocha.json` přes `/level`):

- 180 × 120 m, mřížka 3 × 2 zón po 60 m s id ve formátu města (`z_0_0` … `z_2_1`) a s `dwellings`.
- Ulice 8 m přes hráčovu zónu, kudy jde fronta.
- 3–4 kvádrové budovy se dveřmi a oknem, jedna z nich je domov (`safe_home`).
- Preset: `tune_spread_speed` 2,0, `tune_capacity_max` 10, `tune_active_radius` 40.

**Když se nestíhá, škrtá se v tomto pořadí:**

1. civilisté;
2. růst hordy (`tune_front_pull_radius` 0);
3. řízení spawnu podle fází (zůstane jen oddech po frontě, graf intenzity zůstává);
4. tlumené signály sousedních zón.

Fronta, signály vlastní zóny, F3, rozpočet, simulace mimo hru a test spawnu se neškrtají.

## 9. Technické poznámky (rozhodnuto týmem)

**Soubory** v `game/scripts/spread/`, všechno čistá `static func`:

| Soubor | Co v něm je |
|---|---|
| `zone_graph.gd` (`class_name ZoneGraph`) | `from_zones(Array[Dictionary])`, `from_level(dict)`, `zone_of(pos)` (bod v polygonu, bod mimo všechny zóny → nejbližší `center`), `neighbors(id)`, `is_edge_zone(id, bounds)`, `shared_edge_mid(a, b)` |
| `spread_model.gd` | `step(p, graph, dt, params)`, `next_state(p, state, since_change, params)`, `capacity(dwellings, params)` |
| `front_logic.gd` | další cíl, posun hlavy, odpad a přidávání členů |
| `spawn_budget.gd` | rozdělení uzlů, `is_valid_spawn(point, player_pos, view_dir, fov_deg, has_line_of_sight, in_home, params)` |
| `intensity_logic.gd` | automat fází |

Raycast ve scéně předá `has_line_of_sight` jako `bool`, logika zůstává testovatelná.

**Testy:**

- `test_spread.gd`:
  - monotónnost;
  - „padlá zóna se nevrací“ (ani když `p` na vstupu klesá);
  - „`p` kmitající kolem prahu změní stav nejvýš jednou“;
  - determinismus seedu;
  - osa 20 min;
  - kapacita z `dwellings`.
- `test_zone_graph.gd`:
  - `zone_of` pro nepravidelný polygon;
  - hrana výřezu;
  - kandidáti na zdroj.
- `test_front.gd`:
  - fronta projde všechny zóny 2 × 2 i 3 × 2;
  - hluk se zdrojem zombie frontu nestrhne.
- `test_spawn_budget.gd`:
  - spawn v zorném poli, na dohled a v domově je odmítnut;
  - rozpočet se nikdy nepřekročí.
- `test_intensity.gd`:
  - v oddechu žádný spawn;
  - během útoku intenzita neklesá.

**`SpreadDirector`:** uzel ve scéně úrovně, skupina `tunable`. Tiká model a drží frontu a čísla zón.
S okolím mluví jen přes `Events`.

**Nové signály:** `front_started(from_id, to_id)`, `front_entered_zone(zone_id)`, `front_passed_player()`,
`intensity_phase_changed(phase)`, `broadcast_said(text)`.

**Simulace:** `tools/sim_spread.py` spustí headless Godot se skriptem `game/tools/sim_spread.gd`.
Skript volá stejné static funkce a vypíše JSON, Python z něj vyrobí HTML (jako `level_plan`).
Logika se do Pythonu nekopíruje, aby se simulace a hra nerozjely.

**Výkon:**

- dvě úrovně detailu (`tune_detail_radius`, `tune_far_think_interval` s fází);
- přepočet cest s fází a frontou cest (`tune_paths_per_frame`, pravidlo 93);
- krátká separace;
- mimo aktivní oblast nejsou uzly;
- zombie se berou z poolu, ne přes `instantiate`.

**Záznam pokusů:**

- časy změn stavů;
- `front_heard_at`, `front_at_street`, `front_passed`;
- intenzita a fáze každou sekundu;
- nejvyšší počet uzlů;
- 1% low FPS a ms AI.

**Rozhlas:**

- titulek přes existující HUD;
- znělka je syntetický tón (`AudioStreamGenerator` nebo `tmp_` zvuk);
- šablony jsou v `game/data/broadcast_cs.json` s `{mesto}` a `{zona}`.

## 10. Rozhraní ke městu (sjednoceno s `mesto.md` §6)

Šíření bere zóny ve formátu města. Plán úrovně (`zones[].rect`) se převádí do stejného formátu,
takže greybox plocha i město jdou stejnou cestou.

```json
{"id": "z_0_1", "polygon": [[-200, 0], [0, 0], [0, 200], [-200, 200]],
 "center": [-100, 100], "neighbors": ["z_0_0", "z_1_1"],
 "dwellings": 412, "building_ids": [1203, 1207]}
```

**Co šíření z formátu používá:**

| Pole / funkce | K čemu |
|---|---|
| `id` (`StringName`, `z_<sloupec>_<řádek>`) | Klíč stavu, stejný typ jako v `Events.zone_state_changed`. |
| `polygon` | Jediný zdroj geometrie: bod v zóně, podíl plochy v aktivní oblasti, hrana výřezu, sdílená hrana pro trasu fronty. Na obdélník se nespoléhá. |
| `center` | Cíl trasy fronty a náhradní zóna pro bod mimo polygony. |
| `neighbors` | Šíření a cíl fronty (4-sousednost, sdílená hrana). |
| `dwellings` | Kapacita: `clamp(round(dwellings × tune_capacity_per_dwelling), tune_capacity_min, tune_capacity_max)`. |
| `building_ids` | Spawn na hraně budov zóny, když chybí dveře `zombie_spawn`. |
| `CityZones.zones()`, `zone_of(pos)`, `neighbors(id)` | `ZoneGraph.from_zones(CityZones.zones())`. Ve městě se `zone_of` deleguje na `CityZones`, na greybox ploše ho počítá `ZoneGraph` z polygonu. |

**Co šíření odvodí samo (město to nedodává):**

- kandidáty na zdroj podle pravidla 3;
- startovní zónu jako `zone_of(start hráče)`;
- trasy fronty podle pravidla 30;
- volitelné `front_routes` a `spread_order` jen z plánu úrovně.

**Co šíření potřebuje od města:**

- POI ve skupině `wander_poi` s meta `zone_id` (`mesto.md` 30–31);
- navmesh výřezu;
- domov hráče ve skupině `safe_home`.

**Co šíření nedělá:** nemění geometrii, nespawnuje v interiérech a nečte OSM. Stav zóny drží jen šíření.

**Háček pro 0.0.5a:** zombie vzniklé u dveří s příznakem `interior` smí v interiéru spát do prvního hluku.
Dnes se příznak ignoruje.

**Pilot:** výřez ~400 × 400 m, mřížka 2 × 2 zón (`mesto.md` 28). Datové dlaždice `CityData`
mají 100 × 100 m. Na velikosti zón šíření nezávisí, liší se jen preset.

## 11. Kompromisy a nejlevnější test

**Cena:** největší systém pilotu (5 dní). Váže se na zombie (cíl bloudění, pool), F3, HUD (rozhlas),
zvuk a město. Hráč se ale učí jen tři signály (rozhlas, sirény, ticho) a jeden jev, frontu. Model zón
je pro něj neviditelný.

**Rizika:**

- fronta jako „vlak“ bez reakcí (proti tomu pravidla 32–35 a bot B2);
- výkon při 30 zombiích (měří se první den);
- tempo osy (ladí se v `sim_spread` před hraním);
- jiné měřítko greybox plochy (řeší preset).

**Nejlevnější test:**

1. **Simulace z prvního dne.** Když HTML neukáže osu v oknech, scéna se nestaví.
2. **První hratelný test, den 3.** F6 scénář „fronta za 60 s“: Tomáš stojí v domě u okna a ulicí projde
   14 kapslí se zástupným zvukem. Pak jedna otázka: „Chtěl ses schovat dřív, než jsi je uviděl?“
   Když odpoví ne, předzvěst nefunguje (emoce očekávání, princip 2).

## 12. Otevřené otázky pro režiséra

1. **Padlá zóna:** má se v ní dát potichu žít až do konce běhu (výchozí, pravidlo 43), nebo má hráče
   vyhánět, aby se pořád stěhoval před frontou?
2. **Kde se přečkává:** dá se fronta přečkat i venku (přikrčit se za autem, nehýbat se), nebo jen za
   zavřenými dveřmi? Výchozí stav: jde obojí, venku s větším rizikem.

## 13. Soulad s knihami

| Princip / doporučení knihy | Jak ho specifikace plní |
|---|---|
| Princip 2: očekávání je polovina strachu | Rozhlas → sirény → ticho, zvuk fronty do 120 m, kritérium G5 1 (aspoň 20 s předzvěsti). |
| Princip 9: částečná předvídatelnost, zombie vzniká jen mimo dohled | Osa je čitelná ze signálů, zdroj a pořadí dává seed. Spawn nikdy v zorném poli ani na dohled, ověřuje to static test (pravidlo 22). |
| Princip 13: hordu dělá počet a hluk, ne taktika | Fronta dává jen cíl bloudění, nikoho neobkličuje (pravidlo 31). |
| Princip 15: hluk zombií nesmí řetězit hordu | Hluk nese `source`, hluk zombií se tlumí po generacích. Hordu strhává jen hluk hráče a bariér. Zvuk fronty není herní hluk (pravidla 33, 35, 37). |
| Princip 16: tempo, ne obtížnost; oddech 30–45 s; fronta je vrchol | Nikdy nad cíl zóny. Oddech 35 s je měřitelné kritérium v grafu intenzity. Fronta jde mimo tempo (pravidla 40–42, kritérium 3). |
| Princip 17: příběh ze systémů | Proměna civilisty, odlákání fronty hlukem, zbloudilí po průchodu. Nic z toho není skriptované. |
| Princip 18: ostrá špička | Šíření a fronta jsou jediné nové „koření“. Řetězení a hlukovou mapu specifikace vědomě vynechává. |
| L4D §3: aktivní oblast, mimo ni čísla, spawn nikdy na viditelném místě, horda přichází od fronty | Pravidla 19–24 a 38. |
| L4D §4: náběh → vrchol → doznění → oddech, intenzita při útoku neklesá | Pravidla 39–41, graf intenzity (pravidlo 45). |
| Level Up kap. 11: útočí 1–2 kvůli místu, ne zdvořilosti | Počet útočníků se uměle neomezuje. Omezí ho šířka ulice a dveří a krátká separace. Do CHASE jdou jen ti, kdo hráče vidí. |
| AI for Games kap. 5–6: Markovův automat, prahy s hysterezí, padlá zóna konečná, směr z gradientu | Pravidla 2–9 a 16. Testy monotónnosti, „padlá se nevrací“ a „kmitání u prahu dá jednu změnu“. |
| AI for Games kap. 6: zóna dá jen výchozí cíl, hluk má přednost, při zablokování bloudění | Pravidla 31, 32 a 34. |
| AI for Games kap. 2, 4, 12: LOD, rozpočet 2–3 ms, fronta cest, rozložení jako reakční doba | Kap. 9 a kritérium G5 4. |
| AI for Games: zombie se navzájem strhávají jen se schválením | Nestaví se (kap. 6). Horda roste jen hlukem hráče a bariér (pravidlo 35). |
| Schell kap. 7: nejdřív simulace na papíře, pak hra | `sim_spread.py` a HTML osa hned první den, tempo se ladí před hraním (pravidlo 46). |

---

## 14. Stav po implementaci

### Krok 1 (den 1): čistá logika a simulace mimo hru

Hotovo: `ZoneGraph`, `SpreadModel`, `FrontLogic`, `SpreadSim` (společný tik), `SpawnBudget`, `IntensityLogic`
v `game/scripts/spread/`, testy `test_zone_graph`, `test_spread`, `test_front`, `test_spawn_budget`, `test_intensity`,
simulace `python tools/sim_spread.py --seeds 1-10` → `docs/sim/sireni.html`.

Výsledek simulace s výchozími hodnotami, mřížka 2 × 2 po 200 m, 10 seedů (osa je deterministická, všechny seedy dají stejné časy, liší se jen zdroj):

| Milník | Okno (pravidlo 11) | Simulace |
|---|---|---|
| Startovní zóna v nervozitě | do 1 min | 0,9 min |
| Startovní zóna v chaosu | kolem 3 min | 3,3 min |
| Zdroj padne | kolem 9 min | 9,4 min |
| Fronta vyrazí | – | 10,9 min (90 s po pádu zdroje) |
| Fronta vstoupí do zóny hráče | 12–16 min | 12,6 min (hlava jde 100 s z `center` zdroje k hraně) |
| Padne všechno | do 19 min | 15,4 min |

Předzvěst: od vyražení fronty do vstupu do zóny hráče uplyne 100 s (z toho fronta je slyšet od 120 m, tedy posledních ~2 min cesty).

Upřesnění pravidel, která vyšla ze simulace:

- **Pojistka (pravidlo 7)** běží až od vyražení fronty a `tune_fall_timeout_s` je 360 s (původně 240 s od dosažení stropu). Zóny sousedící se zdrojem dosáhnou stropu v 5,5 min a s původním počítáním by padly v 9,5 min dřív, než fronta vůbec vyrazí.
- **Shoda `p` při výběru cíle (pravidlo 28):** startovní zóna je v pořadí ze seedu první. Bez toho by fronta v 2 × 2 šla k hráči jen v polovině seedů (oba sousedé zdroje mají stejné `p`).
- Padlá zóna má `p` 1,0 (sousedé ji počítají do součtu), zdroj padá přes práh a pásmo (0,82).

### Stav po implementaci (kroky 3–5, 2026-12-17)

Hotovo: fronta ve scéně (členové jako uzly za hlavou mimo zorné pole, odpadlí se vracejí, rezidenti po zónách), rytmus intenzity a rozhlas s titulkem (`broadcast_logic.gd`, `game/data/broadcast_cs.json`), záznam pokusů, `export_runs.py --intensity`, růst hordy hlukem (`tune_front_pull_radius`), F6 menu plochy (1 start, 2 fronta za 60 s, 3 chaos, 4 padlá), boti `tools/spread_bots.py` + `game/tests/spread_bots.gd` (samostatný runner, `bot_runner.gd` je vázaný na arénu).

Škrtnuto: civilisté; zvuk rozhlasu a sirén (jen událost `broadcast_said`); zranění jako vstup intenzity (hra nemá signál); tlumené signály sousedních zón; zavíratelné dveře (v greyboxu jsou jen otvory).

Měření botů (rychlost 2,0, seedy 1–5, `docs/playtests/sireni_boti.md`):

| Kritérium | Cíl | Výsledek |
|---|---|---|
| Předzvěst (zvuk → ulice hráče) | aspoň 20 s | 30 s ve všech během (B3 u 4 seedů neměřeno, bot běží proti frontě) |
| B1 přežije průchod | 4 z 5 | **2 z 5** (v domově bez dveří zombie dovnitř vejdou) |
| Zvuk → průchod | nejvýš 180 s | 60–101 s, B3 až 201 s (bot běží do fronty) |
| B2 odláká aspoň 3 členy | 3 | **max 2** (seedy 1 a 3: 1 a 2) |
| FPS 1% low a AI ms při 30 zombiích | 50 FPS, 3 ms | **neměřeno**: boti dosáhli max 17 uzlů a FPS vyžaduje okenní běh s výhradním Godotem |

G5 tedy není splněno. Příčiny a další krok: B1 padá, protože plocha nemá zavíratelné dveře a členové fronty vstoupí do domova (potřeba blokace vstupu nebo dveře jako překážka); B2 vyžaduje silnější přitažlivost hluku nebo víc uzlů u hlavy; rozpočet 30 uzlů se při této ploše nenaplní, na výkon je třeba větší plocha (město).

### Stav po 2. kole G5 (2026-12-17)

Po pravidlu 35a (domov bez dveří), B1 skrytém v rohu domova od začátku (ne od 4. minuty: stojící bot na ulici ho chytili rezidenti dřív než fronta) a presetu `tune_active_radius` 50, `tune_front_pull_radius` 30:

| Kritérium | Cíl | Výsledek |
|---|---|---|
| B1 přežije průchod | 4 z 5 | **5 z 5** |
| Předzvěst | ≥20 s | 30 s |
| Zvuk → průchod (jen B1, B2; B3 běží frontě naproti, nepočítá se) | ≤180 s | 60–97 s |
| B2 odláká ≥3 členy | 3 | maximum 5 (seed 5), po seedech 0, 2, 1, 0, 5: splněno jen v 1 z 5 seedů, málo členů je uzlem (2–17 uzlů) |
| FPS 1% low a AI ms při 30 zombiích | 50 FPS, 3 ms | **neměřeno, odloženo** (režisér hraje souběžně, výsledek by byl zkreslený) |

### Výkon G5 (okenní běh, 2026-12-17)

`game/tests/spread_perf.gd` (okno, 30 zombií z poolu rozmístěných kolem hráče, ředitel vypnut, 60 s po 5 s zahřátí, výhradní Godot):

| Měření | Cíl | Výsledek |
|---|---|---|
| 1% low FPS | ≥ 50 | **53,4** (průměr 59,9, strop vsync 60) |
| Čas AI | ≤ 3 ms | **není izolován**; celý fyzikální krok (fyzika + AI 30 zombií) průměr 4,65 ms, p99 81 ms (špičky, nejspíš hledání cest). Cíl 3 ms pro samotnou AI tak není prokázán ani vyvrácen, potřeba profiler. |
