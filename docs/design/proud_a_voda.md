# Šíření: proud a voda (milník 0.0.9b)

Stav: **schváleno režisérem 2026-12-18 v rozsahu minima P1** (otázky v kap. 8 podle doporučení). Greybox, zvuky `tmp_*`, žádná nová grafika ani modely.

Navazuje na:
- `sireni.md` (stavy zón, `p`, pád zóny, fronta, hluk hráče a bariér strhává frontu: pravidla 33–35);
- `loot.md` (`WaterSupply.is_on`, kohoutek, žízeň, předmět `kanystr` s tagem `fuel`, třída nesení `hands`);
- `interiery.md` (patra, `player_floor`, id budov a pater);
- `den_noc.md` (pravidla 15, 26–28: osvětlená oblast, `light_source`, `Events.light_emitted`, `lure_source`);
- `domov.md` z 0.0.7 (jen číst: barikády, zatlučená okna, bouchání přilákaných zombie);
- GDD „Proč jít ven“ (proud, voda, agregát), pilíře 1 a 3, „Žádné herní berličky“;
- log 2026-12-16: žízeň je navázaná na výpadek vody, hlad v pilotu není; `plan-vyvoje.md` osa: „10–12 min soumrak, v sousední zóně vypadne proud“.

## 1. Záměr

„Proud a voda jako příznaky zón (horní patra bez vody první), agregát vrátí proud za cenu hluku.“ (roadmapa 0.0.9b)

## 2. Cíl pro hráče

Hráč se vrací domů a **domov mu řekne, že svět padá**, bez jediného ukazatele. Žárovka zabliká, lednice ztichne, kohoutek zasyčí
a začne kapat. Do té chvíle byl domov bezpečný přístav. Teď je to místo, které se opotřebovává, a hráč se rozhoduje:

- Napít se a napustit, dokud voda teče, nebo jít nahoru a tím přijít o vodu?
- Sehnat kanystr (riskantní výprava s plnou rukou), nebo noc přečkat potmě?
- Zapnout agregát, vidět do tmy a být slyšet, nebo ho nechat vypnutý a doufat?

Emoce: tichý neklid z blížícího se konce (principy 2, 16), potom chytrá volba mezi viditelností a skrýší. Lidská hodnota: **bezpečí
proti viditelnosti** a zásoby (princip 1). Noc potmě bez agregátu je **hratelná** a má svou cenu i svou odměnu: dům bez světla
nesvítí a nelíká. Agregát je volba, ne povinnost.

## 3. Pravidla

### A. Stav sítě podle zón (zdroj pravdy)

1. `UtilityState` je čistá `static func` vrstva (`game/scripts/spread/utility_state.gd`), která ze stavu šíření vrací fázi proudu `ON`, `FLICKER`, `OFF`
   pro zónu budovy. Hráč ji nikdy nevidí jako číslo.
2. `grid_p(zóna)` = největší `p` ze zóny a jejích 4-sousedů (podle `sireni.md` kap. 10). Je monotónní, protože `p` nikdy neklesá.
3. Proud je `FLICKER`, jakmile `grid_p ≥ tune_power_flicker_p`, a `OFF`, když je `tune_power_off_delay_s` sekund nějaká zóna z okolí ve stavu `padlá`. Proud
   se sám **nikdy nevrátí** (stav `OFF` je konečný, stejně jako pád zóny).
4. Zóna, která sama padla, má proud `OFF` ihned bez zpoždění.
5. Voda budovy v patře `f` teče do `water_off_at(f) = max(power_off_at, power_off_at + tune_water_reserve_s − f × tune_water_floor_loss_s)`, kde
   `power_off_at` je čas, kdy proud zóny poprvé přešel do `OFF`. **Vyšší patro vyschne dřív**; patro, kde `f × loss ≥ reserve`, vyschne s proudem.
   Pád vlastní zóny vypne vodu ve všech patrech ihned.
6. `WaterSupply.is_on` dostane nový podpis `is_on(zone_id, floor, run_time)` a čte `UtilityState`. `tune_tap_off_time` z 0.0.6 se **odstraní** (jeho test se přepíše).
   Pro scény bez šíření (aréna) zůstane vynucené „teče vždy“ nebo „neteče“ přes jeden příznak.
7. Stejný seed a stejný čas dají stejný průběh proudu a vody (test determinismu přes `SpreadSim`).
8. Při výchozích hodnotách a `tune_spread_speed` 1,0 vypadne proud v zónách sousedících se zdrojem **v 10–12 minutě** (osa v `plan-vyvoje.md`) a
   `sim_spread.py` přidá do HTML řádek „proud OFF / voda OFF po patrech“. Ladí se v simulaci dřív, než se hraje (princip 20).

### B. Signály bez UI (pilíř „žádné berličky“)

9. **Proud, předzvěst:** ve fázi `FLICKER` zabliká každé světlo budovy (emisní kvádr stropního světla) na 0,3–1,2 s v nepravidelném
   intervalu `tune_flicker_interval_s` ± 40 % (seedovaně) a při každém bliknutí cvakne `tmp_` zvuk. Blikání je čitelné i **za denního světla**
   (emise kvádru, ne jen osvětlení).
10. **Proud, výpadek:** při přechodu do `OFF` světla budovy zhasnou, hučení lednice (`tmp_fridge_hum`) skončí, pouliční lampy v zóně zhasnou
    (kaluž světla z `den_noc.md` 29 zmizí) a rozsvícené okno přestane lákat. Ticho po hučení je signál, který hráč pozná i bez pohledu na světlo.
11. **Vypínač:** `E` na vypínači bez proudu dá gesto „nejde“ do 100 ms (princip 4) a popisek akce „bez proudu“. Nikdy tichá nečinnost.
12. **Voda, předzvěst:** posledních `tune_water_warn_s` sekund před výpadkem vody v patře hráče kohoutek zasyčí a vyprská (`tmp_pipe_sputter`).
    Syčení nezačne dřív, než proud začal blikat.
13. **Voda, výpadek:** kohoutek bez vody kape, tedy nepravidelná kapka vizuálem a zvukem (`tmp_drip`) každých `tune_drip_interval_s`. `E` na něm dá
    gesto „nejde“ a popisek „neteče“, nepije se. Voda, která ještě teče, se nezmění (plný proud, pití `tune_tap_drink_time`).
14. **Patro čte hráč tělem:** v jednom paneláku hráč v 4. patře slyší syčení dřív než v přízemí. Hra nic neukazuje, rozdíl je jen v tom, kde
    hráč stojí (test: stejný čas, jiné patro, jiný `water_off_at`).
15. Žádný nový ukazatel, číslo ani ikona. Jediný HUD stav těla zůstává ikona žízně z 0.0.6. Popisky akcí („bez proudu“, „neteče“) se řídí pravidlem 32 z `loot.md`.
16. F3 ukáže (jen ladění): `grid_p`, fázi proudu zóny, `power_off_at`, čas vyschnutí vody po patrech a stav agregátu.

### C. Dopad na hráče

17. **Voda → žízeň:** po výpadku vody se hráč nenapije z kohoutku v daném patře. Žízeň roste podle `loot.md` beze změny, nová čísla se nezavádějí.
    Voda z batohu (`voda`, `kompot`) zůstává funkční.
18. **Světlo → noc:** stropní světlo domova svítí jen když je zapnutý vypínač **a** je proud (síť, nebo běžící agregát). Místnost s rozsvíceným
    světlem a proudem je „osvětlená oblast“ podle `den_noc.md` 15: hráč v ní vidí postavy na plný denní dosah a zombie ho vidí také (`c = 0`).
19. **Světlo láká jen oknem:** rozsvícené okno láká podle `den_noc.md` 27 (`lure_source = LIGHT`) jen v noci, jen když je světlo zapnuté, okno není
    zakryté ani zatlučené (0.0.7) a je proud. Bez proudu dům nesvítí a nelíká. **Zatlučená okna proto nahrazují zhasnutí**, což je volba vedle vypínače.
20. Proud neovlivňuje dveře, zámky ani zombie přímo. Proud mění jen světlo, zvuk ticha a to, zda lze zapnout agregát s užitkem.

### D. Agregát

21. **Agregát je pevná věc ve světě, ne loot.** Každý domov má jeden `generator` (skupina `interactable` a `generator`, greybox kvádr) na místě
    `generator_spot` v přízemí domovské budovy, vybraném ze seedu z přízemních místností **bez hlavního vstupu**. Agregát se nenosí ani netlačí
    (těžší než `tune_push_only_mass`, v souladu s `loot.md` 2).
22. **Palivo je loot.** `kanystr` (tag `fuel`, `loot.md` 1) je už v tabulkách kontejnerů (`auto_kufr`, `garaz_police`, `kryt_co`). Agregát bez paliva
    nespustí, `E` dá gesto „nejde“ a popisek „bez paliva“.
23. `E` s kanystrem v ruce na agregátu ho natankuje (`tune_gen_refuel_time`, hluk `tune_refuel_noise`), kanystr se spotřebuje. Plná nádrž
    vydrží `tune_gen_fuel_s` sekund **běhu**, vypnutý agregát palivo neubírá.
24. `E` na natankovaném agregátu ho spustí za `tune_gen_start_s`, během toho škube (animace kvádru). Stisk se v rozběhu nezahazuje: druhé `E` ho vypne
    (princip 8). Vypnutí je vždy okamžité, hluk skončí do `tune_gen_stop_s`.
25. Běžící agregát napájí **budovu domova** (pravidlo 18). Voda se **nevrací** (čerpadla jsou mimo dům): voda se řeší nádobou a výpravou.
26. **Hluk je cena.** Při startu vyšle `tune_gen_start_noise` m, za běhu puls `tune_gen_noise` m každých `tune_gen_noise_interval_s`
    (`Events.noise_emitted` z pozice agregátu, ne hráče). Tlumení zdmi a stropy platí jako u každého hluku.
27. **Zdroj hluku se klasifikuje jako hluk hráče** (stejná třída jako bariérový hluk z 0.0.7), takže **strhává** zombie do INVESTIGATE, přidává členy do
    hordy podle `tune_front_pull_radius` a nastavuje `lure_source = NOISE`. Hluk agregátu **nikdy nespustí CHASE** (zombie musí hráče vidět).
28. Zombie přilákaná agregátem ničí barikády přes stávající `lure_source` (0.0.7 čte jen toto pole). Nové pole se nezavádí.
29. Agregát nevysílá hluk, dokud nejede (test: žádný puls ve stavu `OFF` a `EMPTY`).

### E. Plnění nádob (volitelné, řez 1)

30. `E` na tekoucím kohoutku s prázdnou `lahev` (nebo `kybl`) v ruce ji za `tune_fill_time` naplní na `voda` (stejná `hydration`). Hluk `tune_fill_noise`.
    Z kohoutku bez vody nejde (gesto „nejde“). Není to výroba: předmět jen změní stav, žádný recept.

## 4. Laditelná čísla

Všechna `@export var tune_*`, uzel `UtilityDirector` ve skupině `tunable` (panel F1, preset do `game/presets/`). Výchozí hodnoty platí pro plnou
osu a `tune_spread_speed` 1,0.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_power_flicker_p` | 0,75 | p | 0,5–0,9 | Blikání začne později a předzvěst je kratší. |
| `tune_power_off_delay_s` | 60 | s | 0–180 | Proud vydrží po pádu sousední zóny déle, předzvěst se natáhne. |
| `tune_flicker_interval_s` | 25 | s | 10–60 | Blikání je řidší a méně nápadné. |
| `tune_water_reserve_s` | 240 | s | 0–600 | Voda vydrží po proudu déle, přízemí je pohodlnější. |
| `tune_water_floor_loss_s` | 60 | s / patro | 0–150 | Horní patra vyschnou dřív, rozdíl pater je čitelnější. |
| `tune_water_warn_s` | 15 | s | 5–40 | Syčení je delší, hráč stihne víc napustit. |
| `tune_drip_interval_s` | 2,5 | s | 1–6 | Kapání je řidší a hůř slyšet. |
| `tune_gen_fuel_s` | 240 | s | 90–600 | Jedna nádrž vystačí na celou noc, výprava za palivem je levnější. |
| `tune_gen_refuel_time` | 3,0 | s | 1–6 | Tankování je zranitelnější. |
| `tune_refuel_noise` | 3 | m | 0–10 | Tankování láká z větší dálky. |
| `tune_gen_start_s` | 2,0 | s | 0,5–4 | Rozběh trvá déle, volba je pomalejší. |
| `tune_gen_stop_s` | 0,5 | s | 0–2 | Doznívá delší hluk po vypnutí. |
| `tune_gen_start_noise` | 28 | m | 12–40 | Start prozradí z větší dálky. |
| `tune_gen_noise` | 20 | m | 8–35 | Běžící agregát láká víc, volba zapnout je dražší. |
| `tune_gen_noise_interval_s` | 1,2 | s | 0,5–3 | Hluk je řidší a zombie méně dráždí. |
| `tune_fill_time` | 2,0 | s | 1–5 | Napouštění láhve stojí víc času. |
| `tune_fill_noise` | 2 | m | 0–6 | Napouštění je slyšet dál. |

Související existující hodnoty, které tento milník nemění: `tune_light_lure_radius_window` (10 m), `tune_thirst_full_time` (720 s),
`tune_tap_drink_time` (3 s), `tune_front_pull_radius`.

## 5. Mimo rozsah

- Kažení jídla a funkce lednice (po 0.1.0, `napady.md`; GDD „Co NEDĚLÁME“: žádný hlad a výroba v pilotu). Lednice jen ztichne.
- Výroba a recepty (GDD „Co NEDĚLÁME“): palivo se nevyrábí, nádoba se jen plní, agregát se neopravuje a nerozebírá.
- Čerpání paliva z aut a vozidla (GDD: žádná vozidla v pilotu). Palivo je jen `kanystr` z lootu.
- Přenášení a tlačení agregátu po městě, více agregátů, kabely, napojení dalších budov.
- Voda z jiných zdrojů (studna, hydrant, déšť), čištění vody, topení, plyn, kanalizace, internet.
- Reálná světla na lampách a oknech a bake světla (`den_noc.md` mimo rozsah). Světla jsou emisní kvádry, nejvýš jedno `OmniLight3D` bez stínů v místnosti hráče
  (výkon se hlídá v kroku 3).
- Rádio jako zdroj informací. Pouze zvuk, který ztichne (`tmp_radio_crackle`), a jen když zbude čas.
- Oprava sítě, hráč nemůže vrátit proud ani vodu v zóně (stejně jako `p` nikdy neklesá).
- Per-byt voda a vlastní patro pro každý byt: platí `floor` budovy domova a patra, kde stojí hráč.
- Nové modely a textury (pravidlo „nejdřív zábava“, ADR 0002). Zvuky jsou `tmp_*`.

## 6. Jak poznáme, že je to zábavné

Otázka z roadmapy a GDD: **sedět doma a čekat musí být špatné rozhodnutí; hráč pozná, že svět padá, a něco kvůli tomu udělá.** Každé kritérium se hodnotí
na čerstvých seedech, hraje režisér (princip 22: očekávání se zapíše předem). Pocit se hlásí hned po běhu.

1. **Hráč pozná výpadek sám.** Při návratu domů do 20 s zareaguje (zkusí vypínač nebo kohoutek, podívá se na lampu, poslouchá) dřív, než ho
   upozorní F3. Měření: záznam pokusu `power_noticed_s` (první `E` na vypínač, kohoutek nebo agregát po `FLICKER`) a poznámka F2. V ≥ 3 z 5 běhů.
2. **Hráč se rozhodne, ne jen přežije.** Aspoň dvakrát v pěti bězích padne jedno z rozhodnutí: napil se nebo napustil dřív, než voda vyschla;
   donesl `kanystr` a agregát zapnul; nezapnul ho a umí říct proč („tma je skrýš“, „nechtěl jsem hluk“). Oba způsoby (zapnout i nezapnout) musí přijít v ≥ 1 z 5.
3. **Agregát má cenu, ale ne smrt.** V ≥ 1 ze 3 spuštění agregátu přijde do INVESTIGATE zombie k domovu (`lure_source = NOISE`), a přitom hráč ho v ≥ 2 ze 3 dokáže
   ještě před frontou vypnout. Když agregát nepřiláká nikdy, nemá cenu. Když hráče zabije vždy, je to past, ne volba.
4. **Žádný mikromanagement.** Za celý běh nejvýš 6 interakcí s agregátem, vypínači a kohoutkem dohromady a nikdy doplňování paliva: jedna nádrž vystačí na noc.
   Když hráč kontroluje stav každou minutu, `tune_gen_fuel_s` je moc krátké.
5. **Signály se čtou.** Na otázku „co ti řeklo, že padá proud a voda?“ hráč zmíní blikání, ticho po lednici nebo kapání, ne „šlo to v F3“. Čitelné i ve dne.

## 7. Kompromisy a nejlevnější test

**Co to stojí.** Vývoj ~4 dny: `UtilityState` a simulace (1 d), signály světla a vody s `tmp_` zvuky (1 d), agregát (1,5 d), QA a boti (0,5 d). Váže se na šíření (`p`, pády),
interiéry (patra), loot (`WaterSupply`, `kanystr`), den/noc (`light_source`, `lure_source`) a domov (zatlučená okna, barikády). Hráč se učí jeden nový předmět
(agregát) a jeden nový stav světa (proud, voda). Žádný nový ovládací prvek kromě `E`.

**Emoce a hodnota.** Posouvá bezpečí (domov se opotřebovává, princip 1) a očekávání (princip 2: blikání před výpadkem). Rozhodnutí „agregát ano / ne“ staví
**viditelnost proti skrýši**, což je přesně napětí pilířů 2 a 3. Zatlučená okna nebo vypnutý vypínač mu dávají druhý ovladač, takže hráč netrefuje jedinou
správnou odpověď (svět jako sada nástrojů).

**Agregát: loot, nebo pevná věc? Doporučení: pevná věc doma, palivo je loot.**
- Přenášení 40 kg po městě by znamenalo 200 m tlačení rychlostí 0,3–1,6 m/s, tedy minuty bez smyslu a velká zranitelnost bez možnosti pustit (rozpor s `loot.md` 7).
- Pevné místo dává hluku **čitelný zdroj** (zombie jdou k agregátu, ne k hráči) a hráč se učí, že se hluk dá odložit od sebe.
- Rozhodnutí „vyrazit pro kanystr“ už existuje (`loot.md`, tag `fuel`, `kanystr` v rukou = žádná zbraň a pomalejší). Nic nového se nestaví.
- Varianta „agregát v garáži jako příležitost s časovým oknem“ (GDD „Proč jít ven“) se odloží po 0.1.0 jako obsah výpravy (nelze unést, musel by stát na místě a kabelem do domu).

**Je to pro 0.1.0 zbytné?** Pro otázku pilotu („je zábavné utíkat, schovávat se, vracet se s lootem?“) **částečně ano**: oblouk bez proudu a vody funguje a G6 kritéria 1–5
na tom nestojí. Přesto ztratíme pilíř „domov se opotřebovává“ (jedna ze tří věcí v GDD „Proč jít ven“) a přijdeme o jediné „světlo × hluk“ rozhodnutí doma. Proto **doporučení: minimum
P1 níže**, ne škrt celého milníku. Pro rozhodnutí G6 3 („dvě rizika“) dává agregát nejlepší cenu za práci. Voda sama je nejslabší díl: žízeň je pomalé pozadí
(`parched` až po ~9 min od posledního napití) a výpadek vody v pilotu žízeň sotva dožene. Hlavně je to **čitelný signál**, ne tlak.

**Priority (pořadí řezu, když se nestíhá, škrtá se odspodu):**

| Priorita | Co | Odhad |
|---|---|---|
| P1 | `UtilityState`, simulace, proud (blikání, výpadek, vypínač), voda s patry a signály, napojení `WaterSupply`, F3 | 2 d |
| P1 | Agregát (pevný, kanystr, hluk, světlo → osvětlená oblast, `lure_source`) | 1,5 d |
| P2 | Plnění nádob (pravidlo 30) | 0,5 d |
| P3 | Rádio (zvuk), pouliční lampy zhasínají | 0,5 d |
| škrt 1 | Rozdíl pater (vše vyschne naráz po `power_off_at`; zůstane jeden kohoutek) | −0,3 d |

**Nejlevnější greybox a test.**
1. **Den 1: HTML simulace.** `sim_spread.py` rozšířený o `power_off_at` a `water_off_at(f)` pro patra 0–4. Když proud nevychází do osy 10–12 min, nic se nestaví.
2. **Den 2: scénář F6 „proud padá za 60 s“.** Jedna místnost se žárovkou, kohoutkem a vypínačem, čas urychlený. Nic víc. Otázka: „Poznal jsi, že se něco děje, ještě než zhasla?“
3. **Den 3: agregát v jedné místnosti** s kanystrem na zemi a jednou zombií za dveřmi. Otázka: „Zapnul bys ho?“ Když je odpověď vždy ano nebo vždy ne, `tune_gen_noise` je špatně.

**Rizika.**
- Výpadek hráč nezažije, protože je venku. Pak se o něm dozví při návratu (signál zůstává). Měří `power_noticed_s`.
- Agregát bez následku (zombie nepřijdou) nebo past (zabije hned): kritérium 3, ladit `tune_gen_noise` a `tune_gen_noise_interval_s`.
- Světlo uvnitř v noci jako povinnost místo volby: kritérium 2 (zapnout i nezapnout). Pozor na `den_noc.md` 10: noc je šedomodrá, ne černá, takže tma není trest.
- Souběh s 0.0.7: dohoda je jen pole `lure_source`, skupina `light_source` a stav zatlučeného okna.
- Žízeň pilot nedohání (viz výše). Když režisér řekne, že voda „neláká“, ladí se `tune_thirst_full_time` v `loot.md`, ne tato specifikace.

**Technická rozhodnutí týmu (zapsat do `docs/decisions/log.md` při schválení).**
- `UtilityState` je `static func` nad slovníky stavů zón, `UtilityDirector` je tenký uzel, který tiká s `SpreadDirector` a vysílá signály `power_phase_changed(zone_id, phase)` a `water_changed(zone_id, floor, on)`.
- Agregát nese skupinu `generator`, hluk vysílá přes `Events.noise_emitted` a zdroj mapuje stejně jako bariérový hluk (programátor zvolí mechanismus, ne nový enum).
- `tune_tap_off_time` se maže, preset ze 0.0.6 se přepíše.

## 8. Otevřené otázky pro režiséra

Jen záměr a pocit. Technika je rozhodnutá výše.

1. **Agregát v noci doma: nechceš nikdy nutit?** Má být noc potmě bez agregátu plně hratelná (dům bez světla je skrýš), nebo má tma hráče tlačit k agregátu?
   **Doporučuji hratelnou potmě.** Jinak agregát přestane být volba a stane se povinností.
2. **Má agregát vracet i vodu?** Doporučuji **ne**, jen světlo (a ticho místo hučení). Voda se řeší výpravou a nádobou. Jinak by jeden kanystr vyřešil oba problémy.
3. **Má hluk agregátu strhávat frontu jako hluk hráče?** Doporučuji **ano**: zapnutý agregát při průchodu fronty je chyba, kterou hráč napraví tím, že ho včas vypne. To je jedna z chvil,
   které si bude hráč pamatovat.
4. **Má jít voda před výpadkem napustit do láhve?** Doporučuji **ano** (P2): z „kape kohoutek“ se stane rozhodnutí „napustit, dokud teče“. Hrozí jen malé zbytečné navýšení rozsahu
   (0,5 dne) a hranice s výrobou (není to výroba, jen změna stavu předmětu).
5. **Kolik varování před výpadkem?** Doporučuji **ohlášený, ne náhlý**: blikání ~2 minuty před zhasnutím a syčení trubek ~15 s před výpadkem vody. Když to zní příliš
   „vedeno za ruku“, zkrátí se tlačítkem `tune_power_flicker_p`, ale ne na nulu (princip 2: očekávání je polovina strachu).

**Rozhodnutí režiséra (2026-12-18): vše podle doporučení, staví se minimum P1** (`UtilityState`, proud a voda
se signály, pevný agregát s kanystrem; ~3,5 d). P2 (plnění nádob) jen když zbude čas, P3 (rádio, lampy) po 0.1.0,
rozdíl pater se škrtá první, když se nestíhá. (1) Noc potmě bez agregátu je plně hratelná. (2) Agregát vrací
jen světlo, ne vodu. (3) Hluk agregátu strhává frontu jako hluk hráče (nikdy CHASE). (4) Napuštění vody do
láhve ano, jako P2. (5) Výpadek je ohlášený: blikání ~2 min, syčení trubek ~15 s.
