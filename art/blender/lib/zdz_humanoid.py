"""Tělo a oblečení postav (společné pro hráče a zombie). Běží uvnitř Blenderu.

Každý díl je `b.part(<kost>)`: celý díl patří jedné kosti (tuhý skinning, viz zdz_rig).
Klouby se kryjí přesahem dílů. Levá strana postavy = -X (postava hledí do +Y).

Rozdíl zombie × hráč: barvy (zelená kůže, zašpiněná mikina a džíny), širší ramena,
větší ruce, roztržený levý rukáv a levá nohavice s roztřepeným okrajem, skvrny krve,
oční jamky, rozcuchané vlasy s odkrytým temenem a šíjí. Hrbení a ruce před tělem jsou
v pózách klipů (kostra je stejná, viz zombie_zakladni.py).
"""
from __future__ import annotations

from zdz_common import Builder

PRISM_FACES = [(0, 1, 2), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)]


def fray(b: Builder, x: float, z: float, width: float, depth: float, length: float, color: str, n: int = 4):
    """Roztřepený okraj: `n` trojúhelníkových hranolů špičkou dolů, vedle sebe od x - width/2."""
    step = width / n
    for i in range(n):
        x0 = x - width / 2 + i * step
        drop = length * (0.65 + 0.35 * ((i * 5) % 3) / 2)
        pts = [(x0, -depth / 2, z), (x0 + step, -depth / 2, z), (x0 + step / 2, -depth / 2, z - drop),
               (x0, depth / 2, z), (x0 + step, depth / 2, z), (x0 + step / 2, depth / 2, z - drop)]
        b.convex(pts, PRISM_FACES, color)


def tuft(b: Builder, center, size, tilt: float, color: str, axis: str = "Y"):
    """Pramen vlasů: kvádr otočený kolem svého středu."""
    with b.rotated(center, axis, tilt):
        b.box(center, size, color)


def build_body(b: Builder, p: dict, zombie: bool = False) -> None:
    hood, hood_d = p["hoodie"], p["hoodie_dark"]
    jeans, cuff = p["jeans"], p["jeans_cuff"]
    shoe, sole, hair, skin = p["shoes"], p["sole"], p["hair"], p["skin"]
    skin_d = p.get("skin_dark", skin)
    hand_c = p.get("hand", skin)
    wide = 0.025 if zombie else 0.0           # zombie má masivnější ramena
    ax = 0.248 + wide                          # osa paží (kost je v 0,23, díl je o kousek dál)

    # --- trup -----------------------------------------------------------------------
    with b.part("pelvis"):
        b.frustum((0, 0), 0.88, 1.02, (0.36, 0.21), (0.36, 0.21), jeans)
    with b.part("spine"):
        b.frustum((0, 0), 0.97, 1.24, (0.40, 0.25), (0.39, 0.24), hood)
        b.box((0, 0, 0.995), (0.415, 0.27, 0.07), hood_d)              # lem mikiny
        b.box((0, 0.135, 1.08), (0.27, 0.05, 0.13), hood_d)            # velká přední kapsa
    with b.part("chest"):
        b.frustum((0, 0), 1.18, 1.46, (0.39, 0.24), (0.47 + 2 * wide, 0.26), hood)
        b.frustum((0, -0.14), 1.28, 1.55, (0.30, 0.11), (0.24, 0.15), hood_d,
                  offset1=(0, 0.03))                                   # kapuce na zádech
        b.frustum((0, 0.01), 1.42, 1.53, (0.25, 0.23), (0.16, 0.16), hood_d)   # límec kolem krku
        if zombie:
            b.box((0.06, 0.133, 1.30), (0.17, 0.012, 0.17), "krev")
            b.box((-0.1, 0.13, 1.22), (0.07, 0.012, 0.05), "krev")
    with b.part("head"):
        neck = (0.12, 0.12, 0.15) if zombie else (0.095, 0.095, 0.12)
        b.box((0, 0, 1.50), neck, skin)                                # krk
        b.frustum((0, 0), 1.52, 1.795, (0.20, 0.235), (0.235, 0.265), skin)
        if zombie:
            # temeno a šíje zůstanou zelené, vlasy jsou jen vzadu a po stranách + rozcuchané pramenech
            b.box((0, -0.075, 1.775), (0.24, 0.12, 0.05), hair)
            b.frustum((0, -0.11), 1.67, 1.78, (0.24, 0.07), (0.24, 0.08), hair)
            for sx in (-1, 1):
                b.box((sx * 0.12, 0.0, 1.73), (0.03, 0.17, 0.09), hair)      # kštice u spánků
            tuft(b, (-0.07, -0.02, 1.81), (0.06, 0.06, 0.075), 0.5, hair)
            tuft(b, (0.05, -0.07, 1.815), (0.05, 0.06, 0.08), -0.45, hair)
            tuft(b, (0.0, -0.12, 1.80), (0.06, 0.06, 0.08), 0.9, hair, "X")
            for sx in (-1, 1):
                b.box((sx * 0.058, 0.127, 1.69), (0.055, 0.03, 0.05), "cerna")   # oční jamky
        else:
            b.box((0, -0.01, 1.775), (0.245, 0.255, 0.055), hair)      # vlasy nahoře
            b.frustum((0, -0.11), 1.58, 1.78, (0.245, 0.08), (0.245, 0.08), hair)   # vlasy vzadu
            b.box((-0.045, 0.13, 1.765), (0.13, 0.04, 0.04), hair)     # ofina, nepravidelná
            b.box((0.07, 0.13, 1.755), (0.09, 0.04, 0.035), hair)
            tuft(b, (0.04, 0.02, 1.805), (0.07, 0.07, 0.06), -0.5, hair)
            tuft(b, (-0.07, -0.05, 1.805), (0.06, 0.07, 0.055), 0.45, hair)
            b.box((0, 0.155, 1.655), (0.05, 0.08, 0.07), skin)         # nos = ukazatel směru

    # --- ruce (levá = -X) -------------------------------------------------------------
    for side, sx in (("r", 1), ("l", -1)):
        torn_arm = zombie and side == "l"
        x = sx * ax
        with b.part(f"upper_arm_{side}"):
            b.frustum((x, 0), 1.12, 1.47, (0.105 + wide, 0.115), (0.135 + wide, 0.14), hood)
        with b.part(f"forearm_{side}"):
            if torn_arm:
                b.frustum((x, 0), 1.04, 1.14, (0.105, 0.11), (0.11, 0.115), hood)
                fray(b, x, 1.045, 0.105, 0.115, 0.07, hood_d, 4)
                b.frustum((x, 0), 0.85, 1.04, (0.085, 0.09), (0.095, 0.10), skin)
                b.box((x, 0.05, 0.96), (0.075, 0.012, 0.11), "krev")
                b.box((x + 0.04, 1.1 * 0.0, 1.07), (0.025, 0.118, 0.05), "krev")
            else:
                b.frustum((x, 0), 0.88, 1.14, (0.10, 0.105), (0.105, 0.115), hood)
                b.box((x, 0, 0.87), (0.113, 0.123, 0.06), hood_d)      # náplet rukávu
        with b.part(f"hand_{side}"):
            if zombie:
                b.box((x, 0.01, 0.775), (0.105, 0.13, 0.19), hand_c)
                b.box((x, 0.07, 0.715), (0.095, 0.07, 0.07), skin_d)   # zahnuté prsty
            else:
                b.box((x, 0.005, 0.785), (0.098, 0.125, 0.17), hand_c)

    # --- nohy -------------------------------------------------------------------------
    for side, sx in (("r", 1), ("l", -1)):
        torn_leg = zombie and side == "l"
        x = sx * 0.095
        with b.part(f"thigh_{side}"):
            b.frustum((x, 0), 0.48, 0.96, (0.14, 0.155), (0.17, 0.18), jeans)
        with b.part(f"shin_{side}"):
            if torn_leg:
                b.frustum((x, 0), 0.42, 0.54, (0.13, 0.14), (0.14, 0.15), jeans)
                fray(b, x, 0.425, 0.13, 0.145, 0.09, jeans, 4)
                b.frustum((x, 0), 0.22, 0.43, (0.085, 0.095), (0.095, 0.105), skin)
                b.box((x, 0.052, 0.32), (0.07, 0.012, 0.09), "krev")
                b.frustum((x, 0), 0.12, 0.23, (0.135, 0.145), (0.128, 0.138), jeans)   # spodek nohavice
                b.box((x, 0, 0.145), (0.145, 0.16, 0.07), cuff)
            else:
                b.frustum((x, 0), 0.14, 0.54, (0.125, 0.135), (0.14, 0.15), jeans)
                b.box((x, 0, 0.145), (0.145, 0.16, 0.07), cuff)       # vyhrnutá nohavice
        with b.part(f"foot_{side}"):
            b.box((x, 0.045, 0.025), (0.125, 0.27, 0.05), sole)        # bílá podrážka
            b.box((x, 0.03, 0.08), (0.115, 0.22, 0.06), shoe)          # svršek
            b.box((x, -0.005, 0.125), (0.105, 0.11, 0.04), shoe)       # kotník
            b.box((x, 0.14, 0.078), (0.113, 0.07, 0.05), sole)         # špička
