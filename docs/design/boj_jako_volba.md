# Boj jako volba (0.0.3e, vložené před rvačku)

Navazuje na `telo_a_utek.md` (pravidla 1 až 102) a `obrana.md`. Pravidla jsou číslovaná od 103.
Výchozí stav podle záznamu `runs/2026-12-17_14-27-18.jsonl` (lať, pravidlo 102 zapnuté):
od kliknutí do zásahu uběhne 0,35 s, po zásahu švih dobíhá celý oblouk (zámek ~0,6 s) a mezi zásahy jsou mezery
0,9 až 1,9 s. Dokročení se nespustilo ani jednou, protože jeho okno vždy uplynulo během zámku.

## 1. Záměr

„Ten boj se zombie je hodně neohrabaný, jak jsou tam ty mezery mezi útoky … tak to opravdu neodpovídá
realitě.“ a „Jakože je to vlastně jen o načasování útoků, což ale opravdu není zábavné.“ (Tomáš, 2026-12-17)

## 2. Cíl pro hráče

Rána přijde hned, jak hráč klikne, a když trefí, ruka je hned volná: hráč může couvnout, udělat úkrok
nebo dojít za odhozenou zombií. Mezera mezi ranami nezmizí, protože každá zombie zůstává hrozbou (pilíř 2), ale
už to nebude čekání: hráč ji vyplní pohybem a volbou další akce. Nepiluje rytmus klikání, rozhoduje se,
**co** udělá: rychlou ranou přeruší výpad, kopnutím pošle zombii na zem, nápřahem riskuje silnou ránu do
hlavy, odstrčením nebo ramenem si udělá místo k útěku. Emoce se má posunout z „čekám, až mi to hra dovolí“ na „mám to
v rukou, a když se netrefím, je to moje chyba“. Lidská hodnota je kompetence v krizi, ne převaha, takže boj zůstává
nouzový (GDD „Boj a kosení“).

## 3. Pravidla

### Část A: pravidlo 103, zásah ukončí švih (krok 1, samostatně hratelný)

Značení: `I` je setrvačnost předmětu bez paže, `ω` úhlová rychlost a `oblouk` hodnota `tune_swing_arc`.
„Zásah“ znamená, že rána předmětem trefila zombii (stojící, zapotácenou i ležící). „Minutí“ znamená, že rána nic netrefila.

103. **Zásah ukončí švih.** Po zásahu se zbytek oblouku nepřehraje. Po hit-stopu následuje jen odraz
     `tune_hit_rebound` (0,1 s). Během odrazu hráč nemůže udeřit a hýbe se rychlostí `tune_swing_move_slow`.
104. **Po odrazu je pohyb volný.** Od konce odrazu se hráč hýbe plnou rychlostí, i když další rána ještě
     není připravená.
105. **Lehké zbraně jsou rychlé.** Předmět se štítkem `light_weapon` má nápřah `tune_windup_light` místo
     `tune_windup`. Při výchozích hodnotách uběhne od kliknutí do zásahu: nůž 0,13 s, láhev 0,13 s,
     lať 0,20 s (vše ≤ 0,2 s). Ostatní předměty mají čas do zásahu beze změny (páčidlo 0,37 s, židle 0,45 s),
     pomalý nápřah je jejich vědomá sázka.
106. **Připravenost na další úder po zásahu** (počítá se od okamžiku zásahu a zahrnuje odraz):
     u lehké zbraně `tune_rearm_light + tune_rearm_light_per_inertia × I`,
     u ostatních stejně jako dnes, tedy `oblouk/ω + tune_recovery_per_inertia × I` (dnešní cyklus minus čas
     do zásahu). Připravenost nikdy není kratší než odraz.
107. **Minout stojí víc.** Po minutí dobíhá celý oblouk a zotavení jako dnes, k tomu navíc `tune_miss_recovery`.
     Celou dobu platí `tune_swing_move_slow`. Cyklus minutí je u každého předmětu delší než cyklus zásahu
     (čas do zásahu + připravenost) a test to hlídá pro všech 8 předmětů.
108. **Bez načasování.** Každý stisk útoku od zásahu do konce připravenosti se zapamatuje (nejvýš jeden)
     a úder začne hned, jak připravenost skončí. Po minutí platí dnešní buffer 0,15 s (pravidla 10 a 66), takže minutí
     rozbije i rytmus. Když hráč drží LMB i po konci připravenosti, nápřah se začne nabíjet až od jejího konce.
109. **Dokročení dostane šanci.** Okno `tune_followup_window` (pravidlo 102) se počítá od konce odrazu.
     U stisku uloženého v bufferu rozhoduje okamžik stisku (stisk během odrazu se počítá jako 0 s od konce odrazu).
110. Únava (`tune_tired_slowdown`) prodlužuje připravenost po zásahu i cyklus minutí. Čas od kliknutí do zásahu ani odraz
     nemění (principy 4 a 6).
111. **Pilíř 2 zůstává.** Cyklus zásahu je čas do zásahu + připravenost. `Logic.light_hits`,
     `WeaponStats.min_kill_time` a testy 68 až 70 počítají s cyklem zásahu, ne s cyklem minutí. Pro všech
     8 předmětů platí: aspoň 3 zásahy, žádná rána nezabije vědomou zombii a nejkratší čisté zabití trvá ≥ 2 s.
     Když některý předmět mez nesplní, zvedne se `tune_rearm_light` (u lehkých zbraní), nebo zůstane předmět těžký.
     Poškození se kvůli tomu neladí.
112. **A/B přepínač.** `tune_hit_ends_swing`: 1 znamená, že platí pravidla 103 až 110, 0 vrací chování po pravidle 102.
     `feel_p1.json` a `feel_p2.json` se liší jen bojovými `tune_*`. Pořadí losuje producent a klíč zapíše do
     `docs/playtests/ab_klic.md`. `FEEL_MELEE_TUNES` v `RunRecord` zapisuje i nová čísla.

### Výpočet pilíře 2 s pravidlem 103 (výchozí hodnoty, zdraví 100)

`h` je čas do zásahu, `c` cyklus zásahu. Čas zabití = Σ nabití nebo kopnutí + (zásahy − 1) × c + h.
Kopnutí počítá s dnešním cyklem kopnutí 1,25 s (0,25 + 1,0). Nabití = `tune_heavy_charge_time` × (1 + 0,3 × I_tot).

| Předmět | h | c (dnes) | Rány do trupu (dnes) | Jen trup | Kop + dobít hlavu | Nápřah (sražení / 1 hlava + trup) | Nejkratší |
|---|---|---|---|---|---|---|---|
| nůž | 0,13 | 0,39 (0,38) | 6 (6), s 5 ranami by to bylo 1,69 s | 2,09 | 3,34 | nesrazí / 2,65 | **2,09** |
| láhev | 0,13 | 0,40 (0,40) | 6 (6) | 2,14 | 2,18 (3 hlavy) | nesrazí / 2,32 | **2,14** |
| lať | 0,20 | 0,62 (0,84) | **4** (3), se 3 ranami by to bylo 1,44 s | 2,07 | 2,07 (2 hlavy) | 2,25 / 2,25 | **2,07** |
| páčidlo | 0,37 | 1,02 (1,02) | 4 (4) | 3,42 | 2,64 (2 hlavy) | 3,31 / 3,31 | **2,64** |

Čím se pilíř drží: u lehkých zbraní počtem ran a připraveností. `light_hits` zvedne lať ze 3 na 4 rány, nůž a láhev
zůstávají na 6. U těžkých se nic nemění. Ve hře ho drží ještě imunita zapotácení (`tune_stagger_immunity`
0,8 s): rychlé rány během imunity jen ubírají zdraví, zombii nezapotácí ani neodhodí a ta dál jde po hráči.
Kdo jen kliká do trupu, riskuje chycení. Rezerva lati a nože je malá (0,07 a 0,09 s). Když se
`tune_rearm_light` naladí níž, počet ran se zvedne sám, cesta „kop + dobít hlavu“ ale ne. Tu hlídá test 70.

### Část B: tabulka akcí (krok 2)

Tabulka je závazná: každá akce má situaci, kde je nejlepší, a situaci, kde je nejhorší. Čísla jsou výchozí
hodnoty po části A (lehká / těžká zbraň).

| Akce | Ovládání | Do zásahu | Zotavení | Pohyb | Dosah | Reakce zombie | Hluk | Riziko | Nejlepší, když | Nejhorší, když |
|---|---|---|---|---|---|---|---|---|---|---|
| Rychlá rána do trupu | klik LMB s předmětem | 0,13 až 0,20 / 0,29 až 0,45 s | odraz 0,1 s, připravenost 0,26 až 0,42 s / beze změny | volný po odrazu | předmět, 1,0 až 1,9 m | poškození, mimo imunitu zapotácení a odhoz | podle předmětu | v imunitě zombii nezastaví | zombie začíná výpad, tlačit ji zpátky, dobít ležící | samotná zombie a hráč má čas (zabíjí pomalu), víc zombií v imunitě |
| Nápřah do hlavy | držet LMB, pustit | nabití 0,57 až 0,91 s + h | jako rána | `tune_aim_move_slow` při nabíjení | předmět | poškození ×(1 + (1 − s)), zapotácení ×1,5, od p ≥ 15 sražení (lať, páčidlo, pánev, židle) | podle předmětu | dlouho odkrytý, výpad během nabíjení znamená chycení | zombie přichází zdálky nebo o hráči neví (×2, strop 0,95) | zombie už je u hráče, víc zombií |
| Kop do nohou | RMB | 0,25 s | 1,0 s, po minutí +0,3 s | jako dnes | 1,1 m | 5 HP, kulhání, podražení (p 18 ≥ 15), leží `tune_down_time` | základní | krátký dosah, dlouhý zámek | samotná zombie (podrazit a dobít hlavu), zombie se prodírá ranami v imunitě, hráč bez předmětu | výpad (pravidlo 114), víc zombií, zombie dál než 1,1 m |
| Odstrčení | LMB bez předmětu | 0,25 s | cyklus 0,8 s | `tune_swing_move_slow` | 1,1 m | zapotácení 0,6 s, odhoz 1,2 m, bez poškození | základní | nezabije, stamina 10 | prázdné ruce, udělat si místo, vystrčit zombii za práh a zabouchnout (34 a 35) | zabít, víc zombií |
| Rameno | LMB v běhu nebo sprintu | hned | hráč vrávorá podle 41 až 49 | běh | těsně | odhoz 1,5 m, vrávorání 1,0 s, nikdy nesrazí | 8 m | hluk, stamina 15 | proběhnout kolem zombie při útěku | souboj na místě |
| Dobití ležící | LMB na ležící zombii | jako rána | jako rána | volný po odrazu | předmět | vždy hlava (pravidlo 110 obrany) | podle předmětu | zombie leží krátce, okolo jsou další | po podražení nebo sražení | zombie už vstala, má imunitu po vstání |

Dvojice, které se nesmí překrývat (jedna akce má vždy nevýhodu):
- **Klik proti kopu:** kop vyhraje u samotné zombie (na zemi ji jde bezpečně dobít). Klik vyhraje proti výpadu,
  proti víc zombiím a na dálku. Kop nikdy nezastaví výpad (pravidlo 114), klik nikdy nepodrazí.
- **Kop proti nápřahu:** nápřah má dosah předmětu a funguje na zombii, která přichází nebo o hráči neví.
  Kop dosáhne jen na 1,1 m, zato jde s jakýmkoli předmětem i bez něj.
- **Klik proti nápřahu:** klik je rychlý a slabý, nápřah silný a pomalý. Nic mezi tím, žádné „poloviční“
  nabití s bonusem.

Pravidla části B:

113. Změna laditelných čísel nesmí tabulku převrátit. Boti z kapitoly 6 hlídají, že každá akce vyhrává ve své
     situaci a prohrává ve své nejhorší.
114. **Kop nezastaví výpad.** Když je zombie v nápřahu výpadu nebo uprostřed skoku (`tune_grab_windup` a skok),
     kop ji nepodrazí ani nezapotácí, jen jí ubere zdraví a přidá kulhání. Proti výpadu pomůže jen rychlá rána (pravidlo
     48 těla a útěku). Hybnost těla, které se vrhá, kop do nohou nezastaví.
115. Minutý kop má navíc zotavení `tune_miss_recovery` (stejné číslo jako minutá rána).
116. Kop podrazí zombii i během imunity zapotácení. Tak to funguje už dnes, nově je to zapsané jako pravidlo s testem.
     Je to odpověď na zombii, která se prodírá rychlými ranami.
117. Prostředí se využívá jen tam, kde to umí existující systémy: odstrčení nebo rameno za práh a zabouchnutí dveří
     (pravidla 34 a 35). Odhoz do zdi nic navíc nedělá.

## 4. Laditelná čísla

Nová čísla jsou na uzlu `Melee` (skupina `tunable`, panel F1). Stávající čísla se nemění, jen
`tune_followup_window` se začíná počítat od jiného okamžiku (pravidlo 109).

| Název | Výchozí | Jednotka | Rozmezí | Co se stane, když zvětším |
|---|---|---|---|---|
| `tune_hit_ends_swing` | 1 | 0/1 | 0 nebo 1 | 0 vrátí chování po pravidle 102 (A/B). |
| `tune_hit_rebound` | 0,10 | s | 0,05 až 0,20 | Zásah víc „zastaví ruku“, hráč déle čeká a boj je těžkopádnější. |
| `tune_windup_light` | 0,05 | s | 0,03 až 0,15 | Lehké zbraně reagují na klik pomaleji a výpad se hůř přerušuje. |
| `tune_rearm_light` | 0,25 | s | 0,15 až 0,45 | Mezi ranami lehkou zbraní je delší pauza a `light_hits` dá méně ran. |
| `tune_rearm_light_per_inertia` | 0,10 | s na kg·m² | 0,0 až 0,2 | Dlouhá lať se po zásahu vrací pomaleji než nůž, víc se od něj liší. |
| `tune_miss_recovery` | 0,30 | s | 0,1 až 0,6 | Minutí (rána i kop) bolí víc, hráč víc míří a méně máchá naslepo. |

Odvozené hodnoty (nejsou `tune_*`): cyklus zásahu nůž 0,39 s, láhev 0,40 s, lať 0,62 s, páčidlo 1,02 s. Cyklus minutí
nůž 0,52 s, láhev 0,55 s, lať 0,82 s, páčidlo 1,32 s. `light_hits` lať 4, nůž a láhev 6.

## 5. Mimo rozsah

- Komba, QTE, zaměření na cíl (lock-on), bloky, dokončovací animace, úskok (dodge). Žádný nový vstup ani akce.
- Nová poškození, zbraně ani předměty. Těžké zbraně mají čas do zásahu i připravenost beze změny.
- Odhoz do zdi s bonusem, rozbíjení prostředí, barikády (0.0.7).
- Rvačka při chycení má vlastní specifikaci `rvacka_pri_chyceni.md` a staví se hned potom. LMB a RMB v rvačce
  tahle specifikace nemění.
- Kop jako nástroj k útěku (bot K1, nesplněno) čeká na rozhodnutí režiséra z `obrana.md`, tady se nemění.
- Pilíř 2 se nezlevňuje a boj zůstává nouzový (GDD „Boj a kosení“, „Co NEDĚLÁME“).

## 6. Jak poznáme, že je to zábavné

Ze záznamů pokusů (`export_runs --analyze`) a z botů, 20 opakování:

1. **Mezery bez čekání:** medián mezery mezi zásahy na stejnou zombii je u lati ≤ 0,7 s a u nože ≤ 0,5 s (dnes 0,9 až 1,9 s).
   Podíl času v souboji, kdy se hráč nemůže hýbat, klesne proti P2 aspoň na polovinu.
2. **Dokročení žije:** proběhne aspoň u 25 % druhých a dalších ran na odhozenou zombii (dnes u 0 %).
3. **Zombie zůstává hrozbou:** O1 (páčidlo, trup) zabije v ≤ 20 % pokusů, O1z ve 40 až 60 %, ve V1z je hráč chycen v ≥ 90 %.
   V O2 a O2e (nůž) je chycen v méně než 18/20 pokusech a trefí aspoň 60 % ran. Nový bot **O1l** (lať, jen trup, jedna zombie)
   je chycen aspoň v 5/20 pokusech, takže klikání do trupu není jistota.
4. **Volba, ne rytmus (krok 2):** nový bot **O1v** (zombie začne výpad, bot odpoví klikem) přeruší výpad v ≥ 80 % pokusů.
   **O1vk** (bot odpoví kopem) je chycen v ≥ 80 %. Při lidském hraní hráč za 10 minut použije aspoň 3 různé akce
   a žádná z nich nemá víc než 70 % všech úderů.

Otázky po hraní A/B (Tomáš neví, který preset je který):
- „Kde ses cítil neohrabaně? Kdy jsi na něco čekal?“ (Očekávání: preset s pravidlem 103 vybere jako plynulejší v obou kolech.)
- „Udělal jsi mezi ranami krok za zombií nebo od ní, aniž bys na to myslel?“
- „Když jsi minul, věděl jsi proč?“ (Minutí má bolet, ne působit náhodně.)
- Krok 2: „Kdy jsi kopl a kdy jsi raději klikl? Proč?“

## 7. Kompromisy a nejlevnější test

**Co to stojí.** Krok 1 (pravidla 103 až 112): úprava stavového automatu švihu v `melee_logic` (zásah ukončí švih,
připravenost, buffer), dva vzorce ve `weapon_stats` (cyklus zásahu a cyklus minutí), přepočet testů 68 až 70, nové
testy na pravidla 105 až 108 a 111, nová čísla v presetech, bot O1l. Odhad 2 dny. Krok 2 (pravidla 113 až 117): jedna podmínka
v zombii (114), zotavení kopu (115), test na 116, boti O1v a O1vk. Odhad 1 den. Celkem 3 dny, potom rvačka (~2 dny),
takže se milník vejde do týdne. Když se to nestihne, **odloží se krok 2** kromě pravidla 114, které je levné a drží tabulku akcí.

**Složitost pro hráče** se nezvyšuje. Nepřibude žádný vstup, mění se jen to, kdy má hráč volnou ruku. Rozdíl mezi zásahem
a minutím pozná tělem: ruka se zastaví, nebo proletí. Riziko: rychlejší boj může lákat k boji místo útěku. Proti tomu
stojí pilíř 2, imunita zapotácení a cíl V1z ≥ 90 % chycení.

**Vazby:** pravidlo 102 (dokročení, `light_hits`), sekce 12.3 připravený úder (používá čas do zásahu), hit-stop,
pravidlo 48 (výpad), rvačka (vstupy se nepřekrývají), A/B presety a `ab_klic.md`.

**Nejlevnější test:** hned po kroku 1, bez jakékoli grafiky, dvě kola A/B naslepo s latí a nožem v existující
scéně O1/O2 (P1 a P2 v prohozeném pořadí), každé 5 minut, k tomu záznam pokusů pro kritéria 1 a 2. Měříme emoci kontroly
(ruka poslouchá), lidská hodnota je kompetence. Když Tomáš naslepo nevybere preset s pravidlem 103 jako plynulejší,
krok 2 se nestaví a hledáme příčinu v záznamech, ne v dohadech.

## 8. Otevřené otázky pro režiséra

1. **Nůž:** je v pořádku šest rychlých bodnutí za ~2 s (zběsilé, živé), nebo má nůž působit spíš jako méně
   silnějších ran? Pilíř 2 vydrží obojí, mění se jen pocit.
2. **Kop:** má zůstat jistou cestou k zabití samotné zombie (podrazit a dobít), nebo má sloužit hlavně
   k útěku (K1)? Tabulka akcí počítá s první možností.
3. **Těžké zbraně:** páčidlo bude po změně působit znatelně pomaleji než lať (0,37 s proti 0,20 s do zásahu).
   Chceš tenhle kontrast (síla za cenu rychlosti), nebo má být rozdíl menší?

## 9. Soulad s knihami

| Princip / doporučení | Jak ho specifikace plní, nebo proč se vědomě odchyluje |
|---|---|
| P1 Navrhuj emoci, ne funkci (Sylvester, Schell) | Cíl pro hráče jmenuje emoci (kontrola) a hodnotu (kompetence), test ji měří. |
| P4 Krátký začátek nouzové rány, nouzová rána nebere pohyb, dlouhý nápřah jen jako sázka (Swink, Rogers) | Lehké zbraně ≤ 0,2 s (105), během odrazu jen zpomalení (103), po něm volný pohyb (104). Pomalé jsou jen nápřah do hlavy a těžké zbraně. **Odchylka:** kop má dál zotavení 1,0 s, protože podle 114 není nouzová akce, ale sázka (podražení). Délka je známá předem, takže to splňuje P24. Držel to bot O1z (log, obrana). |
| P5 Žádné skryté prahy | Zásah a minutí se liší viditelně (ruka se zastaví nebo proletí). Výpad je ohlášený, takže je pravidlo 114 čitelné. |
| P6 Únava nemění odezvu na klávesy | Únava prodlužuje jen připravenost a minutí, čas od kliknutí do zásahu ne (110). |
| P8 Každý stisk se provede, odloží, nebo zahodí | Pravidlo 108 to rozhoduje pro zásah, minutí i držení LMB. |
| P10 Systém smí podvádět ve prospěch hráče | Celý buffer po zásahu (108) a dokročení z bufferu (109). |
| P13 Každá rána vyvolá tělesnou reakci | Rány v imunitě dál vyvolají cuk (existující 74 až 78), čitelnost je oddělená od času, který rána koupí. |
| P24 Kontrola nad ~240 ms jen u zvolené akce se známou délkou | Odraz 0,1 s. Delší zámek mají jen nápřah, těžké zbraně a kop, které si hráč volí sám. |
| P22, P25 Playtest s očekáváním, A/B naslepo | Kapitola 6 (očekávání předem) a pravidlo 112 (P1/P2, klíč u producenta). |
| P20, P21 Nejdřív hračka, nejistotu řešit stavbou | Krok 1 jde hrát samostatně, krok 2 se staví jen po úspěšném A/B. |
| Rogers kap. 10: rána hned po stisku, tabulka akcí, každá akce vyhrává jinde, bez komb, QTE, lock-onu a bloků | Část B a „Mimo rozsah“. |
| Sylvester 02/04: zotavení jako okno pro pohyb (hit-and-run), žádná degenerovaná strategie | Pravidlo 104. Dominanci kopu brzdí pravidla 114 a 115 a boti O1v a O1vk. |

## Stav po implementaci (krok 1, pravidla 103–112)

Hotovo, 447 testů zelených, smoke ok. Boti (20 opakování, semínka 1001–1020, `docs/playtests/runs/bots/2026-12-17_103/`): s 103 mezera mezi zásahy lať 0,69 s a nůž 0,43 s (bez 103 1,20 a 0,45 s), O1 KILLED 0/20, O1z KILLED 11/20, V1z chycen 20/20, O1l chycen 20/20. Odchylky: `miss_cycle` lati je 0,99 s místo 0,82 s v tabulce. Nesplněno: dokročení u ≥ 25 % úderů po zásahu u bota (bot po odrazu volně doběhne a dokročení nepotřebuje, měřeno jen u nože early 50 %), O2 a O2e chycen 20/20 (cíl < 18/20). Kroky 113–117 zatím nejsou.

## Stav po implementaci (krok 2, pravidla 113–117)

Hotovo: 114 (`Logic.kick_holds_lunge` v `Zombie.take_hit`), 115 (`Logic.kick_cycle`), 116 (test), 117 beze změny kódu (využívá existující systémy). Tabulka akcí (113) je v této specifikaci, hlídají ji boti. Boti O1v a O1vk (20 opakování): klik přeruší výpad 20/20, kop 0/20 (kop zasáhl 14/20, 6 minul). Zombie po přerušení začne výpad znovu, bot odpovídá jen jednou, proto jsou oba pokusy CHYCEN. Výsledky: `docs/playtests/runs/bots/2026-12-17_103/krok2/`.

Oprava po rozhodnutí producenta: `miss_cycle` lehkých zbraní sedí na tabulku (nůž 0,52, láhev 0,55, lať 0,82, páčidlo 1,32 s), test `test_miss_cycle_matches_spec_table`. Odchylka lati 0,99 s výše je tím neplatná. Nesplněno beze změny: O2 a O2e chycen 20/20 (stejné bez 103, vyhodnotit po rvačce), dokročení bot neměří. Po opravě O1z KILLED 5/20 (25 %), tedy pod cílem 40–60 %; bot O1z byl rozbitý už dřív (baseline 20 C / 0 K).
