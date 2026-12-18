# ADR 0007: Oficiální Blender MCP pro práci se sochami

- **Stav:** přijato (schválil režisér 2026-12-18)
- **Datum:** 2026-12-18

## Kontext

Tomáš sochá postavy v Blenderu (Sculpt Mode), ostatní kroky dělá tým: kontrolu
rozměrů a trojúhelníků, náhled z herní kamery, retopologii, UV, texturu a export.
Generátory v `art/blender/` běží na pozadí nad soubory. Tým zatím neviděl do
**otevřeného** Blenderu, kde Tomáš právě sochá, a nemohl mu ukázat výsledek přímo
ve viewportu.

## Rozhodnutí

Do uživatelského Blenderu (5.3) a do Claude Code jsme nainstalovali oficiální
**Blender MCP** od Blender Lab.

- Zdroj: https://projects.blender.org/lab/blender_mcp, release **v1.0.3** (2026-09-11)
- Licence: **GPL-3.0-or-later**. Je to jen vývojářský nástroj, do hry ani do repa se
  nedostává.
- Komponenty:
  - Addon `mcp-1.0.3.zip` (id `mcp`, min. Blender 5.1.0), sha256
    `a7a9da81…040707`. Je zapnutý v uživatelských předvolbách
    (`bl_ext.user_default.mcp`).
  - Server `blender-1.0.3.mcpb` (balíček `blender-mcp`), sha256 `d6fe04dd…b97e`.
    Je nainstalovaný jako `uv tool` (`~/.local/bin/blender-mcp.exe`).
  - Záznam `blender` v `~/.claude.json` (user scope) se stejným skrývacím
    wrapperem `pythonw` jako godot-ai.
- Tok: Claude Code ⇄ stdio ⇄ `blender-mcp` ⇄ TCP **localhost:9876** ⇄ addon
  v Blenderu.
- Addon má zapnutý **Auto Start**: most se spustí s každým otevřeným Blenderem.
- Addon potřebuje zapnutý **Online Access** (Preferences → System). Kvůli tomu
  jsme ho zapnuli.
- Nástroje: `execute_blender_code`, souhrny objektů a souboru, screenshoty oblasti
  a okna, `render_viewport_to_path`, `render_thumbnail_to_path`, `jump_to_*`
  a hledání v dokumentaci API a manuálu (celkem 26).
- Ověřeno 2026-12-18: Blender na pozadí (`--command blender_mcp`) nad kopií
  šablony muže. Z klienta MCP prošly `list_tools` (26 nástrojů)
  a `get_objects_summary`, které vrátilo objekty šablony (Fasety_nahled,
  Kamera_hra_18m…).

## Důsledky

- Tým v otevřeném Blenderu načte sochu, zkontroluje ji, vyfotí ji z herní kamery
  a připraví export. Tomáš nemusí nic ukládat ani přepínat.
- **Riziko:** nástroj spouští v Blenderu Python od AI a nemá skutečný sandbox
  (autoři to přiznávají, `weak_sandbox.py` o sobě píše, že „isn't really a sandbox“).
  Kód může měnit otevřený soubor i soubory na disku. Pravidla:
  - Před předáním sochy týmu **ulož** (Ctrl+S). Tým upravuje vždy kopii, ne
    zdrojovou sochu v `art/source/sochy/`.
  - Nedůvěryhodné `.blend` (stažené) neotvírat v Blenderu, ke kterému je MCP
    připojené, nebo bez `--disable-autoexec`.
  - Port poslouchá jen na localhostu. Zneužití by šlo přes prompt injection, stejně
    jako u godot-ai (ADR 0005).
- Nástroje `mcp__blender__*` jsou v Claude Code až v nové session.
- Aktualizace: stáhnout novou verzi z releasů, ověřit sha256, addon přeinstalovat
  v Blenderu (Get Extensions → Install from Disk) a server přes
  `uv tool install --force`. Změnu verze zapsat sem a do CHANGELOGu.

## Jak vypnout nebo odinstalovat

- Dočasně: Blender → Preferences → Add-ons → MCP → vypnout Auto Start nebo celý addon.
- Úplně: `claude mcp remove blender -s user`, `uv tool uninstall blender-mcp`,
  v Blenderu odinstalovat addon MCP a případně vypnout Online Access.
