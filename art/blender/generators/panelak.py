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
    roof_rooms           strojovny výtahu na střeše (cihlově oranžové, nad každou druhou sekcí)
    chimneys             malé komínky na střeše
    panel_joints         mřížka panelových spár ~3 m na čelní a zadní stěně
    balcony_colors       barvy výplní balkonů, střídají se po patrech
    canopy               šikmé stříšky nad vchody se sloupky, podesta, rámeček dveří
    balcony_front        počet balkonů na podlaží a sekci na čelní straně (0-2)
    section_colors       barvy panelů po sekcích (cyklicky); prázdné = `panel`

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
    "chimneys": True,
    "panel_joints": True,
    "balcony_colors": ["cervena", "pastel_modra", "okr"],
    "canopy": True,
    "balcony_front": 1,
    "section_colors": [],
}

JOINT_MODULE = 3.0    # rozteč svislých panelových spár

FRONT_AXES = (1, 2)    # indexy okenních os pro čelní balkony (u schodiště)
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


def canopy(b: Builder, x: float, front: float, w=3.4, proj=1.8, zh=2.75, drop=0.3, th=0.1):
    """Šikmá stříška (klín) nad vchodem + dva sloupky."""
    xl, xr, y0, y1, zl = x - w / 2, x + w / 2, front, front - proj, zh - drop
    b.quad([(xl, y1, zl), (xr, y1, zl), (xr, y0, zh), (xl, y0, zh)], "kov_sedy")
    b.quad([(xl, y0, zh - th), (xr, y0, zh - th), (xr, y1, zl - th), (xl, y1, zl - th)], "beton_tmavy")
    b.quad([(xl, y1, zl - th), (xr, y1, zl - th), (xr, y1, zl), (xl, y1, zl)], "beton_tmavy")
    b.quad([(xr, y1, zl - th), (xr, y0, zh - th), (xr, y0, zh), (xr, y1, zl)], "beton_tmavy")
    b.quad([(xl, y0, zh - th), (xl, y1, zl - th), (xl, y1, zl), (xl, y0, zh)], "beton_tmavy")
    for sx in (xl + 0.1, xr - 0.1):
        b.box((sx, y1 + 0.1, (zl - th) / 2), (0.1, 0.1, zl - th), "kov_sedy", skip={"-z", "+z"})
    # Podesta a schůdek před dveřmi
    b.box((x, front - 0.9, 0.1), (3.0, 1.8, 0.2), "beton_svetly", skip={"-z"})
    b.box((x, front - 2.05, 0.05), (2.2, 0.5, 0.1), "beton_svetly", skip={"-z"})


def gable_window(b: Builder, x_face: float, out: float, y: float, z: float, w=0.7, h=1.0):
    """Úzké okno na boční štítu (out = +1 pro +x, -1 pro -x)."""
    skip = {"-x"} if out > 0 else {"+x"}
    b.box((x_face + out * 0.03, y, z), (0.06, w, h), "ram_bily", skip=skip)
    gx = x_face + out * 0.061
    gw, gh = (w - 0.2) / 2, (h - 0.2) / 2
    if out > 0:
        c = [(gx, y - gw, z - gh), (gx, y + gw, z - gh), (gx, y + gw, z + gh), (gx, y - gw, z + gh)]
    else:
        c = [(gx, y + gw, z - gh), (gx, y - gw, z - gh), (gx, y - gw, z + gh), (gx, y + gw, z + gh)]
    b.quad(c, "sklo")


def build(p: dict, b: Builder):
    floors, sections = int(p["floors"]), int(p["sections"])
    n_win, depth, fh = int(p["windows_per_section"]), float(p["depth"]), float(p["floor_height"])
    sec_w = n_win * WINDOW_MODULE + STAIR_WIDTH
    width, height = sections * sec_w, floors * fh
    front, back = -depth / 2, depth / 2

    # Tělo, sokl, spáry mezi panely
    sec_cols = p["section_colors"] or [p["panel"]]
    for s in range(sections):
        b.box((-width / 2 + (s + 0.5) * sec_w, 0, height / 2), (sec_w, depth, height),
              sec_cols[s % len(sec_cols)], skip={"-z", "+z", "-x", "+x"})
    # Boční štíty: holý beton, technické pruhy a úzká okna
    for out in (-1, 1):
        xf = out * width / 2
        b.quad([(xf, out * -depth / 2, 0), (xf, out * depth / 2, 0), (xf, out * depth / 2, height),
                (xf, out * -depth / 2, height)], "beton")
        for gy in (-depth / 4, depth / 4):
            b.box((xf + out * 0.015, gy, height / 2 + 0.3), (0.03, 0.14, height - 0.6), "beton_tmavy",
                  skip={"-z", "+z", "-x" if out > 0 else "+x"})
        for i in range(1, floors):
            gable_window(b, xf, out, 0, i * fh + 1.45)
    b.box((0, 0, 0.3), (width + 0.1, depth + 0.1, 0.6), "sokl_tmavy", skip={"-z"})
    for i in range(1, floors):
        b.box((0, 0, i * fh), (width + 0.04, depth + 0.04, 0.08), "beton_svetly", skip={"-z", "+z"})
    if p["panel_joints"]:
        # Svislé spáry po ~3 m, vystouplé 1,5 cm (v místě oken je překrývá rám).
        n = int(width // JOINT_MODULE)
        for k in range(1, n + 1):
            jx = -width / 2 + k * JOINT_MODULE
            if jx >= width / 2 - 0.2:
                continue
            for fy, out in ((front, -1), (back, 1)):
                b.box((jx, fy + out * 0.015, (height - 0.6) / 2 + 0.6), (0.14, 0.03, height - 0.6),
                      "beton", skip={"-z", "+z", "+y" if out < 0 else "-y"})

    # Střecha: asfalt + atika + strojovny
    b.quad([(-width / 2, front, height), (width / 2, front, height),
            (width / 2, back, height), (-width / 2, back, height)], "strecha_asfalt")
    t = 0.25
    for cx, cy, sx, sy in ((0, front + t / 2, width, t), (0, back - t / 2, width, t),
                           (-width / 2 + t / 2, 0, t, depth), (width / 2 - t / 2, 0, t, depth)):
        b.box((cx, cy, height + 0.35), (sx, sy, 0.7), "beton_tmavy", skip={"-z"})
        b.box((cx, cy, height + 0.74), (sx + (0.1 if sx < sy else 0), sy + (0.1 if sy < sx else 0), 0.08),
              "beton_svetly", skip={"-z"})

    for s in range(sections):
        x0 = -width / 2 + s * sec_w
        left = n_win // 2
        stair_x = x0 + left * WINDOW_MODULE + STAIR_WIDTH / 2
        cols = [x0 + WINDOW_MODULE * (k + 0.5) for k in range(left)]
        cols += [stair_x + STAIR_WIDTH / 2 + WINDOW_MODULE * (k + 0.5) for k in range(n_win - left)]

        # Schodišťový pruh, vchod, stříška
        b.box((stair_x, front - 0.02, height / 2), (STAIR_WIDTH, 0.04, height), p["accent"], skip={"+y"})
        b.box((stair_x, front - 0.025, 1.1), (1.7, 0.05, 2.2), "ram_bily", skip={"+y"})
        b.box((stair_x, front - 0.04, 1.05), (1.4, 0.06, 2.1), "drevo_tmave", skip={"+y"})
        if p["canopy"]:
            canopy(b, stair_x, front - 0.04)
        else:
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
                    b.box((x, back + 0.65, bz + 0.075), (2.6, 1.3, 0.15), "beton_svetly", skip={"-z"})
                    cols_b = p["balcony_colors"] or [p["accent"]]
                    fill = cols_b[(i + s) % len(cols_b)]
                    b.box((x, back + 1.27, bz + 0.6), (2.6, 0.06, 0.9), fill, skip={"-z", "+z", "+x", "-x"})
                if i >= 1 and p["balcony_front"] and k in FRONT_AXES[:int(p["balcony_front"])] and k < len(cols):
                    bz = i * fh
                    b.box((x, front - 0.65, bz + 0.075), (2.6, 1.3, 0.15), "beton_svetly", skip={"-z"})
                    cols_b = p["balcony_colors"] or [p["accent"]]
                    fill = cols_b[(i + s + 1) % len(cols_b)]
                    b.box((x, front - 1.27, bz + 0.6), (2.6, 0.06, 0.9), fill, skip={"-z", "+z", "+x", "-x"})
            window(b, stair_x, i * fh + 1.45, back, w=1.0, h=1.0)

        if p["roof_rooms"]:
            if s % 2 == 0:
                b.box((stair_x, 0, height + 1.2), (3.0, 3.6, 2.4), "cihla_oranz", skip={"-z", "+z"})
                b.box((stair_x, 0, height + 2.46), (3.3, 3.9, 0.12), "beton_tmavy", skip={"-z"})
            if s % 2 == 1 or sections == 1:
                sx = stair_x + (3.6 if sections == 1 else 0)
                b.box((sx, -1.0, height + 0.8), (2.0, 2.2, 1.6), "cihla_oranz", skip={"-z", "+z"})
                b.box((sx, -1.0, height + 1.66), (2.3, 2.5, 0.12), "beton_tmavy", skip={"-z"})
        if p["chimneys"]:
            dx, dy = ((-3.6, 2.4), (3.4, -3.0))[s % 2]
            cx = min(max(stair_x + dx, -width / 2 + 1.0), width / 2 - 1.0)
            b.box((cx, dy, height + 0.6), (0.85, 0.85, 1.2), "cihla_oranz", skip={"-z", "+z"})
            b.box((cx, dy, height + 1.25), (1.0, 1.0, 0.12), "beton_tmavy", skip={"-z"})


if __name__ == "__main__":
    run_generator("panelak", build, DEFAULTS)
