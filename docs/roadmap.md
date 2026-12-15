# Roadmapa

Každý milník = jedna verze. Milník je hotový, až splní kritéria v „Hotovo, když“.
Po každém milníku: `python tools/bump_version.py patch`, doplnit CHANGELOG, tag.

## Pilot (0.0.x) – je to zábavné?

Všechno greybox (kvádry, kapsle). Žádná finální grafika.

Pořadí je záměrně „zábava dřív než generátor“: zombie a hráč se ověří na malé
ručně postavené scéně a teprve potom se investuje do procedurálního města
a interiérů (viz [ADR 0003](decisions/0003-proceduralni-mesto-z-osm.md)
a [ADR 0004](decisions/0004-generovani-interioru.md)).

| Verze | Cíl | Hotovo, když |
|---|---|---|
| **0.0.1** | Kostra projektu | Hra se spustí, hráč chodí po greybox ulici, kamera ho sleduje, asset pipeline vyrobí panelák. Je to jen důkaz, že kostra funguje. ✅ |
| 0.0.2 | Hráč | Stamina (sprint i plížení, zámky po vyčerpání), hluk po krocích (0 / 2 / 8 / 18 m), otáčení kamery po 90° (Q / R), F3 debug (prstenec hluku + pruh staminy). Testy `static func`: stamina, zámky, poloměr a interval hluku, krok kamery. Ručně: chůze / sprint / plížení jsou znatelně odlišné, žádné zaseknutí ani procházení zdí. Kód co-op friendly. ✅ |
| 0.0.3 | Infikovaný | Jedna zombie na malé ručně postavené scéně: bloudí, slyší hluk, vidí v kuželu, sprintuje, ztrácí stopu. Debug zobrazení stavu. |
| 0.0.3a | Postavy | Výjimka z greyboxu: stylizované low-poly modely hráče a základního infikovaného (ruční Blender, rig, 7 animací), kapsle ve hře nahrazeny, logika se nemění. Prostředí zůstává greybox. Viz `docs/design/postavy.md`. |
| 0.0.4 | Procedurální město | Nástroj v `tools/` předzpracuje OSM data Dobříše. Seed vybere výřez ~400 × 400 m, hra z polygonů postaví exteriéry a ulice, výřez je rozdělený na zóny 2 × 2. Seed je vidět a jde zadat. Stejný seed = stejná mapa (test). |
| 0.0.5 | Interiéry | Do každé budovy jde vstoupit. Obecná šablona (patra, pokoje, dveře, schody) generovaná z polygonu v Godotu, interiér vzniká jen v okolí hráče. Výřez zdí kolem hráče a skrytí pater nad ním. 60 FPS na středním HW. |
| 0.0.6 | Loot a potřeby | Kontejnery s lootem, inventář (pár předmětů), hlad + žízeň, jídlo/pití. |
| 0.0.7 | Domov | Barikádování oken a dveří, výdrž barikád, zombie do nich bouchají. |
| 0.0.8 | Den / noc | Cyklus dne a noci, v noci horší výhled a aktivnější zombie. |
| 0.0.9 | Šíření | Stav zón roste v čase z místa určeného seedem, podle něj spawn zombií. |
| **0.1.0** | Pilot playtest | 15–20 minut hratelné smyčky. Zahrají si to 3–5 lidí, sepíšeme poznámky (`/playtest`). Rozhodnutí: pokračovat / upravit / zahodit. |

## Co-op (0.2.0) – jen když playtest 0.1.0 řekne „pokračovat“

| Verze | Cíl | Hotovo, když |
|---|---|---|
| **0.2.0** | Co-op | 2–4 hráči, autoritativní host, mapa ze sdíleného seedu. Připojení přes ENet (LAN) i Steam. Hlasový chat s push-to-talk, hlasitost určuje hluk. Mrtvý hráč sleduje ostatní, hra končí při smrti všech. Menu jen jako lobby. |

## Vertical slice (po 0.2.0)

Jedna čtvrť ve finální grafice, zvuky, menu, uložení hry, Steam stránka
a sbírání wishlistů. Detail se naplánuje po 0.1.0. Sem patří i typové šablony
interiérů (panelák, rodinný dům, obchod / trafika, hospoda), další města
a velké mapy z dlaždic.

## Odložená rozhodnutí

- Finální postavy a zombie (ZBrush / Blender / Tripo) – před finálními postavami,
  ADR 0002 zatím platí beze změny.
- Gamepad a přemapování kláves – s menu ve vertical slice.

## Demo a early access

Steam Next Fest demo → early access. Plán až podle výsledků vertical slice.
