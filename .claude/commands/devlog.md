---
description: Z CHANGELOGu, commitů a screenshotů připraví návrh devlogu (X CZ + EN, delší blog/YouTube). Nic nepublikuje.
argument-hint: [volitelně: téma nebo úhel, např. "první proměna souseda"]
---

Téma (volitelné): $ARGUMENTS

Jsi producent. Připravuješ **návrh** devlogu k Tomášovu schválení. **Nic nepublikuješ**: žádný post,
upload ani odeslání. Výstup je jen soubor v repu.

Příběh (rámec všech příspěvků): **tester, který s týmem AI staví zombie hru z českého městečka
(Dobříš)**. Tomáš je režisér a hráč, AI tým kóduje a modeluje. Piš poctivě, bez nafukování;
o AI mluv otevřeně (viz ADR 0002: prostředí z generátorů a ruční práce, postavy a zombie mají základ z Tripa
z našich konceptů a tým je dodělává; nepiš, že postavy vznikají ručně od nuly).

1. **Od kdy.** Najdi nejnovější `docs/devlog/*.md` (mimo README a šablonu); jeho datum je „od“.
   Když žádný není, bereš od prvního commitu. Zjisti také, co už bylo oznámeno (sekce „Hotovo“ minulého záznamu).
2. **Co se stalo.** Přečti `CHANGELOG.md` (`[Unreleased]` a verze po tom datu), `git log --since=<od> --oneline`,
   `docs/decisions/log.md` (rozhodnutí od té doby) a `docs/roadmap.md` (milník). Vyber **1–3 věci,
   které poznáš okem nebo pocitem z hraní** (ne refaktory).
3. **Média.** `python tools/capture.py list`: PNG a GIF v `docs/devlog/media/` novější než „od“.
   Nic nevymýšlej: když chybí screenshot k hlavní věci, napiš Tomášovi, ať ve hře stiskne F12
   (screenshot) nebo Shift+F12 (záznam; pak `python tools/capture.py gif`).
4. **Napiš `docs/devlog/<YYYY-MM-DD>-<slug>.md`** podle `docs/devlog/_sablona.md`:
   - **X, česky** (≤ 280 znaků včetně odkazu, 1 myšlenka, 1 médium),
   - **X, anglicky** (≤ 280 znaků, ne doslovný překlad, ale stejná myšlenka),
   - **Delší příspěvek** (blog / popis YouTube, česky, 250–500 slov): co jsme chtěli, co se povedlo, co ne,
     co se naučil, co příště. Navíc osnova krátkého videa (5–7 záběrů z `media/`).
   - **Média** (seznam souborů a kde se hodí) a **Stav: NÁVRH, nepublikovat do schválení**.
5. **Soukromí.** Žádné e-maily, tokeny, cesty k osobním složkám ani jména třetích osob. Obrázky zkontroluj:
   v záběru nesmí být nic z desktopu mimo hru. Nic neodkazuj na soukromé věci. Repo je veřejné, ale
   osobní údaje do příspěvků nepatří.
6. Ukaž Tomášovi shrnutí (3–4 řádky) a cestu k souboru. **Zastav se a čekej na schválení.**
   Po schválení změň ve hlavičce souboru `Stav:` na `SCHVÁLENO (publikuje Tomáš)`, zapiš krátce do
   `docs/decisions/log.md` a commitni. Publikuje vždy Tomáš ručně.
