# Výtah: Game Anim – Video Game Animation Explained

- **Kniha:** Jonathan Cooper, *Game Anim: Video Game Animation Explained*, 2. vydání (CRC Press, 2021)
- **Zdrojový text:** `knowledge/game-anim/` (mimo git, převedeno pypdf, obrázky chybí)
- **Zpracované kapitoly:** A: 4, 5, 9, 13 (2026-12-18)
- **Zaměření:** animace postav a zombie podle `docs/design/animace.md` (přechody a navazování,
  pohybové cykly, reakce na zásah, odezva proti plynulosti, procedurální vrstvy)
- Čísla pravidel v textu odkazují na `docs/design/animace.md`. Návrhy jsou návrhy: přednost má
  specifikace, GDD a `docs/decisions/`.

---

## 4. The Five Fundamentals of Game Animation

Zdroj: `knowledge/game-anim/07-chapter-4-the-five-fundamentals-of-game-animation.md`

**Hlavní myšlenky**

- **Pět základů herní animace** doplňuje 12 klasických principů (psaných pro lineární film): pocit
  (feel), plynulost (fluidity), čitelnost (readability), kontext (context), elegance systému (elegance).
- **Pocit:** každý snímek, kdy klip nejde přerušit, bere hráči rozhodování. Odezva co nejrychlejší;
  těžké akce smějí být pomalejší, útoky nepřítele dost pomalé na reakci. Při sporu „gameplay wins“.
  Sílu prodává dojezd a výdrž v póze, přehnaná reakce zasaženého, hit-stop a stopa švihu. Pomalou akci
  zachrání, když *část* těla zareaguje hned.
- **Plynulost:** šev mezi klipy nesmí být vidět (blend, krátké přechody, smyčky bez švu, dosednutí).
  U smyčky nestačí shoda prvního a posledního snímku, musí sedět i hybnost (směr a rychlost křivky
  každé kosti). Přechod do smyčky se staví přímo nad cílovou smyčkou.
- **Dosednutí (settle):** části těla nedorazí do koncové pózy ve stejném snímku (kořen → hlava →
  končetiny, malé přestřelení, ne ochablé). Dlouhý dojezd jde spojit s odezvou přes rámec přerušení
  (abort frame): od určitého snímku smí nový vstup klip ukončit.
- **Čitelnost:** pohyb neležet v jedné ose, výrazné linie akce, kontrastní pózy. Švih se čte z každého
  úhlu, bodnutí ne. Malá postava na obrazovce potřebuje větší pohyb, než je skutečný.
- **Kontext:** klipy pro mnoho NPC jsou obecnější, odlišují se po skupinách. Ve smyčce nesmí vyčnívat
  jeden krok, osobitost patří do přerušovačů smyčky (cycle breakers) a aditivních vrstev.
- **Elegance:** systém co nejjednodušší (znovupoužití, vrstvení, úpravy za běhu), standardizované
  rozměry světa (výška překážek), úsilí tam, kde je jádro hry.
- Mimo nás: přeskakování cutscén, zpoždění televizorů, plošinovková setrvačnost, brnění a kostýmy.

**Pro Z Day Zero**

*Odezva proti plynulosti*
- Kniha **podporuje pravidla 3 a 46** i hranici z dodatku 11 (boj začíná hned, plynulost přechodem
  z aktuální pózy) a princip 4.
- **Pravidlo 28 (výpad 60/40)** = útok nepřítele dost pomalý, aby šel vidět. Ověřit, že přikrčení a
  zvednuté ruce jsou čitelné před hranicí ~1,5 m (princip 24).
- **Rámec přerušení pro `swing`, `kick`, `shove`:** značka konce logické fáze; dojezd za ní hraje jen
  bez nového vstupu, jinak přechod z aktuální pózy do `tune_oneshot_blend` (36, 46). Napětí mezi 2 a 48
  se tím vyřeší: dojezd je vizuální vrstva horní poloviny (1, 51), postavu nikdy nedrží. Dojezd po
  kopnutí (34) zůstává jako cena.
- **Část těla odpoví hned:** při útěku hlava a trup ke směru kláves dřív než tělo (43, P2 trup k myši);
  u zombie hlava míří na cíl dřív, než se otočí tělo (princip 13).

*Navazování a cykly*
- **Doplnit 39 a 49:** na švu musí sedět i rychlost. `check_characters.py` má porovnat i úhlovou
  rychlost kosti mezi prvními a posledními dvěma snímky (tolerance jako parametr nástroje).
- **Kritérium 9 rozšířit** o skok úhlové rychlosti mezi snímky (najde zlom hybnosti, který skok
  v póze neodhalí).
- **Pravidlo 49:** styčné pózy konce zapotácení a výpadu brát v generátoru přímo ze snímku cílového
  pohybového klipu, ne ručně.
- Pravidlo 47 kniha podporuje. Zhoupnutí trupu při zastavení (43) je levná náhrada drahých klipů
  start/stop a stačí.

*Dosednutí: pád, vstávání*
- **`tune_fall_settle_time` (12)** jako postupné dosednutí: pánev s malým odrazem, pak hlava, pak ruce.
- **Konec vstávání = začátek idle (49):** ruce a hlava dorazí o 1–3 snímky později, koncový snímek
  ale pózu idle splní přesně. Přesah malý (vstávání 0,3 s).
- Generátor hlídá, že `getup_*` vrátí pánev nad počátek (13, 16).

*Čitelnost shora*
- Shora se zkracuje předklon a záklon; čte se změna siluety (natažené ruce, tělo na zemi, otočení
  trupu). Pravidlo 11 je správná volba.
- **Pravidlo 20:** ohnutí od rány doplnit o natočení trupu kolem svislé osy od rány
  (např. `tune_react_twist_share`), ověřit kritériem 1.
- `swing` je oblouk a čte se; `kick` je bodnutí a potřebuje rotaci pánve a oblouk.
- Amplitudy (`tune_flinch_max`, `tune_react_head_gain`, zapotácení) ladit **při nejvzdálenějším
  zoomu hry**, ne v náhledu.

*Kontext a opakování*
- Pravidlo 38 (pohyb podle typu) sedí. Varování k 39: výrazný prvek v cyklu („cuknutí hlavy“) se
  opakuje každé 3 s a prozradí rytmus; patří do událostí (44) a šumu (42).
- **Pravidlo 44 doplnit i pro `idle`** (přešlápnutí, cuknutí ramenem), zombie bez podnětu bude často stát.
- Hráč si zaslouží víc detailu než zombie (podporuje pořadí P1b).

*Elegance a rozsah*
- Podporuje sekci 8 (dva směry pádu + dotočení, procedurální reakce, jedna kostra).
- Pro `vault`/`climb` standardizovat výšku překážek a oken v plánu úrovně i generátoru.

**Kandidáti do principů**
- Šev mezi klipy a na konci smyčky je neviditelný, jen když sedí póza i rychlost každé kosti;
  osobitost patří do občasných přerušovačů a vrstev, ne do kroku.
- Shora se čte změna siluety, ne předklon a záklon; amplituda se ladí při nejvzdálenějším zoomu.

---

## 5. What You Need to Know

Zdroj: `knowledge/game-anim/08-chapter-5-what-you-need-to-know.md`

**Hlavní myšlenky**
- **Tři druhy animací:** cyklus (cycle), lineární akce (linear action, hráč se zavazuje, vstup
  rychlým přechodem) a přechod (transition, jen zjemňuje přesun váhy, hlavně pro velké týmy).
- **Bezešvý cyklus:** kromě stejné pózy musí sedět rychlost a tečny křivek všech kostí; části těla
  nedorazí do pózy ve stejném snímku (overlap); žádné gesto nesmí ze smyčky vyčnívat.
- **Animace = čísla na kostech:** prolnutí (crossfade), aditivní vrstva (additive, vyžaduje odečtení
  referenční pózy), maska kostí (partial), plynulé rozložení váhy po řetězu (feather blend).
- **Klip na místě posouvaný kódem klouže nohama**, když rychlost nesedí na klip; u nepřátel to je
  vidět nejvíc. Konec klipu otočený proti kolizi = cuknutí.
- **IK za běhu je drahé**, jen kde je nutné a u důležitých postav.
- **Skládání za běhu:** stavový automat, parametrický blend, částečné a aditivní vrstvy. Součet
  aditivních vrstev může ohnout kost přes meze. Fyzika navrch maskuje švy přechodů.
- **Look-at** se přidává navrch, hlava vede a tělo následuje. Změna rozhodnutí AI musí být vidět na
  těle: „The job of AI is not to be smart, but to be entertaining.“

**Pro Z Day Zero**
- **Šev smyček (39, 49):** rozšířit kontrolu o shodu rychlosti (rozdíl 0→1 proti N−1→N), v generátoru
  přesadit konec cyklu hlavy a paží o pár snímků. Varianty kroků v cyklu (39) držet malé.
- **Pohyb podle rychlosti (30, 47, 48):** kdyby se místo přepínání použil `AnimationNodeBlendSpace1D`
  se `sync`, synchronizuje se podle normalizovaného času; funguje jen při **stejném počtu kroků**
  v `walk`/`shamble`/`run` jednoho typu. Buď sjednotit počet kroků, nebo navazovat podle značek
  dopadu (47). Rozhodnout a zapsat do logu.
- **Klouzání nohou zombie změřit:** riziko zvyšuje `tune_anim_tempo_jitter` (41), `tune_anim_speed_smooth`
  (50) i změny rychlostí v `exp/boj`. Obecné měření klouzání chodidla (jako v 26, ≤ 0,15 m na krok)
  pro všechny pohybové klipy; referenční rychlost klipu ukládat jako data.
- **Pravidlo 16** (natočení modelu zpět na konci vstávání) kniha podporuje. Ověřit, že `stagger_*`
  nemá posun kořene, který by se sečetl s odhozem z logiky (26).
- **Horní polovina (31, 35): feather blend** dvěma `Blend2` (`spine` ~0,4, `chest`, ruce, hlava 1,0),
  návrh `tune_upper_feather`.
- **Součet vrstev má strop (20–22, 42, 43, 51):** omezit celkovou přidanou rotaci na kost, skládat
  v kvaternionech / `Basis`, ne v Eulerových úhlech. U `Add2` ověřit referenční pózu.
- **Ragdoll zamítnutý** (sekce 8), kniha neodporuje. Levná náhrada „fyziky, která maskuje přechody“:
  tlumená pružina na hlavě a rukou buzená zrychlením kořene. Jen když kritérium 8 najde sekání.
- **IK nohou ne** (sekce 6, 30 zombie, pravidlo 45). Kandidáti na později: hráč na schodech, ruce na
  dveřích a barikádě.
- **Look-at (`head_turn_modifier`):** navrch klipu, hlava vede, `chest`/`spine` se zpožděním, priorita
  cílů podle stavu zombie.
- **Graf stavů:** k `ZombieAnimPick` přidat diagram stavů s typem každého přechodu (z aktuální pózy 46 /
  podle kroku 47 / konec fáze 2). Změna „bloudí → slyšel → sprint“ musí být vidět na těle (princip 13).
- Kompresi animací při importu vypnout nebo ověřit na rychlých klipech. Zešednutí po smrti (18)
  plynule. Mimika a svaly mimo nás.

**Kandidáti do principů**
- Smyčka je bez švu, až když sedí póza i rychlost všech kostí a části těla nedojdou do pózy naráz.
- Procedurální vrstvy se přidávají navrch klipu, nikdy ho nepřepisují, a jejich součet na kosti má strop.

---

## 9. Our Project: Gameplay Animation

Zdroj: `knowledge/game-anim/16-chapter-9-our-project-gameplay-animation.md`

**Hlavní myšlenky**
- **Tři C** (kamera, postava, ovládání) dělají pocit; animace hráče se hodnotí s ovladačem ve hře.
- **Idle je rozcestí:** většina přechodů vede přes něj, má být povahový, asymetrický, ne široký postoj,
  a vzniká jako první (nejdřív jako jedna póza). Pozdější změna idle rozbije mnoho klipů.
- **Cykly:** delší cyklus (4–8 kroků) je méně okoukaný, ale nic v něm nesmí vyčnívat. Šev prozradí
  i nesouhlasné tečny a okamžik, kdy všechny končetiny dorazí do pózy najednou. Klouzání nohou se
  ladí nakonec, až jsou rychlosti stabilní.
- **Starty, zastavení, obraty:** krátké, přerušitelné, vždy stejně dlouhé (nezávislé na noze).
  Náklon do zatáčky od pánve, hlava se otočí první.
- **Útok:** odezva před nápřahem; váhu nese dotažení a držená čitelná póza (recovery = cena rizika).
  Tělo napřed, zbraň švihne až na konci (drag). Hrozbu NPC přehánět v čase i póze (telegraphing).
- **Zásahy:** reakce podle směru a zóny, kvůli vzdálené kameře spíš přehánět. Malé rány aditivně
  přes akci, velké srazí. Krátké zapotácení pohne oběma nohama. Odhod stejný ze všech stran.
- **Dopad mimo animaci:** zvuk, efekty, otřes kamery (hlavně rotací, ve směru pohybu), programový
  hit-stop. Hit-stop zapečený do klipu je chyba (trefa a minutí by vypadaly stejně).

**Pro Z Day Zero**
- **Idle zombie jako první klip** (nejdřív póza), vyzkoušet proti styčným pózám (49). Postoj
  asymetrický, nanejvýš na šířku ramen, jinak budou přechody do `walk`/`shamble` klouzat.
- **Události v idle (44)** přidat i stojícím zombiím; v F1 přepínač „vynutit událost“ pro ladění.
- **Dlouhé cykly (38–40):** jemné rozdíly uvnitř cyklu, výrazná gesta jen přes události (44).
- **Šev smyčky:** kontrola rychlosti na švu, posun klíčů paží a hlavy proti nohám.
- **Kniha odporuje pravidlu 49:** nedoporučuje navazovat do kontaktní pózy (obě nohy roztažené),
  při rozjezdu kloužou chodidla. Lepší průchozí póza (passing pose, jedna noha pod těžištěm).
  Návrh: styčná póza „průchozí póza nad levou nohou“ a stejná na začátku cyklů; k značkám dopadu (47)
  přidat značky průchozí pózy (25 % a 75 %).
- **Kontrola náhledů cyklů pod úhlem herní kamery:** shora je vidět boční přenášení váhy, předklon do
  pohybu a švih paží, svislé houpání skoro ne. U `run` paže sevřené, nanejvýš 1–2 snímky za nohama.
- **Klouzání:** finální doladění cyklů až po verdiktu k rychlostem zombie; jitter nad 0,1 ověřit.
- **Zatáčky (43):** náklon od pánve, ne otočení celého `Visual` u chodidel; hlava první; předklon při
  rozběhu (`burst`) smí trvat déle než skutečné zrychlení.
- **Útěk:** test „vrtění“ (waggle) pro QA, rychle střídat WASD; postava neodjede víc, než hráč chtěl,
  nic se nezasekne. Ve specifikaci chybí.
- **Výpad a chycení:** přehnat pózu (ruce do stran a nahoru, změna siluety shora). Chycení (29):
  posunout jen `Visual` zombie na pevnou vzdálenost a natočení proti hráči, ruce na ramena hráče
  (standardní vzdálenost v obou klipech, nebo jednoduché IK). Ověřit na záznamu shora.
- **Švih a kopnutí hráče:** nápřah do pózy dojet rychle a držet; drag (hlava a ramena první, předmět
  na konci); opakovaný švih z pózy dotažení; recovery kopnutí (34) držet jako čitelnou pózu;
  `tune_oneshot_blend` pro akce hráče ověřit 0–0,03 s.
- **Nápřah nad hlavu (`swing_charge`, 33) je shora skoro neviditelný:** přidat čitelnost ve vodorovné
  rovině (loket ven, předmět za rameno, natočení trupu).
- **Reakce a pády (10–27)** kniha silně podporuje; amplitudy spíš přehnat a ubírat až po kritériu 1.
- **Standardní místa kontaktu:** výšky zón, výška kontaktu švihu a vzdálenost chycení jako jedna
  sdílená tabulka pro generátor (`zdz_rig`) i hru.
- **Přednost reakcí (6, 17)** sedí. Pro P2 (0.0.6): cuk hráče nesmí přerušit běh ani přeskok.
  Smrt při vstávání (18) vizuálně ověřit.
- **Hit-stop a kamera:** programový hit-stop (pravidlo 4, obrana 63) sedí. Otřes (obrana 65) navrhnout
  ve směru rány; pivot kamery nikdy na kost.
- Mimo nás: strafe (až P2 0.0.4a), kamera třetí osoby, svahy, skoky, šplhání po římsách.
- **Playtest:** kritérium 8 rozšířit o vrtění WASD a šev smyčky v 0,25×, F1 události na 100 %.

**Kandidáti do principů**
- Shora je čitelné jen to, co se děje ve vodorovné rovině: hrozby, útoky i reakce jako oblouky
  a změny siluety.
- Ve smyčce nesmí nic vyčnívat: šev má shodné pózy i rychlosti, výrazná gesta patří do událostí.

---

## 13. Our Project: Polish and Debug

Zdroj: `knowledge/game-anim/24-chapter-13-our-project-polish-and-debug.md`

**Hlavní myšlenky**
- **Fáze konce projektu** (Alpha → Beta → RC → Gold): u nás obecně, řídí `/release`.
- **Chyby leží mezi klipy, ne v nich:** klouzání nohou, skok v póze (popping), ztráta hybnosti,
  pronikání. Přechod je pořád animace a končetiny se v něm musí hýbat logicky.
- **Krátký přechod kvůli hratelnosti** nahradit delším přechodem s dřívějším návratem ovládání nebo
  přechodem jen části těla. Dopad podle detekce země bývá o 1–2 snímky pozdě.
- **Ladí se zpomaleně a po snímcích** – nezbytný nástroj pro poslední úroveň vyladění.
- **Cílené leštění:** stovka nejviděnějších animací výborně > tisíc průměrných, ale bez propasti kvality.
- **Komprese:** plošná dělá trhaný pohyb všude, lepší předvolby podle typu akce.
- **Ladění po jednom prvku:** jedna změna = jeden commit, nedůvěřovat chybě, která zmizela sama,
  čísla hledat půlením. Typické příčiny: překlep ve jménu klipu (T-póza), klip zrychlený v kódu,
  nesoulad kostí, aditivní klip přičtený celý místo rozdílu.

**Pro Z Day Zero**
- **Klouzání z tempa (41, 50):** rychlost přehrávání vždy z poměru skutečné a referenční rychlosti
  klipu (u `walk` 1,0 m/s, pravidlo 30). Jitter se má projevit jako jiná délka kroku nebo rychlost
  zombie, ne jako klouzání. Ověřit při 0,1 a 0,25. Nejhorší je to při zrychlení a zastavení.
- **Klouzání při přechodu (47):** `idle` dát postoj, ze kterého `walk` začíná ve fázi 0 %.
- **Skok v póze:** kritérium 9 je automatický detektor; do záznamu i čas a stav logiky. Velký skok se
  řeší styčnou pózou (49), ne delším přechodem (pravidlo 3: `tune_oneshot_blend` ≤ 0,1 s).
- **Komprese při importu glTF** (Optimizer, Compression): u 16 kostí na paměti nezáleží, vypnout nebo
  zpřísnit; kontrolu styčných póz (49) pustit i nad klipy načtenými v Godotu.
- **Pronikání ležícího těla (12–13, 17):** po dopadu paprsek hrudník → hlava; když zasáhne zeď,
  zmenšit dotočení (v rámci 25° z 11) nebo ohnout páteř. Pod podlahu nikdy. IK mimo rozsah.
- **Stavbař:** ruce v `idle` od těla; sdílené klipy animovat na nejširší model. Předmět v `hand_r`
  (32) ověřit u nejdelšího předmětu z arény.
- **Hybnost (10):** zombie ve sprintu, padající ranou proti směru běhu, nesmí na snímek zastavit; výpad
  ze sprintu nesmí začít zabrzděním.
- **Leštění podle kamery shora:** nejvíc `shamble`/`run`, `fall_*`, `getup_*`, `swing`; `turn` a prsty
  mimo nás. Hlídat, aby kapslový soused nebo `climb` nevypadal jako jiná hra.
- **Výkon (45):** měřit se zámkem, vrstvy zapínat po jedné (klipy → reakce → šum → náklony).
- **F1:** přidat zpomalení (`Engine.time_scale` 0,25×) a krokování po snímku (bez toho nejde kritérium 8).
  `tune_loco_blend`, `tune_oneshot_blend` hledat půlením, jedno `tune_*` na pokus, zapsat do presetu.
- **QA a automatické kontroly:** test „chybějící klip = T-póza“ (jména z `ZombieAnimPick` proti
  `check_characters.py`), stejné kosti ve všech modelech (už se hlídá), log skoků v póze po každém
  botím běhu do `docs/bugs.md`. Každá oprava animace = samostatný commit s popisem.
- **Rychlé triáže:** klip jinak ve hře než v náhledu → přehrát samotný v editoru; zdvojená postava →
  vrstva přičítá absolutní rotaci místo rozdílu; konec klipu cukne zpět → kořen v klipu se hýbe.

**Kandidáti do principů**
- Sekání vzniká na švech mezi klipy, ne v klipech: hlídej styčné pózy, fázi kroku a tempo proti
  rychlosti a skoky v póze měř automaticky.
- Laditelné číslo hledej velkými skoky a půlením, vždy jen jedno najednou a se záznamem.
