"""Generátor low-poly paneláku.

Parametry (art/assets.toml → params):
    floors               počet podlaží
    sections             počet sekcí (vchodů)
    windows_per_section  oken na podlaží v jedné sekci (bez schodiště)
    depth                hloubka domu v metrech
    floor_height         výška podlaží
    panel                barva panelů (název z palette.json)
    accent               barva schodišťového pruhu a zábradlí
    balconies            balkony na zadní straně
    roof_rooms           strojovny výtahu na střeše

Osy: X = šířka, Y = hloubka (přední strana se vchody je -Y), Z = nahoru.
Počátek: střed půdorysu na zemi.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

from zdz_common import Builder, run_generator  # noqa: E402

DEFAULTS = {
    "floors": 8,
    "sections": 3,
    "windows_per_section": 4,
    "depth": 11.0,
    "floor_height": 2.8,
    "panel": "panel_bezovy",
    "accent": "panel_okrovy",
    "balconies": True,
    "roof_rooms": True,
}

WINDOW_MODULE = 2.7   # šířka jednoho okenního pole
STAIR_WIDTH = 2.4     # šířka schodišťového pruhu


def window(b: Builder, x: float, z: float, face_y: float, w=1.6, h=1.5):
    """Okno na přední (face_y < 0) nebo zadní (face_y > 0) stěně."""
    out = -1.0 if face_y < 0 else 1.0
    back = "+y" if out < 0 else "-y"
    b.box((x, face_y + out * 0.03, z), (w, 0.06, h), "ram_bily", skip={back})
    gy = face_y + out * 0.061
    gw, gh = (w - 0.24) / 2, (h - 0.24) / 2
    if out < 0:
        corners = [(x - gw, gy, z - gh), (x + gw, gy, z - gh), (x + gw, gy, z + gh), (x - gw, gy, z + gh)]
    else:
        corners = [(x + gw, gy, z - gh), (x - gw, gy, z - gh), (x - gw, gy, z + gh), (x + gw, gy, z + gh)]
    b.quad(corners, "sklo")


def build(p: dict, b: Builder):
    floors, sections = int(p["floors"]), int(p["sections"])
    n_win, depth, fh = int(p["windows_per_section"]), float(p["depth"]), float(p["floor_height"])
    sec_w = n_win * WINDOW_MODULE + STAIR_WIDTH
    width, height = sections * sec_w, floors * fh
    front, back = -depth / 2, depth / 2

    # Tělo, sokl, spáry mezi panely
    b.box((0, 0, height / 2), (width, depth, height), p["panel"], skip={"-z", "+z"})
    b.box((0, 0, 0.3), (width + 0.1, depth + 0.1, 0.6), "beton_tmavy", skip={"-z"})
    for i in range(1, floors):
        b.box((0, 0, i * fh), (width + 0.04, depth + 0.04, 0.08), "beton_svetly", skip={"-z", "+z"})

    # Střecha: asfalt + atika + strojovny
    b.quad([(-width / 2, front, height), (width / 2, front, height),
            (width / 2, back, height), (-width / 2, back, height)], "strecha_asfalt")
    t = 0.25
    for cx, cy, sx, sy in ((0, front + t / 2, width, t), (0, back - t / 2, width, t),
                           (-width / 2 + t / 2, 0, t, depth), (width / 2 - t / 2, 0, t, depth)):
        b.box((cx, cy, height + 0.35), (sx, sy, 0.7), "beton_tmavy", skip={"-z"})

    for s in range(sections):
        x0 = -width / 2 + s * sec_w
        left = n_win // 2
        stair_x = x0 + left * WINDOW_MODULE + STAIR_WIDTH / 2
        cols = [x0 + WINDOW_MODULE * (k + 0.5) for k in range(left)]
        cols += [stair_x + STAIR_WIDTH / 2 + WINDOW_MODULE * (k + 0.5) for k in range(n_win - left)]

        # Schodišťový pruh, vchod, stříška
        b.box((stair_x, front - 0.02, height / 2), (STAIR_WIDTH, 0.04, height), p["accent"], skip={"+y"})
        b.box((stair_x, front - 0.04, 1.05), (1.4, 0.06, 2.1), "drevo_tmave", skip={"+y"})
        b.box((stair_x, front - 0.8, 2.6), (2.8, 1.6, 0.15), "beton")
        for i in range(1, floors):
            window(b, stair_x, i * fh + 0.2, front - 0.04, w=0.9, h=1.3)

        # Okna vpředu i vzadu, balkony vzadu
        for i in range(floors):
            z = i * fh + 1.45
            for k, x in enumerate(cols):
                window(b, x, z, front)
                window(b, x, z, back)
                if p["balconies"] and i >= 1 and k in (0, len(cols) - 1):
                    bz = i * fh
                    b.box((x, back + 0.65, bz + 0.075), (2.6, 1.3, 0.15), "beton_svetly")
                    b.box((x, back + 1.27, bz + 0.6), (2.6, 0.06, 0.9), p["accent"])
            window(b, stair_x, i * fh + 1.45, back, w=1.0, h=1.0)

        if p["roof_rooms"]:
            b.box((stair_x, 0, height + 1.2), (3.0, 3.6, 2.4), "beton", skip={"-z"})


if __name__ == "__main__":
    run_generator("panelak", build, DEFAULTS)
