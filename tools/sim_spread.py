"""Simulace šíření mimo hru (0.0.9a, docs/design/sireni.md pravidlo 46).

Použití: python tools/sim_spread.py --seeds 1-10 [--preset sireni_plocha] [--plan sireni_plocha]
         [--grid 2x2x200] [--minutes 22] [--set rychlost=2,gather_s=30] [--out docs/sim/sireni.html]

Spustí headless Godot se skriptem game/tools/sim_spread.gd. Ten volá stejné static funkce jako hra
(SpreadSim), Python z výstupu jen vyrobí HTML: p a stav zón v čase, trasu fronty a milníky osy
proti oknům z pravidla 11. Pravidla se do Pythonu nekopírují.
"""
from __future__ import annotations

import argparse
import html
import json
import subprocess
import sys

from zdz_paths import GAME, ROOT, godot

OUT = ROOT / "docs" / "sim" / "sireni.html"
STATE_COLORS = ["#7bc47f", "#e0c030", "#e07a30", "#b02828"]
STATE_NAMES = ["klid", "nervozita", "chaos", "padlá"]
ZONE_LINES = ["#2b6cb0", "#c05621", "#2f855a", "#805ad5", "#b83280", "#718096"]
# Okna osy (pravidlo 11) v minutách; jen pro výchozí preset a mřížku 2 × 2 po 200 m.
WINDOWS = [
    ("start_nervous", "Startovní zóna v nervozitě", 0.0, 1.0),
    ("start_chaos", "Startovní zóna v chaosu", 2.0, 4.0),
    ("source_fall", "Zdroj padne", 8.0, 10.0),
    ("front_at_start_zone", "Fronta vstoupí do startovní zóny", 12.0, 16.0),
    # Zóna hráče = domov (pravidlo 53); diagonální domov má okno prodloužené na 12–18 min (sireni.md 15.8).
    ("front_at_home_zone", "Fronta vstoupí do zóny domova", 12.0, 18.0),
    ("all_fallen", "Padne všechno", 0.0, 19.0),
]


def run_sim(args: argparse.Namespace) -> dict:
    cmd = [godot(), "--headless", "--path", str(GAME), "-s", "res://tools/sim_spread.gd", "--",
           "--seeds", args.seeds, "--minutes", str(args.minutes)]
    for key in ("preset", "plan", "grid", "start", "home"):
        value = getattr(args, key)
        if value:
            cmd += [f"--{key}", value]
    if args.set:
        cmd += ["--set", args.set]
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    for line in (proc.stdout + proc.stderr).splitlines():
        if line.startswith("ZDZ_SIM "):
            return json.loads(line[len("ZDZ_SIM "):])
    sys.exit("Simulace nevypsala výsledek:\n" + proc.stdout[-2000:] + proc.stderr[-2000:])


def milestone_rows(data: dict) -> list[dict]:
    """Řádky tabulky milníků: okno, hodnoty po seedech (minuty), zda všechny v okně."""
    rows = []
    for key, label, lo, hi in WINDOWS:
        values = [r["milestones"].get(key, -1) / 60.0 if r["milestones"].get(key, -1) >= 0 else None for r in data["runs"]]
        ok = all(v is not None and lo <= v <= hi for v in values)
        rows.append({"key": key, "label": label, "lo": lo, "hi": hi, "values": values, "ok": ok})
    return rows


def chart(run: dict, zones: dict, minutes: float) -> str:
    w, h, left, bottom = 760, 200, 36, 24
    sx = (w - left - 8) / (minutes * 60.0)
    parts = [f'<svg viewBox="0 0 {w} {h + bottom}" width="{w}" height="{h + bottom}" xmlns="http://www.w3.org/2000/svg">',
             f'<rect x="{left}" y="4" width="{w - left - 8}" height="{h - 8}" fill="#fafafa" stroke="#ccc"/>']
    for m in range(0, int(minutes) + 1, 2):
        x = left + m * 60 * sx
        parts.append(f'<line x1="{x:.1f}" y1="4" x2="{x:.1f}" y2="{h - 4}" stroke="#eee"/>'
                     f'<text x="{x:.1f}" y="{h + 12}" font-size="10" text-anchor="middle">{m}</text>')
    fronts = [e for e in run["events"] if e["type"] in ("front_started", "front_entered", "front_done")]
    for e in fronts:
        x = left + e["t"] * sx
        parts.append(f'<line x1="{x:.1f}" y1="4" x2="{x:.1f}" y2="{h - 4}" stroke="#b02828" stroke-dasharray="3 3"/>'
                     f'<text x="{x + 2:.1f}" y="14" font-size="9" fill="#b02828">{e["type"].replace("front_", "fronta ")}</text>')
    for i, zid in enumerate(zones):
        pts = run["series"][zid]
        color = ZONE_LINES[i % len(ZONE_LINES)]
        path = " ".join(f"{left + t * sx:.1f},{h - 4 - p * (h - 8):.1f}" for t, p, _ in pts)
        parts.append(f'<polyline fill="none" stroke="{color}" stroke-width="1.6" points="{path}"/>')
        last_state = -1
        for t, p, st in pts:
            if st != last_state:
                last_state = st
                parts.append(f'<circle cx="{left + t * sx:.1f}" cy="{h - 4 - p * (h - 8):.1f}" r="3.5" fill="{STATE_COLORS[st]}" stroke="#333" stroke-width=".5"/>')
    legend = " ".join(f'<tspan fill="{ZONE_LINES[i % len(ZONE_LINES)]}">■ {html.escape(z)}</tspan>' for i, z in enumerate(zones))
    parts.append(f'<text x="{left}" y="{h + 22}" font-size="10">{legend}</text></svg>')
    return "\n".join(parts)


def route_svg(data: dict, run: dict) -> str:
    xs = [pt[0] for z in data["zones"].values() for pt in z["polygon"]]
    ys = [pt[1] for z in data["zones"].values() for pt in z["polygon"]]
    x0, y0, x1, y1 = min(xs), min(ys), max(xs), max(ys)
    scale = 360 / max(x1 - x0, y1 - y0)
    def tx(x: float) -> float: return (x - x0) * scale + 6
    def ty(y: float) -> float: return (y - y0) * scale + 6
    parts = [f'<svg width="{(x1 - x0) * scale + 12:.0f}" height="{(y1 - y0) * scale + 12:.0f}" xmlns="http://www.w3.org/2000/svg">']
    for zid, z in data["zones"].items():
        pts = " ".join(f"{tx(p[0]):.1f},{ty(p[1]):.1f}" for p in z["polygon"])
        fill = "#ffe0cc" if zid == run["source"] else ("#cfe8ff" if zid == data["start"] else "#f4f4f4")
        parts.append(f'<polygon points="{pts}" fill="{fill}" stroke="#888"/>'
                     f'<text x="{tx(z["center"][0]):.1f}" y="{ty(z["center"][1]):.1f}" font-size="10" text-anchor="middle">{zid}</text>')
    if run["head"]:
        path = " ".join(f"{tx(x):.1f},{ty(y):.1f}" for _, x, y in run["head"])
        parts.append(f'<polyline points="{path}" fill="none" stroke="#b02828" stroke-width="2"/>')
    parts.append("</svg>")
    return "\n".join(parts)


def build_html(data: dict, windows: bool) -> str:
    minutes = data["minutes"]
    out = ["<!doctype html><meta charset='utf-8'><title>Simulace šíření</title>",
           "<style>body{font:14px sans-serif;max-width:900px;margin:20px auto}td,th{border:1px solid #ccc;padding:3px 8px}"
           "table{border-collapse:collapse}.ok{background:#e1f5d0}.bad{background:#f8d0d0}h3{margin-top:28px}</style>",
           f"<h1>Šíření: simulace osy ({html.escape(data['graph'])})</h1>",
           f"<p>Startovní zóna <b>{data['start']}</b>, {len(data['runs'])} seedů, {minutes:g} min. "
           f"Rychlost šíření {data['params']['tune_spread_speed']:g}×, rychlost fronty {data['params']['tune_front_speed']:g} m/s. "
           "Kruhy na křivkách = změna stavu zóny (zelená klid, žlutá nervozita, oranžová chaos, červená padlá), "
           "červené čáry = fronta.</p>"]
    runs = data["runs"]
    out.append("<h2>Milníky (minuty)</h2><table><tr><th>Milník</th><th>Okno</th>" +
               "".join(f"<th>seed {r['seed']}</th>" for r in runs) + "</tr>")
    for key, label, lo, hi in WINDOWS:
        cells = []
        for r in runs:
            v = r["milestones"].get(key, -1)
            minute = v / 60.0 if v >= 0 else None
            ok = minute is not None and lo <= minute <= hi
            cls = ("ok" if ok else "bad") if windows else ""
            cells.append(f"<td class='{cls}'>{'–' if minute is None else f'{minute:.1f}'}</td>")
        window = f"{lo:g}–{hi:g}" if windows else "(mimo okna)"
        out.append(f"<tr><td>{label}</td><td>{window}</td>{''.join(cells)}</tr>")
    out.append("</table>")
    # Předzvěst: čas od vyražení fronty do vstupu do zóny hráče.
    out.append("<h2>Předzvěst fronty</h2><table><tr><th>Seed</th><th>Zdroj</th><th>Fronta vyrazí</th><th>Vstoupí do zóny domova</th><th>Cesta (s)</th></tr>")
    for r in runs:
        m = r["milestones"]
        a, b = m["front_start"], m.get("front_at_home_zone", m["front_at_start_zone"])
        out.append(f"<tr><td>{r['seed']}</td><td>{r['source']}</td><td>{a / 60:.1f}</td><td>{b / 60:.1f}</td><td>{b - a:.0f}</td></tr>"
                   if a >= 0 and b >= 0 else f"<tr><td>{r['seed']}</td><td>{r['source']}</td><td colspan=3>fronta nedošla</td></tr>")
    out.append("</table>")
    # Proud a voda domova (0.0.9b): čas v minutách, – = do konce simulace nenastalo.
    out.append("<h2>Proud a voda domova (min)</h2><table><tr><th>Seed</th><th>Proud OFF</th>"
               + "".join(f"<th>Voda {f}. patro</th>" for f in range(5)) + "</tr>")
    def fmt(v: float) -> str:
        return "–" if v < 0 else f"{v / 60:.1f}"
    for r in runs:
        u = r.get("utility")
        if u:
            out.append(f"<tr><td>{r['seed']}</td><td>{fmt(u['power_off'])}</td>"
                       + "".join(f"<td>{fmt(v)}</td>" for v in u["water_off"]) + "</tr>")
    out.append("</table>")
    for r in runs[:6]:
        out.append(f"<h3>Seed {r['seed']}, zdroj {r['source']}</h3>")
        out.append(chart(r, data["zones"], minutes))
        out.append(route_svg(data, r))
        names = "; ".join(f"{e['t'] / 60:.1f} min {e['zone']} → {STATE_NAMES[e['state']]}" for e in r["events"]
                          if e["type"] == "state" and e["state"] >= 2)
        out.append(f"<p style='font-size:12px'>{html.escape(names)}</p>")
    return "\n".join(out)


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--seeds", default="1-10")
    parser.add_argument("--preset", help="jméno souboru v game/presets (bez .json)")
    parser.add_argument("--plan", help="plán úrovně v docs/levels (bez .json), jinak mřížka")
    parser.add_argument("--grid", help="mřížka SLOUPCExŘÁDKYxVELIKOST, výchozí 2x2x200")
    parser.add_argument("--start", help="startovní zóna (výchozí první)")
    parser.add_argument("--home", help="zóna domova = zóna hráče pro volbu cíle fronty (výchozí safe_home z plánu, jinak start)")
    parser.add_argument("--minutes", type=float, default=22.0)
    parser.add_argument("--set", help="přepis tune hodnot: spread_speed=2,front_speed=1.5")
    parser.add_argument("--out", default=str(OUT))
    args = parser.parse_args()
    data = run_sim(args)
    windows = not (args.preset or args.plan or args.grid) and not args.set
    OUT_PATH = ROOT / args.out if not args.out.startswith(("/", "C:", "c:")) else __import__("pathlib").Path(args.out)
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(build_html(data, windows), encoding="utf-8")
    for row in milestone_rows(data) if windows else []:
        flag = "ok " if row["ok"] else "MIMO"
        vals = ", ".join("–" if v is None else f"{v:.1f}" for v in row["values"])
        print(f"[sim] {flag} {row['label']} ({row['lo']:g}–{row['hi']:g} min): {vals}")
    print(f"[sim] {OUT_PATH}")


if __name__ == "__main__":
    main()
