# Animace postav: audit a P1 (pád, reakce na ránu, boj)

Stav: návrh ke schválení (2026-12-18). Rozsah: audit animací celé hry do 0.1.0 a plná pravidla pro P1.
P1 se týká hlavně zombie, ale patří sem i bojové akce hráče, proto se soubor jmenuje `animace.md`.

**Vztah k `obrana.md` (dodatek, platí jen s načteným modelem):** přepisuje pravidla 22 a 58 (pád a smrt
přes klip místo otočení `Visual`) a sekce 11.6 a 12.7 v bodě „bez nových klipů“. Ten bod platil
podle pravidla „nejdřív zábava“, které teď pro postavy a zombie ruší výjimka z 2026-12-18. Pravidla 61 a 74
se s modelem provádějí kostmi (viz C), pravidlo 77 se mění u ležící zombie (pravidlo 17). U kapsle
a při `tune_anim_clips` = 0 platí `obrana.md` beze změny. Bojová logika (časy pádu, ležení, vstávání,
zapotácení, výpadu, odolnosti, hit-stop, poškození) se **nemění**. Animace se jí přizpůsobí.

## 1. Záměr

„Jde udělat těch animací víc, aby to ve hře bylo ladnější? Musíme tam dát pád na zem po nárazu, z více
směrů, do toho reakce na ránu atd.“ Doplněno: „Podívej se, na co všechno by se v naší hře hodila
animace, a vytvoř ji.“

## 2. Cíl pro hráče

Hráč shora pozná **z těla postavy**, bez F3 a bez nápisů:
- **Odkud přišla rána a jak silná byla:** zombie se ohne od rány a silná rána ji zapotácí nebo
  povalí ve směru rány.
- **Že zombie leží a kdy vstane:** leží na zádech, nebo na břiše, a chvíli před vstáním se začne zvedat
  na zemi. Hráč má čas se rozhodnout, jestli dorazí, nebo uteče.
- **Že se chystá výpad:** zombie se přikrčí a zvedne ruce, teprve potom chňapne.
- **Co dělá jeho vlastní postava:** máchne předmětem, napřáhne se, kopne a po kopnutí se chvíli
  sbírá. Tím je vidět, co kopnutí stojí.

Pocit: rána má váhu (síla, uspokojení), ale ležící zombie je odpočet, ne vítězství (napětí). Ladnost tu
znamená plynulé přechody a tělo, které reaguje. Neznamená to krásu, která by zakryla čitelnost.

## 3. Audit: kde se animace hodí

Priority: **P1** = stavět teď, ve hře to už je a hráč to vidí v každém boji. **P2** = s milníkem, který
situaci přinese (nespecifikuje se do detailu, nesmí brzdit milník). **Později** = vertical slice a dál.
P1 má vnitřní pořadí P1a → P1b → P1c. Když se nestíhá, škrtá se odzadu.

| Situace | Dnes (procedurálně / nic) | Klip | Priorita | Proč |
|---|---|---|---|---|
| Zombie sražena ranou do hlavy / podražena / spadne z překážky | otočení `Visual` vždy dopředu | `fall_fwd`, `fall_back` + dotočení | **P1a** | Výslovný záměr. Směr pádu ukazuje směr rány a tělo jako deska působí lacině. |
| Zombie vstává | otočení zpět za 0,3 s | `getup_back`, `getup_belly` (příprava + zvednutí) | **P1a** | Hráč potřebuje vidět, kdy vstane (rozhodnutí dorazit, nebo utéct). |
| Smrt zombie | stejné otočení + šedá | znovu použité `fall_*` | **P1a** | Zdarma s pádem. Smrt se má lišit od sražení jen tím, že zombie nevstane a zešedne. |
| Zombie vstává po proměně souseda | otočení `Visual` | znovu použitý `getup_belly` | **P1a** | Zdarma. Proměna je jádro pilotu (0.0.3c). |
| Reakce na ránu (cuk) | náklon celého `Visual` dozadu | vrstva kostí (procedurální), libovolný směr | **P1a** | Výslovný záměr. Funguje přes chůzi a zombie se nezastaví. |
| Zapotácení | náklon `Visual` 0,35 rad | `stagger_back`, `stagger_fwd` | **P1a** | Silná rána má vypadat jinak než slabá. Nohy udělají krok místo klouzání po odhozu. |
| Výpad zombie | předklon + posun `Visual`, ruce nic | `lunge` | **P1b** | Ohlášení ztráty kontroly (princip 24). Ruce jsou nejčitelnější hrozba shora. |
| Zombie drží hráče | `idle` | `grab` (smyčka) | **P1b** | Konec pokusu má být jasný i bez nápisu. |
| Hráč je chycen | klip pohybu dobíhá | `grabbed` (smyčka) | **P1b** | Totéž z druhé strany. |
| Hráč máchne předmětem | otáčí se plovoucí uzel, ruce visí | `swing` (horní polovina těla) | **P1b** | Nejčastější akce hráče v boji. Model se jí dnes neúčastní. |
| Nápřah do hlavy | stejné jako máchnutí | `swing_charge` (póza) | **P1b** | Nabíjení má být vidět na těle, ne jen ve výseči. |
| Kopnutí | vystřelí kvádr „noha“ | `kick` (celé tělo, dlouhé sbírání) | **P1b** | Zotavení 1,0 s je cena kopnutí, hráč ji má vidět. |
| Odstrčení prázdnou rukou | posun kvádru „pěst“ | `shove` (horní polovina) | **P1b** | Levné, stejný vzor jako `swing`. |
| Pomalá chůze zombie (procházení 0,7–1,3 m/s) | `shamble` na 0,3× (zpomalený film) | `walk` | **P1b** | Nejčastěji viděný pohyb zombie. Tempo kroku má ukazovat klid proti honičce. |
| Sebrání předmětu | nic | `pickup` (předklon, 0,4 s) | **P1c** | Ve hře je, shora je předklon vidět. Malý přínos pro boj. |
| Přeskok hráče / přelezení zombie | oblouk ve stoje | `vault`, `climb` | **P1c** | Ve hře je, ale vzácně. Postava ve stoje letící obloukem vypadá jako chyba. |
| Otočení na místě | nohy kloužou | `turn` | Později | Shora skoro neviditelné. Jen když to Tomáš v playtestu uvidí. |
| Zombie se rozhlíží / reaguje na hluk (0.0.3b) | `head_turn_modifier` | nic nového | — | Už to řeší modifikátor hlavy. |
| Pohled za myší (0.0.4a) | natočení celé postavy | natočení trupu k myši (modifikátor) | P2 (0.0.4a) | Hlava a trup ukážou, kam postava kouká. Navazuje to na zorné pole. |
| Otevření / zavření / vypáčení dveří (0.0.5a) | nic | `door_open`, `pry` | P2 (0.0.5a) | Vypáčení dělá hluk a hráč má vidět, že je zaneprázdněný. |
| Prolézt rozbitým oknem (0.0.5b) | — | znovu použitý `vault` / `climb` | P2 (0.0.5b) | Navazuje na P1c. |
| Zranění hráče, kulhání, vytržení z chycení (0.0.6) | — | `walk_injured`, `break_free` | P2 (0.0.6) | Zranění je bez ukazatele zdraví, takže ho musí ukázat tělo. |
| Kousnutí a proměna hráče (0.0.6) | — | klipy proměny (viz soused) | P2 (0.0.6) | Konec běhu. Sdílí klipy se sousedem. |
| Nést velkou věc / tlačit těžkou / pít (0.0.6) | — | `carry`, `push`, `drink` | P2 (0.0.6) | Nesení zpomaluje a hráč má vidět proč. |
| Barikádování, odtlačení nábytku (0.0.7) | — | `barricade`, znovu použitý `push` | P2 (0.0.7) | Hráč má vidět, že je zaneprázdněný a hlučný. |
| Zombie bouchá do dveří a barikády, leze oknem (0.0.7) | — | `bash`, znovu použitý `climb` | P2 (0.0.7) | Hlavní obraz obrany domova. |
| Soused: šok, pád na záda, krmení, křeče, ztuhnutí (0.0.3c) | kapsle: náklony, třes, barvy | `bitten`, `convulse`, `stiffen` | P2 (první model NPC ve hře) | Soused je zatím kapsle. Klipy mají smysl až s modelem (babička / stavbař z Tripa). |
| Civilisté utíkají (0.0.10) | greybox kapsle | — | Později | Roadmapa: civilisté jsou greybox. |
| Horda (0.0.9a): úspora animací na dálku | — | LOD animací | Později | Výkon se řeší, až to změření ukáže. |

## 4. Pravidla (P1)

### A. Společné

1. Animace je jen obraz: nemění pozici, rychlost, stav mozku, časovače ani zásahy. Boti O1z, V1z, K1 a H1
   dávají se `tune_anim_clips` = 1 a = 0 při stejném seedu stejné výsledky.
2. Jednorázový klip se natáhne na čas z logiky (pád, vstávání, zapotácení, výpad, švih, kopnutí). Postavu
   nikdy nedrží déle než logika. Když fáze v logice skončí dřív, klip přejde do dalšího do `tune_oneshot_blend`.
3. Jednorázový klip začne ve stejném snímku jako událost v logice a přechod do něj trvá nejvýš
   `tune_oneshot_blend` (≤ 0,1 s, princip 4).
4. Hit-stop zastaví všechny klipy i vrstvu reakce a po něm pokračují tam, kde stály.
5. Bez modelu (kapsle) a při `tune_anim_clips` = 0 platí greybox podle `obrana.md` a `melee.gd` beze změny.
6. Přednost vrstev, od nejvyšší: smrt > pád / ležení / vstávání > chycení (`grab`, `grabbed`) > zapotácení >
   výpad > akce hráče > pohyb. Vrstva reakce (C) se přidává navrch všeho kromě smrti a vstávání.
7. Smyčky jsou jen `idle`, `walk`, `shamble`, `run`, `sneak`, `grab` a `grabbed`. Všechny ostatní klipy
   se přehrají jednou a zůstanou na posledním snímku, dokud je logika nevystřídá.
8. Volba klipu závisí jen na stavu, směru rány a časech z logiky (deterministická, připravená pro co-op).
9. Procedurální náklony z pohybu (`_lean`, náklon při zaražení, kymácení při kulhání, náklon před sprintem)
   zůstávají navrch pohybu, zapotácení a výpadu. Během pádu, ležení, vstávání a smrti je `Visual` v nule
   a polohu těla řídí klip.

### B. Pád, ležení, vstávání a smrt zombie

10. **Směr ležení L:**
    - sražení ranou do hlavy a smrt: směr rány (od útočníka k zombii)
    - podražení (nohy, kopnutí): směr pohybu zombie, když běží aspoň `tune_trip_momentum_speed`, jinak směr rány
    - pád z překážky: směr přelezení
11. Když L míří do zadní poloviny zombie, hraje `fall_back` (na záda). Jinak hraje `fall_fwd` (na břicho).
    Zbytek úhlu (nejvýš 90°) se během pádu dotočí natočením modelu. Test: v 8 směrech leží hlava
    na straně L s odchylkou do 25°.
12. Pád trvá `tune_fall_time`. Po něm klip dobíhá ještě `tune_fall_settle_time` (dopad, ruce a hlava
    dosednou). V logice zombie už leží.
13. Hrudník ležícího těla je nejvýš 0,4 m od logické pozice zombie (tam, kam míří zásahy na ležící).
14. Vstávání podle polohy: ze zad `getup_back`, z břicha `getup_belly`. Klip má dvě části:
    - **příprava na zemi** začne `tune_getup_warn_time` před koncem ležení (ruce pod tělo, koleno
      přitažené, hlava se zvedne, hlava zůstává pod 0,5 m)
    - **zvednutí** trvá přesně `tune_get_up_time`
15. Když se příprava a dobíhání pádu nevejdou do ležení (pád z překážky leží 1,0 s), příprava se zkrátí
    na ležení − dobíhání, nejméně na 0 s.
16. Na konci zvednutí je natočení modelu zpět v nule a zombie stojí čelem podle logiky (`facing_yaw`).
17. Zásah do padající, ležící nebo vstávající zombie pád ani vstávání nepřeruší. Ležící zombie dostane
    vrstvu reakce jen na hlavu a hrudník s poloviční amplitudou (škub při dorážení, mění pravidlo 77).
    Vstávající zombie reakci nedostane.
18. Smrt ve stoje: pád podle pravidel 10 a 11, potom dobíhání a poslední snímek zůstane. Zombie zešedne
    a příprava na vstávání nepřijde. Smrt vleže: zombie zůstane ležet a dostane jeden škub podle
    pravidla 17. Smrt při vstávání: hraje `fall_*` podle strany, na které ležela, z aktuální pózy.
19. Vstání po proměně (`activate` s `rise_time`): celý `getup_belly` (příprava + zvednutí) natažený
    na `tune_rise_time`.

### C. Reakce na ránu (vrstva kostí)

20. Každý zásah s reakcí `flinch` nebo `stagger` ohne kosti `spine`, `chest` a `head` od rány. Směr rány se
    počítá v souřadnicích zombie, takže funguje z libovolné strany. Amplituda a průběh jsou z pravidla 74
    (`tune_flinch_min`, `tune_flinch_max`, `tune_flinch_time`).
21. Zóna mění rozložení:
    - hlava: hlava × `tune_react_head_gain`, hrudník poloviční
    - trup: páteř a hrudník
    - nohy: trup se neohne, podlomí se koleno na straně zásahu (`thigh_*`, `shin_*`); s modelem to
      nahradí náklon `Visual` z pravidla 61
22. Celý `Visual` se nakloní jen o `tune_react_body_share` × amplituda, takže nohy zůstanou na zemi.
23. Vrstva jde přes pohyb a výpad: kvůli reakci se zombie nezastaví a nohy dál kráčí. Zastaví ji jen
    zapotácení podle logiky.

### D. Zapotácení zombie

24. Rána zepředu (útočník v přední polovině) spustí `stagger_back`, rána zezadu `stagger_fwd`. Boční náklon
    přidá vrstva reakce (C).
25. Tempo klipu = autorská délka / délka zapotácení, oříznuté na `tune_stagger_anim_max_speed`. Když
    zapotácení skončí dřív než klip, klip přejde do pohybu do `tune_oneshot_blend`.
26. Klip zapotácení dělá krok ve směru odhozu, takže chodidla při odhozu (0,3–0,8 m za 0,15 s) neopisují
    klouzavou dráhu delší než 0,15 m.
27. Nové zapotácení během zapotácení spustí klip znovu od začátku s přechodem. Zapotácení, které zruší
    výpad, přejde z pózy výpadu.

### E. Výpad a chycení

28. `lunge` se natáhne na `tune_grab_windup`. V prvních 60 % se zombie přikrčí a zvedne ruce dopředu,
    ve zbylých 40 % se natáhne. Posun `Visual` o `tune_grab_lunge_reach` zůstává, předklon `LUNGE_TILT`
    nahradí klip.
29. Zombie v `ATTACK`, která drží hráče, hraje `grab`: ruce sevřené před sebou, hlava vpřed. Hráč hraje
    `grabbed`: škube sebou a odvrací hlavu. Obě smyčky běží do resetu nebo do puštění.

### F. Chůze zombie

30. Pod `tune_zombie_walk_threshold` hraje `walk` (referenční rychlost 1,0 m/s), nad ním `shamble`.
    Při 0,7–1,3 m/s je tempo `walk` v rozmezí 0,6–1,4.

### G. Hráč

31. `swing` jde jen přes horní polovinu těla (páteř, ruce, hlava), takže nohy dál hrají pohyb. Má tři
    části, které se natáhnou na `tune_windup`, `hit_time` a `cycle` aktuálního profilu zbraně.
32. Předmět v ruce je s modelem připnutý na kost `hand_r`. Plovoucí uzel ruky z greyboxu se skryje.
    Zásahy dál počítá logika oblouku a výseč dosahu ji dál ukazuje.
33. Nápřah do hlavy přechází z konce nápřahu `swing` do pózy `swing_charge` (předmět nad hlavou) podle
    podílu nabití. Plně nabitý drží pózu a puštění spustí švihovou část `swing`.
34. `kick` je přes celé tělo: nápřah na `tune_kick_windup`, výkop a sbírání natažené na `tune_kick_recovery`
    (postava zavrávorá a vrací se do postoje).
35. `shove` jde přes horní polovinu a natáhne se na cyklus odstrčení.
36. Zrušená akce (chycení, E, G) přejde do pohybu do `tune_oneshot_blend`.

### H. P1c (jen když zbyde čas)

37. `pickup` se natáhne na `tune_pickup_time`. `vault` (hráč) se natáhne na délku přeskoku a `climb`
    (zombie) na `tune_climb_time`.

## 5. Laditelná čísla

Nová čísla jsou na `ZombieVisual` a `PlayerVisual` (skupina `tunable`). Bojová `tune_*` se nemění, klipy je jen čtou.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_anim_clips` | 1 | 0/1 | 0–1 | 1 = klipy, 0 = greybox i s modelem (porovnání naslepo). |
| `tune_oneshot_blend` | 0,06 | s | 0–0,1 | Přechody jsou měkčí, ale reakce se zpozdí. Nad 0,1 s působí líně. |
| `tune_fall_settle_time` | 0,3 | s | 0–0,6 | Dopad dobíhá déle, tělo působí těžší. |
| `tune_getup_warn_time` | 0,6 | s | 0,3–1,0 | Hráč dřív vidí, že zombie vstane, a má víc času utéct. Logika se nemění. |
| `tune_trip_momentum_speed` | 1,5 | m/s | 0,5–4,0 | Víc podražených zombií padá ve směru rány místo ve směru běhu. |
| `tune_react_body_share` | 0,3 | × | 0–1 | Náklání se víc celé tělo včetně nohou (deska), méně jen trup. |
| `tune_react_head_gain` | 1,5 | × | 1,0–2,5 | Rána do hlavy víc škubne hlavou a víc se odliší od rány do trupu. |
| `tune_stagger_anim_max_speed` | 2,0 | × | 1,0–3,0 | Krátké zapotácení přehraje celý krok rychleji místo useknutí. |
| `tune_zombie_walk_threshold` | 1,6 | m/s | 1,2–2,2 | Víc rychlostí hraje pomalou chůzi a méně couravý krok. |

## 6. Mimo rozsah

- Ragdoll, IK na nerovném terénu, root motion, mimika, krev a stopy na zemi.
- Samostatné klipy pro pády a zapotácení do boku (řeší je dotočení a vrstva reakce, viz kompromisy).
- Změna bojových čísel a časů. Ladění boje patří do `obrana.md` a botů.
- Nové modely a změna kostry. Jen klipy na existujících kostrách (zombie: 16 kostí, hráč).
- Všechno z řádků P2 a „Později“ v auditu. Specifikuje se s příslušným milníkem.
- Nic z „Co NEDĚLÁME“ v GDD se nedotýká. Generativní AI na klipy se nepoužije (ADR 0002), klipy jsou
  keyframy z generátoru.

## 7. Jak poznáme, že je to zábavné

Otázka pilotu: **zůstává útěk a úkryt hlavním nástrojem, když je boj čitelný?**

1. **Směr rány naslepo:** Tomáš uvidí 6 krátkých záznamů zásahu shora (různé strany, bez F3, bez zvuku)
   a u aspoň 5 řekne, odkud rána přišla.
2. **Rozhodnutí u ležící zombie:** v 5 pokusech aspoň jednou hráč během přípravy na vstávání odstoupí
   nebo uteče místo dorážení (záznam: událost `getup_warn` a pohyb pryč do 0,5 s). Nebo Tomáš sám řekne,
   že viděl, že zombie vstává.
3. **Porovnání naslepo (princip 25):** u `tune_anim_clips` 0 / 1 v náhodném pořadí Tomáš označí klipy
   jako „ladnější“ a výpad nebo kopnutí nebude podle něj hůř čitelné. Jinak se daná část vrátí ke greyboxu.
4. **Pilíř drží:** výsledky botů O1z, V1z, K1 a H1 jsou s klipy stejné (pravidlo 1). Z 5 pokusů hráč
   aspoň ve 2 uteče nebo se schová.

## 8. Kompromisy a nejlevnější test

**Emoce a hodnota:** pád ve směru rány dá hráči pocit síly (kompetence pod tlakem). Příprava na vstávání
vrací napětí: ležící zombie je odpočet, ne vítězství. Výpad a sbírání po kopnutí ukazují cenu riskantní
volby předem, a tak chrání pilíř 2 (boj je nouzový). Ladnost, která neslouží čitelnosti, je past
(Reflexive Beauty Trap, příručka 01). Proto P1 obsahuje jen to, co hráč v boji opravdu čte.

**Technické volby (rozhodl tým, po schválení zapsat do `docs/decisions/log.md`):**
- **Klipy + procedurální vrstva, ne ragdoll.** Klipy jdou natáhnout přesně na `tune_*` (ragdoll ne), tělo
  ležící zombie musí sedět na cíl zásahu (pravidlo 13) a volba je deterministická pro co-op. Tuhý skinning
  low-poly modelu by v ragdollu působil jako hadrový panák. Živost dodá vrstva kostí (princip 13).
- **Dva směry + dotočení místo čtyř.** Shora je čitelné, *kam* tělo padne (to dotočení zajistí), ne jakým
  pohybem padá do boku. Čtyři směry by stály 4 pády + 4 vstávání a hráč by je nerozeznal.
- **Reakce procedurálně kostmi** (`SkeletonModifier3D` jako `head_turn_modifier`, plán z obrana 11.10
  `react(zone, strength, side)`). Pokryje libovolný směr bez klipů a jde přes pohyb.
- **`AnimationTree` sestavený v kódu** (model se načítá za běhu): pohyb → filtr horní poloviny pro akce
  hráče → jednorázové klipy přes celé tělo → modifikátory kostí. `_make_clips_loop` dostane seznam smyček
  (pravidlo 7).
- **Čistá logika se testuje:** `ZombieAnimPick` (`static func`): volba strany pádu a dotočení (10–11),
  fáze ležení s přípravou a zkrácením (12, 14, 15), tempo zapotácení (25), přednost vrstev (6) a volba
  `walk` / `shamble` (30). Testy v `game/tests/test_zombie_anim.gd`. `check_characters.py` hlídá jména
  klipů a jejich nesmyčkovost.
- **Vazby:** vizuál poslouchá `Events.zombie_hit` a čte stav přes existující gettery (`down_phase`,
  `stagger_time_left`, `lunge_time_left`). Do bojového kódu přibude jen getter směru ležení. Klipy
  zombie jdou do společné funkce pro všechny modely zombie se stejnou kostrou (`zombie_zakladni`,
  `stavbar_zombie`) a klipy hráče do generátoru `postava_hrac`.

**Cena pro hráče:** žádné nové ovládání ani pravidla. Riziko: vstávání trvá v logice 0,3 s, takže samotné
zvednutí bude prudké. Proto je příprava na zemi (14) a otázka 1.

**Odhad (v kolech týmu):**

| Kolo | Kdo | Co |
|---|---|---|
| 1 | tech-artist | P1a klipy zombie (`fall_*`, `getup_*`, `stagger_*`), náhledy shora, `check_characters.py` |
| 2–3 | programátor | `AnimationTree`, jednorázové klipy s natažením, vrstva reakce, `ZombieAnimPick` + testy, fallback |
| 4 | tech-artist + programátor | P1b: `lunge`, `grab`, `grabbed`, `walk`, `swing`, `swing_charge`, `kick`, `shove` |
| 5 | qa-tester | botí regrese (pravidlo 1), záznamy pro kritéria 1 a 3 |

P1a: 3–4 kola, celé P1: 5–6 kol, P1c: +1 kolo.

**Koordinace s `exp/boj`:** bojová logika žije ve worktree `zdz-boj`. Klipy (kolo 1 a část 4) vznikají
hned a souběžně, protože na logice nezávisí. Napojení (kola 2–4) se staví na `exp/boj`, nebo po jeho
sloučení do `main`, nikdy proti starému kódu boje. Podle výjimky z 2026-12-18 to nesmí brzdit běžící
milník, takže producent pouští programátora do kol 2–4 jen v souběžném worktree.

**Nejlevnější test (před napojením, 1 kolo tech-artista):** vyrobit jen `fall_back` a `getup_back`
a vyrenderovat je z kamery hry (shora pod úhlem hry) jako GIF vedle dnešního greyboxu na review board.
Tomáš řekne, jestli je směr pádu čitelný a jestli 0,3 s zvednutí s přípravou nepůsobí jako vymrštění.
Teprve potom se staví zbytek P1a.

## 9. Otevřené otázky pro režiséra

1. **Rychlost vstávání:** po ladění boje vstává zombie za 0,3 s. To bude vypadat jako vymrštění.
   Chceš tenhle pocit (nebezpečná, nelidsky rychlá), nebo má být vstávání vidět déle? To by byla změna
   boje, ne animace. **Doporučuji** nechat 0,3 s a viditelnou přípravu na zemi 0,6 s (pravidlo 14).
2. **Ladně, nebo trhaně?** Mají se zombie hýbat plynule jako lidé, nebo záměrně lámaně a nepřirozeně?
   **Doporučuji** plynulé přechody (žádné skoky v pózách) a lámané pózy v klipech.
3. **Smrt proti sražení:** stačí, že mrtvá zešedne a nezačne se zvedat, nebo má padat jinak (ochable,
   bez dopadu)? **Doporučuji** zatím stejný pád a rozdíl přidat, až ho v playtestu spleteš.
4. **Pořadí P1b:** bojové akce hráče (máchnutí, kopnutí) před výpadem a chycením zombie, nebo naopak?
   **Doporučuji** nejdřív výpad a chycení, protože ukazují nebezpečí a to je pilíř 2.

## 10. Dodatek 2026-12-18: přirozený pohyb bez opakování (schváleno režisérem)

**Záměr režiséra:** pohyb zombie má působit profesionálně, i za cenu složitějšího řešení. Postávání,
šourání, chůze a běh nesmí být jeden krátký pohyb dokola a každý typ zombie se má hýbat po svém
(stavbař běží jinak než babička).

**Pravidla (číslování navazuje):**

38. **Povaha typu.** Každý typ zombie má v generátoru vlastní nastavení pohybu (`GaitSpec` a přepisy
    `idle`, `shamble`, `walk`, `run`): nahrbení, délka a šířka kroku, kulhání, asymetrie paží, tuhost.
    Kostra a jména klipů jsou společné, takže hra je čte stejně u všech typů.
39. **Dlouhý cyklus.** Klipy pohybu nejsou jeden krok, ale 4–6 kroků, z nichž každý se trochu liší
    (švih paže, táhnutí nohy, cuknutí hlavy, výška kroku). Variace je deterministická z jména klipu.
    Opakování: `idle` aspoň 6 s, `shamble` a `walk` aspoň 3 s, `run` aspoň 2 s. Smyčka je bez švu
    (poslední snímek = první).
40. **Varianty.** Každý pohybový klip má 2 varianty (`run`, `run_b` atd.). Zombie přepne variantu
    jen na konci cyklu, volba je deterministická z id zombie a počtu cyklů (co-op vidí totéž).
41. **Každá zombie jinak.** Fáze klipu na startu a tempo ±`tune_anim_tempo_jitter` se odvozují
    z id zombie. Dvě zombie vedle sebe nikdy nekráčí v kroku.
42. **Vrstva šumu.** Přes pohyb se skládá pomalé kymácení hlavy, hrudníku a páteře ze dvou frekvencí,
    které nejsou násobkem frekvence kroku, s fází z id zombie. Při chůzi a běhu je amplituda
    `tune_anim_sway`, ve stoje dvojnásobná (zombie „neumí stát rovně“). Skládá se stejně jako reakce
    na ránu (pravidla C), reakce má přednost.
43. **Tělo podle pohybu.** Náklony z pravidla 9 jdou s modelem do kostí: náklon do zatáčky podle úhlové
    rychlosti (`tune_lean_turn_gain`), předklon při zrychlení, zhoupnutí trupu při zastavení. Nohy
    zůstávají na zemi.
44. **Občasné události, jen vizuální.** Pohybující se zombie jednou za čas zakopne (krátké `stagger_fwd`
    jen horní polovinou), škubne hlavou nebo máchne rukou, průměrně `tune_anim_event_rate` za minutu.
    Rychlost, směr a logika zombie se nemění. Událost nikdy nenastane v honičce blíž než
    `tune_anim_event_min_dist` od cíle, při výpadu, chycení, zapotácení ani na zemi. Výběr je
    deterministický z id zombie a herního času.
45. **Výkon.** S 30 zombie v testu výkonu nesmí FPS klesnout o víc než 5 % proti dnešnímu stavu.
    Když klesne, vzdálené zombie (mimo obrazovku) přepočítávají vrstvu šumu a náklonů méně často.

**Laditelná čísla navíc:**

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_anim_tempo_jitter` | 0,1 | × | 0–0,25 | Zombie se víc liší tempem, při velké hodnotě kloužou nohy. |
| `tune_anim_sway` | 0,06 | rad | 0–0,15 | Víc se kymácejí, působí mrtvěji, nad 0,12 opile. |
| `tune_lean_turn_gain` | 0,12 | rad·s/rad | 0–0,3 | Víc se naklánějí do zatáček. |
| `tune_anim_event_rate` | 2 | /min | 0–6 | Častější zakopnutí a cuknutí, při velké hodnotě to začne rušit. |
| `tune_anim_event_min_dist` | 3,0 | m | 1–6 | Události se dějí jen dál od hráče, výpad zůstane čitelný. |

**Jak poznáme, že to funguje:**
5. **Žádné opakování:** ve 30 s záznamu pěti zombie (běh, šourání, postávání) Tomáš nenajde dvě,
   které se hýbou stejně, ani místo, kde se pohyb jedné viditelně opakuje.
6. **Typ podle pohybu:** podle záznamu siluety shora (bez barev) Tomáš pozná stavbaře od základní zombie.
7. Pravidlo 1 platí dál: boti dají s vrstvami stejné výsledky (vše je jen vizuální).

**Kdo co dělá:** pravidla 38–40 tech-artist v `zdz_rig` a generátorech (souběžně s klipy P1a),
41–45 programátor při napojení (kola 2–3), čistá logika (fáze a tempo z id, volba varianty, plán
událostí) v `ZombieAnimPick` s testy.

## 11. Dodatek 2026-12-18: navazování animací (schváleno režisérem)

**Záměr režiséra:** animace na sebe musí navazovat a nesmějí se sekat uprostřed. Režisér to
považuje za důležité.

**Hranice:** reakce v boji (pád, zapotácení, výpad, švih) dál začínají ve stejném snímku jako událost
(pravidlo 3). Na „hezčí okamžik“ se nečeká, protože by se rozbila čitelnost boje. Plynulost
v boji zajišťuje přechod z aktuální pózy, ne zdržení.

**Pravidla (číslování navazuje):**

46. **Žádný skok v póze.** Každý přechod, i přerušení vyšší prioritou (pravidlo 6), vychází z pózy,
    kterou je právě vidět, ne ze začátku nebo konce klipu. Postava nikdy neprobleskne výchozí pózou,
    T-pózou ani začátkem jiného klipu.
47. **Pohyb navazuje podle kroku.** Všechny pohybové klipy (`idle`, `walk`, `shamble`, `run`, `sneak`
    a jejich varianty) mají v generátoru označené dopady nohou: levá na zemi v 0 % kroku, pravá v 50 %.
    Přechod mezi nimi naváže ve stejné fázi kroku, takže noha nepřeskočí a nesklouzne. Přechod trvá
    `tune_loco_blend`.
48. **Bez useknutí uprostřed.** Jednorázový klip doběhne do konce, pokud ho nepřebije vyšší priorita
    (pravidlo 6) nebo konec fáze v logice (pravidlo 2). Přepnutí varianty (pravidlo 40) je jen na konci
    cyklu. Změna pohybového klipu podle rychlosti neskáče tam a zpět: má hysterezi
    `tune_loco_hysteresis` kolem prahů `tune_zombie_walk_threshold` a `tune_zombie_run_threshold`.
49. **Styčné pózy.** Klipy, které jdou po sobě, mají společnou pózu na švu:
    - konec pádu = póza ležení = začátek vstávání (podle polohy: záda nebo břicho)
    - konec vstávání = začátek `idle`
    - začátek a konec zapotácení a výpadu = póza pohybu v dopadu levé nohy, takže z nich pohyb
      naváže podle pravidla 47
    - smyčky: poslední snímek = první (pravidlo 39)

    `check_characters.py` hlídá, že se pózy na švu shodují v toleranci (rotace každé kosti).
50. **Plynulé tempo.** Rychlost přehrávání (natažení klipu na rychlost, tempo podle id z pravidla 41)
    se mění plynule za `tune_anim_speed_smooth`, ne skokem.
51. **Vrstvy doznívají.** Reakce na ránu, vrstva šumu, náklony a vizuální události se zapínají
    i vypínají plynule (doznění), nikdy neskočí do nuly. Když vyšší vrstva vrstvu šumu nebo náklonů
    potlačí (pád, vstávání), zeslabí ji za `tune_oneshot_blend`.

**Laditelná čísla navíc:**

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_loco_blend` | 0,25 | s | 0,1–0,5 | Přechody mezi chůzí a během jsou měkčí, ale změna tempa se projeví později. |
| `tune_loco_hysteresis` | 0,3 | m/s | 0–0,6 | Klip se méně přepíná tam a zpět, pomalejší reakce na změnu rychlosti. |
| `tune_anim_speed_smooth` | 0,3 | s | 0–0,6 | Tempo se mění měkčeji, při velké hodnotě nohy chvíli kloužou. |

**Jak poznáme, že to funguje:**
8. **Bez sekání:** ve zpomaleném záznamu (0,25×) boje s pěti zombie Tomáš nenajde místo, kde postava
   cukne do jiné pózy, noha přeskočí nebo se pohyb utne. Cuknutí, které je záměrné (reakce na ránu,
   lámané pózy), se nepočítá.
9. Automaticky: ve hře se měří největší změna rotace kosti mezi dvěma snímky mimo zásah. Hodnota
   nad `0,35 rad` (při 60 fps) se zapíše do záznamu jako „skok v póze“ s názvy klipů, mezi kterými
   vznikl.

**Kdo co dělá:** pravidla 47 (značky kroku) a 49 (styčné pózy a kontrola) tech-artist v `zdz_rig`;
46, 48, 50, 51 a měření z kritéria 9 programátor při napojení. Čistá logika (hystereze, výběr
místa navázání podle fáze kroku) jde do `ZombieAnimPick` s testy.

## 12. Dodatek 2026-12-18: úpravy podle knih o animaci (schváleno režisérem)

**Záměr režiséra:** co máme a co nesplňuje pravidla z knih o animaci, upravit podle nich. Zdroj:
`docs/knowledge/game-anim.md` (Cooper, *Game Anim*, kapitoly 4, 5, 9, 13) a principy 28–29.
Knihy radí, nerozhodují: pravidla níže jsou to, co z nich pro nás platí.

**Hranice:** nic z toho nemění logiku boje ani časy (`tune_*` v `obrana.md` zůstávají). Mění se jen
to, jak pohyb vypadá a jak na sebe klipy navazují.

**Pravidla (číslování navazuje, některá upravují předchozí):**

52. **Šev v průchozí póze (upravuje 49).** Zapotácení a výpad začínají i končí v průchozí póze nad
    levou nohou (levá stojí, pravá prochází pod tělem, 25 % kroku), ne v dopadu levé nohy. Pohybové
    klipy mají kromě dopadů (0 %, 50 %) označené i průchozí pózy (25 %, 75 %). V průchozí póze je
    nejméně vidět, že se přepnul klip. Ostatní švy z pravidla 49 (pád → ležení → vstávání → `idle`,
    smyčky) platí beze změny.
53. **Cyklus bez výrazných prvků (upravuje 39).** Rozdíly mezi kroky dlouhého cyklu jsou plynulé
    (švih paže, táhnutí nohy, výška kroku). Cuknutí hlavy a jiné ostré prvky z cyklu odcházejí do
    událostí (44) a vrstvy šumu (42). Ostrý prvek, který se vrací ve stejném místě cyklu, cyklus
    prozradí.
54. **Idle žije a navazuje (upravuje 44).** Události z pravidla 44 platí i pro stojící zombie
    (škubnutí hlavou, přešlápnutí, máchnutí rukou), se stejnými výjimkami. `idle` stojí
    v asymetrickém postoji (váha na jedné noze, chodidla zhruba na šířku ramen), ze kterého pohyb
    naváže ve fázi kroku s nejkratším přechodem. Fázi určí tech-artist měřením a zapíše ji do
    metadat klipu.
55. **Rána natočí trup (doplňuje 20–22).** Reakce na ránu kromě ohnutí od rány natočí páteř
    a hrudník kolem svislé osy od strany zásahu, podíl `tune_react_twist_share`. Shora je natočení
    vidět lépe než ohnutí.
56. **Dosednutí po částech (doplňuje 12 a 14).** Pád nedosedne naráz: nejdřív pánev, hrudník a hlava
    o 1–3 snímky později, ruce nakonec. Vstávání stejně: tělo dorazí do postoje `idle`, hlava a ruce
    ho dorovnají o 1–3 snímky později. Styčná póza z pravidla 49 platí pro poslední snímek.
57. **Místo přerušení u akcí hráče (doplňuje 36 a 48).** `swing`, `kick` a `shove` mají v klipu
    označený snímek, od kterého je přerušení čisté (po zásahu, v sbírání). Je to okamžik, kdy logika
    hráče uvolní. Když se hráč od té chvíle pohne, zbytek sbírání se nedohrává a pohyb naváže
    z aktuální pózy (46). Délky nápřahu a zotavení dál určuje jen logika.
58. **Čitelnost shora (princip 29).** Velikost pohybů se ladí a kontroluje při nejvzdálenějším
    zoomu kamery. Hlavní akce mají výraznou vodorovnou složku: `swing_charge` drží předmět stranou
    a vzadu, ne jen nad hlavou, `kick` točí pánví, reakce na ránu točí trupem (55). Náhledy „shora“
    se renderují z výšky odpovídající nejvzdálenějšímu zoomu.

**Laditelná čísla navíc:**

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_react_twist_share` | 0,4 | × | 0–1 | Rána víc natočí trup, shora je směr rány zřetelnější, při velké hodnotě se zombie „točí jako káča“. |

**Jak poznáme, že to funguje:**
10. Při nejvzdálenějším zoomu Tomáš u každé akce (rána, zapotácení, pád, nápřah, kopnutí) pozná
    směr, aniž by se díval na výseč nebo čísla.
11. Ve zpomaleném záznamu (0,25×) Tomáš nenajde místo, kde celé tělo dorazí do pózy v jednom
    snímku jako panák (pád, vstávání, konec akce).

**Kdo co dělá:** tech-artist v `zdz_rig` pravidla 52–54 a 56, 58 u klipů a náhledů, značky přerušení
z pravidla 57 a audit všech dnešních klipů (šev v póze i rychlosti, klouzání chodidel, souběh
končetin). Programátor při napojení 54 (události v `idle`), 55, 57 a zpomalení / krokování v F1.
