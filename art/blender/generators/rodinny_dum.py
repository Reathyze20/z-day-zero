"""Generátor low-poly rodinného domu (viz docs/design/budovy-a-interiery.md).

Model je složený z částí (samostatné objekty v .glb), aby na něj interiér navázal:
    Floor_0 … Floor_n   zdi, okna, dveře, garáž (přízemí nese sokl a vchod)
    Roof                střecha, komín, vikýř, plochá střecha garáže
K modelu vznikne `<asset>.meta.json` (půdorys, výška pater, dveře).

Parametry (art/assets.toml → params):
    width, depth     půdorys vlastního domu v metrech (bez garáže)
    floors           1 nebo 2 podlaží
    attic            podkroví: strmější střecha (interiér ho později bere jako patro)
    roof             "gabled" (sedlová) | "hipped" (valbová)
    ridge_axis       "x" (okap na čelní straně) | "y" (štít dopředu); u valby se ignoruje
    pitch            sklon střechy ve stupních (0 = podle `attic`: 38° / 45° / valba 30°)
    garage           přistavěná garáž na pravé straně (-> ploché střechy)
    garage_width     šířka garáže / přístavku
    garage_door      False = přístavek s velkým oknem místo vrat
    shutters         barva okenic u čelních oken ("" = žádné)
    floor_height     výška podlaží
    wall, roof_color, plinth   barvy (názvy z palette.json)
    chimney, dormer  komín; vikýř na čelním svahu (jen sedlová střecha s ridge_axis "x")

Osy: X = šířka, Y = hloubka (čelní strana se vchodem je -Y), Z = nahoru.
Počátek: střed celého půdorysu (dům + garáž) na zemi.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

from zdz_common import Builder, run_generator  # noqa: E402

DEFAULTS = {
    "width": 9.0,
    "depth": 8.0,
    "floors": 2,
    "attic": False,
    "roof": "gabled",
    "ridge_axis": "x",
    "pitch": 0.0,
    "garage": False,
    "garage_width": 3.2,
    "floor_height": 2.7,
    "wall": "panel_bezovy",
    "roof_color": "strecha_taska",
    "plinth": "beton_tmavy",
    "chimney": True,
    "dormer": False,
    "garage_door": True,   # False = přístavek se zimní zahradou (okno místo vrat)
    "shutters": "",        # barva okenic u čelních oken ("" = bez okenic)
}

WALL_T = 0.06       # tloušťka plošných detailů (okna, dveře)
EAVE = 0.4          # přesah střechy přes okap
RAKE = 0.3          # přesah střechy přes štít
ROOF_T = 0.15       # tloušťka střešní desky
SLOT = 3.0          # přibližná rozteč okenních os


def on_wall(b: Builder, facing: str, wall: float, u: float, z: float, su: float, sz: float,
            thick: float, proud: float, color: str):
    """Plochý detail na stěně. `wall` je poloha stěny na její ose, `u` poloha podél stěny."""
    off = wall + (proud + thick / 2) * (1 if facing[0] == "+" else -1)
    if facing[1] == "y":
        b.box((u, off, z), (su, thick, sz), color)
    else:
        b.box((off, u, z), (thick, su, sz), color)


def window(b: Builder, facing: str, wall: float, u: float, z: float, w: float = 1.2, h: float = 1.3,
           shutter: str = ""):
    on_wall(b, facing, wall, u, z, w + 0.18, h + 0.18, 0.06, 0.0, "ram_bily")
    if shutter:
        for side in (-1, 1):
            on_wall(b, facing, wall, u + side * (w / 2 + 0.28), z, 0.34, h + 0.1, 0.05, 0.0, shutter)
    on_wall(b, facing, wall, u, z, w, h, 0.03, 0.06, "sklo")
    on_wall(b, facing, wall, u, z - h / 2 - 0.12, w + 0.3, 0.07, 0.14, 0.0, "beton_svetly")


def gable_points(a0, a1, c0, c1, z, tan_p, eave, rake):
    """Dvě střešní desky sedlové střechy v souřadnicích (a = osa hřebene, c = napříč).
    Vrací dvě hexaedra (po 8 bodech) ve tvaru (a, c, z)."""
    mid = (c0 + c1) / 2
    half = (c1 - c0) / 2 + eave
    rise = half * tan_p
    tv = ROOF_T / math.cos(math.atan(tan_p))
    plates = []
    for side in (-1, 1):
        edge_c = mid + side * half
        top = [(a0 - rake, edge_c, z - 0.05), (a1 + rake, edge_c, z - 0.05),
               (a1 + rake, mid, z - 0.05 + rise), (a0 - rake, mid, z - 0.05 + rise)]
        plates.append(top + [(a, c, zz - tv) for a, c, zz in top])
    return plates, mid, rise, tv


HEX_FACES = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def put(b: Builder, pts, faces, color, swap):
    """Vloží těleso; `swap` prohodí osy (a, c) → (y, x), tedy hřeben podél Y."""
    mapped = [(c, a, z) if swap else (a, c, z) for a, c, z in pts]
    b.convex(mapped, faces, color)


def gabled_roof(b: Builder, a0, a1, c0, c1, z, tan_p, roof_color, gable_color, swap=False,
                eave=EAVE, rake=RAKE):
    plates, mid, rise, tv = gable_points(a0, a1, c0, c1, z, tan_p, eave, rake)
    for plate in plates:
        put(b, plate, HEX_FACES, roof_color, swap)
    # trojúhelníkový štít pod střechou (barva fasády), zapuštěný do desek
    half = (c1 - c0) / 2
    apex = z - 0.05 + (half + eave) * tan_p - tv + 0.05
    tri = [(a0, mid - half, z), (a0, mid + half, z), (a0, mid, apex),
           (a1, mid - half, z), (a1, mid + half, z), (a1, mid, apex)]
    put(b, tri, [(0, 1, 2), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], gable_color, swap)
    return z - 0.05 + (half + eave) * tan_p  # výška hřebene (horní plocha)


def hipped_roof(b: Builder, x0, x1, y0, y1, z, tan_p, roof_color, o=EAVE):
    xa, xb, ya, yb = x0 - o, x1 + o, y0 - o, y1 + o
    rise = min(xb - xa, yb - ya) / 2 * tan_p
    xc, yc = (xa + xb) / 2, (ya + yb) / 2
    run = max((xb - xa) - (yb - ya), 0.0) / 2
    zb = z - 0.05
    pts = [(xa, ya, zb), (xb, ya, zb), (xb, yb, zb), (xa, yb, zb),
           (xc - run, yc, zb + rise), (xc + run, yc, zb + rise)]
    faces = [(0, 1, 2, 3), (0, 1, 5, 4), (2, 3, 4, 5), (3, 0, 4), (1, 2, 5)]
    if run < 0.01:  # jehlan
        pts = pts[:4] + [(xc, yc, zb + rise)]
        faces = [(0, 1, 2, 3), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)]
    b.convex(pts, faces, roof_color)
    return zb + rise


def build(p: dict, b: Builder):
    if p["floors"] not in (1, 2):
        raise SystemExit("rodinny_dum: floors musí být 1 nebo 2")
    if p["roof"] not in ("gabled", "hipped"):
        raise SystemExit("rodinny_dum: roof musí být 'gabled' nebo 'hipped'")
    if p["ridge_axis"] not in ("x", "y"):
        raise SystemExit("rodinny_dum: ridge_axis musí být 'x' nebo 'y'")
    if p["dormer"] and not (p["roof"] == "gabled" and p["ridge_axis"] == "x"):
        raise SystemExit("rodinny_dum: vikýř jde jen na sedlovou střechu s ridge_axis 'x'")

    w, d, fh, floors = p["width"], p["depth"], p["floor_height"], p["floors"]
    gw = p["garage_width"] if p["garage"] else 0.0
    if p["garage"] and gw < 2.6:
        raise SystemExit("rodinny_dum: garage_width musí být aspoň 2.6 m")
    total_w = w + gw
    xa, xb = -total_w / 2, -total_w / 2 + w     # vlastní dům
    xc = (xa + xb) / 2
    y_front, y_back = -d / 2, d / 2
    wall, roof_c = p["wall"], p["roof_color"]
    z_eave = floors * fh

    # --- patra ------------------------------------------------------------
    slots = max(2, round(w / SLOT))
    xs = [xa + (i + 0.5) * w / slots for i in range(slots)]
    door_slot = slots // 2
    door_x = xs[door_slot]
    rear_slot = 0                      # zadní vchod (na terasu) v krajní ose, ne naproti předním
    rear_x = xs[rear_slot]
    gh = 2.4                           # výška garáže: pod okapem domu, ať se nesplývá se střechou
    for f in range(floors):
        with b.part(f"Floor_{f}"):
            zc = f * fh + fh / 2
            b.box((xc, 0, zc), (w, d, fh), wall, skip={"+z", "-z"})
            if f >= 1:   # římsa mezi patry
                b.box((xc, 0, f * fh), (w + 0.08, d + 0.08, 0.14), "beton_svetly", skip={"+z", "-z"})
            zw = f * fh + fh * 0.55
            for i, x in enumerate(xs):
                if not (f == 0 and i == door_slot):
                    # užší okno vedle vchodu a nad ním, ať čelo nemá strojovou mřížku
                    wf = 0.9 if (f == 0 and abs(i - door_slot) == 1) else (0.85 if i == door_slot else 1.2)
                    window(b, "-y", y_front, x, zw, w=wf, shutter=p["shutters"])
                if f == 0 and i == rear_slot:
                    on_wall(b, "+y", y_back, x, 1.12, 1.25, 2.25, 0.07, 0.0, "ram_bily")
                    on_wall(b, "+y", y_back, x, 1.05, 1.0, 2.1, 0.05, 0.07, "drevo")
                    b.box((x, y_back + 0.55, 0.1), (1.9, 1.1, 0.2), "beton")
                else:   # střídání šířky oken, ať zadní strana není kopie čela
                    window(b, "+y", y_back, x, zw, w=1.0 if i % 2 == 0 else 1.4)
            window(b, "-x", xa, 0.0, zw, w=1.1)
            if not p["garage"]:
                window(b, "+x", xb, 0.0, zw, w=1.1)
            if f == 0:
                b.box((xc, 0, 0.2), (w + 0.1, d + 0.1, 0.4), p["plinth"], skip={"+z", "-z"})
                # vchod: rám, dveře, podesta, stříška na sloupcích
                on_wall(b, "-y", y_front, door_x, 1.12, 1.25, 2.25, 0.07, 0.0, "ram_bily")
                on_wall(b, "-y", y_front, door_x, 1.05, 1.0, 2.1, 0.05, 0.07, "drevo")
                b.box((door_x, y_front - 0.35, 0.1), (2.2, 0.7, 0.2), "beton")
                b.box((door_x, y_front - 0.85, 0.05), (1.8, 0.4, 0.1), "beton_svetly")   # druhý schod
                b.box((door_x, y_front - 0.55, 2.45), (2.5, 1.1, 0.1), "kov_rez")
                for sx in (-1.1, 1.1):
                    b.box((door_x + sx, y_front - 0.95, 1.25), (0.12, 0.12, 2.3), "ram_bily")
                if p["garage"]:
                    gx = xb + gw / 2
                    b.box((gx, 0, gh / 2), (gw, d, gh), wall, skip={"+z", "-z"})
                    b.box((gx, 0, 0.2), (gw + 0.1, d + 0.1, 0.4), p["plinth"], skip={"+z", "-z"})
                    if p["garage_door"]:
                        on_wall(b, "-y", y_front, gx, 1.1, gw - 0.5, 2.1, 0.05, 0.0, "kov_sedy")
                        for k in range(1, 5):   # žebra vrat
                            on_wall(b, "-y", y_front, gx, 0.42 * k, gw - 0.5, 0.05, 0.03, 0.05, "beton_svetly")
                    else:
                        window(b, "-y", y_front, gx, 1.25, w=gw - 0.9, h=1.4, shutter=p["shutters"])
                    window(b, "+x", xb + gw, 0.0, 1.5, w=0.8, h=0.7)

    # --- střecha ------------------------------------------------------------
    with b.part("Roof"):
        pitch = p["pitch"] or (45.0 if p["attic"] else (30.0 if p["roof"] == "hipped" else 38.0))
        tan_p = math.tan(math.radians(pitch))
        if p["roof"] == "hipped":
            ridge_z = hipped_roof(b, xa, xb, y_front, y_back, z_eave, tan_p, roof_c, o=0.3)
            chim = (xc, 0.0)
        elif p["ridge_axis"] == "x":
            ridge_z = gabled_roof(b, xa, xb, y_front, y_back, z_eave, tan_p, roof_c, wall)
            chim = (xa + w * 0.3, 0.0)
        else:
            ridge_z = gabled_roof(b, y_front, y_back, xa, xb, z_eave, tan_p, roof_c, wall, swap=True)
            chim = (xc, y_front + d * 0.3)
        if p["chimney"]:
            b.box((chim[0], chim[1], ridge_z - 0.1), (0.7, 0.7, 1.8), "cihla_oranz")
            b.box((chim[0], chim[1], ridge_z + 0.9), (0.85, 0.85, 0.14), "beton")
        if p["roof"] == "gabled":   # okapní lišta a hřebenáč v druhé barvě
            if p["ridge_axis"] == "x":
                for sy in (-1, 1):
                    b.box((xc, sy * (d / 2 + EAVE - 0.04), z_eave - 0.15), (w + 2 * RAKE, 0.1, 0.16), "ram_hnedy")
                b.box((xc, 0, ridge_z + 0.03), (w + 2 * RAKE + 0.05, 0.28, 0.1), "ram_hnedy")
            else:
                for sx in (-1, 1):
                    b.box((xc + sx * (w / 2 + EAVE - 0.04), 0, z_eave - 0.15), (0.1, d + 2 * RAKE, 0.16), "ram_hnedy")
                b.box((xc, 0, ridge_z + 0.03), (0.28, d + 2 * RAKE + 0.05, 0.1), "ram_hnedy")
        if p["roof"] == "gabled" and (p["attic"] or p["ridge_axis"] == "y"):
            # okénko ve štítu (podkroví), ať není trojúhelník prázdná plocha
            if p["ridge_axis"] == "x":
                window(b, "-x", xa, 0.0, z_eave + 0.9, w=0.7, h=0.7)
                if not p["garage"]:
                    window(b, "+x", xb, 0.0, z_eave + 0.9, w=0.7, h=0.7)
            else:
                window(b, "-y", y_front, xc, z_eave + 1.0, w=0.8, h=0.8)
                window(b, "+y", y_back, xc, z_eave + 1.0, w=0.8, h=0.8)
        if p["dormer"]:
            dw, dd, dh = 1.5, 1.7, 1.4
            dy_front = y_front + 0.1
            dx = xc - w * 0.2
            z_slope = z_eave - 0.05 + (EAVE + 0.1) * tan_p
            zb = z_slope - 0.1
            b.box((dx, dy_front + dd / 2, zb + dh / 2), (dw, dd, dh), wall, skip={"+z", "-z"})
            window(b, "-y", dy_front, dx, zb + dh * 0.5, w=0.8, h=0.8)
            gabled_roof(b, dy_front - 0.15, dy_front + dd, dx - dw / 2, dx + dw / 2, zb + dh, 0.55,
                        roof_c, wall, swap=True, eave=0.15, rake=0.12)
        if p["garage"]:
            b.box((xb + gw / 2, 0, gh + 0.08), (gw + 0.3, d + 0.3, 0.16), "strecha_asfalt")

    # --- metadata pro interiér ----------------------------------------------
    b.meta = {
        "footprint": {"width": round(total_w, 3), "depth": d},
        "floor_height": fh,
        "floors": floors,
        "attic": p["attic"],
        "base_y": 0.0,
        "doors": [{"id": "front", "kind": "entrance", "floor": 0,
                   "pos": [round(door_x, 3), y_front], "facing": "-y", "width": 1.0},
                  {"id": "back", "kind": "back", "floor": 0,
                   "pos": [round(rear_x, 3), y_back], "facing": "+y", "width": 1.0}],
        "house": {"x_min": round(xa, 3), "x_max": round(xb, 3)},
        "garage": {"x_min": round(xb, 3), "x_max": round(xb + gw, 3)} if p["garage"] else None,
        "roof": {"shape": p["roof"], "ridge_axis": p["ridge_axis"], "pitch": pitch},
    }


if __name__ == "__main__":
    run_generator("rodinny_dum", build, DEFAULTS)
