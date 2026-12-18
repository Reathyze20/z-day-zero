"""Generátor zombie stavbaře: tvar z Tripa, barvy z našeho konceptu (ADR 0002, změna 2026-12-18).

Zdroj tvaru je `art/source/tripo/stavbar_zombie_base.npz` (přední figura z Tripa, převedená
do os hry a zjednodušená na 40 000 trojúhelníků skriptem `art/blender/setup/prep_tripo.py`).
Tripo nedal barvy ani UV, proto generátor:

1. obarví JEMNÝ zdroj (40k): těžiště každé plochy promítne do konceptu
   `docs/references/stavbar_infikovany_turnaround_01.png` (plochy otočené dopředu do přední
   figury, dozadu do zadní; zakryté plochy zkusí druhou stranu), okolí pixelu zařadí podle
   nejbližšího vzoru barvy v ZÓNĚ těla (hlava, ruce, trup, pás, nohy, boty). Zóna řeší, že kůže,
   reflexní pruhy a kalhoty mají v konceptu skoro stejnou šedozelenou. Plochy v boku koncept
   nevidí: bok trupu je vesta, zbytek doplní sousedi; pak několik kol vyhlazení většinou sousedů,
2. zjednoduší tvar na rozpočet `tris` (Decimate collapse, flat shading; cíl se doladí, ať
   výsledek i po řezu pruhů skončí těsně pod `tris`),
3. barvu hrubé fasety určí většina z několika bodů v ploše, nejbližších k jemné síti
   (krev vyhraje už při menším podílu, ať skvrny nezmizí),
4. reflexní pruhy vesty dořízne geometricky (bisect jen oranžových faset), ať jsou rovné
   a ostré i při nízkém rozpočtu.

Shody se rozhodují přes `sorted`, ať build nezávisí na hash seedu (deterministický výstup).

Zatím bez kostry (rig přijde po verdiktu ke vzhledu).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

from zdz_common import ART_DIR, Builder, run_generator  # noqa: E402

SOURCE = ART_DIR / "source" / "tripo" / "stavbar_zombie_base.npz"
CONCEPT = ART_DIR.parent / "docs" / "references" / "stavbar_infikovany_turnaround_01.png"

DEFAULTS = {
    "tris": 2000,
    "skin": "kuze_stavbar",
    "skin_dark": "kuze_stavbar_tmava",
    "hair": "sokl_tmavy",
    "vest": "vesta_oranz",
    "reflective": "reflex_seda",
    "jacket": "bunda_modra",
    "shirt": "tricko_bezove",
    "pants": "kalhoty_seda",
    "pads": "chranic_okr",
    "boots": "boty_hnede",
    "dark": "cerna",
    "blood": "krev",
}

# Postavy v konceptu (pixely obrázku 1456×816): levý a pravý okraj, temeno, chodidla.
FRONT = {"x0": 30, "x1": 495, "top": 34, "bottom": 783}
BACK = {"x0": 957, "x1": 1424, "top": 47, "bottom": 788}
HEIGHT = 1.8

# Hranice zón v metrech (model hledí do +Y, chodidla z = 0, výška 1,8 m).
HEAD_Z = 1.50       # nad tím (a blízko osy) hlava
HEAD_X = 0.20
ARM_X = 0.35        # dál od osy a pod ARM_Z jsou ruce (předloktí, dlaně)
ARM_Z = 1.30
HEM_Z = 0.80        # spodní lem bundy
BELT_Z = 0.93       # pásek: mezi lemem a páskem jsou vidět kalhoty mezi cípy bundy
BOOT_Z = 0.22
SHIRT_X = 0.13      # tričko jen vpředu v pruhu mezi klopami
HAND_Z = 0.85       # v zóně rukou pod touto výškou jsou dlaně (stínovaná kůže je v konceptu modrošedá)
HAIR_Z = (1.62, 1.76)  # krátké šedé vlasy: věnec na zátylku a po stranách, temeno je holé
HAIR_NY = 0.2       # vlasy jen na plochách natočených do boku nebo dozadu (obličej ne)
SOLE_Z = 0.05       # černá je na botách jen podrážka
VEST_X_MAX = 0.30   # vesta obepíná jen trup; dál od osy je rukáv bundy

# Reflexní pruhy vesty podle konceptu. Vodorovné pruhy jsou vzadu o 8 cm výš než vpředu
# (shrbená záda vytáhnou vestu), proto střed pruhu z = STRIPE_Z + STRIPE_TILT * y.
# Síť se podél okrajů pruhů rozřízne, aby měly rovné hrany i při malém rozpočtu.
STRIPE_Z = (1.05, 1.24)        # střed pruhu na ose y = 0
STRIPE_TILT = -0.2             # vpředu (y > 0) níž, vzadu výš
STRIPE_HALF = 0.024            # polovina šířky pruhu
STRIPE_X = (0.195, 0.24)       # svislé pruhy (vpředu celé, vzadu nad horním)
VEST_Z = (0.84, 1.56)

# Vzory barev z konceptu (shluky k-means z obou figur) podle tónu: světlý šedozelený, tmavý…
SKIN_L = ("#b8c7b2", "#9ea897", "#dee3d8")
GREY = ("#878a7e", "#727267")
BLUE_GREY = ("#566168",)
NAVY = ("#303840", "#414b56", "#24282d")
DARK = ("#120e0e", "#231c19", "#332f28")
DARK_WARM = ("#444239", "#5a574d")
ORANGE = ("#f5913e", "#e0762c", "#f3c269", "#99531e", "#623817")
OCHRE = ("#a2824e",)

# Zóna → {klíč barvy z DEFAULTS: vzory}. Každý vzor patří v zóně právě jedné barvě.
# „light“ je pomocný klíč: na trupu vpředu uprostřed tričko, jinde vesta (pruhy řeší geometrie).
# „hole“ jsou díry a hluboké stíny na trupu: v malém rozpočtu by byly jen šum, barvu dostanou
# od sousedů.
# Záměrně málo barev na zónu: stínované odstíny jedné látky se nesmí rozpadnout na víc barev.
ZONES = {
    "head": {"skin": SKIN_L + GREY, "skin_dark": BLUE_GREY + DARK_WARM, "dark": DARK,
             "jacket": NAVY, "vest": ORANGE + OCHRE},
    "arm": {"skin": SKIN_L + GREY, "jacket": NAVY + BLUE_GREY + DARK + DARK_WARM + ORANGE + OCHRE},
    "torso": {"vest": ORANGE, "light": SKIN_L + GREY, "pads": OCHRE,
              "jacket": NAVY + BLUE_GREY, "hole": DARK + DARK_WARM},
    "waist": {"vest": ORANGE, "pants": GREY + SKIN_L + DARK_WARM + OCHRE,
              "jacket": NAVY + BLUE_GREY + DARK},
    "legs": {"pants": SKIN_L + GREY + BLUE_GREY + DARK_WARM + DARK + NAVY,
             "pads": ORANGE + OCHRE},
    "boots": {"boots": GREY + BLUE_GREY + DARK_WARM + ORANGE + OCHRE + SKIN_L, "dark": DARK + NAVY},
}
FALLBACK = {"head": "skin", "arm": "skin", "torso": "jacket", "waist": "pants",
            "legs": "pants", "boots": "boots"}

GRAZING = 0.3       # plochy natočené víc do boku (|normal.y| menší) se z konceptu nečtou,
                    # průmět je tam nespolehlivý; barvu dostanou od sousedů
SIDE_X = (0.20, 0.28)   # bok trupu (pod paží): vesta obepíná trup, takže boční plochy jsou vesta
BLOOD_SHARE = 0.3   # hrubá faseta je krvavá, když krev pokrývá aspoň tuto část jejích vzorků

# Body v trojúhelníku (barycentrické souřadnice) pro přenos barvy na hrubou fasetu.
SAMPLES = ((1 / 3, 1 / 3, 1 / 3), (0.6, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.2, 0.6),
           (0.45, 0.45, 0.1), (0.45, 0.1, 0.45), (0.1, 0.45, 0.45))


def _hex(h: str) -> tuple[float, float, float]:
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def zone_of(x: float, z: float) -> str:
    """Zóna těla podle polohy (čistá logika, zrcadlově souměrná)."""
    ax = abs(x)
    if z >= HEAD_Z and ax < HEAD_X:
        return "head"
    if ax > ARM_X and z < ARM_Z:
        return "arm"
    if z >= BELT_Z:
        return "torso"
    if z >= HEM_Z:
        return "waist"
    if z >= BOOT_Z:
        return "legs"
    return "boots"


def is_blood(rgb) -> bool:
    """Krev v konceptu: tmavě červená (oranžová ve stínu má modrou o hodně nižší než zelenou)."""
    r, g, b = rgb
    return r < 200 and r - g > 40 and g - b < 25


def resolve_light(x: float, front: bool) -> str:
    """Světlá látka na trupu: tričko mezi klopami vpředu, jinde vesta (pruhy dodá stripe_key)."""
    return "shirt" if front and abs(x) < SHIRT_X else "vest"


def refine(key: str, x: float, z: float) -> str:
    """Oprava barvy plochy podle polohy, kde je koncept ve stínu nejednoznačný (čistá logika)."""
    zone = zone_of(x, z)
    if key == "blood":
        return key
    if zone == "arm" and z < HAND_Z:
        return "skin"
    if zone == "boots":
        return "dark" if z < SOLE_Z and key == "dark" else "boots"
    if key == "vest" and abs(x) > VEST_X_MAX:
        return "jacket"
    return key


def is_hair(x: float, z: float, normal_y: float) -> bool:
    """Věnec vlasů podle konceptu: hlava, pás výšek, plochy do boku nebo dozadu (čistá logika)."""
    return zone_of(x, z) == "head" and HAIR_Z[0] <= z <= HAIR_Z[1] and normal_y < HAIR_NY


def stripe_key(x: float, y: float, z: float, front: bool) -> str:
    """Faseta vesty: reflexní pruh, nebo oranžová (čistá logika podle polohy těžiště)."""
    centers = [c + STRIPE_TILT * y for c in STRIPE_Z]
    if any(abs(z - c) <= STRIPE_HALF for c in centers):
        return "reflective"
    if STRIPE_X[0] <= abs(x) <= STRIPE_X[1] and (front or z >= centers[-1] + STRIPE_HALF):
        return "reflective"
    return "vest"


def load_concept() -> np.ndarray:
    img = bpy.data.images.load(str(CONCEPT), check_existing=True)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    # Blender ukládá řádky odspodu; u 8bit PNG jsou `pixels` přímo hodnoty souboru (sRGB) / 255.
    return (np.flipud(px.reshape(h, w, 4)[:, :, :3]) * 255.0).astype(np.float32)


def project(fig: dict, p: Vector, front: bool) -> tuple[int, int]:
    """Bod modelu → pixel v dané figuře konceptu (pravoúhlý průmět zepředu / zezadu)."""
    scale = (fig["bottom"] - fig["top"]) / HEIGHT
    cx = (fig["x0"] + fig["x1"]) / 2
    u = cx - p.x * scale if front else cx + p.x * scale
    v = fig["bottom"] - p.z * scale
    return int(round(u)), int(round(v))


def load_source() -> tuple[list, list]:
    data = np.load(SOURCE, allow_pickle=False)
    return [Vector(v) for v in data["verts"].tolist()], data["faces"].tolist()


def decimate(verts: list, faces: list, tris: int) -> bmesh.types.BMesh:
    mesh = bpy.data.meshes.new("stavbar_src")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    obj = bpy.data.objects.new("stavbar_src", mesh)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.ratio = min(1.0, tris / len(mesh.polygons))
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(out)
    bpy.data.objects.remove(obj)
    return bm


def cut_stripes(bm: bmesh.types.BMesh, layer, vest_index: int) -> None:
    """Rozřízne jen oranžové fasety vesty podél okrajů reflexních pruhů (bunda a ruce ne).

    Nové plochy z řezu dědí vrstvu `layer` (index barvy) po původní ploše."""
    def region(pred=lambda c: True):
        faces = [f for f in bm.faces if f[layer] == vest_index and pred(f.calc_center_median())]
        edges = {e for f in faces for e in f.edges}
        verts = {v for f in faces for v in f.verts}
        return faces + list(edges) + list(verts)

    for c in STRIPE_Z:
        for z in (c - STRIPE_HALF, c + STRIPE_HALF):
            bmesh.ops.bisect_plane(bm, geom=region(), dist=1e-4,
                                   plane_co=(0, 0, z), plane_no=(0, -STRIPE_TILT, 1))
    top = STRIPE_Z[-1] + STRIPE_HALF
    for x in STRIPE_X:
        for sx in (x, -x):
            # Svislé pruhy: vpředu celé, vzadu jen nad horním vodorovným.
            geom = region(lambda c: c.y > 0 or c.z >= top + STRIPE_TILT * c.y - 0.05)
            bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4,
                                   plane_co=(sx, 0, 0), plane_no=(1, 0, 0))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])


def _neighbours(faces: list) -> list[list[int]]:
    by_vert: dict[int, list[int]] = {}
    for fi, f in enumerate(faces):
        for vi in f:
            by_vert.setdefault(vi, []).append(fi)
    out = []
    for fi, f in enumerate(faces):
        ns = {n for vi in f for n in by_vert[vi]}
        ns.discard(fi)
        out.append(list(ns))
    return out


def color_fine(verts: list, faces: list) -> list[str]:
    """Barva každé jemné plochy zdroje (40k) podle konceptu; šum vyhladí většina sousedů."""
    img = load_concept()
    h, w, _ = img.shape
    bvh = BVHTree.FromPolygons(verts, faces)
    protos = {zone: [(key, np.array(_hex(c), dtype=np.float32)) for key, cs in table.items() for c in cs]
              for zone, table in ZONES.items()}

    keys: list[str | None] = []
    for f in faces:
        a, b, c = (verts[i] for i in f)
        normal = (b - a).cross(c - a).normalized()
        pt = (a + b + c) / 3
        key = None
        if abs(normal.y) < GRAZING:
            side = (zone_of(pt.x, pt.z) == "torso" and SIDE_X[0] < abs(pt.x) < SIDE_X[1]
                    and VEST_Z[0] <= pt.z <= VEST_Z[1])
            keys.append("vest" if side else None)
            continue
        for front in ((True, False) if normal.y >= 0 else (False, True)):
            direction = Vector((0, 1 if front else -1, 0))
            if bvh.ray_cast(pt + normal * 1e-3 + direction * 1e-3, direction)[0] is not None:
                continue  # zakryté z této strany
            u, v = project(FRONT if front else BACK, pt, front)
            if 0 <= u < w and 0 <= v < h:
                rgb = img[max(v - 1, 0):v + 2, max(u - 1, 0):u + 2].reshape(-1, 3).mean(0)
                if rgb.min() < 235:  # mimo postavu (bílé pozadí) nehlasuje
                    zone = zone_of(pt.x, pt.z)
                    if is_blood(rgb):
                        key = "blood"
                    else:
                        key = min(protos[zone], key=lambda kc: float(((kc[1] - rgb) ** 2).sum()))[0]
                        if key == "light":
                            key = resolve_light(pt.x, front)
                        elif key == "hole":
                            key = None
                        if key is not None:
                            key = refine(key, pt.x, pt.z)
            break
        keys.append(key)

    neighbours = _neighbours(faces)
    # Neviditelné plochy: většina známých sousedů, opakovaně; zbytek záloha podle zóny.
    for _ in range(60):
        missing = [fi for fi, k in enumerate(keys) if k is None]
        if not missing:
            break
        for fi in missing:
            known = [keys[n] for n in neighbours[fi] if keys[n] is not None]
            if known:
                keys[fi] = max(sorted(set(known)), key=known.count)
    for fi, k in enumerate(keys):
        if k is None:
            a = verts[faces[fi][0]]
            keys[fi] = FALLBACK[zone_of(a.x, a.z)]

    # Vyhlazení: plocha převezme barvu, kterou má aspoň polovina okolí (krev zůstává, je to detail).
    for _ in range(6):
        new = list(keys)
        for fi, ns in enumerate(neighbours):
            if keys[fi] == "blood" or not ns:
                continue
            around = [keys[n] for n in ns]
            best = max(sorted(set(around)), key=around.count)
            if best != keys[fi] and best != "blood" and around.count(best) >= 0.5 * len(around):
                new[fi] = best
        keys = new
    # Doplnění sousedy mohlo vestu roztáhnout na rukáv nebo černou na boty: znovu podle polohy.
    for fi, f in enumerate(faces):
        pt = sum((verts[i] for i in f), Vector()) / 3
        keys[fi] = refine(keys[fi], pt.x, pt.z)
        a, b, c = (verts[i] for i in f)
        if keys[fi] != "blood" and is_hair(pt.x, pt.z, (b - a).cross(c - a).normalized().y):
            keys[fi] = "hair"
    return keys


def transfer(bm: bmesh.types.BMesh, fine_bvh: BVHTree, fine_keys: list[str]) -> list[str]:
    """Barva hrubé fasety = většina jemných ploch pod jejími vzorkovými body; pak pruhy vesty."""
    out = []
    for f in bm.faces:
        a, b, c = (v.co for v in f.verts)
        votes: dict[str, int] = {}
        for wa, wb, wc in SAMPLES:
            hit = fine_bvh.find_nearest(a * wa + b * wb + c * wc)
            if hit[2] is not None:
                k = fine_keys[hit[2]]
                votes[k] = votes.get(k, 0) + 1
        if votes.get("blood", 0) >= BLOOD_SHARE * len(SAMPLES):
            key = "blood"
        else:
            votes.pop("blood", None)
            key = max(votes, key=votes.get) if votes else "jacket"
        out.append(key)
    return out


KEYS = tuple(k for k in DEFAULTS if k != "tris")


def smooth_coarse(bm: bmesh.types.BMesh, layer, passes: int = 2) -> None:
    """Osamocené fasety cizí barvy převezmou barvu, kterou mají aspoň 2 sousedé přes hranu.

    Krev zůstává (je to záměrný detail) a sousední krev nikoho nepřebarví."""
    blood = KEYS.index("blood")
    for _ in range(passes):
        new = {}
        for f in bm.faces:
            if f[layer] == blood:
                continue
            around = [g[layer] for e in f.edges for g in e.link_faces if g is not f]
            counts = {k: around.count(k) for k in sorted(set(around)) if k != blood}
            if not counts:
                continue
            best = max(counts, key=counts.get)
            if best != f[layer] and counts[best] >= 2:
                new[f] = best
        for f, k in new.items():
            f[layer] = k


def coarse_mesh(verts: list, faces: list, fine_keys: list[str], target: int):
    """Zjednodušená síť s barvou na fasetu (vrstva `key`) a rozříznutými pruhy vesty."""
    bm = decimate(verts, faces, target)
    layer = bm.faces.layers.int.new("key")
    fine_bvh = BVHTree.FromPolygons(verts, faces)
    for f, key in zip(bm.faces, transfer(bm, fine_bvh, fine_keys)):
        f[layer] = KEYS.index(key)
    smooth_coarse(bm, layer)  # před řezem pruhů, ten tvoří úzké fasety záměrně
    cut_stripes(bm, layer, KEYS.index("vest"))
    bm.normal_update()
    return bm, layer


def build(p, b: Builder):
    verts, faces = load_source()
    fine_keys = color_fine(verts, faces)
    # Řezy pruhů přidají trojúhelníky a rozpočet `tris` platí pro výsledek: cíl zjednodušení
    # se párkrát doladí, ať výsledek skončí těsně pod rozpočtem.
    budget = int(p["tris"])
    target = budget
    for _ in range(4):
        bm, layer = coarse_mesh(verts, faces, fine_keys, target)
        over = len(bm.faces) - budget
        if -0.03 * budget <= over <= 0:
            break
        bm.free()
        target -= over
    else:
        bm, layer = coarse_mesh(verts, faces, fine_keys, target)
    vmap = {v: b.bm.verts.new(v.co) for v in bm.verts}
    for f in bm.faces:
        key = KEYS[f[layer]]
        if key == "vest":
            ctr = f.calc_center_median()
            key = stripe_key(ctr.x, ctr.y, ctr.z, f.normal.y >= 0)
        b._face([vmap[v] for v in f.verts], p[key])
    bm.free()


run_generator("stavbar_zombie", build, DEFAULTS)
