"""Review board: docs/review/index.html s náhledy assetů, screenshoty ze hry a referencemi vedle sebe.

Použití:
    python tools/review_board.py             # vygeneruje HTML, spustí lokální server (127.0.0.1:8765),
                                             # otevře prohlížeč; verdikty se ukládají do docs/review/verdicts.json
    python tools/review_board.py --build-only   # jen HTML (verdikty pak jde stáhnout tlačítkem)
    python tools/review_board.py --summary      # vypíše uložené verdikty (to čte tým)

Zdroje položek:
  - náhledy assetů `art/previews/*.png` (vyrobí `build_assets.py --preview`) + reference z `docs/references/`
    podle mapování níže,
  - screenshoty ze hry: `docs/review/screenshots/*.png|jpg` a `docs/devlog/media/*.png|jpg`.
U každé položky: Schválit / Přepracovat + poznámka. Server naslouchá jen na localhostu a zapisuje
jen do `docs/review/verdicts.json`.
"""
from __future__ import annotations

import argparse
import html
import json
import re
import sys
import webbrowser
from datetime import datetime
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from zdz_paths import ROOT

REVIEW_DIR = ROOT / "docs" / "review"
VERDICTS = REVIEW_DIR / "verdicts.json"
PREVIEWS = ROOT / "art" / "previews"
REFERENCES = ROOT / "docs" / "references"
SCREENSHOT_DIRS = [REVIEW_DIR / "screenshots", ROOT / "docs" / "devlog" / "media"]
IMAGE_EXT = {".png", ".jpg", ".jpeg"}
VALID = {"approve", "rework"}
ID_RE = re.compile(r"^(asset|screenshot)/[\w .\-]{1,100}$")
MAX_BODY = 200_000

# Prefix jména assetu → prefixy souborů v docs/references (podle docs/references/README.md).
REFERENCE_MAP: list[tuple[str, list[str]]] = [
    ("panelak_", ["sidliste_", "00_style_anchor"]),
    ("kiosk_", ["sidliste_", "00_style_anchor"]),
    ("obchod_", ["sidliste_", "00_style_anchor"]),
    ("rodinny_dum_", ["domy_", "00_style_anchor"]),
    ("garaz_", ["domy_", "00_style_anchor"]),
    ("kulna_", ["domy_", "00_style_anchor"]),
    ("postava_", ["postava_zdrava_turnaround", "00_style_anchor"]),
    ("zombie_", ["infikovany_turnaround", "00_style_anchor"]),
]


def references_for(name: str, ref_files: list[str]) -> list[str]:
    """Reference k assetu podle prefixu jména; bez shody `00_style_anchor`. Čistá funkce (test)."""
    for prefix, wanted in REFERENCE_MAP:
        if name.startswith(prefix):
            return [f for f in ref_files if any(f.startswith(w) for w in wanted)][:6]
    return [f for f in ref_files if f.startswith("00_style_anchor")]


def rel(path: Path) -> str:
    """Cesta z docs/review/index.html (stejná i pod serverem, který slouží celý projekt)."""
    return "../../" + path.relative_to(ROOT).as_posix()


def collect_items(root: Path = ROOT) -> list[dict]:
    """Seznam položek boardu: {id, kind, title, images:[...], refs:[...]}. Řazeno: assety, pak screenshoty."""
    previews, refs_dir = root / "art" / "previews", root / "docs" / "references"
    ref_files = sorted(p.name for p in refs_dir.iterdir() if p.suffix.lower() in IMAGE_EXT) if refs_dir.exists() else []
    items: list[dict] = []
    if previews.exists():
        for p in sorted(previews.glob("*.png")):
            items.append({"id": f"asset/{p.stem}", "kind": "asset", "title": p.stem,
                          "image": "../../" + p.relative_to(root).as_posix(),
                          "refs": ["../../docs/references/" + f for f in references_for(p.stem, ref_files)]})
    for d in (root / "docs" / "review" / "screenshots", root / "docs" / "devlog" / "media"):
        if d.exists():
            for p in sorted(d.iterdir()):
                if p.suffix.lower() in IMAGE_EXT:
                    items.append({"id": f"screenshot/{p.stem}", "kind": "screenshot", "title": p.name,
                                  "image": "../../" + p.relative_to(root).as_posix(), "refs": []})
    return items


def merge_verdicts(current: dict, incoming: dict, now: str) -> dict:
    """Sloučí příchozí verdikty do uložených. Neplatné položky zahodí. Čistá funkce (test)."""
    items = dict(current.get("items", {}))
    for iid, v in (incoming.get("items") or {}).items():
        if not (isinstance(iid, str) and ID_RE.match(iid) and isinstance(v, dict)):
            continue
        verdict = v.get("verdict")
        note = str(v.get("note", ""))[:2000]
        if verdict is None and not note:
            items.pop(iid, None)
        elif verdict in VALID or verdict is None:
            items[iid] = {"verdict": verdict, "note": note, "at": now}
    return {"updated": now, "items": items}


def summarize(data: dict) -> str:
    """Text pro tým: nejdřív co se má přepracovat, pak schválené. Čistá funkce (test)."""
    names = {"approve": "SCHVÁLENO", "rework": "PŘEPRACOVAT", None: "BEZ VERDIKTU (jen poznámka)"}
    lines = []
    for verdict in ("rework", "approve", None):
        for iid, v in sorted(data.get("items", {}).items()):
            if v.get("verdict") == verdict:
                note = f" – {v['note']}" if v.get("note") else ""
                lines.append(f"{names[verdict]}: {iid}{note}")
    return "\n".join(lines) if lines else "Žádné verdikty."


def load_verdicts() -> dict:
    if VERDICTS.exists():
        try:
            return json.loads(VERDICTS.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            pass
    return {"updated": None, "items": {}}


def render_html(items: list[dict], verdicts: dict) -> str:
    cards = []
    for it in items:
        v = verdicts.get("items", {}).get(it["id"], {})
        refs = "".join(f'<a href="{html.escape(r)}" target="_blank"><img loading="lazy" src="{html.escape(r)}"></a>' for r in it["refs"])
        cards.append(f"""<section class="card" data-id="{html.escape(it['id'])}">
<h2>{html.escape(it['title'])} <small>{it['kind']}</small></h2>
<div class="pair"><a href="{html.escape(it['image'])}" target="_blank"><img class="main" loading="lazy" src="{html.escape(it['image'])}"></a>
<div class="refs">{refs or '<em>bez reference</em>'}</div></div>
<div class="bar"><button data-v="approve">✔ Schválit</button><button data-v="rework">✘ Přepracovat</button>
<input type="text" placeholder="Poznámka…" value="{html.escape(v.get('note', ''))}"><span class="state"></span></div>
</section>""")
    body = "\n".join(cards) or "<p>Žádné položky. Spusť <code>python tools/build_assets.py --preview</code> nebo dej screenshoty do <code>docs/review/screenshots/</code>.</p>"
    initial = json.dumps(verdicts, ensure_ascii=False).replace("</", "<\\/")
    return f"""<!doctype html><html lang="cs"><meta charset="utf-8"><title>Z Day Zero – review board</title>
<style>
body{{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#1d1f23;color:#e8e8e8}}
header{{position:sticky;top:0;background:#111;padding:10px 20px;display:flex;gap:16px;align-items:center;z-index:2}}
.card{{margin:18px 20px;padding:14px;background:#2a2d33;border-radius:8px;border-left:6px solid #555}}
.card.approve{{border-left-color:#4caf50}}.card.rework{{border-left-color:#e0603a}}
h2{{margin:0 0 10px;font-size:18px}}small{{color:#999;font-weight:normal;margin-left:8px}}
.pair{{display:flex;gap:14px;align-items:flex-start;flex-wrap:wrap}}
.main{{max-width:620px;max-height:520px;background:#fff;border-radius:4px}}
.refs{{display:flex;gap:8px;flex-wrap:wrap;max-width:620px}}.refs img{{height:150px;border-radius:4px}}
.bar{{margin-top:10px;display:flex;gap:10px;align-items:center}}
button{{padding:7px 14px;border:0;border-radius:5px;cursor:pointer;font-size:14px;background:#444;color:#fff}}
.card.approve button[data-v=approve]{{background:#2e7d32}}.card.rework button[data-v=rework]{{background:#c0392b}}
input{{flex:1;padding:7px;border-radius:5px;border:1px solid #555;background:#1d1f23;color:#eee}}
.state{{color:#999;font-size:12px;min-width:140px}}
</style>
<header><strong>Z Day Zero – review board</strong><span id="count"></span>
<button id="dl">Stáhnout verdicts.json</button><span id="mode"></span></header>
{body}
<script>
const data = {initial};
let server = location.protocol.startsWith('http');
document.getElementById('mode').textContent = server ? 'ukládá se do docs/review/verdicts.json' : 'bez serveru: použij Stáhnout a ulož do docs/review/';
const cards = [...document.querySelectorAll('.card')];
function paint(c){{const v=data.items[c.dataset.id]||{{}};c.classList.toggle('approve',v.verdict==='approve');c.classList.toggle('rework',v.verdict==='rework');}}
function count(){{const v=Object.values(data.items);document.getElementById('count').textContent=
  `schváleno ${{v.filter(x=>x.verdict==='approve').length}}, přepracovat ${{v.filter(x=>x.verdict==='rework').length}}, celkem ${{cards.length}}`;}}
async function save(c){{
  const id=c.dataset.id, st=c.querySelector('.state');
  if(!server){{st.textContent='změněno (nestažené)';return;}}
  try{{const r=await fetch('/api/verdicts',{{method:'POST',headers:{{'Content-Type':'application/json'}},body:JSON.stringify({{items:{{[id]:data.items[id]||{{verdict:null,note:''}}}}}})}});
    st.textContent=r.ok?'uloženo '+new Date().toLocaleTimeString():'CHYBA ukládání';}}catch(e){{st.textContent='CHYBA ukládání';}}
}}
cards.forEach(c=>{{paint(c);
  const note=c.querySelector('input');
  const set=()=>{{const id=c.dataset.id,cur=data.items[id]||{{verdict:null,note:''}};data.items[id]=cur;
    if(!cur.verdict&&!cur.note)delete data.items[id];paint(c);count();save(c);}};
  c.querySelectorAll('button').forEach(b=>b.onclick=()=>{{const id=c.dataset.id;const cur=data.items[id]||{{verdict:null,note:note.value}};
    cur.verdict=cur.verdict===b.dataset.v?null:b.dataset.v;cur.note=note.value;data.items[id]=cur;set();}});
  note.onchange=()=>{{const id=c.dataset.id;const cur=data.items[id]||{{verdict:null,note:''}};cur.note=note.value;data.items[id]=cur;set();}};
}});
document.getElementById('dl').onclick=()=>{{const a=document.createElement('a');
  a.href=URL.createObjectURL(new Blob([JSON.stringify({{updated:new Date().toISOString(),items:data.items}},null,2)],{{type:'application/json'}}));
  a.download='verdicts.json';a.click();}};
count();
</script></html>"""


class Handler(SimpleHTTPRequestHandler):
    """Slouží soubory projektu (jen čtení) a přijímá POST /api/verdicts. Nic jiného nezapisuje."""

    def do_POST(self) -> None:
        if self.path != "/api/verdicts":
            self.send_error(404)
            return
        length = int(self.headers.get("Content-Length", 0))
        if length <= 0 or length > MAX_BODY:
            self.send_error(413)
            return
        try:
            incoming = json.loads(self.rfile.read(length).decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            self.send_error(400)
            return
        merged = merge_verdicts(load_verdicts(), incoming, datetime.now().isoformat(timespec="seconds"))
        VERDICTS.write_text(json.dumps(merged, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")

    def log_message(self, fmt: str, *args) -> None:  # tichý server
        pass


def build() -> Path:
    items = collect_items()
    REVIEW_DIR.mkdir(parents=True, exist_ok=True)
    out = REVIEW_DIR / "index.html"
    out.write_text(render_html(items, load_verdicts()), encoding="utf-8")
    print(f"[zdz-review] {len(items)} položek → {out}")
    return out


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser()
    ap.add_argument("--build-only", action="store_true")
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--no-open", action="store_true")
    args = ap.parse_args()
    if args.summary:
        print(summarize(load_verdicts()))
        return
    out = build()
    if args.build_only:
        return
    server = ThreadingHTTPServer(("127.0.0.1", args.port), partial(Handler, directory=str(ROOT)))
    url = f"http://127.0.0.1:{args.port}/docs/review/index.html"
    print(f"[zdz-review] server běží na {url} (Ctrl+C ukončí)")
    if not args.no_open:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n[zdz-review] konec")


if __name__ == "__main__":
    main()
