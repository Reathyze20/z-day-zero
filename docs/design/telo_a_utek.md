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
6. ~~Z klidu na plnou rychlost sprintu se hráč dostane do 0.1 s (`tune_acceleration` 65 m/s²). Totéž platí
   pro zastavení a obrat.~~ Nahrazeno pravidlem 70 (2026-12-17).
7. Plížení (Ctrl) má přednost před během i sprintem.

### Ovládání sprintu (dvě varianty, přepínač v F1)

8. `tune_sprint_scheme` = 0 (varianta A, výchozí): stisk Shiftu kratší než `tune_sprint_tap_time` (0.2 s)
   přepne běh zap/vyp. Shift držený déle znamená sprint po dobu držení. Po puštění se vrátí stav přepínače.
   **Upřesněno pravidlem 68 (2026-12-17):** sprint naskočí hned při stisku, ťuk se rozpozná až při puštění.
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
    i se zbraní v ruce. **Upřesnění 2026-12-17 (žádný skrytý práh, principy 5):** o ramenu rozhoduje režim
    pohybu (běh, unavený běh, sprint), ne rychlost; `tune_shoulder_min_speed` jen brání ramenu při rozjezdu
    z klidu a musí být pod rychlostí unaveného běhu (výchozí 3,6). LMB ve stoje nebo v chůzi zůstává úder nebo nabití podle obrany kap. 14.
42. Rameno trvá `tune_shoulder_time` (0.25 s), hráč běží dál, stojí `tune_shoulder_stamina` (15),
    nezraňuje a vydá hluk `tune_shoulder_noise` (8 m).
43. Rameno zasáhne zombii v kuželu ±45° před hráčem do `tune_shoulder_reach` (1.3 m).
44. Zombie zasažená z boku nebo zezadu, případně stojící nebo bloudící, odletí o `tune_shoulder_knockback` (1.5 m)
    a vrávorá `tune_shoulder_stagger` (1.0 s).
45. Zombie v CHASE zasažená čelně (běží proti hráči) dostane jen `tune_shoulder_front_factor` (0.5) odhozu
    i vrávorání a hráč sám vrávorá `tune_shoulder_self_stagger` (0.3 s).
46. Čelní střet se zombií ve výpadu se řídí doporučením v otevřené otázce 9.1. Výchozí implementace je doporučení A.
47. Rameno zombii nikdy neshodí na zem (to umí jen kop) a nevysvobodí z úchopu. *(Platí dál i s rvačkou, `rvacka_pri_chyceni.md`.)*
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

### Ovládání a vnímání podle knih (režisér 2026-12-17)

Záměr: „Udělej vše, co doporučují knihy, a pak uvidíme, jak to změní ovládání a feel ze hry.“ Výchozí pocit
z hraní: „těžkopádné, mačkání kláves nedělá, co bych čekal“. Cíl: „lehce, reálně, živě“. Zdroje: Swink
(game feel: 100 ms, obálka rozjezdu, kontext prostoru), Millington (blízký smysl, orbita kolem sloupu,
stabilní náhoda), Nystrom (stav × vstup, souběžné automaty, zdroj události), Schell (skryté módy,
čočka hračky, playtest s očekáváním). Jen greybox a zástupné zvuky. **Pilíř 2 se nesmí rozbít** (kap. 7).

**A. Každý stisk odpoví**

65. Na každý stisk hráč do 100 ms uvidí nebo uslyší odezvu: akci, nebo gesto **„nejde“**. Gesto: kapsle
    hráče cukne do strany o `tune_deny_shake` (0,06 m) na `tune_deny_time` (0,12 s) a zazní zástupný tupý
    „ťuk“ ze `synth.gd` (slyší jen hráč, není to hluk). Spouští ho každý stisk, který tabulka v pravidle 67
    zahodí, a Shift u vyčerpaného hráče (navíc jednou pulzne oblouk výdrže, pravidlo 59). Během chycení
    se gesto nehraje (chycení má vlastní odezvu z obrany).
66. **Buffer vstupu:** stisk mezerníku, LMB, RMB, E a Q/R, který nejde provést hned, ale zamčený stav
    skončí do `tune_input_buffer` (0,15 s), se uloží a provede první snímek, kdy to jde. Stisk, kdy zbývá
    víc, se zahodí s gestem „nejde“ (hráč hned ví, že bylo moc brzy). Akce tělem mají jedno místo
    (novější stisk přepíše starší), Q/R má vlastní místo a ve frontě nejvýš 1 otočku.
    Mezerník stisknutý, když podmínky pravidla 28 ještě neplatí, ale hrana je do `tune_vault_hint_distance`:
    hrana hned blikne (odezva) a přeskok proběhne, jakmile podmínky začnou platit do `tune_input_buffer`.
    Jinak gesto „nejde“. Mezerník bez přelezitelné hrany do `tune_vault_hint_distance` nedělá nic.
    **Nahrazuje** v pravidle 30 „nemůže útočit ani sbírat“ (stisky na konci přeskoku se odloží, nepropadnou)
    a dosavadní chování kamery „Q/R během rotace nejde“.
67. **Tabulka stav × vstup** (P = provést, O = odložit podle 66, Z = zahodit):

    | Stav \ vstup | Mezerník | LMB | RMB (kop) | E | Q/R |
    |---|---|---|---|---|---|
    | Volný pohyb | P (nebo O podle 66) | P | P | P | P |
    | Švih nebo kop běží | O | O (už funguje) | O | O | P |
    | Nápřah (držené LMB) | O | obrana beze změny | P (zruší nápřah, kop; režisér 2026-12-17) | P (zruší nápřah, obrana) | P |
    | Hit-stop | O | O (už funguje) | O (už funguje) | O (už funguje) | O |
    | Přeskok | O | O | O | O | P |
    | Rotace kamery | P | P | P | P | O |
    | Vrávorání po rameni (45) | O | O | O | O | P |
    | Chycen | Z bez gesta | rána zblízka (`rvacka_pri_chyceni.md` 11) | vytrhávání (`rvacka_pri_chyceni.md` 7) | Z bez gesta | P |

68. **Sprint bez čekání (varianta A), nahrazuje pravidlo 8:** stisk Shiftu dá sprint od prvního snímku.
    Puštění dřív než za `tune_sprint_tap_time` (0,2 s) je ťuk: přepne běh zap/vyp a sprint skončí. Puštění
    později jen ukončí sprint a vrátí stav přepínače. Výdrž za sprint během ťuku se nevrací (nejvýš 3).
    Vyčerpaný hráč dostane unavený běh a gesto podle 65. Pravidlo 9 a varianta B beze změny.
69. **Viditelné režimy** (platí i mimo debug build): každý režim jde rozlišit na screenshotu z výchozí kamery.
    - Přepínač běhu zapnutý (varianta A): krátká bílá čárka na zemi před postavou ve směru natočení, zmizí s vypnutím přepínače.
    - Unavený běh: postava shrbená o `tune_tired_hunch` (10°) navíc k náklonu, k tomu dech (60) a červený oblouk (59).
    - Zamčený sprint: červený blikající oblouk (59) a pulz při stisku Shiftu (65).
    - Plížení: přikrčená animace (existuje). Když není z 14 m čitelná, kapsle se ztmaví o jeden odstín palety.

**B. Pohyb hráče: rozjezd, brzda, obrat**

70. **Nahrazuje pravidlo 6 a `tune_acceleration`:** rychlost hráče se mění podle čtyř zrychlení:
    - rozjezd pod rychlost chůze `tune_accel_initial` (60 m/s², chůze za 0,06 s),
    - zrychlení nad chůzí `tune_accel` (20 m/s², běh z klidu za 0,11 s, sprint za 0,21 s),
    - zpomalení ve směru pohybu i po puštění kláves `tune_decel` (45 m/s², sprint → stání 0,14 s, dráha 0,47 m),
    - složka rychlosti kolmá na nový směr nebo proti němu (zatáčka, obrat) `tune_reverse_accel` (70 m/s²,
      obrat ze sprintu za 0,19 s).

    První viditelná změna pohybu po stisku nastane do 1 snímku. „Odezva 0.1 s“ v kap. 8 (Neškrtá se) se teď
    měří jako čas z klidu do rychlosti chůze.
71. Přeskok ani rameno nikdy nedají rychlost nad cílovou rychlost režimu, který hráč drží po akci: výstupní
    rychlost se ořízne na cíl. **Upřesňuje pravidlo 48:** rameno bez cíle je gesto vpřed (náklon a posun
    v rámci cílové rychlosti), rychlost nepřidá.
72. **Kroky podle skutečné rychlosti:** krok (hluk pro zombie i zvuk z pravidla 77) nastane jen při skutečné
    rychlosti aspoň `tune_step_min_speed` (0,5 m/s). Proti zdi se tedy „neběží na místě“ a zombie neslyší
    kroky, které hráč nedělá. Interval a poloměr podle režimu beze změny.
73. **Animace bez klouzání:** pod skutečnou rychlostí `tune_run_clip_min` (3,0 m/s) hraje klip chůze i v režimu
    běhu, sprintu a unaveného běhu (rozjezd a dojezd nebudou „běh na místě“). Tempo podle rychlosti beze změny.

**C. Prostor, ve kterém jde rychlost vidět**

74. **Vzor na zemi:** hřiště a testovací ulice (až vznikne) mají dlaždice 1 × 1 m ve dvou blízkých šedých
    z palety a podél okrajů sloupky (kvádr 0,15 × 1 × 0,15 m) po 6 m. Greybox, žádná nová grafika.
75. **Kamera:** vzdálenost je `tune_camera_distance`, výchozí 14 m (dosud `distance` 18), rozsah 10–22.
    Zoom kolečkem zůstává v mezích `min_distance` a `max_distance`.
76. **Scénář F6 „hřiště pohybu“** (`movement_playground`): žádné zombie. Sloup 1 × 1 m, sloup 2 × 2 m, řada
    3 aut s mezerami, nízký přelezitelný plot, slalom 5 sloupků po 3 m, rovinka 30 m s čarou po metru,
    dveře, až existují (32–40). Slouží k testu „prázdné hřiště 30 s“ a k botovi P1 (kap. 7).

**D. Zvuk těla (jen pro hráče)**

77. **Kroky:** zástupný syntetický „ťap“ ze `synth.gd` zazní přesně při události kroku `Footsteps`, tedy ve
    stejnou chvíli jako hluk pro zombie (hráč slyší, co slyší zombie). Základní hlasitost `tune_step_volume_db`
    platí pro běh a unavený běh, plížení −18 dB, chůze −6 dB, sprint +3 dB proti ní.
78. **Dopad po přeskoku:** tupý „dup“ při dopadu s hlasitostí `tune_land_volume_db`, unavený přeskok o 4 dB
    hlasitější. Hluk přeskoku (30) beze změny. Zvuky 65, 77 a 78 slyší jen hráč, zombie nic navíc.
    **Výjimka z K7** s precedentem pravidla 60 (malý kousek 0.0.4a vytažený dopředu). Škrtají se hned po dechu.

**E. Zombie zblízka: tělo, ne orbita**

79. **Dotek:** do `tune_touch_range` (1,0 m) zombie hráče cítí bez paprsku, přes sloup i roh. Plížícího jen do
    menší z hodnot `tune_touch_range` a `tune_close_sense_sneak`. Mezi `tune_touch_range` a `tune_sense_radius`
    platí blízký smysl s paprskem jako dosud.
80. **Ostré otáčení zblízka:** zombie v CHASE, která hráče právě nevidí (zná ho z hluku nebo doteku) a je od něj
    do `tune_close_range` (2,5 m), mění rychlost až o `tune_close_accel` (30 m/s²) místo `tune_chase_accel`.
    Kolem sloupu tedy neobíhá v kruhu. Když hráče vidí, platí `tune_chase_accel`, takže přestřelení podle
    pravidel 17 a 18 zůstává beze změny i zblízka.
    *Upřesnění 2026-12-17:* ostré otáčení platí i když zombie hráče vidí, pokud mezi nimi stojí překážka:
    cesta navmeshe k cíli má roh (bod cesty dál než 0,05 m od přímky zombie → cíl). Na volném prostranství
    (přímá cesta) platí `tune_chase_accel` a přestřelení. Důvod: H1 0/5, zombie po zahlédnutí za rohem vyletěla ven.
81. **Nadbíhání se vypne**, když paprsek k předpovězenému bodu (pravidlo 14) narazí do překážky, nebo když je
    hráč do `tune_close_range`. Zombie pak míří přímo na hráče nebo na jeho poslední známé místo.
82. Kroky hráče slyšené do `tune_step_chase_range` (2,5 m) spustí CHASE, ne INVESTIGATE. Neplatí pro kroky
    plížení a pro hluk, jehož zdrojem není hráč.
83. **Kroužení:** zombie v CHASE nebo SEARCH, která se za posledních `tune_loop_detect_time` (4 s) otočila
    o víc než 360° a celou dobu zůstala v kruhu o poloměru `tune_loop_radius` (3 m), obrátí směr obcházení
    na `tune_loop_reverse_time` (1,5 s). Není to klička (pravidlo 15): spouští ji vlastní kroužení, ne hráč.
    Vrací funkci odstraněného `tune_circle_time` (K4), ale detekcí místo časovače.
    *Upřesnění 2026-12-17:* v CHASE s posledním známým místem hráče do `tune_close_range` se neobrací (kolem
    sloupu obrácení jen zahodí náskok a hráč ho zrcadlí). Obrací v SEARCH a v CHASE s cílem dál. Boti H1
    po 20: bez výjimky 0/5, s výjimkou 18/20; výjimka „jen když vidí“ dala také 18/20, zvolena jednodušší.
84. **Dojití (arrive):** ve WANDER, INVESTIGATE a SEARCH zombie od `tune_arrive_slow_radius` (2 m) před cílem
    zpomaluje úměrně vzdálenosti, nejvýš na `tune_arrive_min_factor` (0,3) své rychlosti. CHASE nezpomaluje nikdy.
85. **Stabilní náhoda:** pád po přelezení (24) se losuje přesně jednou na přelezení, na jeho začátku, z generátoru
    zombie (`_rng`). F3 ukáže výsledek dopředu a boti se stejným seedem dají stejný výsledek.

**F. Stavba zombie (beze změny chování)**

86. Tělo zombie je souběžný automat `Body {FREE, STAGGERED, DOWN, RISING, CLIMBING}` vedle mozku (`Brain.State`).
    Mozek si drží svůj stav i během těla mimo FREE. Refaktor nemění chování: boti H1, S8, S9, O1, O1z a V1z
    před pravidly 79–85 dají stejné výsledky jako `docs/playtests/runs/bots/2026-12-17_0.0.3e-cast1/` (± 2/20).
87. **Hluk se zdrojem:** událost hluku nese `source` (hráč, zombie, dveře, nebo nic = svět). Zombie ignoruje
    vlastní hluk. Obsluha hluku nikdy sama hluk nevysílá. Dosah se zkontroluje dřív než paprsek zdi.
    Hluk se zdrojem zombie slyší ostatní zombie s poloměrem × `tune_zombie_noise_factor` (1,0, takže bouchání
    z pravidla 37 beze změny) a nikdy z něj nevznikne CHASE, jen INVESTIGATE (žádné řetězení hordy).
88. **Důvod přechodu:** každý přechod stavu zombie nese důvod (viděla, slyšela krok, slyšela hluk, dotek,
    ztratila zrak, došla, hledání vypršelo, zásah, chycení ap.). F3 ho ukáže u zombie, `RunRecorder` ho zapíše
    a `export_runs` / `analyze_runs` z něj hlásí nález „kmitání“ (víc než 2 přechody CHASE ↔ SEARCH za 1 s).

**G. Měření a playtest**

89. F2 `[auto]` a záznam pokusu zapisují: čas z klidu na 90 % rychlosti běhu a sprintu, brzdnou dráhu ze sprintu,
    čas obratu o 180° (od změny vstupu do 90 % rychlosti v novém směru) a počet odložených, z bufferu
    provedených a zahozených stisků podle akce.
90. V `game/presets/` jsou dva presety pro A/B: **pevný** (všechna čtyři zrychlení 65, `tune_input_buffer` 0,
    `tune_vault_buffer` 0, `tune_lean_max` 0) a **živý** (výchozí hodnoty této sekce). Podle pravidla 97 se
    jmenují neutrálně `feel_p1.json` a `feel_p2.json`, co je co, je v `docs/playtests/ab_klic.md`.
91. `docs/playtests/co_zkusit.md` (panel F8) je přepsaný na otázky s předem zapsaným očekáváním („Čekám, že…“)
    a má vždy dvě pevné otázky: „Co tě překvapilo?“ a „Tři nejhorší chvíle“. Pocit se zapisuje zvlášť
    po první minutě a po 10 minutách.

**H. Podle kapitol B (Swink 2, 10, 11; Millington 2, 4, 6, 12), schváleno režisérem 2026-12-17**

92. **Kop z nápřahu:** RMB během drženého nápřahu nápřah zruší a hned kopne (tabulka 67). Nápřah nesmí být past,
    když zombie vleze pod ruku. Bot O1z znovu po 20 (cíl 40–60 % K).
93. **Minutý roh cesty je splněný.** Bod cesty se odškrtne, když je zombie blíž než `tune_waypoint_reach`
    (0,6 m, dnes pevně 0,35), **nebo** když překročila přímku vedenou rohem kolmo na další úsek (roh je „za ní“).
    Přeběhnutí v zatáčce (17, 80) zůstává, zmizí jen návrat k minutému rohu. Když je zombie od úseku cesty dál
    než `tune_path_max_distance` (1,0 m), cesta se přepočítá z místa, kde je. F3 ukáže cestu a aktuální bod.
    Bot H1 měří „návrat k odškrtnutému bodu“ (cíl 0) a přidá se scénář „roh domu“ (obrat 90°).
94. **Přeskok odpouští doběh:** stisk přeskoku se drží `tune_vault_buffer` (0,3 s), ať hráč, kterému hrana
    blikla, k ní stihne doběhnout (1 m = 0,22–0,29 s). Ostatní akce dál `tune_input_buffer`.
95. **Ohlášení výpadu je aspoň jeden korekční cyklus:** dolní mez `tune_burst_telegraph` je 0,3 s (princip 24).
96. **Každý přechod stavu zombie má jeden tělesný projev** (zarazí se, otočí hlavu, přikrčí se, zakolísá),
    v greyboxu pohybem těla, ne textem. Patří sem i zakolísání po přestřeleném výpadu. Dělá se s krokem 3 (86).
97. **A/B naslepo:** presety pro porovnání mají neutrální jména (`P1`, `P2`), co je co, zapisuje producent
    do `docs/playtests/` a prozradí až po verdiktu. Stejně se porovnávají nové složitosti AI a boje
    proti jednodušší verzi (princip 25).
98. **Přepočet cesty šetrně:** cesta se nepočítá každý snímek, ale po `tune_repath_interval` (0,2 s, každá
    zombie s náhodnou fází) nebo když se cíl posune o víc než `tune_repath_move` (0,5 m). Při výpadu,
    přelézání a pádu se nepřepočítává. Před `map_get_path` levné odmítnutí podle vzdušné vzdálenosti.
    Zátěžový bot s 30 a 100 zombiemi v CHASE měří dotazy za sekundu a ms snímku (cíl 60 FPS). Patří k A1.
99. `co_zkusit.md` má navíc dvě otázky: „Chápal jsi, co zombie ví?“ a „Chovalo se něco jinak, než bys čekal?“.

#### I. Po hraní 2026-12-17 („boj je stále takový těžkopádný“, schváleno režisérem)

Data: `docs/playtests/2026-12-17-v0.0.2.md` (při nápřahu 1,84 m/s proti 3,49 m/s v pohybu, lehký zásah
zakolísání 0,09 s a odhoz 0,31 m, 22 zásahů a 1 zabití).

100. **Úder hráče nezasekne:** výchozí `Melee.tune_swing_move_slow` 0,7 → 0,85 a `tune_aim_move_slow` 0,85 → 0,95.
     Bot V1z („úder a útěk“) se nezhorší, O1 / O1z neposílí obranu nad cíle obrany (pilíř 2).
101. **Lehký zásah je čitelný:** každý zásah, který zombii nesrazí, ji rozhodí (`Body.STAGGERED`) aspoň na
     `tune_stagger_floor` (0,25 s, rozsah 0,15–0,4) s tělesným projevem podle 96 (zakolísá, hlava a trup
     ucuknou od rány). Imunita `tune_stagger_immunity` platí dál, takže rychlé rány zombii nezamknou.
     Dělá se v kroku 3 (86) spolu s 96, krok 3 jde před A1–A5.
102. **Dokročení a kratší souboj** (doplněno po upřesnění režiséra „když jsem zasáhl zombie a pak mezera
     pro další zásah“). Data z pokusu 3 (nůž): 8 zásahů za 11 s, mezi zásahy 1,3–1,8 s, přitom cyklus nože
     je 0,38 s. Mezeru nedělá zbraň, ale vzdálenost: po zásahu zombie odletí a stojí, hráč se vzdaluje
     (2,6 m/s), odstup naroste z 0,9 na 2,5 m a zombie se vrací ~1,3 s. Nůž potřeboval 9 ran.
     - **Dokročení:** úder (klik) spuštěný do `tune_followup_window` (0,5 s, rozsah 0–0,8, 0 = vypnuto)
       po zásahu, který zombii nesrazil ani nezabil, posune hráče během nápřahu k zasažené zombii nejvýš
       o `tune_followup_step` (0,45 m, rozsah 0,2–0,7), ale jen do vzdálenosti dosahu zbraně (nenaráží do ní)
       a jen když je zombie v úhlu `tune_hit_arc` před hráčem. Pohyb kláves hráče se sčítá, směr pryč od
       zombie dokročení zruší (hráč, který couvá, nedokračuje). Neplatí pro nápřah do hlavy, kop a odstrčení.
     - **Kratší souboj:** lehké zbraně (nůž, lať, láhev) zabijí vědomou zombii ranami do trupu za 3–5 ran
       (dnes nůž 9). Meze pilíře 2 platí dál: aspoň 3 rány a testy obrany (zabití ne pod hranicí v testech);
       když 3–5 ran s nimi nejde u rychlé zbraně dohromady, rychlá zbraň dostane víc ran (5), pomalá méně (3).
       *Stav po implementaci (log 2026-12-17 [programátor]):* nůž a láhev 6 ran (s 5 by nůž zabil za 1,80 s,
       pod mezí 2 s), lať 3, páčidlo beze změny 4. Pod 6 ran u nože jen rozhodnutím režiséra o mezi pilíře 2.
     - **Ověření naslepo:** P1 = stav po 101, P2 = P1 + 102 (presety `feel_p1/p2.json`, klíč v `ab_klic.md`).
       Cíle: mezi zásahy na stejnou zombii medián ≤ 0,8 s, souboj nožem do zabití ≤ 6 s, V1z (úder a útěk)
       se nezhorší, O1 / O1z neposílí obranu nad cíle (pilíř 2), O2 / O2e nůž bez chycení pod 18/20 C.

### Ladění a měření

55. Všechny nové hodnoty jsou `@export var tune_*` na uzlech ve skupině `tunable` a dají se ladit v F1.
56. F2 `[auto]` zapisuje: délku honičky, počet výpadů a výpadů minutých (přestřelení), přeskoků, přelezení a pádů,
    zabouchnutí (úspěšných i neúspěšných), bouchání a zásahů ramenem.
57. F3 ukazuje vektor rychlosti zombie, ohlášení výpadu a přelezitelné hrany.

## 4. Laditelná čísla

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_run_speed` (Player) | 4.5 | m/s | 4.0–5.0 | Hráč na rovině déle drží odstup a honička se prodlouží. |
| ~~`tune_acceleration` (Player, z 18)~~ | ~~65~~ | m/s² | – | Nahrazeno čtyřmi zrychleními podle pravidla 70. |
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
| `tune_burst_telegraph` | 0.4 | s | 0.3–0.6 (pravidlo 95) | Víc času na reakci, výpad je snazší přečíst. |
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
| `tune_shoulder_min_speed` | 3.6 | m/s | 3.0–3.9 | Rameno nepůjde hned po rozjezdu z klidu; o ramenu jinak rozhoduje režim (pravidlo 41). |
| `tune_shoulder_reach` | 1.3 | m | 1–1.6 | Snazší trefa. |
| `tune_shoulder_time` | 0.25 | s | 0.15–0.4 | Delší akce, delší zranitelnost. |
| `tune_shoulder_stamina` | 15 | výdrž | 8–25 | Méně ramen za honičku. |
| `tune_shoulder_knockback` | 1.5 | m | 0.8–2.5 | Větší odhoz, víc času na útěk. |
| `tune_shoulder_stagger` | 1.0 | s | 0.5–1.5 | Delší okno na útěk. |
| `tune_shoulder_front_factor` | 0.5 | 0–1 | 0.2–1 | Čelní rameno je účinnější (riziko pro pilíř 2). |
| `tune_shoulder_self_stagger` | 0.3 | s | 0–0.8 | Čelní střet víc trestá hráče. |
| `tune_shoulder_noise` | 8 | m | 4–12 | Náraz přiláká víc zombie. |
| `tune_deny_shake` (Player, pravidlo 65) | 0.06 | m | 0–0.15 | Gesto „nejde“ je výraznější, ale víc ruší. |
| `tune_deny_time` | 0.12 | s | 0.05–0.25 | Gesto je čitelnější, ale táhne se. |
| `tune_input_buffer` (66) | 0.15 | s | 0–0.3 | Odpustí dřívější stisk; moc velký spustí akci, kterou hráč už nechce (0 = vypnuto). |
| `tune_accel_initial` (70) | 60 | m/s² | 30–120 | Rozjezd do chůze je ostřejší. |
| `tune_accel` (70) | 20 | m/s² | 10–40 | Běh a sprint naskočí dřív, postava ztrácí váhu. |
| `tune_decel` (70) | 45 | m/s² | 25–80 | Kratší brzdná dráha, méně klouže, méně živé. |
| `tune_reverse_accel` (70) | 70 | m/s² | 40–120 | Ostřejší zatáčky a obraty. |
| `tune_tired_hunch` (69) | 10 | ° | 0–20 | Unavený běh je na postavě výraznější. |
| `tune_step_min_speed` (72) | 0.5 | m/s | 0.2–1.5 | Pomalý pohyb přestane vydávat kroky (zvuk i hluk). |
| `tune_run_clip_min` (CharacterVisual, 73) | 3.0 | m/s | 2.0–3.5 | Klip běhu naskočí při rozjezdu později. |
| `tune_camera_distance` (CameraRig, dosud `distance`, 75) | 14 | m | 10–22 | Hráč vidí víc okolí, rychlost a tělo působí menší a pomalejší. |
| `tune_step_volume_db` (77) | −12 | dB | −30–0 | Kroky jsou hlasitější. |
| `tune_land_volume_db` (78) | −8 | dB | −30–0 | Dopad po přeskoku je hlasitější. |
| `tune_touch_range` (Zombie, 79) | 1.0 | m | 0–1.5 | Zombie cítí hráče za sloupem z větší dálky. |
| `tune_close_range` (80, 81) | 2.5 | m | 0–4 | Ostré otáčení a vypnutí nadbíhání platí dál od hráče. |
| `tune_close_accel` (80) | 30 | m/s² | 8–40 | Zombie zblízka za překážkou zatáčí ostřeji (hodnota = `tune_chase_accel` pravidlo vypíná). |
| `tune_step_chase_range` (82) | 2.5 | m | 0–4 | Blízké kroky spustí honičku z větší dálky. |
| `tune_loop_detect_time` (83) | 4 | s | 2–8 | Kroužení se pozná později. |
| `tune_loop_radius` (83) | 3 | m | 2–5 | Za kroužení se bere i obcházení větší překážky. |
| `tune_loop_reverse_time` (83) | 1.5 | s | 0.5–3 | Obrácený směr drží déle. |
| `tune_arrive_slow_radius` (84) | 2.0 | m | 0–4 | Zombie začne před cílem brzdit dřív (0 = vypnuto). |
| `tune_arrive_min_factor` (84) | 0.3 | 0–1 | 0.1–1 | Zombie dojde k cíli rychleji. |
| `tune_zombie_noise_factor` (87) | 1.0 | 0–1 | 0–1 | Hluk zombií slyší ostatní zombie z větší dálky. |
| `tune_stagger_floor` (Zombie, 101) | 0.25 | s | 0.15–0.4 | Lehký zásah zombii zastaví na déle, nůž a lehké věci zdrží víc. |
| `tune_followup_window` (Melee, 102) | 0.5 | s | 0–0.8 | Delší okno: dokročí i pomalejší druhá rána; 0 = bez dokročení. |
| `tune_followup_step` (Melee, 102) | 0.45 | m | 0.2–0.7 | Delší krok: hráč dojde k odhozené zombii i z větší dálky, boj je víc „tlak dopředu“. |
| `tune_light_hits` (Melee, 102) | 3 | rány | 0–5 | Nejmenší počet ran lehké zbraně do trupu (rychlá zbraň dostane víc, aby zabití trvalo aspoň 2 s); 0 = fyzikální poškození. |

Odstraňují se: `tune_feint_chance`, `tune_circle_time`, `tune_chase_overrun`, `tune_side_commit`.
Sekce „Ovládání a vnímání podle knih“ navíc odstraňuje `tune_acceleration` (nahrazuje ho pravidlo 70).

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
- Ze sekce podle knih: křivka zájmu počítaná z dat, šíření nákazy po zónách, „čichová“ mapa hordy (0.0.9a),
  GOAP a behavior trees (automat stačí, pravidla 86–88), gamepad. Jiné nové zvuky než kroky, dopad
  a „nejde“ (pravidla 65, 77, 78) zůstávají v 0.0.4a.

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

**Ovládání podle knih (pravidla 65–91), otázka „je teď ovládání lehké, reálné a živé?“:**

5. **Prázdné hřiště 30 s:** na hřišti pohybu (76) Tomáš bez úkolu aspoň 30 s sám od sebe běhá, kličkuje
   a přeskakuje a nepoužije slovo „těžkopádné“ (čočka hračky: pohyb baví i bez zombie).
6. **A/B (90):** producent bez ohlášení přepne preset pevný a živý, Tomáš ve 2 ze 3 kol vybere živý.
7. Mezi „třemi nejhoršími chvílemi“ (91) není „mačkal jsem a nic se nestalo“.
8. Zombie zblízka Tomáš nepopíše jako „krouží kolem sloupu/auta“ ani „vidí přes zeď“.

| Měření (záznam, pravidlo 89, výchozí hodnoty) | Cíl |
|---|---|
| První viditelná změna po stisku (pohyb, gesto nebo akce) | ≤ 0,1 s u 100 % stisků |
| Z klidu na 90 % běhu / sprintu | ≤ 0,15 s / ≤ 0,25 s |
| Brzdná dráha ze sprintu | 0,3–0,7 m |
| Obrat o 180° ze sprintu | ≤ 0,25 s |
| Zahozené stisky bez gesta (mimo chycení) | 0 |
| Nález „kmitání“ (88) | 0 ve všech botech |

| Bot | Popis | Cíl |
|---|---|---|
| Refaktor (86) | H1, S8, S9, O1, O1z, V1z před pravidly 79–85 | Jako cast1 ± 2/20 |
| H1 | Stávající, chůze kolem sloupu 1 × 1 m | Chycen ≥ 18/20 (cast1: 0/20, opravují pravidla 79–83) |
| H1b | Nový: chůze kolem sloupu 2 × 2 m | Chycen ≥ 18/20, medián do 10 s |
| S8, S9 | Stávající | Útěk ≥ 15/20 (cast1: 15/20 a 20/20, nesmí klesnout) |
| O1, O1z, V1z | Stávající | Jako cast1 (buffer kopu nesmí pomoct proti dvěma zombie) |
| Přestřelení | 90° obrat ve volném prostoru, zombie hráče vidí | 1–1,5 m (17), výpad asi 2 m (18), jako před změnou |
| P1 | Nový, hřiště pohybu: sprint diagonálně podél řady aut | Ztráta rychlosti ≤ 10 % |
| U1 | Až bude ulice | Chycen ≥ 16/20 (beze změny cíle) |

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

**Kolo „ovládání podle knih“ (pravidla 65–91), odhad 4 dny.** Pořadí podle rizika: ovládání hráče první
(nejvíc mění pocit a nezávisí na zombie), refaktor zombie před změnami jejího chování (jinak nepoznáme,
co rozbilo boty).

| Den | Obsah |
|---|---|
| A | Hráč: zrychlení a ořez (70, 71), sprint bez čekání (68), buffer a tabulka (66, 67), gesto „nejde“ (65), metriky (89), presety (90). Hned krátký A/B playtest. |
| B | Vnímání: vzor (74), kamera (75), hřiště pohybu (76), kroky a klip (72, 73), režimy (69), zvuky (77, 78), `co_zkusit.md` (91). Playtest „prázdné hřiště“. |
| C | Stavba zombie beze změny chování: tělo (86), zdroj hluku (87), důvody (88). Boti proti cast1 musí sedět. |
| D | Zombie zblízka (79–85). Boti H1, H1b, S8, S9, O1, O1z, V1z, P1, přestřelení. |

**Pořadí škrtání v kole** (od prvního):
1. Dopad po přeskoku (78)
2. Zvuk kroků (77)
3. Dojití (84)
4. Viditelné režimy kromě unaveného běhu (69)
5. Hřiště pohybu jako samostatný scénář (76; stačí vzor na hřišti)
6. Tlumení hluku zombií a zákaz CHASE z něj (87; `source` a pořadí kontrol zůstávají)

**Neškrtá se v kole:** gesto, buffer, tabulka a sprint bez čekání (65–68), zrychlení a ořez (70, 71),
zombie zblízka kvůli H1 (79–82), metriky (89).

Kolo přidává asi 4 dny k části 2 (dveře, rameno, ulice). Podle pravidla „milník max 1 týden“ o zařazení
(samostatný týden před částí 2, nebo zúžení) rozhoduje producent s režisérem.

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

**Ovládání a vnímání podle knih (pravidla 65–91):**

- **Co už funguje a nestaví se znovu:** buffer LMB během švihu (`Logic.swing_step`), čekání LMB, RMB a E
  na konec hit-stopu (`melee.gd` vrací před `_clear_presses()`), tempo animace podle rychlosti v ustálených
  rychlostech (bez klouzání), obsluha hluku zombie nic nevysílá, odpojení `_on_noise` při `deactivate()`.
- **Buffer (66, 67):** čistá třída `InputBuffer` (`scripts/player/input_buffer.gd`):
  `static func decide(state: int, action: int, lock_left: float, buffer: float) -> int` (EXECUTE / DEFER / DROP)
  a `static func tick(slot: Dictionary, delta: float) -> Dictionary`. Tabulka 67 je konstanta, test
  `test_input_buffer.gd` projde všechny buňky. `InputBuffer` doplní jen chybějící buňky (přeskok, kop ve švihu,
  E v akci, vše na konci přeskoku, Q/R). Přeskok přestane číst `is_action_just_pressed` jen v dosahu hrany,
  čte slot bufferu, i během hit-stopu. Kamera drží frontu 1 otočky.
- **Gesto (65):** `Events.action_denied(kind: int)`; hráč cukne jen vizuálem (ne kolizí), oblouk výdrže
  pulzne, zvuk pustí přehrávač zvuků těla.
- **Sprint A (68):** `SprintInput.requested_mode` ve variantě A vrací SPRINT hned při `shift_down`; ťuk se
  vyhodnotí v `tick` na hraně puštění (`shift_held_time < tap_time` → přepnout). Nejdřív upravit
  `test_sprint_input.gd` (červený → zelený).
- **Zrychlení (70):** `static func accel_step(velocity: Vector3, desired: Vector3, walk_speed: float,
  p: Dictionary, delta: float) -> Vector3` rozloží rychlost na složku podél požadovaného směru (rozjezd,
  zrychlení, zpomalení) a kolmou nebo protisměrnou (`reverse_accel`); test na časy a dráhy z kap. 7.
  `BodyLean.target` bere jako referenci `tune_reverse_accel` (plný náklon = obrat). `tune_acceleration`
  zmizí i z presetu `default.json`.
- **Ořez (71):** výstupní rychlost přeskoku = min(rychlost před skokem, cíl režimu při dopadu), totéž v rameni.
- **Kroky a klip (72, 73, 77):** `Footsteps.step` dostane skutečnou vodorovnou rychlost; při kroku vyšle
  stávající hluk a `Events.player_stepped(mode: int)`. Dopad: `Events.player_landed(tired: bool)` na konci
  přeskoku (`player_vaulted` zůstává pro začátek). Volba klipu v `locomotion_anim.gd` podle skutečné rychlosti,
  `tune_run_clip_min` na `CharacterVisual`.
- **Zvuky (65, 77, 78):** `synth.gd` dostane `step_samples()`, `land_samples()` a `deny_samples()` (krátký
  filtrovaný šum s obálkou, statická cache jako u dechu). Přehrávač `player_body_sound.gd`
  (AudioStreamPlayer3D na hráči). Žádné zvukové soubory, žádný hluk navíc.
- **Vzor a kamera (74, 75):** dlaždice jako `StandardMaterial3D` s texturou 2 × 2 px vytvořenou v kódu (filtr
  nearest, `uv1_scale` podle rozměru plochy), barvy jménem z palety; sloupky jako kvádry `MeshInstance3D`
  v `playground.gd` (a v ulici). Nic v `game/assets/models/`. `camera_rig.gd`: `distance` → `@export var
  tune_camera_distance`, uzel do skupiny `tunable`, převést presety.
- **Hřiště pohybu (76):** položka v `scripts/debug/scenarios.gd` s nulou zombií, geometrie v kódu jako
  u ostatních scénářů. Bot P1 jako data v `bot_scenarios.json`.
- **Zombie zblízka (79–84):** blízký smysl volá `_wall_between` jen nad `tune_touch_range`. Výběr zrychlení
  `static func chase_accel_now(dist, sees, close_range, close_accel, chase_accel) -> float`. Nadbíhání:
  `_clip_aim` při zásahu překážky vrátí cíl bez předpovědi. Kroužení: `static func loop_step(acc: Dictionary,
  pos: Vector2, yaw: float, delta: float, p: Dictionary) -> Dictionary` (součet otočení, kotva kruhu,
  reset při opuštění kruhu). Dojití: `static func arrive_factor(dist, slow_r, stop_r, min_f) -> float`.
  Vše s testy v `test_zombie.gd` nebo `test_hunt.gd`.
- **Pád (85):** dnes se losuje na konci přelezení přes globální `randf()`. Nově los v začátku přelezení přes
  `_rng.randf()`, uložit do `_climb_will_fall`; `_tick_climb` jen čte. Boti nastaví seed `_rng`.
- **Tělo (86):** `scripts/zombie/zombie_body.gd` se `static func body_step(body: int, timers: Dictionary,
  inputs: Dictionary, delta: float) -> Dictionary`; přesunou se do něj `_freeze_left`, `_rise_left`,
  `_climbing` a ticky vrávorání a ležení. Postup: testy na stávající chování → přesun → boti proti cast1.
  Samostatný commit, ať jde vrátit.
- **Hluk (87):** `Events.noise_emitted(position, radius, source: Node)`, všechna volání doplní zdroj
  (`null` = svět). V `_on_noise` pořadí: `source == self` → konec, `Brain.can_hear` (dosah) → `_wall_between`.
  Test, že obsluha nic nevysílá.
- **Důvod (88):** `Brain.next_state` vrací navíc `reason: int` (enum `Brain.Reason`),
  `Events.zombie_state_changed` dostane 4. parametr `reason`, `RunRecorder` ho zapíše, `tools/analyze_runs.py`
  přidá nález „kmitání“.
- **Metriky (89):** čistá třída `MoveMetrics` (vzorky čas, rychlost, vstup → časy a dráhy) s testem,
  zapisuje `RunRecorder` a `[auto]` v F2.
- **Presety (90, 97):** `game/presets/feel_p1.json` a `feel_p2.json` ve formátu `default.json`, klíč v `docs/playtests/ab_klic.md`.
- **Log:** zapsat nahrazení pravidel 6 a 8 a části 30, upřesnění 48, výjimku z K7 (zvuky 65, 77, 78),
  přejmenování `distance`, obrácení kolem překážky (83) proti K4.
