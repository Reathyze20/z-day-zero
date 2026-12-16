# Devlog

Příběh: **tester, který s AI týmem staví zombie hru z českého městečka.**
Zápisy vznikají příkazem `/devlog` (z CHANGELOGu, commitů, rozhodnutí a screenshotů od posledního záznamu).
Každý záznam je jeden soubor `YYYY-MM-DD-<slug>.md` se stavem **NÁVRH** → **SCHVÁLENO**.
**Nic se nepublikuje automaticky**: publikuje Tomáš ručně po schválení.

## Média

Do `docs/devlog/media/` ukládá hra (jen debug build, spuštěný ze zdrojového projektu):

| Klávesa | Co udělá |
|---|---|
| **F12** | screenshot celého okna → `v<verze>_<scéna>_<čas>.png` |
| **Shift+F12** | start/stop záznamu snímků (10 fps, max 8 s) do `media/_frames/…` |

Snímky převede na GIF `python tools/capture.py gif` (nejnovější záznam; po převodu je smaže).
`python tools/capture.py list` vypíše, co je v `media/`. GIF má do ~8 MB (LFS i sítě), delší video
natáčej mimo hru (OBS) a do repa nedávej.
