# Z Day Zero – Game Design Document

> Živý dokument. Když se něco změní, uprav ho tady, ne jen v hlavě.

## Vize (jedna věta)

Zažij první dny zombie apokalypsy v Československu, které nikdy nepadlo, v malém
městě a přežij, zatímco se nákaza šíří ulici po ulici kolem tebe a rozhlas hlásí,
že je všechno v pořádku.

### Tón: survival, zábavný, ale uvěřitelný

Realismus znamená, že pravidla světa dávají smysl a činy mají důsledky. Neznamená to
realistickou grafiku (ta zůstává low-poly podle `art-style.md`) ani simulaci kvůli simulaci.

- **Důsledky:** zranění, hlad, žízeň a únava omezují schopnosti, nejsou jen čísla.
  Smrt postavy není konec hry: hraješ dál za dalšího přeživšího bez věcí (rozhodnuto 2026-12-19,
  viz „Mapa, komunita a cesta“). Konec přijde, když dojdou lidé.
- **Nedostatek:** jídlo, léky a materiál docházejí, každý výlet ven je riziko a rozhodnutí.
- **Uvěřitelný svět:** lidé i zombie se chovají věrohodně, jejich pravidla jsou pevná
  a čitelná. Hráč chápe, proč ho něco chytilo.
- **Žádné herní berličky:** žádné šipky k cíli ve světě, ukazatele zombie přes zdi ani magické
  léčení. Hráč ví jen to, co vidí a slyší. (F1–F4 jsou ladicí nástroje, ne hra.)
- **Když se realismus bije se zábavou, vyhrává zábava.** Zábava ale vzniká z napětí
  a rozhodování, ne z odpouštění chyb.
- **Filtr realismu (rozhodnuto 2026-12-19):** realistická mechanika projde do hry, jen když
  splní všechny čtyři body: (1) vzniká z ní rozhodnutí, (2) dá se vyčíst ze signálu světa,
  (3) dá se tušit předem, (4) ztráta je skutečná, ale zasloužená. Cíl je balanc: realismus,
  radost z úspěchu a strach, že to člověk extra pokazí. Měřák, který jen hlídáš (hlad po
  minutách), filtrem neprojde.

### Svět: Československo, které nepadlo (rozhodnuto 2026-12-16)

- **Alternativní současnost:** socialismus v roce 1989 nepadl. Domy, ulice a tvoje adresa
  jsou dnešní (OSM, RÚIAN), ale obchody, nápisy, úřady, rozhlas a ekonomika jsou
  socialistické. Dnešní stavby se „převlékají“ (supermarket → samoobsluha Jednota).
- **Satira z kontrastu:** režim tvrdí, že je vše v pořádku, hráč vidí opak. Vtip je
  ve slovech světa (rozhlas, plakáty, nápisy), herní situace zůstávají vážné (pilíř 2).
- **Příběh vypráví svět, ne kampaň:** hlášení obecního rozhlasu se mění se stavem zóny
  („cvičení Civilní obrany“ → „poplašné zprávy nepřátelských vysílačů“ → ticho → dech
  v mikrofonu), k tomu plakáty, nápisy, tranzistorák. Šablony s dosazeným jménem města,
  takže fungují v každém městě.
- **Nedostatek je normál, ne apokalypsa:** samozřejmé místo je prázdné, chytré místo je
  plné. Obchody jsou vybrakované už před nákazou; zásoby jsou ve sklepech (zavařeniny),
  garážích kutilů, skladech za obchodem, na chatách a v krytech Civilní obrany.
  Kdo přemýšlí jako člověk té doby, najde víc.

### Tvoje město, tvůj dům

Pořadí (rozhodnuto 2026-12-16): pilot v Dobříši → **naše kurátorovaná města**
(postupně odemykaná: Dobříš → větší město → výřez velkoměsta) → v budoucnu **jakékoli
město** podle hráče, start u vlastní adresy, takže pozná svůj dům, ulici a hospodu za
rohem. Proto musí budovy sedět (půdorys, počet pater, typ podle RÚIAN). Naše města
vznikají stejnou pipeline, město je od začátku jen parametr. Velká města umožní
dlaždice, streaming, slučování budov a zjednodušená simulace daleko od hráče
(kamera shora ukazuje jen okolí). Low-poly k tomu dává výkonovou rezervu.
Velkoměsto nikdy celé, vždy výřez (čtvrť nebo pár čtvrtí).

**Odlišení:** Zombies Aren't Real a Infection Free Zone (skutečná města) jsou strategie,
kde velíš obraně shora. *Tam velíš městu. Tady jsi jeden člověk v něm.*

### Běh hry a výzvy

> Rozhodnuto 2026-12-19 (`/vize` Otevřený svět, komunita, proč se vracet): uzavřený běh
> na 1–2 hodiny a „smrt maže uložení“ z rána téhož dne neplatí. Hra je otevřená kampaň
> na mapě, hratelná X večerů sólo i v co-opu. Podrobně „Mapa, komunita a cesta“ níže.

- **Mapa = město + seed** (+ modifikátory: zima, start v noci, nákaza začne
  u tebe). Mapa končí odchodem z města (přežil kdo odjel), nebo když dojdou lidé.
- **Délka plyne z velikosti města:** malé několik herních dní, velké víc; herní den
  20–30 min (výchozí odhad, ladí se), jedna mapa = kampaň na pár večerů. Ukládá se
  průběžně, smrt uložení nemaže. Pilot 0.1.0 = první den.
- **Velikost mění charakter, ne jen délku:** malé město = nedostatek a málo úkrytů;
  velké = hustota, velké hordy, těžká evakuace (zácpy, mosty).
- **Výzvy jsou šablony nad skutečnými daty** (evakuace ze stadionu, přes řeku dřív,
  než padne most, přečkat tři fronty, léky z nemocnice). Kurátorovaná města dostanou
  ruční akcent (šablona + ruční úprava, jako interiéry v ADR 0004). Výzva je cesta ven
  z města, ne samostatný cíl vedle něj.
- Žádný nekonečný sandbox: každá mapa má konec (odchod z města) a obsah se drží
  v rozsahu sólo vývojáře.

#### Zážitek a výzva (rozhodnuto 2026-12-19, `/vize` Odlišení a zážitek)

- **Cílový pocit běhu je úleva a „dokázal jsem to“:** přežil jsem a sehnal, co jsme potřebovali,
  aspoň zčásti. Ne triumf. Částečný úspěch je pořád úspěch.
- **Výzva vzniká z rozhodnutí, tempa a ztráty, ne z vyšších čísel.** Měň tempo, ne obtížnost
  (napětí → vrchol → oddech, princip 16); vrchol se kvůli hráči nesnižuje.
- **Obrácená progrese:** hráč nesílí, město se hroutí. Začátek = den nula (zásob dost, nevíš, co
  se děje), střed = zóny padají, služby vypadávají, chodí se dál, konec = padlé město, fronty,
  evakuace. Vylepšuje se **domov** (barikády, agregát, zásoby), **parta** a **znalost hráče**,
  ne statistiky postavy ani strom výroby.
- **Potřeby zadává svět signály**, ne deník úkolů: opotřebení domova, příležitosti s časovým oknem
  z rozhlasu, později prosby přeživších. Hráč rozhoduje činem (Sylvester: slovesa jako volby).
- **Každý den přinese jednu změnu, která přepíše plán** (padlá zóna, výpadek služby, příležitost,
  fronta). Druhý den nesmí být kopie prvního.
- **Ukládání:** průběžné uložení stavu světa, smrt ho **nemaže** (hraješ za dalšího přeživšího).
  Stav světa se navrhne jednou pro uložení i pro synchronizaci co-opu. (Původní „ukládání jako
  FTL, smrt maže“ z rána 2026-12-19 zrušeno.)
- **Konec mapy je bilance se jmény, i při pádu:** kolik dní, kdo odjel a kdo zůstal (jménem, ne
  číslem), co hráč donesl domů („Naše věci“), kde a proč to skončilo. Žádné skóre.
- **Starty se odemykají činem, postava nesílí.** Start mění rozhodnutí, ne čísla (kde: panelák ×
  domek, centrum × okraj; kdo: konkrétní člověk; kdy: vypuknutí v noci, hráč v práci daleko od
  domova). Start za člověka používá stejný model jako přeživší. Starty přijdou až po cestě mezi
  mapami.
- **Náhoda ve prospěch hráče** (pád zombie o zeď apod.) smí vytvořit příležitost, viditelně ho
  zachránit nesmí; jinak se ztrácí „dokázal jsem to“ (princip 10).

#### Mapa, komunita a cesta (rozhodnuto 2026-12-19, `/vize` Otevřený svět, komunita, proč se vracet)

Proč se vracet: každý večer jde o konkrétní lidi, kteří ti můžou zemřít, a o cestu ven, kterou
si připravuješ sám. Odměna je člověk, světlo a úleva, ne body.

1. **Otevřený svět místo uzavřeného běhu.** Kampaň na X večerů, sólo i co-op. Hra moc neodpouští,
   jde o kreativitu přežití.
2. **Mapy = města seřazená podle obtížnosti.** Jedna mapa je kampaň na pár večerů. Těžší mapa
   přináší nové hrozby (víc nákazy, méně zásob, nepřátelští lidé, zima, delší noc), ne vyšší
   čísla (princip 16).
3. **Cíl mapy: dostat se z města živý.** Odchod si komunita připraví sama (autobus, koridor přes
   rádio) a spustí ho, kdy chce. Pevný termín není, ale město každý den houstne (šíření,
   nezachránění se proměňují). Počet zachráněných je důsledek, ne skóre: samotné číslo hráče
   nemotivuje.
4. **Ve městě je konečný počet přeživších.** Každý je výzva, schopnost, život navíc i cena.
   Najdeš je podle signálů světa (světlo v okně, rádio, nápis). Jméno a schopnost otevírají
   možnost (mechanik = generátor a autobus, doktorka = kousnutí, kluk z paneláku = zadní cesty,
   vysílačka = koridor). Cena: hlad, hluk, panika.
5. **Smrt:** hraješ dál za dalšího přeživšího bez věcí. Stará postava je zombie s tvými věcmi,
   silnější díky okolnostem (čerstvá, bunda, helma). Poznáš ji podle místa pádu a stop (telefon,
   baterka), ne podle značky; minimapa zombie nikdy neukazuje (rozhodnutí 2026-12-18). Když
   dojdou lidi, mapa končí.
6. **Malá komunita, domov nikdy úplně bezpečný.** Panika má stupně (klid → neklid → nahlas →
   výbuch), čitelné příčiny a lék, který něco stojí. Potřeby se řeší po dnech: společná spíž,
   jedna osobní starost na člověka, nejvýš 1 problém komunity za den (režisér tempa). Lidé dělají
   role sami, bez menu. Doma hráč stráví nejvýš asi pětinu večera; komunita nesmí být honění
   za tím, aby byli všichni klidní.
7. **Tvrdé volby:** smíš člověka nevzít, vyhnat i zabít. Zabití je obyčejný útok (sloveso jako
   volba), žádný dialog. Následky poznáš z chování lidí (bojí se, nechtějí ven, odejdou, nový se
   nepřidá), žádný ukazatel karmy. První verze má jen 2 reakce: „bojí se“ a „odejde“. Potřeba
   člověka je nabídka, ne povinnost.
8. **Nákaza přeživších:** kousnutí → proměna po hodinách s viditelnými příznaky (kašel, horečka,
   slabost). Volby: zabít hned, zavřít do sklepa a čekat, vyhnat. Komunita odliší nutné zabití
   od krutosti. Totéž platí pro hráče (odpočet → hraješ za dalšího).
9. **Cesta mezi mapami:** jedou lidé, kteří se vejdou do odvozu (omezená místa), věci zůstanou.
   Postavy se přenášejí se jménem, schopností, krátkou historií, vztahy a jizvami. Mezi mapami
   se nezlepšují ve statistikách, jen mění (jizvy, strachy, vazby). Jednu schopnost navíc
   dostane jen **X vybraných postav** (laditelné, návrh 1–2). Když umřou všichni, cesta končí;
   zůstane bilance se jmény a odemčené starty.
10. **Schopnost vyplyne z role na mapě** (výpravy → plížení, hlídky → míření, ošetřování → první
    pomoc). Jsou to malé osobní cíle postav, které hráč plní tím, komu dá jakou práci. Ukazují
    se ve světě a v bilanci, ne v deníku úkolů.
11. **Každá mechanika projde filtrem realismu** (viz „Tón“).
12. **Žádné body ani XP za kreativitu.** Odměna je člověk, světlo, úleva. Na konci se ukáže, kdo
    odjel a kdo zůstal.

Opora v knihách: Sylvester (vnitřní motivace se odměnami vytlačuje, slovesa jako volby, labeling),
This War of Mine (postavy jako lidé, nejednoznačné volby), principy 1, 9, 13, 16, 17, 18, 19.
Varování Darkwoodu před scope platí: komunita i cesta přijdou až po co-opu a po ověření, že
první mapa baví.

### Svět jako sada nástrojů (simulace, ne skript)

Hráč řeší problémy tím, co svět reálně nabízí, a hra mu v tom nebrání. Na jednu
situaci má být víc řešení (zablokovat dveře skříní, zatlouct je, utéct oknem,
odlákat hlukem) a hráč nad nimi přemýšlí.

- **Bohaté interiéry:** byty a obchody jsou plné low-poly věcí, ne prázdné krabice.
  Do 0.1.0 greybox kvádry, potom pár parametrických generátorů nábytku a drobností.
- **Vzít jde, co člověk unese.** Kam se věc dostane, určí její velikost a hmotnost:
  malá → batoh (sloty), velká (židle, televize) → jen do rukou a jen jedna, zpomalí
  tě; těžká (skříň, lednice) → jde jen tlačit nebo táhnout.
- **Užitek plyne z fyzikálních vlastností**, ne z ruční nálepky: boj, barikáda i hluk
  se počítají z hmotnosti, materiálu a tvaru. Vzít jde skoro všechno, ale k boji
  nebo do barikády se hodí jen málo věcí (polštář nic, skříň před dveřmi hodně).
- **Barikády ze světa:** odtlačit nábytek před dveře, zatlouct okna, zablokovat
  průchod. Hra nemá „povolená místa“ pro barikádu, platí fyzika a výdrž.
- Při sporu se zábavou vyhrává zábava (viz Tón): žádné počítání kil v tabulce.

### Živý svět (rozhodnuto 2026-12-18)

Hra má působit živě hratelností a okolím, ne grafikou (ta zůstává low-poly). Živost
dělá hráčova hlava z jednoduchého chování s viditelným ohlasem (principy 13 a 17).

- **Zombie jsou těla, ne roboti.** Rychlá zombie v ostré zatáčce nebo v hloučku občas
  narazí do zdi či rohu a svalí se. Je to náhoda podle pohybu, hráč ji nenaplánuje.
  Pád je slyšet. Mezi mnoha zombiemi to není groteska, ale věrohodný pohyb.
- **Zvuky zombie dráždí a podráždění se sčítá:** první zvuk = trhne hlavou a zarazí se,
  druhý brzy potom = prudce se otočí a jde ke zdroji rychleji.
- **Zombie reagují na sebe, jen na nejbližší sousedku:** běžící strhne sousedku (jen jednu),
  zakopnou o padlou, podrážděně se odstrčí. Řev se neřetězí (žádná lavina).
- **Okolí reaguje levně a čitelně:** alarm auta, pes, obecní rozhlas, každý s jedním
  spouštěčem (alarm spustí třeba padlá zombie).
- Pořád platí pilíř 2: zombie jsou **agresivní, ne chytré**. Nebezpečí dělá počet,
  rychlost a tělo. Chytrost má jen člověk (přeživší po 0.2.0).

### Fantazie hráče (rozhodnuto 2026-12-18)

Zombie nejsou maso na kácení, ale skutečná hrozba. Přežiješ tím, že je čteš (slyšíš, vidíš,
předvídáš), ne tím, že je kosíš. Boj je nouzové řešení, které stojí zdraví, zbraň a hluk.

- Smrt musí jít vysvětlit: „byla to moje chyba, slyšela mě“, ne „to bylo nefér“.
- Měřítko v playtestu: hráč se boji sám vyhýbá a v záznamu pokusů je víc útěků a schování než zabití.
- Novost hledáme v kombinaci (skutečné české město, nákaza jako hodiny a zombie jako těla),
  ne v mechanikách vymyšlených kvůli tomu, aby byly nové.

## Design pilíře

Každá funkce musí podporovat aspoň jeden pilíř. Když nepodporuje žádný, nedělá se.

1. **Šíření je hodiny hry.** Svět se mění v reálném čase: nejdřív to vypadá jako
   běžný den, pak zprávy, policie, evakuace, padající čtvrti. Hráč vidí, jak se
   to blíží.
2. **Rychlí infikovaní = strach z hluku.** Zombie jsou rychlé a agresivní,
   bojovat s víc než jednou je sebevražda. Hlavní nástroje jsou skrývání,
   ticho, útěk a barikády.
3. **Domov, který si vybojuješ.** Nestavíš z ničeho – zabereš existující byt,
   dům nebo obchod, zatlučeš okna, posuneš skříně, zapojíš agregát.
4. **Známé místo.** Paneláky, trafika, nádraží, hospoda, chatová oblast.
   Hráč z Česka to pozná, cizinec to vnímá jako svěží prostředí. Každá hra se
   odehrává ve **výřezu skutečného českého města** (půdorysy budov a ulice
   z OpenStreetMap, první město Dobříš; skutečné lokace podle OSM / RÚIAN), takže místa jsou reálná a náhodné je
   jen to, kam hráče seed zasadí.

## Hlavní smyčka

```
Průzkum → Loot → Návrat domů → Barikády / výroba → Přežít noc → (nákaza postoupí) → znovu
```

- **Průzkum:** vybíráš, kam jít. Čím dál od domova a čím později, tím víc
  infikovaných.
- **Loot:** jídlo, voda, léky, nářadí, materiál na barikády. Důvody jít ven: „Proč jít ven“.
- **Domov:** barikádování existujících budov, sklad, spaní.
- **Noc:** infikovaní jsou aktivnější, slyší víc.

## Začátek hry

Záměr režiséra (2026-12-16, upraveno týž den v diskuzi `/vize` „Proč vůbec jít ven?“):

- Hra začne **venku za běžného dne**, pár ulic od domova (pilot 200–300 m). Hráč ví,
  kde bydlí, a jediný cíl je **dostat se domů** (v krizi se lidé nejdřív snaží domů).
  Hra ho tam nenutí: může zalézt do nejbližší budovy a opevnit ji.
- Místo šipky má **papírovou mapu** výřezu (domov zakroužkovaný, později i místo evakuace) a malou
  **minimapu** nejbližšího okolí. Obě ukazují vlastní polohu a názvy ulic, protože postava své město
  zná a hráč ne. Nikdy neukazují zombie, zóny, frontu nákazy ani čas (rozhodnuto 2026-12-16,
  upraveno 2026-12-18 po playtestu: hráč se bez polohy nezorientoval).
- Svět během pár minut **eskaluje** (pilíř 1): sirény, lidé utíkají, první proměna.
  Zprávy přicházejí venku (rozhlas, lidé, sirény), ne z televize.
- Byt (panelák nebo rodinný dům podle seedu) **není vybavený jako ve skutečnosti**, ale má
  **pár věcí, kterými se dá bránit** (např. kuchyňský nůž, pánev). Lepší věci jsou venku.
- Zařazení: byt s interiéry (0.0.5), vybavení bytu s lootem (0.0.6), start venku
  s eskalací 0.0.10. Obrana předměty: `design/obrana.md`.

## Proč jít ven (domov je základna, ne konec)

Sedět za barikádou a čekat musí být špatné rozhodnutí. Hráče ven žene tlak i tah:

- **Domov se opotřebovává**, protože služby přestanou obsluhovat lidé:
  - **proud** padá čtvrť po čtvrti, jak padají zóny (lednice, světlo, čerpadla, zprávy);
    **agregát** ho vrátí, ale je hlučný,
  - **voda** dojde nejdřív v horních patrech paneláku (čerpadla na proud), pak i dole:
    vysoké patro je bezpečné, ale bez vody,
  - **barikády** se ničí, ale jen když hluk nebo světlo přiláká zombie.
  Každé opotřebení má viditelný signál (kape kohoutek, blikají světla, rádio) a vede
  k rozhodnutí, ne k povinnosti.
- **Svět nabízí a bere:** příležitosti s časovým oknem (nevyrabovaná lékárna, agregát
  v garáži, evakuační autobus ve 14:00). Když zóna padne, příležitost zmizí; blízké
  zásoby docházejí, takže se chodí dál.
- **Horda je fronta nákazy:** infikovaní z padlé zóny táhnou dál a jednou projdou tvou
  ulicí, hluk je strhává a horda roste. Hráč ji vidí přicházet a **přečkává a přelstí**
  (ticho, tma, odlákání, zablokované schodiště, přesun). Boj je až poslední možnost.
- **Finále:** průchod poslední fronty, pak evakuace nebo útěk z města. Čas a místo evakuace
  zná hráč od eskalace (rozhlas) a může s nimi plánovat. Kdo ji nestihne, hraje dál
  v padlém městě (rozhodnuto 2026-12-16).
- **Rytmus:** den venku → večer návrat → noc obrany → ráno, co došlo a co se změnilo.
  V pilotu jedna výprava a jedna noc; fronta projde v noci a je vrcholem běhu.
- Hlad a žízeň jsou pomalé pozadí, ne hlavní důvod jít ven. V pilotu jen žízeň, navázaná
  na výpadek vody.
- Zbraně (i palné, po 0.1.0) jsou vzácné a hlasité: koupí čas, hordu nevyřeší.

## Šíření nákazy (core systém)

- Město je rozdělené na **zóny**. V pilotu mřížka 2 × 2 (po ~200 m) nad
  výřezem, místo vypuknutí nákazy určuje seed (obvykle okraj mapy). Zóny podle
  ulic a čtvrtí až po pilotu.
- Každá zóna má stav: `klid → nervozita → chaos → padlá`.
- Nákaza se šíří mezi sousedními zónami podle hustoty obyvatel a času.
- Stav zóny ovlivňuje: počet infikovaných, NPC (utíkají / rabují),
  dostupnost lootu, události (policejní zátarasy, evakuační bod, požár).
- Rychlost šíření je hlavní knoflík obtížnosti.

## Boj a kosení

Záměr režiséra (2026-12-16):

- Bránit se jde čímkoliv po ruce, ale obrana je **nouzová** (pilíř 2): v otevřeném prostoru je
  víc než jedna zombie vždy sebevražda. Rána míří do hlavy, trupu nebo nohou (viz `design/obrana.md`).
- **Kosení zombií je odměna, kterou si hráč vybojuje**, ne výchozí stav: přípravou, výbavou
  a hlavně **místem**. V úzkém místě (dveře, okno, schody, plot, barikáda) lezou zombie po jedné
  a hráč zvládne celou vlnu.
- Kosení má cenu: hluk boje přivolá další, vlna roste, barikáda slábne a nakonec je potřeba utéct.
  Strach zůstává.
- V pilotu se kosení jako cíl nedělá (pilot ověřuje útěk a schovávání). Dovednosti, lepší zbraně
  a obtížnost jsou v `napady.md`.

## Infikovaní

- **Smysly:** sluch (hluk = hlavní spouštěč), zrak (kužel, horší v noci).
- **Stavy:** bloudí → slyšel něco (jde zkontrolovat) → vidí cíl (sprint) → útok.
- Rychlejší než hráč při sprintu na krátkou dobu, ale rychle ztrácejí stopu,
  když nevidí ani neslyší.
- Bouchají do barikád; barikády mají výdrž.
- **Tělo a nálada:** občas upadnou o zeď nebo roh, zvuky je dráždí (podráždění se
  sčítá), strhávají a odstrkují nejbližší sousedku. Viz „Živý svět“.

## Hráč

- Pohyb: chůze, sprint (stamina), plížení (tišší). Od 0.0.3e navíc vytrvalý běh
  (viz Pohyb a útěk). Sprint i plížení se drží
  (Shift, Ctrl), plížení má přednost.
- **Stamina** 100: sprint ubírá 25/s, obnova 15/s s prodlevou 1 s, po vyčerpání
  se sprint zamkne, dokud stamina nevystoupá na 30. Plížení je náročné: ubírá
  3/s, při něm se stamina neobnovuje a po vyčerpání se zamkne do 30 – hráč musí
  střídat plížení a odpočinek (skrýš). Všechno jsou `@export` hodnoty k ladění.
- **Hluk** se vysílá po jednotlivých krocích (`Events.noise_emitted`):
  ve stoje 0 m, plížení 2 m (krok každých ~0,8 s), chůze 8 m (~0,55 s),
  sprint 18 m (~0,32 s). V co-opu přibude hlas (viz Co-op).
- Potřeby (pilot): žízeň, stamina, zranění. Hlad v pilotu není (za 20 minut se neprojeví),
  přijde s běhy na víc dní. Později: spánek, léčení, další zranění.
- **Chycení a smrt** (rozhodnuto 2026-12-16, upraveno 2026-12-17, `design/rvacka_pri_chyceni.md`):
  chycení = **rvačka**. Kdo se vytrhne (dech) nebo se vyprostí ranou (předmět), utíká dál. První
  neúspěch = rána přes oblečení, hráč je **zraněný** do konce běhu (o 10 % pomalejší, hlasitější,
  vidět na postavě), nenakazí se. Druhý neúspěch nebo chycení druhou zombií během rvačky =
  **kousnutí** a běh končí (u hráče bez odpočtu proměny, jen obrazem). Žádný ukazatel zdraví, v pilotu žádné léčení. Pravidlo světa
  „kousnutý se promění“ platí pro hráče stejně jako pro všechny ostatní.
- Inventář: **slotový**, 8 slotů v pilotu (rozhodnuto 2026-12-16). Batoh váhu nesčítá;
  velká věc jde jen do rukou a zpomalí, těžká jen tlačit (viz Svět jako sada nástrojů).

## Pohyb a útěk

Záměr režiséra (2026-12-16, diskuze `/vize` o přirozeném pohybu):

- **Novinka hry: útěk je souboj prostředí s tělem zombie.** Neutíká se rychlostí, ale
  rytmem a místem: ploty, auta, dveře, úzké průchody. Zombie je rychlá na rovině, ale
  její tělo má setrvačnost a na překážkách platí.
- **Zombie, která hráče vidí, je agresivní, ne chytrá.** Jde nejkratší cestou, překážku
  přeleze (neobchází ji), nefintuje. Předbíhání ve směru hráčova běhu zůstává (instinkt).
  Když hráče ztratí, hledá vytrvale.
- **Tělo zombie je čitelné:** setrvačnost a přeběhnutí v zatáčce, ohlášený výpad, po přelezení
  riziko pádu (asi 1 s), buší do zavřených dveří, kulhá po zásahu do nohou.
- **Hráč reaguje okamžitě** (rozjezd i zastavení zhruba za 0,1 s). Realismus a únava se
  projeví na akcích (míření, přeskok, odstrčení), ne na ovládání.
- **Tři rychlosti:** chůze (3,5 m/s, hluk 8 m), běh (~4,5 m/s, ~12 m, vytrvalý),
  sprint (6,5 m/s, 18 m, krátký a drahý). Honička má trvat 20–60 s.
- **Kontextové akce:** přeskok nízké překážky (zvýrazněná hrana, jen v pohybu k ní, stojí hluk,
  staminu a chvilku zranitelnosti), zabouchnutí dveří, odstrčení ramenem v běhu a sprintu.
- **Filtr na nápady k pohybu:** akce musí být reálná a zároveň pomáhat útěku nebo schovávání.
- Animace, motion matching, IK a ragdoll se v pilotu nedělají. Z izometrie se čte hlavně dráha
  těla a do 0.1.0 platí greybox.

## Pohled a styl

- Izometrická / top-down 3D kamera, low-poly, flat barvy z jedné palety.
- Kamera se otáčí po 90° (Q / R) s plynulým přechodem (~0,25 s), zoom kolečkem
  myši. Pohyb sleduje aktuální (animované) natočení kamery, další krok se přijme
  až po dokončení předchozího.
- F3 zapíná debug: prstenec hluku při každém kroku a pruh staminy.
- Zdi mezi kamerou a hráčem se proříznou výřezem (dithering shader) a patra
  nad hráčem se skryjí, aby hráč nikdy neztratil postavu z pohledu.
- Viz [`art-style.md`](art-style.md).

### Co hráč vidí a slyší (rozhodnuto 2026-12-16)

Kamera je shora, ale hráč ví jen to, co by věděla jeho postava (viz Tón).

- **Svět je vidět vždy a celý:** ulice, terén a budovy zvenku. Žádná mlha, žádné ztmavení.
- **Do budov vidět není.** Místnost se ukáže, až když v ní postava je.
- **Postavy (zombie, lidé) jsou vidět jen v zorném poli:** před postavou a periferně po
  stranách, s volným výhledem. Za zády hráč nevidí nic, i když tam zombie jsou. Uprostřed
  náměstí vidí, co má před sebou a vedle sebe, ne to, co se k němu blíží zezadu.
- **Pohled jde za myší, pohyb je na klávesách.** Ohlédnout se je rozhodnutí, které něco
  stojí: dokud se hráč dívá za sebe, nevidí, kam běží, a běží pomaleji.
- **Co není vidět, jde slyšet.** Zvuk je druhá polovina vnímání: kroky, zombie, bouchání,
  sirény. V pilotu zástupné syntetické zvuky, finální až ve vertical slice.
- Platí stejné pravidlo jako pro zombie: zorné pole, dosah, zeď v cestě, v noci kratší dohled.
- **Otevřené (2026-12-18):** playtest 0.1.0 porovná naslepo zorné pole a normální
  viditelnost (zombie za rohem jen jako tmavá silueta, špatně čitelná, ne černá).
  Do verdiktu platí zorné pole.

## Mapa a seed

- Každá hra má **seed** (např. `CZ-4F9K2`), který je vidět a jde zadat.
  Stejný seed = stejná mapa, takže jde chyby reprodukovat a testovat.
- Seed určuje **výřez města, interiéry, loot a průběh nákazy**. Exteriéry
  (půdorysy, ulice) jsou z reálných dat.
- Pilot: výřez ~400 × 400 m. Dlouhodobá vize jsou velké mapy, proto se mapa
  dělí na dlaždice od začátku.
- Okraj výřezu je **karanténní uzávěra** (zátarasy, za nimi město jen jako kulisa). Vysvětluje,
  proč nejde prostě odejít pěšky, a dává směr evakuaci (rozhodnuto 2026-12-16).
- Do **každé** budovy jde vstoupit, ale některé dveře jsou zamčené (v paneláku většina
  bytů) a jdou **vypáčit s hlukem**, který přitahuje zombie. Viz
  [budovy-a-interiery.md](design/budovy-a-interiery.md). Interiér má obecnou šablonu, typové šablony
  (panelák, rodinný dům, obchod / trafika, hospoda) ji později přepisují, ruční
  šablona má vždy přednost před generátorem.
- Interiér se vytváří jen v okolí hráče. Cíl je 60 FPS na středním počítači.
- Podrobnosti: [ADR 0003](decisions/0003-proceduralni-mesto-z-osm.md),
  [ADR 0004](decisions/0004-generovani-interioru.md).

## Co-op (cíl verze 0.2.0)

- Pilot (0.0.x → 0.1.0) je single-player, ale kód se píše co-op friendly: vstup
  přes akce, hluk přes `Events`, hráč není globální singleton.
- 0.2.0: **2 až 4 hráči**, autoritativní host (listen server) řídí zombie, zóny
  a loot, klienti posílají vstup. Mapa se nesynchronizuje, každý ji vygeneruje
  ze sdíleného seedu. Synchronizují se hráči, zombie, dveře, barikády a loot.
- Připojení: ENet pro vývoj a LAN, **Steam networking** pro skutečné hraní.
- **Hlasový chat** s push-to-talk (mikrofon se nezapne bez něj). Hlasitost určuje
  poloměr hluku (orientačně šepot 3 m, řeč 10 m, křik 25 m).
- Smrt: bez oživení. Mrtvý hráč převezme NPC přeživšího z party, pokud nějaký zbývá,
  jinak sleduje spoluhráče. Hra končí, když padne celá parta (změna 2026-12-16).
- Podmínka: 0.2.0 se dělá, jen když playtest 0.1.0 řekne „pokračovat“.
- Podrobnosti: [ADR 0006](decisions/0006-co-op.md).

## Přeživší (první verze před co-opem 0.2.0, parta a komunita po něm)

Rozhodnuto v diskuzi `/vize` (2026-12-16), upraveno 2026-12-19 (viz „Mapa, komunita a cesta“).
Hra jde hrát sólo i v co-opu.

- **První verze (0.1.x, před co-opem):** zabarikádovaní lidé ve městě = životy navíc + jedna
  schopnost; po smrti hraješ za dalšího, stará postava je zombie s tvými věcmi.
- **Později (po 0.2.0):** parta, povely a komunita podle bodů níže.

- **Parta = hráči + NPC přeživší, nejvýš 4.** Sólo hráč si vezme 2–3 přeživší, čtyři
  hráči nikoho. Obtížnost se ladí podle velikosti party, ne podle počtu hráčů.
- **Přeživší jsou konkrétní lidé** (věk, kondice, zkušenost). Hbití chodí na výpravy,
  starší nebo slabší zůstávají doma. Každý má hodnotu i cenu, nikdo není jen přítěž.
- **Přepínání postav v reálném čase**, postavy bez hráče dělají jen to, co jim řekneš
  (vzor Shadow Tactics / Commandos): následuj (kopíruje plížení i chůzi), čekej /
  schovej se, prohledej místnost, hlídej. Boj samy nezačínají, při odhalení utečou
  k hráči nebo se schovají.
- **Smrt v sólu:** hraješ dál za dalšího člena party, konec je, když padne celá parta.
- **Role doma jen nad systémy, které má i hráč:** hlídka, opravy barikád, jídlo a voda;
  léčení až se zraněním. Žádné systémy jen pro NPC.
- **Riziko přeživšího:** hluk (panika, kašel), spotřeba zásob, vlastní hlava (nesouhlasí,
  odejde, ukradne). Kousnutí = proměna po hodinách s viditelnými příznaky (kašel, horečka,
  slabost); volba zabít, zavřít, vyhnat (změněno 2026-12-19, dřív proměna ~15 s).
- **Tón:** žádné děti jako oběti; zranitelní lidé mají vždy co nabídnout.
- Samostatní parťáci (vzor Dragon Age) ne: ve hře o plížení každá chyba AI zabije partu.

## Co NEDĚLÁME (scope)

- Žádný obří svět v pilotu – jeden výřez města o pevné velikosti (~400 × 400 m)
  se seedem. Velké mapy jsou vize, ne pilot.
- Žádná generativní AI na viditelné assety (ADR 0002). „Generované“ v tomto
  GDD znamená procedurální algoritmus se seedem, ne AI.
- Žádné volné stavění od základů – jen barikády a úpravy existujících budov.
- Žádný multiplayer v pilotu. Co-op je cíl verze 0.2.0, ne až 1.0.
- Žádné vozidla v pilotu.
- Žádná lineární příběhová kampaň s dialogy a scénami: příběh vypráví svět a rozhlas
  (rozhodnuto 2026-12-16).
- Žádný hlad, výroba ani léčení v pilotu (rozhodnuto 2026-12-16): věci se nacházejí hotové,
  zranění se nedá vyléčit.
- Žádný deník úkolů (questy) a žádná trvalá vylepšení hráčovy postavy (rozhodnuto
  2026-12-19): potřeby zadává svět. Postavy mezi mapami jen mění (jizvy, strachy, vazby),
  jednu schopnost navíc dostane jen X vybraných. Odemykají se starty.
- Žádné body, XP ani skóre za kreativitu a žádný ukazatel karmy (rozhodnuto 2026-12-19):
  odměna je člověk, světlo, úleva; následky voleb se čtou z chování lidí.
- Žádné úrovně a statistiky přeživších ani výběr schopnosti z menu (rozhodnuto 2026-12-19).

## Pilot (0.0.x → 0.1.0) – na co odpovídá

> **Je zábavné utíkat před rychlou zombií, schovávat se a vracet se domů s lootem?**

Rozsah pilotu je v [`roadmap.md`](roadmap.md).
