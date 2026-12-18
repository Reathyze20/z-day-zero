# Živost z knih (pilot, 4 malé věci)

Stav: **schváleno režisérem 2026-12-18 (záměr), technické detaily tým** (log 2026-12-18, oživení pilotu podle knih).
Podklad: Level Up kap. 11 (výtah `level-up.md`), Alien: Isolation (`alien-isolation-ai.md` §3 a §4), L4D (`l4d-ai.md`),
This War of Mine (`darkwood-twom.md`). Navazuje na `zombie_honicka.md` (SEARCH, pravidla 13–21), `infikovany.md`,
`smysly.md`, `sireni.md` §3.5, `loot.md` pravidlo 38, `domov.md`. Pilíř 2 platí: **nic z toho nedělá zombie chytřejší**,
mění se čitelnost jejího chování a okolí.

Stavy v kódu: `Brain.State { WANDER, INVESTIGATE, CHASE, SEARCH, ATTACK, FEEDING }` (`zombie_brain.gd`),
`SEARCH_EXPIRED` je `Brain.Reason`. Logika hledání je v `hunt_logic.gd`, intenzita v `intensity_logic.gd`.

## 1. Záměr

Zombie, kterou hráč ztratil, to čitelně vzdá. Zombie u hluku hledá v okolí, ne v bodě. Hrozba poblíž se dá cítit i bez honičky.
Domov ukazuje, co hráč přinesl.

## 2. Viditelné vzdání hledání (Level Up 11, pravidlo 96)

**Cíl hráče.** Hráč pozná „už mě nehledá“ a vydechne; schování a ticho se vyplatí a hráč to vidí.

1. Při `SEARCH_EXPIRED` zombie neodejde hned: `tune_giveup_time` s stojí, hlava se odvrátí o `tune_giveup_head_sweep` ° od
   středu hledání a zazní krátký vzdech (`growl` varianta, hlasitost k hráči jako `tune_alert_sound_range`).
2. Pak přejde do WANDER podle pravidla 21 (domov = střed hledání, dohledávání `tune_linger_*`). Nový stav automatu nevzniká,
   `_giveup_left` je podstav stejně jako `_listen_left`.
3. Během vzdávání zombie **normálně vnímá** (zrak, sluch, dotek): uvidí-li hráče, jde do CHASE, uslyší-li, do INVESTIGATE.
   Vzdání není slepota ani odměna zadarmo.
4. Vzdání se nehraje, když SEARCH skončí jinak (zrak, hluk, chycení) ani při odchodu od dveří (domov.md 299 řeší bouchání zvlášť:
   tam vzdání použije stejný projev).
5. Jeden projev na přechod (pravidlo 96 `telo_a_utek.md`); F3 ukáže „VZDÁVÁ 0,8 s“.

| Název | Výchozí | Uzel | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|---|
| `tune_giveup_time` | 1,2 | zombie | s | 0–2,5 | Vzdání je čitelnější, zombie ale déle stojí na místě. |
| `tune_giveup_head_sweep` | 60 | zombie | ° | 0–90 | Otočka je výraznější, hlava ale může vypadat „robotsky“. |

Čistá logika (`HuntLogic`): `giveup_step(left, dt) -> float`, `giveup_head_yaw(left, total, sweep_rad) -> float` (0 → sweep → 0, hladce),
`giveup_allowed(reason) -> bool` (jen `SEARCH_EXPIRED`). **Poznáme:** v playtestu hráč, který se schoval, při vzdání řekne
„už odešla“ nebo vyleze později (měřit čas od vzdání po první pohyb hráče > 1 s; žádný `grab` do 2 s po vzdání u úniku).
**Pracnost: 1 kolo.**

## 3. Hledání v okruhu kolem hluku (Alien: Isolation, `tune_noise_stop_radius`)

**Cíl hráče.** Zombie nedojde přesně k hluku; hráč s ní hraje (byl jsem 2 m od ní a nenašla mě), ale nikdy ne „bezpečně
za rohem“.

6. Při vstupu do INVESTIGATE z hluku (`Lure.NOISE`) zombie vybere **bod zastavení** v disku o poloměru `r` kolem vnímaného cíle
   (už zatíženého `tune_hearing_error`, aby se náhoda nesčítala dvakrát). Celková odchylka od skutečného hluku nepřekročí 4 m.
7. `r = tune_noise_stop_radius × tune_noise_shrink^opakování × min(1, tune_noise_stop_ref / poloměr_hluku)`, nejméně
   `tune_noise_stop_min`. Opakování = hluky do `tune_noise_repeat_window` s od předchozího a do 4 m od něj. Silnější a opakovaný
   hluk tedy zombii navádí přesněji.
8. Bod se přichytí na navmesh a musí být dosažitelný (jinak se zkusí znovu, po 3 pokusech se vezme vnímaný cíl).
9. Příchod do bodu zastavení je „arrived“ → SEARCH se středem **v bodě zastavení** (ne ve skutečném hluku); pravidlo 20 platí:
   bod nikdy nezávisí na poloze hráče.
10. Zrak, dotek a sluch platí jako dosud: hráč 2 m od zastavení bude zpravidla zahlédnut. Okruh jen zmenšuje jistotu zombie.

| Název | Výchozí | Uzel | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|---|
| `tune_noise_stop_radius` | 3,0 | zombie | m | 0–5 | Zombie míjí zdroj víc, hluk je méně nebezpečný. |
| `tune_noise_stop_min` | 0,6 | zombie | m | 0–2 | Ani opakovaný hluk nenavede zombii přesně. |
| `tune_noise_stop_ref` | 8,0 | zombie | m | 4–20 | Víc hluků se bere jako „slabé“ (širší okruh). |
| `tune_noise_shrink` | 0,65 | zombie | × | 0,3–1,0 | Opakování zmenšuje okruh pomaleji. |
| `tune_noise_repeat_window` | 12 | zombie | s | 4–30 | Delší paměť na opakovaný hluk. |

Čistá logika (nový `noise_stop_logic.gd`): `radius(base, noise_radius, ref, repeats, shrink, min_r)`, `pick(center, r, u1, u2)`
(rovnoměrně v disku, dodané náhodné hodnoty = deterministické), `repeats(history, pos, now, window)`.
**Poznáme:** v záznamu medián vzdálenosti bodu zastavení od hluku v rozmezí 1–3 m u prvního hluku a klesá u druhého; hráč
aspoň jednou řekne, že zombie „přišla blízko, ale ne přesně“. **Pracnost: 1 kolo.**

## 4. Napětí z blízkosti vnímajících zombií (Alien: menace, L4D)

**Cíl hráče.** Hráč cítí tlak i v tichu, když ho zombie za zdí slyší nebo hledá; honička není jediný zdroj napětí.

11. Zombie ve stavu INVESTIGATE, SEARCH nebo CHASE (mimo dosah `INTENSITY_HUNT_DIST`) do `tune_aware_range` m přidává intenzitě
    `tune_aware_rise` za s; nejvýš `tune_aware_max_count` zombií se počítá (ne lavina). Zombie za zdí platí poloviční.
12. Bloudící zombie dál přidává jen stávající `RISE_NEAR` (< 10 m). Vnímající zombie tedy napětí zvedá dřív a víc.
13. Intenzita už řídí režiséra šíření (`sireni.md` 39–42). Navíc se z ní odvozuje **tension** 0–1 (vyhlazená: nárůst
    `tune_tension_attack` s, doznění `tune_tension_release` s), který smí řídit jen **ambient vrstvu** (hlasitost a filtr
    nesměrového dronu) a F3 / RunRecorder. Hudba a ambient jsou na větvi `exp/zvuky`; zde se jen vystaví `Events.tension_changed(value)`.
14. **Kamera ani UI zombii neprozradí:** tension nemá směr, počet ani ukazatel, nehýbe kamerou, vinětou ani HUD. Zombie, kterou
    hráč vidí, a ta, kterou nevidí, mají na tension stejný vliv (test: stejný vstup, jiná viditelnost = stejný výsledek).
15. Pravidlo 39 platí: intenzita neklesá během útoku. Oddech 35 s (`tune_relax_s`) se nemění.

| Název | Výchozí | Uzel | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|---|
| `tune_aware_range` | 16 | SpreadDirector | m | 8–30 | Napětí začíná dál od zombie, víc oddechu mizí. |
| `tune_aware_rise` | 0,08 | SpreadDirector | 1/s | 0–0,3 | Rychlejší nárůst, dřív vrchol bez honičky. |
| `tune_aware_max_count` | 3 | SpreadDirector | ks | 1–6 | Víc zombií se sčítá, napětí rychleji saturuje. |
| `tune_tension_attack` / `tune_tension_release` | 2 / 6 | SpreadDirector | s | 0,5–5 / 2–15 | Ambient reaguje pomaleji (nárůst / doznění). |

Čistá logika (`IntensityLogic`): rozšířit `inputs` o `aware` (počet vnímajících, už oříznutý), `tension_step(t, target, dt, attack, release)`,
`aware_weight(state, dist, range, behind_wall) -> float`. **Poznáme:** v grafu intenzity (`export_runs --intensity`) roste i v úsecích bez
CHASE, když je zombie v SEARCH do 16 m; hráč po tichém úseku s hledající zombií řekne „bylo to napjaté“ a nehledá ukazatel.
**Pracnost: 1 kolo** (zvuk jen háček).

## 5. „Naše věci“ doma (This War of Mine), jen greybox

**Cíl hráče.** Domov ukazuje pokrok: po každé výpravě přibude na polici nebo na zemi to, co hráč přinesl; prázdná police motivuje.

16. Předmět odložený do `tune_stash_home_radius` m od domovského bodu (loot.md 38) se zapíše do `HomeStash` a objeví se jako
    **kvádr** (rozměr z `ItemData`, barva podle tagu) na prvním volném slotu police; po vyčerpání `tune_stash_slots` slotů
    na zemi v řadě u zdi.
17. Slot a obsah jsou součást `BuildingDiff` (nová položka `stash`), přežijí zahození interiéru jako výdrž otvoru a nábytek.
18. Předmět jde zvednout zpět (slot se uvolní). Sbírání nic neodemyká a nespotřebovává (použití je domov 0.0.7), jen ukazuje.
19. Jen greybox, žádný nový model, žádná nová grafika; kvádr se nepočítá do nosnosti ani hluku, kolize jen jako kulisa.
20. Úplně prázdný domov má prázdnou polici viditelnou (pravidlo `loot.md` o vybrakovaných místech).

| Název | Výchozí | Uzel | Jednotka | Rozmezí | Když zvětším |
|---|---|---|---|---|---|
| `tune_stash_slots` | 24 | `HomeStash` | ks | 8–48 | Víc věcí na polici, než začnou ležet na zemi. |
| `tune_stash_home_radius` | 5,0 | `HomeStash` | m | 2–8 | Odkládat jde z dálky, snáz se započítá omylem. |

Čistá logika (`stash_logic.gd`): `slot_pos(index, slots, origin, shelf_dims)`, `next_free(occupied, slots)`, `to_dict` / `from_dict`
(round trip jako `BuildingDiff`). **Poznáme:** hráč se po výpravě sám podívá na polici a řekne, co mu chybí nebo co „už má“; po
návratu z druhé výpravy ho ukáže bez návodu. **Pracnost: 1 kolo.**

## Mimo rozsah

Nová grafika a zvuky (pravidlo „nejdřív zábava“); hlad, výroba a léčení (GDD „Co NEDĚLÁME“); chytřejší zombie (kryt, plánování);
směrový ukazatel hrozby; spotřeba věcí z police (0.0.7); mapa napětí pro režiséra jako UI.

## Varování z knih

- **Pevná skrýš bez hluku vydrží** (Alien): zombie nehledá tam, kde je hráč skrytý, dokud ho nevydá hluk. Okruh (bod 3) ani vzdání
  (bod 2) to nemění; test: hráč stojí / plíží se 3 m od středu hledání za zdí = SEARCH ho nenajde v ≥ 80 % pokusů podle kritéria 3 v `zombie_honicka.md` (schovaný tichý hráč).
- **Kamera neprozradí neviděné zombie** (princip 10, pilíř „zorné pole“): bod 4 je jen nesměrový ambient, žádná viněta ani ukazatel.
- **Eskalace nezrychluje zombie** (Rogers, pilíř 2): napětí i opakovaný hluk mění tempo režiséra a přesnost hledání, ne rychlost,
  zrak ani sluch zombie. Hlídá test: `tune_chase_speed` a poloměry smyslů se nikdy nemění z `tension` ani z intenzity.

## Jak poznáme, že je to zábavné (souhrn)

Hráč aspoň jednou řekne „vzdala to“; aspoň jednou se schová místo útěku (kritérium z Fantazie hráče: víc útěků a schování než
zabití); neustále neprohledává okolí kvůli ukazateli; po výpravě se dívá na polici.

## Kompromisy, nejlevnější test

Emoce: úleva a napětí (princip 13, čitelnost). Cena: bod 3 mění místo SEARCH středu (pravidlo 13 `zombie_honicka` 13), proto
regresní test pravidel 13–21. Nejlevnější greybox: F6 scénář „Hluk a vzdání“ (kámen hozený 2× na stejné místo, schovaný hráč),
5 pokusů, F2 poznámka. Bod 4 testovat nejdřív jen v grafu intenzity, zvuk až s `exp/zvuky`. Pořadí: 2, 3, 4, 5; 2 kola AI týmu
v paralelních worktree (2+3 zombie, 4+5 ostatní).

## Otevřené otázky pro režiséra

1. Má tension v pilotu řídit i hudbu / ambient (po slučení `exp/zvuky`), nebo zatím jen graf pro tým?
2. Má police doma ukazovat všechno, co hráč přinesl, nebo jen věci s tagy (jídlo, zbraně, nářadí)?
