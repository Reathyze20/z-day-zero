"""2D plán úrovně: z `docs/levels/<jméno>.json` vyrobí `docs/levels/<jméno>.html` (samostatné SVG).

Použití: python tools/level_plan.py <jméno | cesta k .json> [--no-base-map]
Souřadnice jsou v metrech, střed úrovně je (0, 0), +x východ, +y jih (stejně jako
`tools/prepare_city.py`, takže OSM/RÚIAN podklad sedí bez převodu). Plán je JSON, aby ho
mohl upravovat tým i režisér; HTML je jen náhled k připomínkám, před 3D greyboxem v Godotu.

Formát (všechny seznamy jsou volitelné, kromě `size`, `player_start`, `first_turn`):
  size [š, v]; zones [{id, name, rect [x,y,š,v], spread_order}]; passages [{id, name, from, to, width}]
  buildings [{id, name, rect, access: open|locked|barricaded|inaccessible, loot}]
  loot [{id, at, kind}]; player_start {at}; first_turn [{id, at, note}];
  markers [{id, at, note}] – ostatní body scénáře (např. odkud vybíhá kousač);
  base_map {file, offset [x,y]} – volitelný podklad z `prepare_city.py` (budovy z RÚIAN);
  obstacles [{id, name, rect, height, vaultable}] – ploty, zídky, auta (výška v m; přelezitelná jen 0.8–1.2 m);
  doors [{id, building, at, state: open|closed}] – dveře na hraně budovy (0.0.3e).
Vygenerovaný plán (`generated: true`, SeedReport města, docs/design/mesto.md pravidlo 39) nemusí mít
first_turn; budovy a překážky smí mít místo `rect` obrys `ring [[x,y], …]` (budova s `label` se popíše);
routes [{name, color, pts}] – lomené čáry; overlays [{name, cell, origin [x,y], values [[…] po řádcích],
colors {"hodnota": barva} | gradient [barva 0, barva max], labels}] – vrstva buněk (otevřenost, heatmapa),
-1 a u gradientu 0 se nekreslí.
"""
from __future__ import annotations

import argparse
import html
import json
import sys
from pathlib import Path

from zdz_paths import ROOT

LEVELS = ROOT / "docs" / "levels"
ACCESS = {"open": ("#7bc47f", "otevřená"), "locked": ("#e0a030", "zamčená"),
          "barricaded": ("#d96a3a", "barikáda"), "inaccessible": ("#8a8a8a", "nepřístupná")}
DOOR_STATES = ("open", "closed")
VAULT_HEIGHT = (0.8, 1.2)  # telo_a_utek.md pravidlo 27
DOOR_EDGE_TOL = 0.6  # jak daleko od hrany budovy smí dveře ležet (m)
ZONE_COLORS = ["#cfe8ff", "#e1f5d0", "#fff1c2", "#f6d6ee", "#d6f0ef", "#ffe0cc"]


def in_rect(p: list[float], r: list[float]) -> bool:
    return r[0] <= p[0] <= r[0] + r[2] and r[1] <= p[1] <= r[1] + r[3]


def on_edge(p: list[float], r: list[float], tol: float) -> bool:
    """Leží bod do `tol` od obvodu obdélníku (zevnitř i zvenku)?"""
    x0, y0, x1, y1 = r[0], r[1], r[0] + r[2], r[1] + r[3]
    if not (x0 - tol <= p[0] <= x1 + tol and y0 - tol <= p[1] <= y1 + tol):
        return False
    return min(abs(p[0] - x0), abs(p[0] - x1), abs(p[1] - y0), abs(p[1] - y1)) <= tol


def in_ring(p: list[float], ring: list[list[float]]) -> bool:
    """Leží bod uvnitř mnohoúhelníku (sudý počet průsečíků)?"""
    inside = False
    n = len(ring)
    for i in range(n):
        (x1, y1), (x2, y2) = ring[i], ring[(i + 1) % n]
        if (y1 <= p[1]) != (y2 <= p[1]) and p[0] < x1 + (p[1] - y1) / (y2 - y1) * (x2 - x1):
            inside = not inside
    return inside


def in_shape(p: list[float], item: dict) -> bool:
    return in_ring(p, item["ring"]) if "ring" in item else in_rect(p, item["rect"])


def overlay_color(ov: dict, v: float, vmax: float) -> str | None:
    """Barva buňky vrstvy, None = nekreslit."""
    if v < 0:
        return None
    if "colors" in ov:
        return ov["colors"].get(str(int(v)))
    if v == 0 or vmax <= 0:
        return None
    (r0, g0, b0), (r1, g1, b1) = (tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) for c in ov["gradient"])
    t = min(1.0, v / vmax)
    return "#%02x%02x%02x" % (round(r0 + (r1 - r0) * t), round(g0 + (g1 - g0) * t), round(b0 + (b1 - b0) * t))


def overlay_runs(ov: dict) -> list[tuple[int, int, int, str]]:
    """Běhy stejné barvy po řádcích: (řádek, sloupec, délka, barva)."""
    vmax = max((max(r) for r in ov["values"] if r), default=0)
    out = []
    for y, row in enumerate(ov["values"]):
        x = 0
        while x < len(row):
            col = overlay_color(ov, row[x], vmax)
            n = 1
            while x + n < len(row) and overlay_color(ov, row[x + n], vmax) == col:
                n += 1
            if col:
                out.append((y, x, n, col))
            x += n
    return out


def validate(plan: dict) -> list[str]:
    """Vrátí seznam chyb plánu (prázdný = v pořádku). Čistá funkce, testuje se."""
    errors: list[str] = []
    size = plan.get("size")
    if not (isinstance(size, list) and len(size) == 2 and size[0] > 0 and size[1] > 0):
        return ["size musí být [šířka, výška] v metrech"]
    half = [size[0] / 2, size[1] / 2]

    def inside(p: list[float]) -> bool:
        return abs(p[0]) <= half[0] and abs(p[1]) <= half[1]

    ids: set[str] = set()
    for kind in ("zones", "passages", "buildings", "loot", "first_turn", "markers", "obstacles", "doors"):
        for item in plan.get(kind, []):
            iid = item.get("id")
            if not iid:
                errors.append(f"{kind}: položka bez id")
            elif iid in ids:
                errors.append(f"duplicitní id '{iid}'")
            ids.add(iid)
    for kind in ("zones", "buildings", "obstacles"):
        for item in plan.get(kind, []):
            if "ring" in item:  # obrys na okraji výřezu smí přečnívat (náhled ho ořízne)
                ok = any(inside(p) for p in item["ring"])
            else:
                r = item["rect"]
                ok = inside([r[0], r[1]]) and inside([r[0] + r[2], r[1] + r[3]])
            if not ok:
                errors.append(f"{kind} '{item['id']}' leží mimo plochu úrovně")
    for r in plan.get("routes", []):
        if not all(inside(p) for p in r.get("pts", [])):
            errors.append(f"trasa '{r.get('name', '?')}' leží mimo plochu úrovně")
    for ov in plan.get("overlays", []):
        if not ("colors" in ov or len(ov.get("gradient", [])) == 2):
            errors.append(f"vrstva '{ov.get('name', '?')}': chybí colors nebo gradient [od, do]")
    for item in plan.get("buildings", []):
        if item.get("access") not in ACCESS:
            errors.append(f"budova '{item['id']}': access musí být {', '.join(ACCESS)}")
    for o in plan.get("obstacles", []):
        hgt = o.get("height", 0)
        if not hgt > 0:
            errors.append(f"překážka '{o['id']}': výška musí být > 0 m")
        elif o.get("vaultable") and not VAULT_HEIGHT[0] <= hgt <= VAULT_HEIGHT[1]:
            errors.append(f"překážka '{o['id']}': přelezitelná smí být vysoká {VAULT_HEIGHT[0]}–{VAULT_HEIGHT[1]} m, má {hgt} m")
    buildings = {b["id"]: b for b in plan.get("buildings", []) if "id" in b}
    for d in plan.get("doors", []):
        if d.get("state") not in DOOR_STATES:
            errors.append(f"dveře '{d['id']}': state musí být {', '.join(DOOR_STATES)}")
        b = buildings.get(d.get("building"))
        if b is None:
            errors.append(f"dveře '{d['id']}': budova '{d.get('building')}' neexistuje")
        elif "rect" in b and not on_edge(d["at"], b["rect"], DOOR_EDGE_TOL):
            errors.append(f"dveře '{d['id']}' neleží na hraně budovy '{b['id']}'")
    for item in plan.get("passages", []):
        if not (inside(item["from"]) and inside(item["to"])):
            errors.append(f"průchod '{item['id']}' leží mimo plochu úrovně")
    for item in plan.get("loot", []) + plan.get("first_turn", []) + plan.get("markers", []):
        if not inside(item["at"]):
            errors.append(f"'{item['id']}' leží mimo plochu úrovně")
    orders = [z["spread_order"] for z in plan.get("zones", []) if "spread_order" in z]
    if len(orders) != len(set(orders)):
        errors.append("zones: spread_order se opakuje (pořadí šíření musí být jednoznačné)")
    start = plan.get("player_start", {}).get("at")
    if not start:
        errors.append("chybí player_start.at")
    else:
        if not inside(start):
            errors.append("player_start leží mimo plochu úrovně")
        for b in plan.get("buildings", []):
            if b.get("access") in ("locked", "inaccessible") and in_shape(start, b):
                errors.append(f"player_start je uvnitř zamčené budovy '{b['id']}'")
    if not plan.get("first_turn") and not plan.get("generated"):
        errors.append("chybí first_turn (místo první proměny)")
    return errors


def load_base_map(plan: dict, enabled: bool = True) -> list[list[list[float]]]:
    """Obrysy budov z RÚIAN podkladu (`prepare_city.py`), posunuté o offset. Chybějící soubor = žádný podklad."""
    bm = plan.get("base_map")
    if not (enabled and bm):
        return []
    path = ROOT / bm["file"]
    if not path.exists():
        print(f"[zdz-level] podklad {bm['file']} neexistuje (spusť tools/prepare_city.py), kreslím bez něj")
        return []
    ox, oy = bm.get("offset", [0, 0])
    data = json.loads(path.read_text(encoding="utf-8"))
    return [[[x + ox, y + oy] for x, y in b["ring"]] for b in data.get("buildings", [])]


def render_svg(plan: dict, base: list | None = None, px_per_m: float | None = None) -> str:
    w, h = plan["size"]
    k = px_per_m or min(1100 / w, 800 / h)
    pad = 30

    def X(x: float) -> float: return (x + w / 2) * k + pad
    def Y(y: float) -> float: return (y + h / 2) * k + pad
    def R(r: list[float], **a: str) -> str:
        attrs = " ".join(f'{n.replace("_", "-")}="{v}"' for n, v in a.items())
        return f'<rect x="{X(r[0]):.1f}" y="{Y(r[1]):.1f}" width="{r[2] * k:.1f}" height="{r[3] * k:.1f}" {attrs}/>'
    def T(x: float, y: float, s: str, size: int = 12, **a: str) -> str:
        attrs = " ".join(f'{n.replace("_", "-")}="{v}"' for n, v in a.items())
        return f'<text x="{X(x):.1f}" y="{Y(y):.1f}" font-size="{size}" {attrs}>{html.escape(s)}</text>'

    o = [f'<defs><clipPath id="area"><rect x="{pad}" y="{pad}" width="{w * k:.1f}" height="{h * k:.1f}"/></clipPath></defs>',
         f'<rect x="{pad}" y="{pad}" width="{w * k:.1f}" height="{h * k:.1f}" fill="#fafaf5" stroke="#333"/>', '<g clip-path="url(#area)">']
    for ring in base or []:
        pts = " ".join(f"{X(x):.1f},{Y(y):.1f}" for x, y in ring)
        o.append(f'<polygon points="{pts}" fill="#dcdcdc" stroke="#bbb" stroke-width="0.5"/>')
    def P(ring: list, **a: str) -> str:
        attrs = " ".join(f'{n.replace("_", "-")}="{v}"' for n, v in a.items())
        return f'<polygon points="{" ".join(f"{X(x):.1f},{Y(y):.1f}" for x, y in ring)}" {attrs}/>'
    def centre(item: dict) -> tuple[float, float]:
        if "ring" in item:
            ring = item["ring"]
            return sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring)
        r = item["rect"]
        return r[0] + r[2] / 2, r[1] + r[3] / 2

    for i, z in enumerate(plan.get("zones", [])):
        o.append(R(z["rect"], fill=ZONE_COLORS[i % len(ZONE_COLORS)], fill_opacity="0.55", stroke="#7a8", stroke_dasharray="6 4"))
        order = f" (šíření #{z['spread_order']})" if "spread_order" in z else ""
        o.append(T(z["rect"][0] + 0.5, z["rect"][1] + 1.5, z["name"] + order, 12, fill="#456"))
    for ov in plan.get("overlays", []):
        c, (ox, oy) = ov["cell"], ov["origin"]
        o.append('<g opacity="0.45">')
        for y, x, n, col in overlay_runs(ov):
            o.append(f'<rect x="{X(ox + x * c):.1f}" y="{Y(oy + y * c):.1f}" width="{n * c * k:.1f}" height="{c * k:.1f}" fill="{col}"/>')
        o.append("</g>")
    for p in plan.get("passages", []):
        (x1, y1), (x2, y2) = p["from"], p["to"]
        o.append(f'<line x1="{X(x1):.1f}" y1="{Y(y1):.1f}" x2="{X(x2):.1f}" y2="{Y(y2):.1f}" '
                 f'stroke="#9bb" stroke-width="{p.get("width", 1) * k:.1f}" stroke-linecap="butt" opacity="0.6"/>')
        o.append(T((x1 + x2) / 2, (y1 + y2) / 2, p["name"], 11, fill="#255", text_anchor="middle"))
    for b in plan.get("buildings", []):
        color = ACCESS[b["access"]][0]
        if "ring" in b:
            o.append(P(b["ring"], fill=color, fill_opacity="0.75", stroke="#333", stroke_width="1"))
            if b.get("label"):
                o.append(T(*centre(b), b["label"], 12, text_anchor="middle", fill="#111", font_weight="bold"))
            continue
        o.append(R(b["rect"], fill=color, fill_opacity="0.75", stroke="#333", stroke_width="1.5"))
        label = f'{b["name"]} · {ACCESS[b["access"]][1]}' + (f' · loot {b["loot"]}' if b.get("loot") else "")
        o.append(T(b["rect"][0] + b["rect"][2] / 2, b["rect"][1] + b["rect"][3] / 2, label, 11, text_anchor="middle", fill="#111"))
    for ob in plan.get("obstacles", []):
        vault = ob.get("vaultable", False)
        if "ring" in ob:  # vygenerovaný plán: stovky překážek, bez popisků
            o.append(P(ob["ring"], fill="#3c8d5a" if vault else "#555", stroke="none"))
            continue
        o.append(R(ob["rect"], fill="#3c8d5a" if vault else "#555", fill_opacity="0.9" if not vault else "0.8",
                   stroke="#1d4d2e" if vault else "#222", stroke_dasharray="3 2" if vault else "none"))
        cx, cy = ob["rect"][0] + ob["rect"][2] / 2, ob["rect"][1] + ob["rect"][3] / 2
        thin = min(ob["rect"][2], ob["rect"][3]) < 1.0
        label = f'{ob.get("name", ob["id"])} {ob["height"]:.1f} m' + (" ⤴" if vault else "")
        o.append(T(cx, cy - 0.5 if thin else cy + 0.3, label, 10, text_anchor="middle", fill="#1d4d2e" if vault else "#fff" if not thin else "#222"))
    for r in plan.get("routes", []):
        pts = " ".join(f"{X(x):.1f},{Y(y):.1f}" for x, y in r["pts"])
        o.append(f'<polyline points="{pts}" fill="none" stroke="{r.get("color", "#1f5fd0")}" stroke-width="3" '
                 f'stroke-linejoin="round" opacity="0.85"/>')
    for d in plan.get("doors", []):
        x, y = X(d["at"][0]), Y(d["at"][1])
        closed = d.get("state") == "closed"
        o.append(f'<rect x="{x - 6:.1f}" y="{y - 6:.1f}" width="12" height="12" fill="{"#7a4a1e" if closed else "#fff"}" '
                 f'stroke="#7a4a1e" stroke-width="2.5"/>')
        o.append(T(d["at"][0], d["at"][1] - 0.9, d.get("name", d["id"]), 10, text_anchor="middle", fill="#5a3410"))
    o.append("</g>")  # body a popisky se neořezávají (domov u okraje výřezu)
    for l in plan.get("loot", []):
        o.append(f'<rect x="{X(l["at"][0]) - 5:.1f}" y="{Y(l["at"][1]) - 5:.1f}" width="10" height="10" fill="#e6b800" stroke="#333"/>')
        o.append(T(l["at"][0] + 0.4, l["at"][1] - 0.4, l.get("kind", "loot"), 10, fill="#640"))
    for t in plan.get("first_turn", []):
        x, y = X(t["at"][0]), Y(t["at"][1])
        o.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="11" fill="#c0392b" fill-opacity="0.85" stroke="#fff" stroke-width="2"/>'
                 f'<text x="{x:.1f}" y="{y + 4:.1f}" font-size="11" text-anchor="middle" fill="#fff">Z</text>')
        o.append(T(t["at"][0] + 0.9, t["at"][1] + 0.3, t.get("note", "první proměna"), 11, fill="#900"))
    for m in plan.get("markers", []):
        x, y = X(m["at"][0]), Y(m["at"][1])
        o.append(f'<polygon points="{x:.1f},{y - 8:.1f} {x + 8:.1f},{y:.1f} {x:.1f},{y + 8:.1f} {x - 8:.1f},{y:.1f}" '
                 f'fill="#6b1020" stroke="#fff" stroke-width="1.5"/>')
        o.append(T(m["at"][0] - 0.3, m["at"][1] + 1.4, m.get("note", m["id"]), 11, fill="#6b1020"))  # pod značku, ať se nepere s popiskem zóny
    s = plan["player_start"]["at"]
    o.append(f'<polygon points="{X(s[0]):.1f},{Y(s[1]) - 12:.1f} {X(s[0]) + 10:.1f},{Y(s[1]) + 8:.1f} {X(s[0]) - 10:.1f},{Y(s[1]) + 8:.1f}" '
             f'fill="#2060d0" stroke="#fff" stroke-width="2"/>')
    o.append(T(s[0] + 0.9, s[1] + 0.5, "start hráče", 11, fill="#124", font_weight="bold"))
    # Měřítko 10 m.
    o.append(f'<line x1="{pad}" y1="{h * k + pad + 18:.1f}" x2="{pad + 10 * k:.1f}" y2="{h * k + pad + 18:.1f}" stroke="#000" stroke-width="3"/>'
             f'<text x="{pad + 10 * k + 6:.1f}" y="{h * k + pad + 22:.1f}" font-size="11">10 m</text>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w * k + 2 * pad:.0f}" height="{h * k + 2 * pad + 30:.0f}" '
            f'font-family="Segoe UI, Arial, sans-serif">' + "".join(o) + "</svg>")


def render_html(plan: dict, base: list | None = None) -> str:
    legend = "".join(f'<li><span style="background:{c}"></span>{n}</li>' for c, n in ACCESS.values())
    extra = "".join(f'<li><span style="background:{r.get("color", "#1f5fd0")}"></span>{html.escape(r["name"])}</li>'
                    for r in plan.get("routes", []))
    for ov in plan.get("overlays", []):
        if "colors" in ov:
            extra += "".join(f'<li><span style="background:{c};opacity:0.6"></span>{html.escape(ov["name"])}: '
                             f'{html.escape(ov.get("labels", {}).get(v, v))}</li>' for v, c in ov["colors"].items())
        else:
            extra += (f'<li><span style="background:linear-gradient(90deg,{ov["gradient"][0]},{ov["gradient"][1]})"></span>'
                      f'{html.escape(ov["name"])}</li>')
    return f"""<!doctype html><html lang="cs"><meta charset="utf-8"><title>Plán úrovně: {html.escape(plan.get('title', plan['name']))}</title>
<style>body{{font-family:Segoe UI,Arial,sans-serif;margin:20px;color:#222}}ul{{list-style:none;padding:0;display:flex;gap:18px}}
li span{{display:inline-block;width:14px;height:14px;margin-right:6px;vertical-align:middle;border:1px solid #333}}</style>
<h1>{html.escape(plan.get('title', plan['name']))}</h1><p>{html.escape(plan.get('note', ''))}</p>
<ul>{legend}<li><span style="background:#e6b800"></span>loot</li><li><span style="background:#c0392b"></span>první proměna</li><li><span style="background:#6b1020"></span>bod scénáře</li><li><span style="background:#2060d0"></span>start hráče</li><li><span style="background:#3c8d5a"></span>přelezitelná překážka ⤴</li><li><span style="background:#555"></span>nepřelezitelná překážka</li><li><span style="background:#7a4a1e"></span>dveře zavřené (□ otevřené)</li>{extra}</ul>
{render_svg(plan, base)}
<p><small>Generováno z docs/levels/{html.escape(plan['name'])}.json (tools/level_plan.py). Připomínky piš tomu, kdo plán vede, nebo přímo do JSON.</small></p></html>"""


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser()
    ap.add_argument("level", help="jméno plánu (docs/levels/<jméno>.json) nebo cesta k .json")
    ap.add_argument("--no-base-map", action="store_true")
    args = ap.parse_args()
    path = Path(args.level) if args.level.endswith(".json") else LEVELS / f"{args.level}.json"
    plan = json.loads(path.read_text(encoding="utf-8"))
    plan.setdefault("name", path.stem)
    errors = validate(plan)
    for e in errors:
        print(f"[zdz-level] CHYBA: {e}")
    if errors:
        sys.exit(1)
    out = path.with_suffix(".html")
    out.write_text(render_html(plan, load_base_map(plan, not args.no_base_map)), encoding="utf-8")
    print(f"[zdz-level] {path.name} → {out}")


if __name__ == "__main__":
    main()
