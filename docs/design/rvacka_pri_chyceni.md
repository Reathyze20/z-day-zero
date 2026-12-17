# Rvačka při chycení (vložený krok 0.0.3e)

Stav: návrh ke schválení. Navazuje na `obrana.md` (sekce 4, 5, 12.5, 14), `telo_a_utek.md`
(výdrž, tabulka 67) a `infikovany.md`. Greybox, žádná nová grafika ani animace.

## 1. Záměr

„Je potřeba to udělat tak, aby když dojde k chycení, byla možnost, jak z toho jít ven, a dávalo to
smysl. Zároveň to musí člověka zablokovat dost na to, aby ho jiná zombie dorazila.“

## 2. Cíl pro hráče

Chycení přestane být okamžitý konec. Začne krátká, čitelná rvačka: zombie drží hráče a hlava se
mu blíží ke krku. Hráč má zhruba vteřinu na jedno rozhodnutí: **vytrhnout se silou** (stojí hodně
dechu) nebo **bodat a mlátit tím, co drží** (nůž rychle, ostatní pomaleji, s holýma rukama nic).
Když to stihne, zombie odletí a on má chvilku na útěk. Když ne, je zraněný do konce běhu
a hlasitější. Hráč cítí paniku a pak úlevu, nebo strach z ceny. Sám na sám je rvačka přežitelná
a odměňuje přípravu (nevyběhaný dech, nůž v ruce). Ve dvou je smrt, protože rvačka hráče drží na
místě a hlučí.

Emoce: panika, úleva, strach ze ztráty (příručka 01). Lidská hodnota: sebezáchova, „jak bych se
zachoval, kdyby mě chytil“ (GDD, záměr hry). Odměňovaná dovednost: hospodaření s dechem a výběr
věci do ruky před honičkou, ne mačkání tlačítek.

## 3. Pravidla

### Začátek a průběh

1. Chycení vzniká jako dnes (výpad `tune_grab_windup` 0,4 s, dosah `tune_attack_distance`
   + `tune_grab_lunge_reach`). Místo konce pokusu nebo pevného držení na `tune_grab_duration`
   začne **rvačka**.
2. V rvačce hráč stojí na místě: pohybové klávesy, mezerník, E a Q/R se chovají podle tabulky 67,
   řádek „Chycen“ (bez gesta, Q/R P). Mění se jen LMB a RMB (pravidla 7 až 15).
3. Rvačka má **odpočet kousnutí** `tune_bite_time` (1,4 s). Když doběhne a hráč není volný,
   zombie kousne (pravidla 20 až 23).
4. Odpočet je vidět na zombii: kapsle se během odpočtu lineárně naklání k hráči až na
   `tune_bite_lean` a přibližuje o `tune_bite_approach`. Hráč čte „hlava se blíží“ bez HUD.
5. Odpočet je vidět i na zemi: kruh kolem hráče se plní ve směru hodin (vnější prstenec = hlava),
   uvnitř je prstenec **sevření** (začíná na 100 %, vyproštění při 0 %).
6. Výdrž se během rvačky neobnovuje. Na oblouku výdrže je po dobu rvačky vyznačená značka ceny
   vytržení (`tune_breakout_stamina`), takže hráč hned vidí, jestli má dost dechu.

### Vytržení (RMB)

7. RMB v rvačce spustí **vytrhávání** (místo kopu). Je to závazek: dokud běží, LMB nic nedělá
   a druhé stisknutí RMB se ignoruje.
8. Vytrhávání odstraní zbývající sevření `g` (0–1) rovnoměrně za dobu
   `g × lerp(tune_breakout_tired_time, tune_breakout_time, min(1, výdrž / (tune_breakout_stamina × g)))`,
   kde výdrž je hodnota v okamžiku stisku. Z plného sevření: s výdrží ≥ 35 trvá 0,6 s, s nulovou
   1,6 s.
9. Vytrhávání spotřebuje výdrž úměrně odstraněnému sevření, `tune_breakout_stamina` za 100 %
   sevření. Výdrž nikdy neklesne pod 0.
10. Vytržení funguje vždy, nikdy neukáže gesto „nejde“. Vyběhaný hráč je jen pomalejší, a proto
    s nulovou výdrží (1,6 s > 1,4 s) kousnutí nestihne.

### Rána zblízka (LMB)

11. LMB v rvačce zasadí **ránu zblízka** tím, co hráč drží. Rána dopadne `tune_grab_hit_interval`
    (0,3 s) po stisku, další jde nejdřív za stejný interval. Držení LMB opakuje rány v tomto
    rytmu, rychlejší klikání nic nezrychlí.
12. Každá rána sníží sevření o `tune_grab_hit_base + tune_grab_hit_sharp × s` procent, kde `s`
    je ostrost předmětu z `weapon_stats` (sekce 5 obrany). Výchozí čísla dávají: nůž (s 0,9)
    2 rány = 0,6 s, každý jiný předmět ze sekce 4 obrany 3 rány = 0,9 s.
13. S prázdnýma rukama LMB v rvačce nedělá nic a ukáže gesto „nejde“ (pravidlo 65 těla a útěku).
14. Rána zblízka stojí `tune_grab_hit_stamina` výdrže a **zraní zombii jako normální zásah do trupu**
    × `tune_grab_hit_damage_scale` (1,0, rozsah 0–1; rozhodnutí režiséra 2026-12-17: bodnout nožem
    a nic neudělat nedává smysl). Během držení ji neodhazuje ani nerozhodí, počítá se do zásahů
    a smí zabít. Pojistka pilíře 2 je čas a hluk rvačky a druhá zombie. Boti ověří, že rvačka
    není rychlejší cesta k zabití než normální boj; když je, sníží se `tune_grab_hit_damage_scale`.
15. Rány a vytrhávání jdou kombinovat jen v pořadí rány, potom RMB: vytrhávání dokončí zbytek
    sevření podle pravidla 8 (kratší čas, menší cena). Po RMB už rány nejdou (pravidlo 7).

### Hluk a druhá zombie

16. Rvačka vydává hluk se zdrojem v hráči: `tune_grab_noise` metrů každých
    `tune_grab_noise_interval` sekund od začátku do konce rvačky (spouští CHASE jako hluk hráče,
    pravidlo 87 se na něj nevztahuje).
17. Když se jiná zombie během rvačky dostane do dosahu chycení a dokončí výpad (stejný
    `tune_grab_windup`), hráč **umírá** (výsledek DEAD), bez ohledu na sevření a odpočet.

### Konec rvačky

18. **Vyproštění** (sevření 0 % dřív než konec odpočtu): zombie odletí o
    `tune_breakfree_knockback` směrem od hráče a vrávorá `tune_breakfree_stagger` (stav STAGGERED
    automatu `Body`). Hráč se `tune_breakfree_recover` vzpamatovává (jen chůze, bez sprintu,
    úderu a přeskoku), pak má plné ovládání. Vyproštění nepřidává zadýchání nad cenu z pravidel
    9 a 14.
19. **Remíza:** sevření a odpočet se vyhodnocují ve stejném snímku; když obojí skončí najednou,
    vyhrává hráč.
20. **První neúspěch = rána** (výsledek WOUNDED): zombie trhne zuby přes oblečení, pustí hráče,
    couvne o 0,5 m a je omámená `tune_post_wound_daze`. Hráč je od té chvíle **zraněný** do konce
    běhu (scéna nebo pokus). Nenakazí se, žádný odpočet proměny.
21. Zraněný hráč: všechny rychlosti pohybu × `tune_wounded_speed_mult` (0,9), hluk kroků
    a přeskoku × `tune_wounded_noise_mult` (1,3). Výdrž, rána zblízka a vytržení se nemění.
22. Zranění je vidět na postavě: tmavě červený kvádr přes rameno a paži (barva z palety jménem,
    greybox) a ve chůzi i běhu mírné kulhání (kapsle se při kroku na jednu stranu sníží
    o 0,03 m). Žádný ukazatel zdraví v HUD (GDD).
23. **Druhý neúspěch = kousnutí = konec běhu** (výsledek DEAD). Totéž platí pro pravidlo 17.
    Kousnutý se podle pravidla světa promění, hra to ukáže jen závěrečným obrazem (kapsle padne,
    nápis), bez hratelného odpočtu.
24. Zraněný hráč při dalším chycení dostane stejnou rvačku se stejnými čísly (žádné přitěžování
    nad pravidlo 21).

### HUD a měření

25. HUD během rvačky: „RVAČKA – RMB vytrhnout se / LMB bodnout“ (u tupých předmětů „udeřit“,
    s prázdnýma rukama jen „RMB vytrhnout se“). Po konci na 1 s: „VYPROSTIL SES“, „ZRANĚN“, nebo
    trvale „MRTEV – F4 znovu“.
26. `TurnScenario` dostane přepínač scénáře `grab_mode` (ne `tune_*`): 0 = chycení ukončí
    pokus (dnešní `hold_grab`, pro regresní boty), 1 = rvačka. Výchozí je 1, stávající bot
    scénáře V1z, O1, O1z, H1 si nastaví 0.
27. Ve výčtu výsledků pokusu se **na konec** přidá ESCAPED_GRAB, WOUNDED, DEAD (čísla
    stávajících se nemění). V režimu 1 pokus končí smrtí, nebo podmínkami jako dnes; výsledek
    je nejhorší stav, kterého pokus dosáhl (DEAD > WOUNDED > ESCAPED_GRAB > ostatní).
28. RunRecorder zapíše každou rvačku: čas začátku, reakční čas (od začátku po první LMB/RMB),
    metodu (RMB, LMB, kombinace, nic), předmět, výdrž při začátku, délku, výsledek, vzdálenost
    nejbližší další zombie na začátku a na konci. `analyze_runs --by-scenario` je sečte.
29. Mimo arénu (hřiště, ulice) platí rvačka stejně. DEAD zastaví hru s nápisem a F4 načte
    scénu znovu.

## 4. Laditelná čísla

Uzel: rvačka patří hráči (`Player` nebo nový uzel `Grapple` ve skupině `tunable`), odpočet
a náklon zombii. Rozhodne programátor, zapíše do logu.

| Název | Výchozí | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|
| `tune_bite_time` | 1.4 | s | 1.0–2.0 | Víc času na reakci, sám na sám snazší, druhá zombie spíš doběhne (pilíř 2 drží víc). |
| `tune_bite_lean` | 30 | ° | 10–45 | Blížící se hlava je výraznější. |
| `tune_bite_approach` | 0.3 | m | 0–0.5 | Zombie se víc „natahuje“, čitelnější odpočet. |
| `tune_breakout_time` | 0.6 | s | 0.4–1.0 | Vytržení i odpočatého hráče je pomalejší, méně vyproštění. |
| `tune_breakout_tired_time` | 1.6 | s | 1.2–2.5 | Vyběhaný hráč je víc trestaný, výdrž před chycením rozhoduje víc. |
| `tune_breakout_stamina` | 35 | výdrž | 20–60 | Vytržení je dražší, méně dechu na útěk po něm. |
| `tune_grab_hit_interval` | 0.3 | s | 0.2–0.5 | Rány zblízka jsou pomalejší, předmět v ruce pomůže míň. |
| `tune_grab_hit_base` | 35 | % sevření | 20–50 | Tupé předměty vyprostí rychleji (při 50 dvěma ranami, rozdíl proti noži zmizí). |
| `tune_grab_hit_sharp` | 35 | % sevření | 0–60 | Nůž a ostré věci mají větší výhodu. |
| `tune_grab_hit_stamina` | 5 | výdrž | 0–15 | Rány zblízka víc unaví, řetězit rvačky jde hůř. |
| `tune_grab_noise` | 12 | m | 8–18 | Rvačka přiláká zombie z větší dálky. |
| `tune_grab_noise_interval` | 0.5 | s | 0.3–1.0 | Hluk rvačky je řidší. |
| `tune_breakfree_knockback` | 1.5 | m | 0.8–2.5 | Větší náskok po vyproštění. |
| `tune_breakfree_stagger` | 1.2 | s | 0.6–2.0 | Delší chvilka bezpečí po vyproštění. |
| `tune_breakfree_recover` | 0.3 | s | 0–0.6 | Hráč se vzpamatovává déle, druhá zombie ho snáz chytí. |
| `tune_post_wound_daze` | 1.5 | s | 0.5–3.0 | Po zranění víc času utéct, druhé chycení stejnou zombií je vzácnější. |
| `tune_wounded_speed_mult` | 0.9 | × | 0.8–1.0 | Při menším čísle je zraněný pomalejší (pozor na spirálu smrti, sekce 8). |
| `tune_wounded_noise_mult` | 1.3 | × | 1.0–1.6 | Zraněný je hlasitější, víc musí chodit a plížit se. |

Odstraňují se: `tune_grab_duration` a `tune_post_grab_daze` (nahrazuje je rvačka a
`tune_breakfree_stagger` / `tune_post_wound_daze`). Režim `grab_mode` 0 je zachová jako
konstanty jen pro regresní boty.

Kontrolní výpočet reakčního okna (odpočet 1,4 s, výchozí čísla):

| Situace | Délka akce | Hráč musí začít do |
|---|---|---|
| RMB, výdrž ≥ 35 | 0,6 s | 0,8 s |
| RMB, výdrž 17 | 1,1 s | 0,3 s |
| RMB, výdrž 0 | 1,6 s | nestihne |
| LMB nůž | 0,6 s | 0,8 s |
| LMB jiný předmět | 0,9 s | 0,5 s |
| 1 rána tupým (35 %) + RMB, výdrž ≥ 23 | 0,3 + 0,39 s | 0,7 s |
| Prázdné ruce, výdrž 0 | – | nestihne |

## 5. Co se tím přepisuje (provede producent po schválení)

- **GDD, sekce Hráč, „Chycení a smrt“:** „Chycení = rvačka. Kdo se vytrhne (dech) nebo se
  vyprostí ranou (předmět), utíká dál. První neúspěch = rána přes oblečení, hráč je zraněný do
  konce běhu (o 10 % pomalejší, hlasitější, vidět na postavě), nenakazí se. Druhý neúspěch nebo
  chycení druhou zombií během rvačky = kousnutí a konec běhu. Žádný ukazatel zdraví, žádné
  léčení.“ Věta o proměně ~15 s u přeživších zůstává pro postavy, u hráče se konec ukáže jen
  obrazem.
- **Roadmapa:** nový řádek „0.0.3e+ Rvačka při chycení“ (vložený krok před 0.0.4a). Řádek 0.0.6
  „Zranění a smrt hráče“ se zkrátí na „ověřit zranění a smrt s lootem v rukou a cestou domů“;
  „do ~15 s proměna“ se pro hráče ruší.
- **Log:** záznamy z řádků 58 a 105 (proměna hráče do ~15 s) se doplní odkazem na tuto spec.
- **`obrana.md`:** pravidlo 16 (chycený nemůže útočit) platí s výjimkou rány zblízka; sekce 12.5
  (pravidla 96 až 99, chycení = konec pokusu) platí jen pro `grab_mode` 0; z mimo rozsahu se maže
  položka „rvačka při chycení“.
- **`telo_a_utek.md`, tabulka 67, řádek „Chycen“:** LMB = rána zblízka (pravidlo 11), RMB =
  vytrhávání (pravidlo 7). Pravidlo 47 (rameno nevysvobodí) platí dál.
- **`infikovany.md`, sekce 5:** položka „rvačka s chyceným hráčem“ odkáže sem.

## 6. Mimo rozsah

- Léčení, obvazy, ukazatel zdraví (GDD „Co NEDĚLÁME“: v pilotu žádné léčení).
- Nákaza hráče s odpočtem, hraní za proměněného, proměna jako scéna (jen závěrečný obraz).
- Animace rvačky, IK, ragdoll, nová grafika (GDD, CLAUDE.md: do 0.1.0 jen greybox).
- QTE, mačkání tlačítek na čas, náhoda ve výsledku rvačky.
- Rvačka se dvěma zombiemi jako hratelná situace (je to smrt, pravidlo 17).
- Zabití zombie v rvačce, zvláštní „finišery“.
- Zvuky rvačky (přijdou s 0.0.4a; do té doby jen hluk jako podnět pro zombie a HUD).
- Spoluhráč, který vyprostí chyceného (co-op není v pilotu).

## 7. Jak poznáme, že je to zábavné

Otázka pilotu: je útěk před rychlými zombiemi napínavý a férový? Rvačka ji rozšiřuje na „i když
mě chytí, mám šanci, ale draze zaplacenou“.

1. Tomáš se v playtestu sám na sám aspoň jednou vyprostí a aspoň jednou je zraněn, a po
   pokusu vlastními slovy řekne proč („měl jsem málo dechu“, „neměl jsem nic v ruce“). Když řekne
   „nevím“, chybí signál (princip 5).
2. Po prvním zranění se změní chování: Tomáš víc chodí nebo se plíží, nebo si dřív bere nůž,
   a v F2 to popíše jako napětí, ne jako otravnost.
3. Se dvěma rychlými zombiemi Tomáš do rvačky nechce jít a začne je od sebe oddělovat nebo
   utíkat. Rvačku ve dvou popíše jako „moje chyba“, ne „nefér“.
4. Boti (`bot_scenarios.json`, pevné rozestavení, 20 běhů):
   - **G1** sám na sám, výdrž plná, RMB s reakcí 0,4 s: ESCAPED_GRAB ≥ 90 %.
   - **G1k** nůž, jen LMB, reakce 0,4 s: ESCAPED_GRAB ≥ 90 %, střední délka rvačky kratší než G1.
   - **G1b** páčidlo, jen LMB, reakce 0,4 s: ESCAPED_GRAB ≥ 80 %; s reakcí 0,7 s WOUNDED ≥ 80 %.
   - **G1t** výdrž 0 při chycení, prázdné ruce: WOUNDED 100 %.
   - **G2** dvě rychlé zombie do 3 m od sebe, hráč s nožem hraje rvačku nejlépe a pak utíká:
     DEAD ≥ 90 % do 20 s (pilíř 2).
   - Regrese s `grab_mode` 0: V1z chycen ≥ 90 %, O1 ≤ 20 % zabití, O1z 40–60 %, H1 beze změny.

Čočky (Schell): **1 Podstatný zážitek** – „chytil mě, ale ještě nejsem mrtvý“. **14 Snižování
rizika** – největší riziko je, že rvačka bude buď jistá (nuda), nebo beznadějná; G1 a G1t ho
měří. **32 Smysluplná volba** – dech, nebo předmět, a to už před honičkou. **41 Trest** – trest
odpovídá chybě, kterou hráč vidí (oblouk výdrže, prázdné ruce, druhá zombie v dohledu).

## 8. Kompromisy a nejlevnější test

**Co to stojí.** Odhad 1,5 až 2 dny, vložený krok 0.0.3e+: čistá logika rvačky ve `static func`
(sevření, odpočet, výsledek, čas vytržení z výdrže) s testy 0,5 dne; napojení `Player`, `Zombie`,
`Melee` a stavu chycení 0,5 dne; greybox (kruh, náklon, kvádr zranění, kulhání, nápisy) 0,3 dne;
`TurnScenario`, RunRecorder, boti 0,5 dne. Smrt hráče se tím posouvá z 0.0.6 dopředu.

**Složitost pro hráče.** Nový stav se dvěma volbami a dvěma prstenci. Drží se to jen proto, že
LMB a RMB zůstávají „útok“ a „obrana tělem“ jako mimo rvačku (stejný význam kláves, jiný kontext,
princip 5 a game-feel „stavy mění význam vstupu“). Jestli Tomáš prstence nečte, škrtáme vnitřní
prstenec dřív než náklon zombie.

**Vazby.** Výdrž (sprint před chycením zdražuje rvačku, to je záměr), `weapon_stats` (ostrost),
hluk (zraněný hráč, hluk rvačky), pilíř 2 (pravidla 14, 16, 17, 18 ho drží: rána zblízka
nezabíjí, rvačka hlučí, druhá zombie zabíjí, vyproštěný se chvilku vzpamatovává).

**Riziko spirály smrti (příručka 02).** Zranění zpomalí běh na 4,05 m/s, tedy pod rychlost
honičky 4,5 m/s; po zranění tak na rovině pomůže jen sprint, ploty a dveře. Proto je zpomalení
malé, hlavní cena je hluk, zranění se nesčítá (pravidlo 24) a zombie po ráně dává 1,5 s náskok.
Když playtest ukáže „po zranění už nemá smysl hrát“, první krok je `tune_wounded_speed_mult`
na 0,95, ne zrušení zranění.

**Ztráta kontroly (princip 24).** Rvačka bere pohyb na víc než 240 ms nedobrovolně, ale je
ohlášená výpadem a hráč v ní má akce se známou délkou. Po vyproštění omezí pohyb jen
vzpamatování (0,3 s, chůze jde), které následuje po akci, kterou hráč spustil sám.

**Nejlevnější test.** Než vznikne HUD a kulhání: jen čistá logika, náklon zombie a nápis s
odpočtem v aréně, scénář F6 se jednou rychlou zombií a scénář se dvěma. Tomáš odehraje 10 pokusů
každého a odpoví na jedinou otázku: „Měl jsi pocit, že výsledek rvačky záležel na tobě?“ Pokud
ano, dodělá se zbytek. Pokud „bylo to náhodné“, je problém v čitelnosti odpočtu, ne v číslech
(pravidlo 4 skillu: pocit je data, vysvětlení si hledá tým). Současně boti G1, G1t a G2 ukážou,
jestli čísla drží pilíř 2, ještě než Tomáš hraje.

## 9. Rozhodnutí režiséra (2026-12-17, schváleno s doporučením producenta)

1. **Pravidlo světa:** první neúspěch = rána přes oblečení (zraněný, nenakažený), druhý = kousnutí
   a konec. Hráč není výjimkou z „kousnutý se promění“.
2. **Tvrdost:** zatím „zasloužené přípravou“ (odpočatý se sám na sám skoro vždy vyprostí). Když
   to při hraní přijde moc bezpečné, přitvrdí se čísly.
3. **Priorita:** smrt hráče se přesouvá z 0.0.6 do vloženého kroku 0.0.3e+ před 0.0.4a (+~2 dny).
4. **Rána v rvačce zombii zraní** (pravidlo 14 upraveno).
