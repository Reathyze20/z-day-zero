"""Generátor low-poly dřevěné židle s příčkovým opěradlem.

Reference: docs/references/zidle_drevena_ref.png (zepředu, ze 3/4, zezadu).

Parametry (art/assets.toml → params):
    seat_height    výška horní plochy sedáku
    seat_w         šířka sedáku (X)
    seat_d         hloubka sedáku (Y)
    seat_t         tloušťka sedáku
    seat_overhang  přesah sedáku přes nohy do stran a dopředu
    height         celková výška (vršek zadních noh)
    leg            průřez nohy nahoře (čtverec)
    leg_taper      zúžení nohy dole (násobek `leg`)
    back_tilt      sklon opěradla dozadu ve stupních
    slats          počet svislých příček v opěradle
    stretchers     příčky mezi nohama dole (boky + vpředu)
    color          barva dřeva (název z palette.json)
    seat_color     barva sedáku

Osy: X = šířka, Y = hloubka (přední strana -Y), Z = nahoru.
Počátek: střed půdorysu na zemi.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

from zdz_common import Builder, run_generator  # noqa: E402

DEFAULTS = {
    "seat_height": 0.46,
    "seat_w": 0.44,
    "seat_d": 0.42,
    "seat_t": 0.035,
    "seat_overhang": 0.03,
    "height": 0.92,
    "leg": 0.042,
    "leg_taper": 0.8,
    "back_tilt": 8.0,
    "slats": 3,
    "stretchers": True,
    "color": "drevo",
    "seat_color": "drevo",
}


def seat(b: Builder, w: float, d: float, z_top: float, t: float, color: str, chamfer=0.012):
    """Deska sedáku se zkosenou horní hranou (fasety jako na referenci)."""
    z0, zm = z_top - t, z_top - chamfer
    hw, hd = w / 2, d / 2
    cw, cd = hw - chamfer, hd - chamfer
    pts = []
    for z, (x, y) in ((z0, (hw, hd)), (zm, (hw, hd)), (z_top, (cw, cd))):
        for kx, ky in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            pts.append((kx * x, ky * y, z))
    faces = [(0, 1, 2, 3), (8, 9, 10, 11)]
    for ring in (0, 4):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((ring + i, ring + j, ring + 4 + j, ring + 4 + i))
    b.convex(pts, faces, color)


def build(p, b: Builder):
    col, leg = p["color"], p["leg"]
    sz = p["seat_height"]
    seat_bottom = sz - p["seat_t"]
    # Nohy stojí pod sedákem, sedák je přesahuje do stran a dopředu.
    fx = p["seat_w"] / 2 - p["seat_overhang"] - leg / 2       # X osy noh
    fy = -(p["seat_d"] / 2 - p["seat_overhang"] - leg / 2)    # Y předních noh
    by = p["seat_d"] / 2 - leg / 2                             # Y zadních noh (zarovnané se zadní hranou)
    low = leg * p["leg_taper"]

    # --- přední nohy (zužují se dolů) -----------------------------------
    for x in (-fx, fx):
        b.frustum((x, fy), 0.0, seat_bottom, (low, low), (leg, leg), col, skip={"+z"})

    # --- zadní nohy: spodek svisle, nad sedákem se sklání dozadu ---------
    for x in (-fx, fx):
        b.frustum((x, by), 0.0, seat_bottom, (low, low), (leg, leg), col, skip={"+z"})

    tilt = -math.radians(p["back_tilt"])   # záporný úhel kolem X = vršek jde do +Y (dozadu)
    pivot = (0.0, by, seat_bottom)
    upper = p["height"] - seat_bottom
    with b.rotated(pivot, "X", tilt):
        for x in (-fx, fx):
            # Vršek nohy s malou špičkou (zkosení jako na referenci).
            b.frustum((x, by), seat_bottom, seat_bottom + upper - 0.02, (leg, leg), (leg * 0.92, leg * 0.92),
                      col, skip={"-z", "+z"})
            b.frustum((x, by), seat_bottom + upper - 0.02, seat_bottom + upper, (leg * 0.92, leg * 0.92),
                      (leg * 0.55, leg * 0.55), col, skip={"-z"})

        inner = 2 * fx - leg                     # světlost mezi zadníma nohama
        rail_t = leg * 0.6                       # tloušťka lišt opěradla (Y)
        top_h, low_h = 0.085, 0.035
        top_z = seat_bottom + upper - 0.035 - top_h / 2
        low_z = sz + 0.085
        b.box((0.0, by, top_z), (inner, rail_t, top_h), col, skip={"+x", "-x"})
        b.box((0.0, by, low_z), (inner, rail_t, low_h), col, skip={"+x", "-x"})

        # Svislé příčky mezi lištami.
        n = int(p["slats"])
        if n > 0:
            slat_w, slat_t = 0.026, rail_t * 0.7
            z0, z1 = low_z + low_h / 2, top_z - top_h / 2
            step = inner / (n + 1)
            for i in range(n):
                x = -inner / 2 + step * (i + 1)
                b.box((x, by, (z0 + z1) / 2), (slat_w, slat_t, z1 - z0), col, skip={"+z", "-z"})

    # --- luby pod sedákem ------------------------------------------------
    apron_h, apron_t = 0.07, 0.02
    az = seat_bottom - apron_h / 2
    span_x = 2 * fx - leg
    span_y = by - fy - leg
    for y in (fy, by):
        b.box((0.0, y, az), (span_x, apron_t, apron_h), col, skip={"+x", "-x", "+z"})
    for x in (-fx, fx):
        b.box((x, (fy + by) / 2, az), (apron_t, span_y, apron_h), col, skip={"+y", "-y", "+z"})

    # --- sedák -----------------------------------------------------------
    seat(b, p["seat_w"], p["seat_d"], sz, p["seat_t"], p["seat_color"])

    # --- příčky dole: boky níž, vpředu o kus výš (nekříží se) ------------
    if p["stretchers"]:
        st = 0.024
        for x in (-fx, fx):
            b.box((x, (fy + by) / 2, 0.14), (st, span_y, st * 1.3), col, skip={"+y", "-y"})
        b.box((0.0, fy, 0.2), (span_x, st, st * 1.3), col, skip={"+x", "-x"})


run_generator("zidle", build, DEFAULTS)
