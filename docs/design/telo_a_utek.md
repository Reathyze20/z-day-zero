# Tělo a útěk (milník 0.0.3e)

Stav: schváleno režisérem 2026-12-17 (stavba ve dvou částech, viz log). Navazuje na `zombie_honicka.md`, `infikovany.md`, `obrana.md` (kap. 13–14),
GDD „Pohyb a útěk“ a log 2026-12-16 (vize pohybu, nový milník 0.0.3e, pravidlo scope).

## 0. Konflikty a překryvy (nic neblokuje, rozhodnuto takto)

| # | Co se bije | Řešení v 0.0.3e |
|---|---|---|
| K1 | Bouchání do dveří je v plánu až v 0.0.7 (barikády, výdrž). | Režisér ho zařadil do 0.0.3e (log 2026-12-16). Zombie bouchá, ale dveře **nikdy nepovolí**. Výdrž a rozbití zůstávají v 0.0.7. |
| K2 | Zavírání dveří a „zombie jde za hráčem do budovy“ patří do 0.0.5a. | 0.0.3e postaví jen ručně umístěnou komponentu `Door` (otevřeno/zavřeno) a jednopatrový greybox. 0.0.5a ji převezme, nebo nahradí. Bez zámků, páčení, oken a pater. |
| K3 | `infikovany.md` pravidlo 8 a log 2026-12-15: výpad jen při vstupu do CHASE. | Nahrazuje se. Výpad se v CHASE opakuje, je ale vždy ohlášený (pravidlo 19). Zapsat do logu. |
| K4 | `zombie_honicka.md` pravidlo 9 (klamný manévr, `tune_feint_chance` 0.4) | Vyřazeno podle logu 2026-12-16 (bez kliček). Kód se odstraní. |
| K5 | `zombie_honicka.md` skriptované přeběhnutí (`tune_chase_overrun`, `tune_side_commit`) | Nahrazuje ho fyzická setrvačnost (pravidla 16–18). Skript se odstraní, jinak by se přestřelení počítalo dvakrát. |
| K6 | Klávesa E už sbírá a mění předměty. | Pravidlo priority 32. |
| K7 | 0.0.4a Smysly (zorné pole, pohled za myší se zpomalením, nové zvuky) | Do 0.0.3e nepatří nic z toho. Použijí se jen existující syntetické zvuky (vrčení, kroky, náraz). |
| K8 | GDD „Žádná vozidla“ | Auta jsou statické greybox kvádry, slouží jako kryt a překážka. Do aut se nenastupuje. |

## 1. Záměr

„Chci, aby pohyb hráče a zombie byl co nejpřirozenější… robustní, ale funkční model běhu, chůze, boje,
útěku… aby se to dobře používalo a bylo v něčem inovativní.“ K tomu: „Tomu se nedá utéct, aspoň ne
v tom playground.“, „Utíkání musí trvat dýl, ne že po 6 s už nemůžu.“, „Realistický člověk by měl
možnost odstrčení ramenem.“, „Zombie mají být spíš agresivnější, když hráče vidí, než inteligentní.“

## 2. Cíl pro hráče

- Hráč utíká dlouho a souvisle (běh), sprint si šetří na krátké kritické úseky.
- Na volném prostranství zombie hráče postupně dožene. Útěk je souboj prostředí s tělem zombie:
  plot, dveře, roh, auto.
- Tělo zombie se dá číst. Hráč vidí, že se chystá výpad, a uhne. Ví, že v zatáčce zombie přestřelí
  a že přes plot leze pomalu, někdy spadne. Chytrá zombie není, je jen neúnavná a agresivní.
- Ovládání reaguje okamžitě. Únava se projeví na akcích (pomalejší přeskok, žádný sprint),
  ne na tom, jak hráč postavu řídí.
- Pocit: „Utekl jsem, protože jsem přeskočil plot a zabouchl dveře, ne protože měla zombie smůlu.“

## 3. Pravidla

### Rychlosti a výdrž (hráč)

1. Hráč má tři rychlosti: chůze 3.5 m/s, běh `tune_run_speed` 4.5 m/s, sprint 6.5 m/s. Plížení 1.6 m/s zůstává.
2. Krok v běhu vydá hluk o poloměru `tune_run_step_noise` (12 m) s intervalem `tune_run_step_interval` (0.42 s).
   Chůze 8 m a sprint 18 m zůstávají.
3. Běh čerpá výdrž rychlostí `tune_run_drain` (2/s), takže z plné výdrže vydrží asi 50 s. Během běhu se výdrž nedoplňuje.
4. Sprint čerpá `tune_sprint_drain` (25/s). Regenerace 15/s po 1 s, zámek do 30 a plížení −3/s se nemění,
   jen se z konstant stanou laditelné hodnoty.
5. ~~Když výdrž klesne na 0, běh i sprint přejdou do chůze, dokud výdrž nedosáhne 30.~~ Nahrazeno pravidlem 58 (2026-12-17).
6. Z klidu na plnou rychlost sprintu se hráč dostane do 0.1 s (`tune_acceleration` 65 m/s²). Totéž platí
   pro zastavení a obrat.
7. Plížení (Ctrl) má přednost před během i sprintem.

### Ovládání sprintu (dvě varianty, přepínač v F1)

8. `tune_sprint_scheme` = 0 (varianta A, výchozí): stisk Shiftu kratší než `tune_sprint_tap_time` (0.2 s)
   přepne běh zap/vyp. Shift držený déle znamená sprint po dobu držení. Po puštění se vrátí stav přepínače.
9. Ve variantě A se přepínač běhu vypne sám, když hráč stojí (bez pohybového vstupu) déle než 1 s.
10. `tune_sprint_scheme` = 1 (varianta B, režisérova): držený Shift = běh. Dvojité ťuknutí stejného směru
    do `tune_sprint_double_tap` (0.3 s) při drženém Shiftu = sprint, dokud hráč drží tento směr.
    Puštění Shiftu = chůze.
11. Obě varianty vrací stejný požadovaný režim (IDLE/SNEAK/WALK/RUN/SPRINT) a liší se jen výkladem vstupu.
12. Přepnutí varianty v F1 platí okamžitě a nevyžaduje restart scény.

### Tělo zombie

13. Zombie v CHASE běží `tune_chase_speed` 4.5 m/s, tedy stejně jako běžící hráč.
14. Předvídání, kam hráč běží (`tune_lead_time` 0.5 s), zůstává.
15. Zombie nedělá kličky ani klamné manévry. Feint se z kódu odstraní.
16. Vektor rychlosti zombie v CHASE se mění nejvýš o `tune_chase_accel` (8 m/s²) za sekundu.
    Zombie tedy nemůže okamžitě zatočit.
17. Při ostré změně směru hráče o 90° zombie v běhu přestřelí o 1–1.5 m (měřeno v F3, při výchozích hodnotách).
18. Ve výpadu (6 m/s) platí stejné zrychlení, takže zombie při uhnutí přestřelí víc (asi 2 m).
19. Výpad se v CHASE opakuje, smí ale nastat jen tehdy, když zombie hráče vidí a je od něj do
    `tune_burst_trigger_distance` (10 m). Dva výpady dělí aspoň `tune_burst_cooldown` (7 s).
20. Každému výpadu předchází ohlášení `tune_burst_telegraph` (0.4 s): zombie se v greyboxu předkloní a změní barvu
    a zazní vrčení. Během ohlášení běží zombie dál rychlostí CHASE.
21. Výpad trvá `tune_burst_duration` (2.5 s) rychlostí `tune_burst_speed` (6 m/s).
22. Zombie bere nejkratší cestu. Překážku označenou jako přelezitelnou přeleze a neobchází ji.
    Ostatní překážky (zdi, auta, vysoký plot) obchází.
23. Přelezení trvá `tune_climb_time` (1.0 s). Zombie se během něj nemůže otočit ani chytit.
24. Po přelezení v CHASE zombie s pravděpodobností `tune_climb_fall_chance` (0.3) spadne a leží `tune_climb_fall_time` (1.0 s).
    Ležení je stejný stav jako v obraně kap. 14 (zásahy jdou na hlavu) a platí i ochrana `tune_down_immunity`.
    Mimo CHASE zombie leze bez pádu.
25. Zombie nikdy neotevírá dveře.
26. Zombie se v honičce neunaví (do verdiktu otevřené otázky 9.2).

### Přeskok (hráč)

27. Přeskok (`vault`, mezerník) jde jen přes překážku označenou jako přelezitelná, vysokou 0.8–1.2 m a silnou nejvýš 0.5 m.
28. Přeskok se spustí jen tehdy, když je hráč nejvýš `tune_vault_reach` (1.0 m) od hrany a jeho pohybový vstup
    míří k překážce v úhlu do `tune_vault_angle` (45°). Ve stoje se mezerník ignoruje.
29. Když hráč splňuje podmínky směru a je do `tune_vault_hint_distance` (2 m), hrana překážky se zvýrazní (greybox
    pruh). Jinak zvýrazněná není.
30. Přeskok trvá `tune_vault_time` (0.45 s), stojí `tune_vault_stamina` (10) a vydá hluk `tune_vault_noise` (12 m).
    Hráč se během něj nemůže řídit, útočit ani sbírat a zombie ho může chytit.
31. Když má hráč méně výdrže než `tune_vault_stamina`, přeskočí stejně, jen trvá `tune_vault_tired_time` (0.8 s).
    Výdrž klesne na 0. Po přeskoku hráč pokračuje režimem, který drží.

### Dveře

32. E u dveří: když je hráč do `tune_door_reach` (1.5 m) a dívá se na dveře (±60°), E ovládá dveře, ne sběr.
    Jinak E sbírá jako dosud.
33. Zavřené dveře hráč otevře za `tune_door_open_time` (0.3 s).
34. Otevřené dveře hráč zabouchne za `tune_door_slam_time` (0.25 s) s hlukem `tune_door_slam_noise` (10 m).
35. Když je ve dveřním otvoru nebo do `tune_door_block_radius` (0.8 m) od něj tělo zombie, zabouchnutí selže,
    dveře zůstanou otevřené a hluk zazní stejně.
36. Zavřené dveře blokují pohyb a zrak a hluk tlumí jako zeď. Navigace je bere jako neprůchozí.
37. Zombie, která hráče ztratila za zavřenými dveřmi (cesta k poslednímu známému místu vede jimi), bouchá do dveří
    `tune_door_bang_time` (6 s). Každý úder po `tune_door_bang_interval` (0.8 s) vydá hluk `tune_door_bang_noise` (15 m),
    který přiláká i jiné zombie.
38. Po bouchání zombie přejde do SEARCH od dveří. Jinou cestu dovnitř cíleně nehledá, najde ji jen náhodou při prohledávání.
39. Dveře v 0.0.3e nikdy nepovolí.
40. (P2) Podržení E déle než 0.4 s dveře zavře potichu: trvá 1 s a vydá hluk 2 m.

### Odstrčení ramenem

41. LMB v běhu nebo sprintu při rychlosti aspoň `tune_shoulder_min_speed` (4 m/s) je vždy odstrčení ramenem,
    i se zbraní v ruce. LMB ve stoje nebo v chůzi zůstává úder nebo nabití podle obrany kap. 14.
42. Rameno trvá `tune_shoulder_time` (0.25 s), hráč běží dál, stojí `tune_shoulder_stamina` (15),
    nezraňuje a vydá hluk `tune_shoulder_noise` (8 m).
43. Rameno zasáhne zombii v kuželu ±45° před hráčem do `tune_shoulder_reach` (1.3 m).
44. Zombie zasažená z boku nebo zezadu, případně stojící nebo bloudící, odletí o `tune_shoulder_knockback` (1.5 m)
    a vrávorá `tune_shoulder_stagger` (1.0 s).
45. Zombie v CHASE zasažená čelně (běží proti hráči) dostane jen `tune_shoulder_front_factor` (0.5) odhozu
    i vrávorání a hráč sám vrávorá `tune_shoulder_self_stagger` (0.3 s).
46. Čelní střet se zombií ve výpadu se řídí doporučením v otevřené otázce 9.1. Výchozí implementace je doporučení A.
47. Rameno zombii nikdy neshodí na zem (to umí jen kop) a nevysvobodí z úchopu.
48. Rameno bez cíle je krátký výpad vpřed za poloviční výdrž.
49. RMB (kop) v běhu nebo sprintu nejdřív zpomalí hráče na chůzi a pak kopne beze změny čísel z obrany.
    Nabíjení (držené LMB) se rozběhnutím zruší. Odstrčení holýma rukama v chůzi (obrana pravidlo 15/49) zůstává.

### Testovací ulice

50. Ve hře je nová scéna testovací ulice podle schváleného plánu z `/level` (kap. 5). F7 přepíná hřiště → aréna → ulice (F6 zůstává menu scénářů v aréně, viz log 2026-12-17).
51. Střecha budovy zmizí, když je hráč uvnitř, a vrátí se, když vyjde.
52. Hřiště (playground) zůstává. Jeho nízký plot 0.9 m je přelezitelný pro hráče i zombie.

### Pilíř 2 (nesmí se rozbít)

53. Na volném prostranství bez překážek zombie běžícího hráče dožene (bot U1, kap. 7).
54. Rameno ani přeskok neudělají ze dvou zombie zvládnutelný souboj (bot U4, V1z beze změny).

### Únava bez srázu a výdrž na očích (po hraní části 1, schváleno 2026-12-17)

Z hraní: pohyb působil těžkopádně, protože sprint vydržel asi 4 s a pak hráče na ~3 s shodil na chůzi
3,5 m/s, pomaleji než zombie. Výdrž přitom nebyla vidět (jen v F3). Inspirace: postupná únava
(Project Zomboid) a výdrž ukázaná u postavy (Zelda: Breath of the Wild).

58. (nahrazuje 5) Když výdrž klesne na 0, je hráč **vyčerpaný**, dokud výdrž nedosáhne `tune_unlock_at`.
    Vyčerpaný hráč nesprintuje. Požadavek na běh nebo sprint dá **unavený běh** `tune_tired_run_speed`
    (4,0 m/s): pomalejší než zombie v CHASE, rychlejší než chůze. Unavený běh výdrž nečerpá, ale ani
    nedoplňuje; vydechnout jde jen chůzí, plížením nebo stáním. Hluk kroků jako běh.
59. **Výdrž u postavy** (platí i mimo debug build): na zemi kolem hráče greybox oblouk, jehož délka
    odpovídá výdrži. Ukáže se, když výdrž není plná, a zmizí 1 s po naplnění. Barva bílá, pod 30 %
    oranžová, vyčerpaný hráč červená a pomalé blikání.
60. **Dech:** vyčerpaný hráč hlasitě oddychuje (zástupný zvuk ze `synth.gd`), dokud vyčerpání nepřejde.
    Slyší ho jen hráč, zombie ne (nejde o hluk). Škrtá se jako první, když se kousek nestihne.
61. Nové výchozí hodnoty: `tune_sprint_drain` 25 → 15 (sprint z plné asi 7 s), `tune_unlock_at` 30 → 15,
    `tune_regen_delay` 1,0 → 0,5 s. Rozsahy beze změny. Nové `tune_tired_run_speed` 4,0 (rozsah 3,5–4,5).

### Živý pohyb (režisér 2026-12-17: „lehce, reálně, živě“)

Postava se dívá ke kurzoru i při útěku, takže běží pozpátku s animací běhu dopředu, a tělo nereaguje na
rozjezd, brzdu ani zatáčku. Jen kód nad stávající postavou a animacemi (žádná nová grafika).

62. V běhu, unaveném běhu a sprintu se postava natáčí **po směru pohybu**, ne ke kurzoru. Ke kurzoru se
    otočí při úderu, nápřahu a kopu (rychlostí `tune_turn_speed`) a vždy v chůzi, plížení a ve stoje.
    Přepínač `tune_face_move_when_running` (zap = výchozí) v F1, ať jde porovnat se starým chováním.
63. Chůze a plížení **pozpátku** (úhel mezi pohybem a natočením nad 110°): rychlost × `tune_backpedal_factor`
    (0,75) a animace chůze se přehraje pozpátku. Do strany beze změny.
64. **Náklon těla:** vizuál postavy se nakloní ve směru zrychlení (rozjezd dopředu, brzda dozadu, zatáčka
    do strany), nejvýš `tune_lean_max` (8°), vyhlazeně rychlostí `tune_lean_speed` (10/s). Jen vzhled,
    kolize ani míření se nemění. Totéž pro zombie s `Zombie.tune_lean_max` (6°), ať setrvačnost (pravidlo 13–18)
    je vidět i na těle.

### Ladění a měření

55. Všechny nové hodnoty jsou `@export var tune_*` na uzlech ve skupině `tunable` a dají se ladit v F1.
56. F2 `[auto]` zapisuje: délku honičky, počet výpadů a výpadů minutých (přestřelení), přeskoků, přelezení a pádů,
    zabouchnutí (úspěšných i neúspěšných), bouchání a zásahů ramenem.
57. F3 ukazuje vektor rychlosti zombie, ohlášení výpadu a přelezitelné hrany.

## 4. Laditelná čísla

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_run_speed` (Player) | 4.5 | m/s | 4.0–5.0 | Hráč na rovině déle drží odstup a honička se prodlouží. |
| `tune_acceleration` (Player, z 18) | 65 | m/s² | 40–90 | Postava reaguje ostřeji a méně klouže. |
| `tune_run_drain` | 2 | výdrž/s | 1–4 | Běh vydrží kratší dobu. |
| `tune_sprint_drain` (dosud konstanta) | 25 | výdrž/s | 15–35 | Sprint je kratší a dražší. |
| `tune_stamina_regen` (dosud konstanta) | 15 | výdrž/s | 8–25 | Hráč se rychleji vydýchá. |
| `tune_regen_delay` (dosud konstanta) | 1.0 | s | 0.5–2 | Delší pauza před doplňováním výdrže. |
| `tune_unlock_at` (dosud konstanta) | 30 | výdrž | 15–50 | Delší nucená chůze po vyčerpání. |
| `tune_run_step_noise` | 12 | m | 10–14 | Běh přiláká víc zombie. |
| `tune_run_step_interval` | 0.42 | s | 0.35–0.5 | Méně častý hluk kroků (zvuk i šance na zaslechnutí). |
| `tune_sprint_scheme` | 0 (A) | výčet | 0–1 | 0 = ťuk/drž, 1 = Shift + dvojité ťuknutí směru. |
| `tune_sprint_tap_time` | 0.2 | s | 0.15–0.3 | Delší stisk se ještě bere jako ťuk, sprint naskočí později. |
| `tune_sprint_double_tap` | 0.3 | s | 0.2–0.4 | Dvojité ťuknutí jde snadněji, ale víc náhodných sprintů. |
| `tune_chase_accel` (Zombie) | 8 | m/s² | 5–14 | Zombie méně přestřeluje a útěk je těžší. |
| `tune_burst_speed` (stávající) | 6.0 | m/s | 5.5–7 | Výpad víc zkrátí odstup. |
| `tune_burst_duration` (z 3.0) | 2.5 | s | 1.5–3.5 | Delší výpad, zombie dožene dřív. |
| `tune_burst_cooldown` (z 6.0) | 7 | s | 5–12 | Výpadů je méně a honička je delší. |
| `tune_burst_telegraph` | 0.4 | s | 0.25–0.6 | Víc času na reakci, výpad je snazší přečíst. |
| `tune_burst_trigger_distance` | 10 | m | 6–14 | Výpad přichází z dálky a hůř zasáhne. |
| `tune_climb_time` | 1.0 | s | 0.7–1.4 | Plot hráči dá víc náskoku. |
| `tune_climb_fall_chance` | 0.3 | 0–1 | 0–0.6 | Plot dá častěji velký náskok, víc štěstí. |
| `tune_climb_fall_time` | 1.0 | s | 0.6–1.6 | Delší okno na útěk nebo na zásah do hlavy. |
| `tune_vault_reach` | 1.0 | m | 0.6–1.5 | Přeskok jde spustit z větší dálky (snazší, méně přesný). |
| `tune_vault_angle` | 45 | ° | 30–60 | Přeskok se spustí i při šikmém přiblížení. |
| `tune_vault_hint_distance` | 2.0 | m | 1–3 | Zvýraznění hrany se ukáže dřív. |
| `tune_vault_time` | 0.45 | s | 0.3–0.7 | Delší zranitelnost, menší náskok proti lezoucí zombii. |
| `tune_vault_tired_time` | 0.8 | s | 0.6–1.2 | Unavený přeskok je víc trestaný. |
| `tune_vault_stamina` | 10 | výdrž | 5–20 | Přeskoků za honičku je méně. |
| `tune_vault_noise` | 12 | m | 8–16 | Přeskok přiláká víc zombie. |
| `tune_door_reach` (Door) | 1.5 | m | 1–2 | Dveře jdou ovládat z dálky a víc kolidují se sběrem. |
| `tune_door_open_time` | 0.3 | s | 0.2–0.6 | Vběhnutí dovnitř stojí víc času. |
| `tune_door_slam_time` | 0.25 | s | 0.15–0.5 | Na zabouchnutí potřebuje hráč větší náskok. |
| `tune_door_slam_noise` | 10 | m | 6–14 | Zabouchnutí prozradí úkryt dál. |
| `tune_door_block_radius` | 0.8 | m | 0.5–1.2 | Zabouchnutí selže častěji. |
| `tune_door_bang_time` (Zombie) | 6 | s | 3–12 | Zombie déle drží hráče uvnitř a přiláká víc zombie. |
| `tune_door_bang_interval` | 0.8 | s | 0.5–1.5 | Bouchání je řidší a tišší v součtu. |
| `tune_door_bang_noise` | 15 | m | 10–20 | Bouchání přiláká zombie z větší dálky. |
| `tune_shoulder_min_speed` | 4.0 | m/s | 3.6–5 | Rameno půjde jen v plném běhu nebo sprintu. |
| `tune_shoulder_reach` | 1.3 | m | 1–1.6 | Snazší trefa. |
| `tune_shoulder_time` | 0.25 | s | 0.15–0.4 | Delší akce, delší zranitelnost. |
| `tune_shoulder_stamina` | 15 | výdrž | 8–25 | Méně ramen za honičku. |
| `tune_shoulder_knockback` | 1.5 | m | 0.8–2.5 | Větší odhoz, víc času na útěk. |
| `tune_shoulder_stagger` | 1.0 | s | 0.5–1.5 | Delší okno na útěk. |
| `tune_shoulder_front_factor` | 0.5 | 0–1 | 0.2–1 | Čelní rameno je účinnější (riziko pro pilíř 2). |
| `tune_shoulder_self_stagger` | 0.3 | s | 0–0.8 | Čelní střet víc trestá hráče. |
| `tune_shoulder_noise` | 8 | m | 4–12 | Náraz přiláká víc zombie. |

Odstraňují se: `tune_feint_chance`, `tune_circle_time`, `tune_chase_overrun`, `tune_side_commit`.

## 5. Testovací ulice: požadavky na plán pro `/level`

Producent napíše `docs/levels/test_ulice.json` (formát podle hlavičky `tools/level_plan.py`, vzor
`zombie_arena.json`) a Tomáš schválí HTML, teprve pak vznikne 3D greybox.

- Velikost asi 70 × 36 m. Ulice vede západ–východ středem, chodníky jsou po obou stranách.
- **Budovy (3, volitelně 4):**
  - Vchod paneláku (sever, otevřený): přední dveře z ulice, schodiště jako slepý konec v přízemí,
    zadní dveře do dvora.
  - Rodinný dům se zahradou (jih, otevřený): přední dveře do ulice, zadní dveře do zahrady.
  - Obchůdek (sever, zamčený).
  - Volitelně garáž nebo druhý domek (zamčený).
- **Ploty:**
  - Zahradu od ulice dělí nízký plot 1.0 m (přelezitelný) s brankou 1.2 m.
  - Zahradu od sousedního pozemku dělí vysoký plot 1.8 m (nepřelezitelný).
  - Ze zahrady vede zadní nízký plot do uličky.
- **Auta:** 4–5 zaparkovaných podél chodníků, 1.5 m, nepřelezitelná. Mezi nimi jsou mezery na průchod.
- **Smyčky:** aspoň dvě uzavřené trasy pro honičku:
  - ulice → branka → zahrada → zadní plot → ulička → ulice
  - ulice → panelák skrz → dvůr → ulička → ulice
- **Volný úsek:** aspoň 40 m rovné ulice bez úkrytů pro bot U1.
- **Zombie a hráč:** 3 zombie (ulice, u obchodu, dvůr paneláku), hráč startuje na východním konci.
  Povinné pole `first_turn` vyplnit formálně, proměna se v ulici nespouští.
- **Rozšíření formátu:** `level_plan.py` neumí ploty, auta ani dveře. Producent přidá volitelná pole
  `obstacles {id, rect, height, vaultable}` a `doors {id, building, at, state}` a jejich vykreslení.
  Je to práce producenta, mimo tuto specifikaci.
- Budovy jsou jednopatrové greybox kvádry se střechou jako samostatným uzlem. Navmesh se peče pro interiéry
  a ulici dohromady, takže zombie projde otevřenými dveřmi bez systému 0.0.5a.

## 6. Mimo rozsah

- Animace, motion matching, IK, ragdoll (GDD Pohyb a útěk, log 2026-12-16). Vše je greybox: kapsle, barvy, náklon.
- Kličky zombie, obcházení přelezitelných překážek (log 2026-12-16).
- Únava zombie (otevřená otázka 9.2).
- Zorné pole, pohled za myší, nové zvuky (0.0.4a).
- Generované interiéry, patra, okna, zámky, páčení, průhlednost pater, `visible_rooms` (0.0.5a).
- Výdrž a rozbití dveří, barikády (0.0.7).
- Přeskok aut a přelézání vysokých plotů, protahování mezerami, shazování věcí do cesty, stopy
  (`docs/napady.md`).
- Vozidla (GDD Co NEDĚLÁME), nová finální grafika (pravidlo „nejdřív zábava“).
- Kulhání a pády z obrany kola 2B (zůstávají v 0.0.3d).

## 7. Jak poznáme, že je to zábavné

Otázka pilotu: „Je zábavné utíkat před rychlou zombií, schovávat se a vracet se domů s lootem?“

**Playtest (Tomáš):**
1. Honička na ulici trvá podle `[auto]` řádků 20–60 s a Tomáš ji nepopíše jako „po 6 s nemůžu“.
2. Tomáš aspoň jednou uteče díky přeskoku nebo zabouchnutí a aspoň jednou ho zombie chytí na volném místě.
   Chycení přisuzuje vlastní chybě, ne zombii.
3. Aspoň jednou úmyslně uhne ohlášenému výpadu (`[auto]` hlásí minutý výpad) a řekne, že výpad šel přečíst.
4. Verdikt: „útěk je zábavný“ (podmínka hotovosti milníku v roadmapě).

**Boti (20 běhů, `tools/bot_runs.py`):**

| Scénář | Popis | Cíl |
|---|---|---|
| U1 | Ulice, smyčka jen během a sprintem, bez přeskoků a dveří | Chycen ≥ 16/20, medián honičky 20–60 s |
| U2 | Smyčka přes zahradu s přeskoky | Útěk ≥ 8/20 (40 %), medián honičky 20–60 s |
| U3 | Vběhne do domu a zabouchne | Útěk ≥ 12/20, bouchání se objeví v ≥ 12/20 |
| U4 | Jako U2, ale 2 zombie | Útěk ≤ 6/20 (pilíř 2) |
| H1 | Stávající, chůze kolem sloupu | Chycen ≥ 18/20 (beze změny) |
| S8, S9 | Stávající, útěk mezerou a rohem | Útěk ≥ 15/20 (nesmí klesnout) |
| V1z | Stávající, souboj se 2 zombie | Beze změny (rameno nepomůže) |
| K1 | Stávající, kop a útěk | Útěk ≥ 4/20 (dosud 0/20, jen informativní) |
| S1, S2 | Hřiště, ztráta zraku s nízkým plotem | Měří se, cíl až po verdiktu |

## 8. Rozsah a priority (max 1 týden)

| Den | Obsah |
|---|---|
| 1 | Běh, režim RUN ve výdrži a krocích, laditelné konstanty, zrychlení 65, varianty sprintu A a B (čistá logika + testy). |
| 2 | Setrvačnost zombie, opakovaný ohlášený výpad, odstranění feintu a skriptovaného přestřelení. Přeměření H1, S8, S9 a V1z. |
| 3 | Přeskok, přelezitelné překážky, přelézání zombie s pádem, nízký plot na hřišti. |
| 4 | Komponenta `Door`, bouchání, greybox ulice podle schváleného plánu, skrytí střech. |
| 5 | Rameno, scénáře U1–U4, ladění, preset do `game/presets/`. |

**Pořadí škrtání** (od prvního):
1. Tiché zavírání (40)
2. 4. budova
3. Skrytí střech (budovy bez střech)
4. Čelní rozlišení ramene (45, 46 → jeden efekt)
5. Pád po přelezení (24)
6. Varianta sprintu B

**Neškrtá se:** běh a výdrž, odezva 0.1 s, setrvačnost a ohlášený výpad, přeskok s přelézáním, zabouchnutí
s boucháním, ulice s boty U1–U3.

Odhad: 5 dní práce, rezerva 1–2 dny na ladění podle botů.

## 9. Otevřené otázky pro režiséra

1. **Čelní rameno proti zombii ve výpadu.** Co má být pocitově?
   - A (doporučuji): střet bez výhody. Oba vrávorají a hráč déle (0.6 s proti 0.3 s). Je to realistické,
     učí výpadu uhnout, ne do něj vrazit, a drží pilíř 2.
   - B: rameno ve výpadu selže úplně a zombie hráče rovnou chytí.
   - C: rameno funguje stejně jako jinde.
2. **Únava zombie.** Mají se zombie po dlouhé honičce zpomalit?
   - Doporučuji **zatím ne**. Zombie „neunavitelná a agresivní“ je jádro strachu. Délku honičky ladíme cooldownem výpadu
     a překážkami. Vrátit se k tomu, pokud U1 skončí pod 20 s nebo playtest řekne „beznadějné“.
3. **Výchozí varianta sprintu.**
   - Doporučuji **A (ťuk = běh, drž = sprint)** jako výchozí. Funguje jedním prstem bez koordinace se směrem
     a na diagonálách WASD je spolehlivější.
   - B je v F1 k vyzkoušení. Po playtestu rozhodneš ty a druhou variantu pak odstraníme.

## 10. Technické poznámky (rozhodnuto týmem, zapsat do logu)

- **Výdrž:**
  - `Stamina.Mode` dostane `RUN` mezi WALK a SPRINT.
  - Konstanty se přesunou do parametrů `step(...)`, aby šly ladit z `@export` hráče a zůstaly `static`.
  - `Footsteps` dostane RUN (12 m, 0.42 s).
- **Varianty sprintu:** nová čistá třída `SprintInput` (`static func requested_mode(scheme, shift_down, shift_held_time,
  tap_toggle, dir_double_tapped, moving, sneak) -> int`) s testy `test_sprint_input.gd`. Stav (přepínač,
  časy ťuknutí) drží hráč.
- **Setrvačnost:**
  - `static func steer_velocity(current: Vector3, desired: Vector3, accel: float, delta: float) -> Vector3`
    (move_toward na vektoru) s testem přestřelení při 90° obratu.
  - Skriptované přestřelení a feint se z `hunt_logic.gd` odstraní.
- **Výpad:**
  - Stav výpadu (READY → TELEGRAPH → BURST → COOLDOWN) jako čistá funkce s testem.
  - Ohlášení vyšle `Events` signál pro vrčení (`zombie_voice.gd`) a greybox náklon.
- **Přelézání:**
  - Přelezitelné překážky jsou uzel `Vaultable` (StaticBody na vrstvě 1, jako nízký plot) s `NavigationLink3D` na obě strany.
  - Zombie stav `CLIMB` čte link a hráč čte `Vaultable` pro přeskok i zvýraznění.
  - Geometrie podmínky přeskoku (vzdálenost, úhel, výška) je `static func` s testem.
- **Dveře:**
  - Scéna `door.tscn` se skriptem `Door` (class_name, používá ji i 0.0.5a).
  - Zavřené dveře zapnou kolizi na vrstvě zdí (2) a vypnou `NavigationLink3D` dveřního otvoru,
    případně vlastní `NavigationRegion3D`, aby nebylo nutné přepékat.
  - Priorita E se řeší v hráči, ne v `InputActions`.
- **Vstupy:** nová akce `vault` = `KEY_SPACE` v `InputActions.ACTIONS`.
- **Rameno:**
  - Patří do stávajícího melee kódu hráče vedle odstrčení holýma rukama.
  - Výběr akce LMB podle režimu je `static func` s testem.
  - Výsledek podle úhlu a stavu zombie je `static func shoulder_outcome(...)` s testem.
- **Střechy:** `Area3D` interiéru na budovu, signál `Events.player_entered_building` a `Events.player_left_building`.
  Jednoduchý předchůdce, 0.0.5a ho nahradí.
- **Boti:** scénáře U1–U4 jako data v `bot_scenarios.json`. Bot potřebuje akce `vault` a `interact` (dveře).
- **Log:** zapsat K3–K6, odstranění tunables a priority E.
