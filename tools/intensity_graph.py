"""Graf intenzity z záznamu pokusů (sireni.md pravidlo 45): `python tools/export_runs.py --intensity`.

Z .jsonl bere řádky `intensity` (i, phase každou sekundu) a události předzvěsti fronty
(`front_heard_at`, `front_at_street`, `front_passed`) a `zone_state`. Výstup HTML+SVG vedle záznamu.
"""
from __future__ import annotations

import html
import json
from pathlib import Path

PHASES = ["náběh", "vrchol", "doznění", "oddech"]
PHASE_COLORS = ["#4a90d9", "#d94a4a", "#d9a64a", "#5fb36b"]
MARKS = {"front_heard_at": ("slyšet frontu", "#b04ad9"), "front_at_street": ("v ulici", "#d94a4a"),
         "front_passed": ("prošla", "#444444")}
W, H, PAD = 900, 260, 40


def load_rows(path: Path) -> list[dict]:
    rows = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line:
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError:
                continue
    return rows


def series(rows: list[dict]) -> dict:
    """Body intenzity [t, i, phase], značky předzvěsti {kind: [t…]} a změny stavů zón."""
    points = [[float(r["t"]), float(r["i"]), int(r["phase"])] for r in rows if r.get("k") == "intensity"]
    marks: dict[str, list[float]] = {k: [] for k in MARKS}
    for r in rows:
        if r.get("k") in marks:
            marks[r["k"]].append(float(r["t"]))
    zones = [[float(r["t"]), str(r["zone"]), int(r["state"])] for r in rows if r.get("k") == "zone_state"]
    return {"points": points, "marks": marks, "zones": zones}


def foreshadow_seconds(data: dict) -> float | None:
    """Sekundy mezi prvním slyšitelným zvukem fronty a vstupem do ulice hráče (kritérium G5 1)."""
    heard = data["marks"]["front_heard_at"]
    street = data["marks"]["front_at_street"]
    if not heard or not street:
        return None
    return street[0] - heard[0]


def render_svg(data: dict) -> str:
    pts = data["points"]
    if not pts:
        return "<p>Záznam nemá řádky intenzity.</p>"
    t_max = max(max(p[0] for p in pts), 1.0)

    def x(t: float) -> float:
        return PAD + (W - 2 * PAD) * t / t_max

    def y(i: float) -> float:
        return H - PAD - (H - 2 * PAD) * i

    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" style="background:#fafafa">']
    out.append(f'<line x1="{PAD}" y1="{y(0)}" x2="{W - PAD}" y2="{y(0)}" stroke="#999"/>')
    for a, b in zip(pts, pts[1:]):
        out.append(f'<line x1="{x(a[0]):.1f}" y1="{y(a[1]):.1f}" x2="{x(b[0]):.1f}" y2="{y(b[1]):.1f}" '
                   f'stroke="{PHASE_COLORS[a[2] % 4]}" stroke-width="2"/>')
    for kind, times in data["marks"].items():
        label, color = MARKS[kind]
        for t in times:
            out.append(f'<line x1="{x(t):.1f}" y1="{PAD}" x2="{x(t):.1f}" y2="{H - PAD}" stroke="{color}" '
                       f'stroke-dasharray="4 3"/><text x="{x(t) + 3:.1f}" y="{PAD + 10}" font-size="10" '
                       f'fill="{color}">{html.escape(label)}</text>')
    out.append(f'<text x="{PAD}" y="{H - 12}" font-size="11">čas 0–{t_max:.0f} s</text></svg>')
    return "".join(out)


def render_html(name: str, data: dict) -> str:
    fs = foreshadow_seconds(data)
    legend = " ".join(f'<span style="color:{c}">■ {n}</span>' for n, c in zip(PHASES, PHASE_COLORS))
    note = "předzvěst: neměřeno" if fs is None else f"předzvěst: {fs:.0f} s (cíl aspoň 20 s)"
    return (f'<!doctype html><meta charset="utf-8"><title>Intenzita {html.escape(name)}</title>'
            f'<h1>Intenzita: {html.escape(name)}</h1><p>{legend}</p><p>{note}</p>{render_svg(data)}')


def write_graph(path: Path) -> Path:
    out = path.with_suffix(".intenzita.html")
    out.write_text(render_html(path.stem, series(load_rows(path))), encoding="utf-8")
    return out
