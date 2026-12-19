"""Generátor zombie stavbaře z Tripa (ADR 0002, změna 2026-12-18).

Tvar je první model z Tripa (`art/source/tripo/stavbar_zombie_base.npz`, 40k trojúhelníků v osách
hry): je čitelný (klopy, kapsy, vousy, pásek, boty). Barvy jsou z textury modelu z Multiview
(`stavbar_zombie_mv.npz`, barvy textury v 7 bodech na plochu); oba soubory vyrábí
`art/blender/setup/prep_tripo.py`. Tvary se liší mediánem o ~1 cm, každý bod part_1 vezme barvu
nejbližšího vzorku na MV. Textura je jen předloha, finální barva je jedna z palety na fasetu:

1. každý bod textury se zařadí k nejbližšímu vzoru látky (`MATERIALS`) a látka se podle ZÓNY
   těla převede na klíč barvy (`ZONES`): šedá je na hlavě vlasy, na nohách kalhoty atd.,
2. hlasy se rozlijí po síti (`diffuse` kol, `diffuse()`), takže z bodového šumu textury vzniknou
   souvislé oblasti oblečení; krev jen tam, kde má podíl aspoň `blood_share`; `refine` opraví
   podle polohy, co textura plete, a ostrůvky menší než `island` ploch převezmou barvu okolí,
3. zjednoduší tvar na rozpočet `tris` (Decimate collapse, flat shading, barva jede v
   `material_index`; cíl se doladí, ať výsledek i po řezu pruhů skončí těsně pod `tris`),
4. reflexní pruhy vesty dořízne geometricky (bisect jen oranžových faset), ať jsou rovné,
5. rozsvítí plochy v očních důlcích (klíč `eyes`, `Builder.glowing`, materiál `ZDZ_Glow`):
   oko má tvar podle modelu, ne přidané těleso; tvar jde upravit ruční přemalbou.

Chrániče kolen, lokte a popruhy jsou podle polohy (`gear_key`), ne z textury: hlasy textury
jsou tam slabé a rozlití je smazalo. Ruční přemalba z `stavbar_zombie_paint.npz`
(`python tools/paint_asset.py stavbar_zombie`) má přednost před automatikou.

Shody se rozhodují přes `sorted`, ať build nezávisí na hash seedu (deterministický výstup).

Kostra a klipy (idle / shamble / run) se staví při každém buildu: vlastní klidové pozice
kostí podle tvaru, automatické váhy (heat), max 4 kosti na vrchol. Přemalba je nerozbije.

Varianty (`art/assets.toml`, `stavbar_zombie_0*`, log 2026-12-19): každá je vlastní glb ze stejného
generátoru. Liší se barvami (klíče palety), postavou (`height` = měřítko celé kostry, `shoulders`,
`belly`, `head` = deformace sítě a kloubů před skinováním) a kulháním (`limp` = síla jako násobek
schváleného, `limp_side` = strana). Výchozí hodnoty dají přesně schválený `stavbar_zombie` (deformace
i měřítko se přeskočí). Pro hru jdou do extras kostry `zdz_limp`, `zdz_limp_side`, `zdz_height`
a `zdz_speed_mult` (doporučený násobek rychlosti pohybu: kdo kulhá víc, je pomalejší).
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

import zdz_rig as rig  # noqa: E402
from zdz_common import ART_DIR, Builder, run_generator  # noqa: E402

SOURCE = ART_DIR / "source" / "tripo" / "stavbar_zombie_base.npz"   # tvar: první model z Tripa
COLORS = ART_DIR / "source" / "tripo" / "stavbar_zombie_mv.npz"     # barvy: textura z Multiview
PAINT = ART_DIR / "source" / "tripo" / "stavbar_zombie_paint.npz"   # ruční přemalba (volitelná)

# Parametry, které nejsou barvy: rozpočet, ochrana hranic barev při decimaci, vyhlazení látky,
# slučování skoro rovinných faset (viz `decimate`), čištění barev (viz `color_fine`).
# Varianty: `limp` síla kulhání (násobek schváleného, ~0,4–1,6), `limp_side` "r" / "l",
# `height` měřítko postavy (0,92–1,10), `shoulders` m navíc na každou stranu (±0,04),
# `belly` m vyboulení břicha dopředu (0–0,07), `head` měřítko hlavy (0,9–1,12), `seed` = jiné
# náhodné odchylky dvojkroků a postávání (varianty nejdou v klipech stejně, "" = schválené).
SHAPE = ("tris", "border", "smooth", "planar", "island", "diffuse", "blood_share",
         "limp", "limp_side", "height", "shoulders", "belly", "head", "seed")
DEFAULTS = {
    "tris": 4000,
    "border": 0.0,
    "smooth": 0,
    "planar": 0.0,
    "island": 60,
    "diffuse": 25,
    "blood_share": 0.15,
    "limp": 1.0,
    "limp_side": "r",
    "height": 1.0,
    "shoulders": 0.0,
    "belly": 0.0,
    "head": 1.0,
    "seed": "",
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
    "eyes": "oci_zare",
}

# Hranice zón v metrech (model hledí do +Y, chodidla z = 0, výška 1,8 m), změřené na tvaru part_1.
HEAD_Z = 1.50       # nad tím (a blízko osy) hlava
HEAD_X = 0.20
ARM_X = 0.35        # dál od osy a pod ARM_Z jsou ruce
ARM_Z = 1.30
HEM_Z = 0.80        # spodní lem bundy
BELT_Z = 0.93       # pásek: mezi lemem a páskem jsou vidět kalhoty mezi cípy bundy
BOOT_Z = 0.22
SHIRT_X = 0.13      # tričko jen vpředu v pruhu mezi klopami
HAND_Z = 0.85       # v zóně rukou pod touto výškou jsou dlaně
SOLE_Z = 0.05       # černá je na botách jen podrážka
VEST_X_MAX = 0.30   # vesta obepíná jen trup; dál od osy je rukáv bundy

# Reflexní pruhy vesty (změřené na tvaru part_1, souhlasí s texturou Multiview). Vzadu jsou o pár cm výš než vpředu (shrbená záda
# vytáhnou vestu), proto střed pruhu z = STRIPE_Z + STRIPE_TILT * y.
STRIPE_Z = (1.05, 1.24)       # střed pruhu na ose y = 0
STRIPE_TILT = -0.2             # vpředu (y > 0) níž, vzadu výš
STRIPE_HALF = 0.024            # polovina šířky pruhu
STRIPE_X = (0.195, 0.24)       # svislé pruhy (vpředu celé, vzadu nad horním)

# Chrániče kolen (okrové, jen čelo nohy) a jejich popruhy (tmavé, kolem celé nohy), změřené na
# part_1, souhlasí s texturou Multiview. Nohy nejsou souměrné (pravá +X je víc vpředu), proto se
# čelo nohy pozná podle normály plochy, ne podle pevného y.
KNEE_Z = (0.37, 0.49)
KNEE_X = (0.11, 0.28)          # |x| čela obou nohou
KNEE_NY = 0.35                 # plocha míří dopředu
STRAP_Z = (0.44, 0.51)         # pod chráničem (vpředu ho překryje) a nad ním
STRAP_HALF = 0.02               # pás 4 cm, užší se po decimaci rozpadne na fleky
STRAP_X = 0.30
# Chránič lokte jen na levé ruce postavy (−X), zadní strana (koncept zezadu).
ELBOW_X = -0.31
ELBOW_Y = -0.14
ELBOW_Z = (1.00, 1.24)
ELBOW_NY = -0.3

# Oči: středy důlků vedle nosu (změřeno na part_1), hlava je natočená o EYE_YAW kolem Z.
# Svítí plochy důlku uvnitř elipsoidu EYE_R (poloosy v natočené hlavě: šířka, hloubka, výška).
EYES = ((-0.072, 0.176, 1.678), (0.006, 0.191, 1.678))
EYE_R = (0.02, 0.03, 0.011)
EYE_YAW = 0.19
EYE_NY = 0.2                    # jen plochy mířící dopředu (ne víčko shora, ne bok nosu)

# Vzory látek podle odstínů textury (shluky k-means přes celou texturu).
MATERIALS = {
    "navy": ("#323a45",),
    "skin": ("#82a28b", "#88a893", "#83938b"),
    "dark": ("#474944",),
    "grey": ("#74776b", "#5d615b", "#7c827b"),
    "light": ("#a9ac93",),
    "orange": ("#e2790e", "#bd681d", "#803c17"),
    "brown": ("#665844",),
    "pad": ("#aa8748",),
    "blood": ("#491313", "#502d28"),
}

# Zóna → {látka: klíč barvy z DEFAULTS}. „light“ je pomocný klíč: na trupu vpředu uprostřed
# tričko, jinde vesta (pruhy řeší geometrie). Chybějící látka = FALLBACK zóny.
ZONES = {
    "head": {"skin": "skin", "light": "skin", "pad": "skin", "dark": "skin_dark",
             "brown": "skin_dark", "grey": "hair", "navy": "jacket", "orange": "vest"},
    "arm": {"skin": "skin", "light": "skin"},
    "torso": {"orange": "vest", "grey": "light", "light": "light", "pad": "vest",
              "skin": "skin"},
    "waist": {"orange": "vest", "navy": "jacket", "dark": "jacket", "skin": "skin"},
    "legs": {"brown": "boots"},  # chrániče a popruhy dodá gear_key
    "boots": {"dark": "dark", "navy": "dark"},
}
FALLBACK = {"head": "skin", "arm": "jacket", "torso": "jacket", "waist": "pants",
            "legs": "pants", "boots": "boots"}

# Body v trojúhelníku (barycentrické souřadnice), ve kterých prep_tripo.py vzorkuje texturu.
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


def resolve_light(x: float, front: bool) -> str:
    """Světlá látka na trupu: tričko mezi klopami vpředu, jinde vesta (pruhy dodá stripe_key)."""
    return "shirt" if front and abs(x) < SHIRT_X else "vest"


def refine(key: str, x: float, z: float) -> str:
    """Oprava barvy plochy podle polohy, kde textura plete látky (čistá logika)."""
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


def stripe_key(x: float, y: float, z: float, front: bool) -> str:
    """Faseta vesty: reflexní pruh, nebo oranžová (čistá logika podle polohy těžiště)."""
    centers = [c + STRIPE_TILT * y for c in STRIPE_Z]
    if any(abs(z - c) <= STRIPE_HALF for c in centers):
        return "reflective"
    if STRIPE_X[0] <= abs(x) <= STRIPE_X[1] and (front or z >= centers[-1] + STRIPE_HALF):
        return "reflective"
    return "vest"


def gear_key(x: float, y: float, z: float, ny: float) -> str | None:
    """Ochranné prvky podle polohy těžiště a normály plochy (čistá logika): chrániče kolen
    (obě nohy, jen čelo) a chránič lokte (jen −X, zezadu). Jinak None. Popruhy kolen se
    neřeší tady na jemné síti (po decimaci by z nich zbyly fleky), ale řezem v `cut_straps`."""
    ax = abs(x)
    if KNEE_Z[0] <= z <= KNEE_Z[1] and KNEE_X[0] <= ax <= KNEE_X[1] and y > 0 \
            and ny >= KNEE_NY:
        return "pads"
    if x <= ELBOW_X and y <= ELBOW_Y and ELBOW_Z[0] <= z <= ELBOW_Z[1] and ny <= ELBOW_NY:
        return "pads"
    return None


def load_paint(path: Path, n_faces: int) -> dict[int, str]:
    """Ruční přemalba: {index plochy zdroje: klíč barvy}. Chybí-li soubor, prázdná."""
    if not path.exists():
        return {}
    data = np.load(path, allow_pickle=False)
    if int(data["n_faces"]) != n_faces:
        raise ValueError(f"{path.name}: přemalba je pro {int(data['n_faces'])} ploch, zdroj má "
                         f"{n_faces} (změnil se zdroj, přemaluj znovu)")
    unknown = sorted(set(data["keys"].tolist()) - set(PAINT_KEYS))
    if unknown:
        raise ValueError(f"{path.name}: neznámé klíče barev {unknown}")
    return dict(zip(data["faces"].tolist(), data["keys"].tolist()))


def apply_paint(keys: list[str], paint: dict[int, str]) -> list[str]:
    """Přemalované plochy dostanou ruční barvu, ostatní zůstanou (čistá logika)."""
    return [paint.get(fi, k) for fi, k in enumerate(keys)]


def load_source() -> tuple[list, list, np.ndarray]:
    """Tvar z part_1 a ke každé jeho ploše barvy textury v bodech SAMPLES, převzaté z nejbližšího
    vzorku na modelu z Multiview (oba jsou v osách hry, liší se mediánem o ~1 cm)."""
    data = np.load(SOURCE, allow_pickle=False)
    verts = [Vector(v) for v in data["verts"].tolist()]
    faces = data["faces"].tolist()
    col = np.load(COLORS, allow_pickle=False)
    cv = [Vector(v) for v in col["verts"].tolist()]
    cf = col["faces"].tolist()
    crgb = col["rgb"]
    bvh = BVHTree.FromPolygons(cv, cf)
    tri = [[cv[i] for i in f] for f in cf]
    rgb = np.zeros((len(faces), len(SAMPLES), 3), np.uint8)
    for fi, f in enumerate(faces):
        a, b, c = (verts[i] for i in f)
        for si, (wa, wb, wc) in enumerate(SAMPLES):
            hit = bvh.find_nearest(a * wa + b * wb + c * wc)
            if hit[2] is None:
                continue
            ta, tb, tc = tri[hit[2]]
            pts = [ta * u + tb * v + tc * w for u, v, w in SAMPLES]
            k = min(range(len(pts)), key=lambda n: (pts[n] - hit[0]).length_squared)
            rgb[fi, si] = crgb[hit[2], k]
    return verts, faces, rgb


def material_of(rgb: np.ndarray) -> np.ndarray:
    """Index látky (pořadí MATERIALS) pro každý bod textury: nejbližší vzor odstínu."""
    names, protos = [], []
    for name, cs in MATERIALS.items():
        for c in cs:
            names.append(list(MATERIALS).index(name))
            protos.append(_hex(c))
    d = ((rgb[..., None, :].astype(np.float32) - np.array(protos, np.float32)) ** 2).sum(-1)
    return np.array(names)[d.argmin(-1)]


def key_of(material: str, x: float, y: float, z: float) -> str:
    """Klíč barvy pro látku v daném místě těla (čistá logika)."""
    zone = zone_of(x, z)
    if material == "blood":
        return "blood"
    key = ZONES[zone].get(material, FALLBACK[zone])
    if key == "light":
        key = resolve_light(x, y > 0)
    return refine(key, x, z)


def decimate(verts: list, faces: list, keys: list[int], tris: int, border: float,
             smooth: int, planar: float) -> bmesh.types.BMesh:
    """Zjednoduší síť tak, aby hranice barev vedly po hranách (ne přes fasety).

    Index barvy nese `material_index`. Vrcholy na hranici barev mají váhu 1 ve skupině, kterou
    Decimate (collapse) chrání (`border` = síla ochrany). Volitelně předtím vyhladí hrboly
    látky (`smooth` kol) a potom sloučí skoro rovinné sousední plochy stejné
    barvy do velkých faset (`planar` = úhel ve stupních, 0 = vypnuto)."""
    mesh = bpy.data.meshes.new("stavbar_src")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    for k in range(len(KEYS)):
        mesh.materials.append(bpy.data.materials.new(f"k{k}"))
    mesh.polygons.foreach_set("material_index", keys)
    if smooth:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        for _ in range(smooth):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5,
                                  use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.to_mesh(mesh)
        bm.free()
    obj = bpy.data.objects.new("stavbar_src", mesh)
    bpy.context.scene.collection.objects.link(obj)
    on_border = set()
    by_vert: dict[int, set] = {}
    for poly in mesh.polygons:
        for vi in poly.vertices:
            by_vert.setdefault(vi, set()).add(poly.material_index)
    on_border = [vi for vi, ks in by_vert.items() if len(ks) > 1]
    group = obj.vertex_groups.new(name="border")
    group.add(on_border, 1.0, "REPLACE")
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.ratio = min(1.0, tris / len(mesh.polygons))
    if border > 0:
        # Váha 0 = beze změny, proto obrácená skupina: hranice se zjednodušují méně.
        mod.vertex_group = "border"
        mod.invert_vertex_group = True
        mod.vertex_group_factor = border
    if planar > 0:
        pl = obj.modifiers.new("planar", "DECIMATE")
        pl.decimate_type = "DISSOLVE"
        pl.angle_limit = math.radians(planar)
        pl.delimit = {"MATERIAL"}
        obj.modifiers.new("tri", "TRIANGULATE")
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


def is_eye(x: float, y: float, z: float, ny: float, grow: float = 1.0) -> bool:
    """Plocha leží v očním důlku (čistá logika). `grow` zvětší elipsoid (hrubá síť má větší
    fasety, jejich těžiště jsou dál od středu)."""
    if ny < EYE_NY:
        return False
    c, s = math.cos(-EYE_YAW), math.sin(-EYE_YAW)
    for ex, ey, ez in EYES:
        dx, dy = x - ex, y - ey
        lx, ly = c * dx - s * dy, s * dx + c * dy
        rx, ry, rz = (r * grow for r in EYE_R)
        if (lx / rx) ** 2 + (ly / ry) ** 2 + ((z - ez) / rz) ** 2 <= 1.0:
            return True
    return False


def strap_key(key: str, x: float, y: float, z: float, ny: float) -> str:
    """Barva fasety nohy po řezu popruhů (čistá logika): v pásu popruhu tmavá, kromě čela
    chrániče kolena; krev a jiné látky zůstávají."""
    if abs(x) > STRAP_X or key not in ("pants", "pads", "dark"):
        return key
    if not any(abs(z - c) <= STRAP_HALF for c in STRAP_Z):
        return key
    return key if gear_key(x, y, z, ny) == "pads" else "dark"


def cut_straps(bm: bmesh.types.BMesh, layer) -> None:
    """Rozřízne fasety nohou podél okrajů popruhů kolen a pás obarví tmavě (`strap_key`),
    ať popruhy zůstanou rovné pásy jako reflexní pruhy vesty."""
    def leg_faces():
        return [f for f in bm.faces
                if BOOT_Z < f.calc_center_median().z < HEM_Z
                and abs(f.calc_center_median().x) <= STRAP_X]

    for c in STRAP_Z:
        for z in (c - STRAP_HALF, c + STRAP_HALF):
            faces = leg_faces()
            geom = faces + list({e for f in faces for e in f.edges}) \
                + list({v for f in faces for v in f.verts})
            bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4, plane_co=(0, 0, z),
                                   plane_no=(0, 0, 1))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.normal_update()
    for f in leg_faces():
        ctr = f.calc_center_median()
        f[layer] = KEYS.index(strap_key(KEYS[f[layer]], ctr.x, ctr.y, ctr.z, f.normal.y))


def clean_islands(faces: list, keys: list[str], min_size: int) -> list[str]:
    """Souvislé ostrůvky jedné barvy menší než `min_size` ploch převezmou barvu okolí.

    Sousedství přes hranu; krev se nechává (záměrný detail), pokud má aspoň 2 plochy."""
    by_edge: dict[tuple, list[int]] = {}
    for fi, f in enumerate(faces):
        for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
            by_edge.setdefault((min(a, b), max(a, b)), []).append(fi)
    adj: list[list[int]] = [[] for _ in faces]
    for fs in by_edge.values():
        for a in fs:
            adj[a].extend(n for n in fs if n != a)
    keys = list(keys)
    for _ in range(3):
        seen = [False] * len(faces)
        changed = False
        for start in range(len(faces)):
            if seen[start]:
                continue
            island, stack = [], [start]
            seen[start] = True
            while stack:
                fi = stack.pop()
                island.append(fi)
                for n in adj[fi]:
                    if not seen[n] and keys[n] == keys[start]:
                        seen[n] = True
                        stack.append(n)
            limit = 2 if keys[start] == "blood" else min_size
            if len(island) >= limit:
                continue
            members = set(island)
            around = [keys[n] for fi in island for n in adj[fi] if n not in members]
            if around:
                keys_new = max(sorted(set(around)), key=around.count)
                for fi in island:
                    keys[fi] = keys_new
                changed = True
        if not changed:
            break
    return keys


def edge_pairs(faces: list) -> np.ndarray:
    """Dvojice ploch sdílejících hranu (obousměrně), pro difuzi po síti."""
    by_edge: dict[tuple, list[int]] = {}
    for fi, f in enumerate(faces):
        for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
            by_edge.setdefault((min(a, b), max(a, b)), []).append(fi)
    pairs = [(a, b) for fs in by_edge.values() for a in fs for b in fs if a != b]
    return np.array(sorted(pairs), np.int64).reshape(-1, 2)


def diffuse(prob: np.ndarray, pairs: np.ndarray, passes: int) -> np.ndarray:
    """Rozlije pravděpodobnosti barev do okolí: plocha = průměr sebe a sousedů přes hranu.

    Na zdroji 40k je hrana ~1,3 cm, `passes` kol dosáhne zhruba na 1,3·√passes cm; malé
    skvrny šumu zmizí, velké oblasti oblečení zůstanou (čistá logika, testovatelná bez bpy)."""
    deg = np.bincount(pairs[:, 0], minlength=len(prob)).astype(np.float32)[:, None] + 1
    for _ in range(passes):
        acc = prob.copy()
        np.add.at(acc, pairs[:, 0], prob[pairs[:, 1]])
        prob = acc / deg
    return prob


def color_fine(verts: list, faces: list, rgb: np.ndarray, island: int,
               passes: int, blood_share: float) -> list[str]:
    """Barva každé plochy zdroje po oblastech: hlasy bodů textury (klíč podle látky a zóny) se
    rozlijí po síti (`diffuse`) a vyhraje nejsilnější barva; krev jen tam, kde je jí hodně.
    Chrániče a popruhy pak dodá `gear_key` podle polohy. Bez ruční přemalby (`apply_paint`)."""
    mats = material_of(rgb)  # plochy × body
    names = list(MATERIALS)
    vs = np.array([tuple(v) for v in verts], np.float64)
    fs = np.array(faces, np.int64)
    ctr = vs[fs].mean(1)
    nrm = np.cross(vs[fs[:, 1]] - vs[fs[:, 0]], vs[fs[:, 2]] - vs[fs[:, 0]])
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
    prob = np.zeros((len(faces), len(KEYS)), np.float32)
    for fi, row in enumerate(mats):
        x, y, z = ctr[fi]
        for m in row:
            prob[fi, KEYS.index(key_of(names[m], x, y, z))] += 1.0 / len(row)
    prob = diffuse(prob, edge_pairs(faces), passes)
    blood = KEYS.index("blood")
    is_blood = prob[:, blood] >= blood_share
    prob[:, blood] = -1
    best = prob.argmax(1)
    keys = ["blood" if is_blood[fi] else KEYS[best[fi]] for fi in range(len(faces))]
    # Rozlití mohlo vestu roztáhnout na rukáv nebo černou na boty: znovu podle polohy.
    for fi in range(len(faces)):
        x, y, z = ctr[fi]
        keys[fi] = gear_key(x, y, z, nrm[fi, 1]) or refine(keys[fi], x, z)
    keys = clean_islands(faces, keys, island)
    # Oči až po úklidu ostrůvků (jsou to malé oblasti, úklid by je smazal).
    return ["eyes" if is_eye(*ctr[fi], nrm[fi, 1]) else k for fi, k in enumerate(keys)]


KEYS = tuple(k for k in DEFAULTS if k not in SHAPE)
PAINT_KEYS = KEYS               # malovat jde i tvar očí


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


def coarse_mesh(verts: list, faces: list, fine_keys: list[str], target: int, p):
    """Zjednodušená síť s barvou na fasetu (vrstva `key`) a rozříznutými pruhy vesty a popruhy kolen."""
    bm = decimate(verts, faces, [KEYS.index(k) for k in fine_keys], target,
                  float(p["border"]), int(p["smooth"]), float(p["planar"]))
    layer = bm.faces.layers.int.new("key")
    for f in bm.faces:
        f[layer] = f.material_index
    smooth_coarse(bm, layer)  # před řezem pruhů, ten tvoří úzké fasety záměrně
    cut_stripes(bm, layer, KEYS.index("vest"))
    cut_straps(bm, layer)
    bm.normal_update()
    # Decimace malé oči může „přehlasovat“: plochy hrubé sítě v důlku je znovu rozsvítí.
    eyes = KEYS.index("eyes")
    for f in bm.faces:
        ctr = f.calc_center_median()
        if is_eye(ctr.x, ctr.y, ctr.z, f.normal.y, grow=1.3):
            f[layer] = eyes
    return bm, layer


# Klidové pozice kostí podle tvaru z Tripa (změřeno na řezech `stavbar_zombie_base.npz`): stavbař je
# širší než sdílená kostra, ruce visí dál od těla a hlava je předsunutá. Výšky kyčle, kolena a kotníku
# zůstávají ze `zdz_rig` (IK nohou počítá s jeho délkami stehna a holeně).
def _joints(p: dict | None = None) -> dict:
    """Klouby; s parametry varianty posune paže o `shoulders` a zvětší hlavu o `head`."""
    p = p or DEFAULTS
    wide, hs = float(p["shoulders"]), float(p["head"])
    neck = (0.0, -0.01, 1.48)
    head_tail = tuple(n + (t - n) * hs for n, t in zip(neck, (0.0, 0.08, 1.80)))
    j = {
        "pelvis": ((0, -0.02, rig.HIP_Z), (0, -0.02, 1.0)),
        "spine": ((0, -0.02, 1.0), (0, -0.03, 1.18)),
        "chest": ((0, -0.03, 1.18), (0, -0.01, 1.48)),
        "head": (neck, head_tail),
    }
    for side, sx in (("r", 1), ("l", -1)):
        ox = sx * wide
        shoulder, elbow = (sx * 0.27 + ox, -0.05, 1.40), (sx * 0.40 + ox, -0.06, 1.10)
        wrist, hand_end = (sx * 0.46 + ox, 0.03, 0.85), (sx * 0.48 + ox, 0.06, 0.66)
        hip, knee = (sx * 0.13, -0.01, rig.HIP_Z), (sx * 0.17, 0.0, rig.KNEE_Z)
        ankle, toe = (sx * 0.20, -0.04, rig.ANKLE_Z), (sx * 0.21, 0.13, 0.03)
        j[f"upper_arm_{side}"] = (shoulder, elbow)
        j[f"forearm_{side}"] = (elbow, wrist)
        j[f"hand_{side}"] = (wrist, hand_end)
        j[f"thigh_{side}"] = (hip, knee)
        j[f"shin_{side}"] = (knee, ankle)
        j[f"foot_{side}"] = (ankle, toe)
    return j


# Tvar z Tripa je shrbený už v klidu (hlava před hrudníkem), klipům stačí menší předklon.
HUNCH = dict(lean=0.40, head_down=0.12)
# Paže natažené dopředu, ne ohnuté do „gardy“ (s pěstmi to četlo jako rváč), a levá visí:
# jedna natažená ruka je shora nejčitelnější znak zombie.
IDLE = dict(arm_fwd=0.85, elbow=0.35, arm_asym=-0.55, head_yaw=0.20, sway=0.05, knee=0.12)
# Povaha stavbaře (pravidlo 38, jinak než základní zombie): těžký a tuhý, kulhá na pravou nohu
# (kratší opora `duty_r`, propad pánve na ní, tuhé koleno = malý zdvih a zvednutý bok v přenosu,
# špička táhne po zemi), kratší a rychlejší kroky, trup se skoro netočí, paže skoro nehoupou.
# Kulhání musí být čitelné shora (pravidlo 58): v opoře na pravé se trup a hlava přelijí nad ni
# (`limp_lurch`), boky se kymácí víc (`sway`, trup se proti zvednutému boku skoro nesrovnává,
# `hike_counter`) a tuhá pravá noha v přenosu opíše oblouk do strany (`swing_out_r`).
LIMP = dict(limp_lurch=0.13, hike_counter=0.2, swing_out_r=0.18)
SHAMBLE = dict(arm_fwd=0.95, arm_fwd_l=0.30, elbow=0.35, period=0.56, duty_r=0.60, lift=0.035, lift_l=0.08,
               hip_hike=0.08, limp_dip=0.035, twist=0.05, arm_swing=0.06, arm_swing_l=0.14,
               elbow_swing=0.06, sway=0.07, head_roll=0.04, bob=0.02, **LIMP)
WALK = dict(arm_fwd=0.85, arm_fwd_l=0.25, elbow=0.35, period=0.86, duty_r=0.62, lift=0.03, lift_l=0.07,
            hip_hike=0.09, limp_dip=0.04, twist=0.04, arm_swing=0.05, arm_swing_l=0.12,
            elbow_swing=0.05, sway=0.07, head_roll=0.03, **LIMP)
# Běh: těžký, nižší a s kratším krokem, pravá ruka natažená po kořisti, levá pumpuje, pravá
# noha pořád kratší a kulhání napůl.
RUN = dict(period=0.44, duty=0.36, duty_r=0.30, lean=0.50, head_down=0.06, drop=0.14, bob=-0.04,
           lift=0.13, lift_l=0.20, hip_hike=0.05, limp_dip=0.03, twist=0.16, arm_fwd=1.15,
           arm_fwd_l=0.45, arm_swing=0.12, arm_swing_l=0.55, elbow=0.25, elbow_swing=0.35,
           sway=0.045, head_roll=0.04, limp_lurch=0.065, hike_counter=0.2, swing_out_r=0.09)
STYLE = rig.Style(amount=0.65, drag=0.45, drag_side="r", idle_look=0.12, idle_events=2)

# Parametry kulhání, které síla `limp` násobí (vše ostatní ve stylu chůze zůstává). Oblouk tuhé
# nohy `swing_out_r` jen dolů; nad schválenou hodnotu jde přídavek `swing_out_extra` (ve vzduchu),
# jinak by noha u země na konci švihu klouzala do strany (skluz > 25 mm).
LIMP_SCALED = ("hip_hike", "limp_dip", "limp_lurch")


def limp_gait(gait: dict, base_duty: float, k: float, side: str) -> dict:
    """Klip kulhání varianty: `k` = síla jako násobek schváleného (1 = schválené), `side` = noha.
    Násobí se odchylky od zdravé chůze (kratší opora, větší zdvih zdravé nohy, propad, zvednutý
    bok, přelití trupu, oblouk nohy), strana se zrcadlí v `zdz_rig` (`limp_side`). Pro k = 1
    a pravou nohu vrátí přesně schválený klip."""
    out = dict(gait)
    if k == 1.0 and side == "r":
        return out
    for key in LIMP_SCALED:
        if key in out:
            out[key] = out[key] * k
    if "swing_out_r" in out:
        base = out["swing_out_r"]
        out["swing_out_r"] = base * min(k, 1.0)
        if k > 1.0:
            out["swing_out_extra"] = base * (k - 1.0)
    duty = out.get("duty", base_duty)
    if "duty_r" in out:
        out["duty_r"] = duty + k * (out["duty_r"] - duty)
    if "lift_l" in out:
        lift = out.get("lift", 0.05)
        out["lift_l"] = lift + k * (out["lift_l"] - lift)
    out["limp_side"] = side
    return out


def speed_mult(k: float) -> float:
    """Doporučený násobek rychlosti pohybu ve hře: kdo kulhá víc, je pomalejší (k = 1 → 1)."""
    return min(1.15, max(0.75, 1.0 - 0.3 * (k - 1.0)))


def _smooth(t: float) -> float:
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def deform(co, p: dict):
    """Postava varianty: posun vrcholu `co` (x, y, z) podle `shoulders`, `belly` a `head`.
    Vrací novou trojici; s výchozími parametry ji vůbec nevolat (výstup musí zůstat bit po bitu)."""
    x, y, z = co
    ax = abs(x)
    wide, belly, hs = float(p["shoulders"]), float(p["belly"]), float(p["head"])
    if hs != 1.0:
        # Hlava se zvětší kolem krku, plynule od krku nahoru a jen blízko osy (límec ne).
        t = _smooth((z - 1.44) / 0.10) * (1 - _smooth((ax - 0.16) / 0.08))
        f = 1 + (hs - 1) * t
        x, y, z = x * f, -0.01 + (y + 0.01) * f, 1.48 + (z - 1.48) * f
    if belly:
        # Vyboulení vpředu mezi pasem a hrudí (vrchol ~1,05 m), do stran slábne.
        bz = max(0.0, 1 - ((z - 1.05) / 0.24) ** 2) ** 2
        bx = max(0.0, 1 - (x / 0.26) ** 2)
        y += belly * bz * bx * _smooth((y + 0.02) / 0.12)
    if wide:
        # Ramena: celé paže se posunou ven, trup se k nim od osy plynule natáhne (jen nahoře).
        w = _smooth((ax - 0.10) / 0.22) * max(_smooth((z - 1.0) / 0.25), _smooth((ax - 0.28) / 0.06))
        x += math.copysign(wide * w, x)
    return x, y, z


def is_default_body(p: dict) -> bool:
    return (float(p["height"]) == 1.0 and float(p["shoulders"]) == 0.0
            and float(p["belly"]) == 0.0 and float(p["head"]) == 1.0)


def build(p, b: Builder):
    k, side, h = float(p["limp"]), str(p["limp_side"]), float(p["height"])
    if side not in ("r", "l"):
        raise SystemExit(f"limp_side musí být 'r' nebo 'l', ne {side!r}")
    body = not is_default_body(p)
    arm = rig.make_armature(positions=_joints(p))
    b.skeleton = arm
    b.auto_skin = True
    verts, faces, rgb = load_source()
    fine_keys = color_fine(verts, faces, rgb, int(p["island"]), int(p["diffuse"]),
                           float(p["blood_share"]))
    fine_keys = apply_paint(fine_keys, load_paint(PAINT, len(faces)))
    # Řezy pruhů přidají trojúhelníky a rozpočet `tris` platí pro výsledek (i s očima): cíl
    # zjednodušení se párkrát doladí, ať výsledek skončí těsně pod rozpočtem.
    budget = int(p["tris"])
    target = budget
    for _ in range(4):
        bm, layer = coarse_mesh(verts, faces, fine_keys, target, p)
        over = len(bm.faces) - budget
        if -0.03 * budget <= over <= 0:
            break
        bm.free()
        target -= over
    else:
        bm, layer = coarse_mesh(verts, faces, fine_keys, target, p)
    if body:
        vmap = {v: b.bm.verts.new(deform(tuple(v.co), p)) for v in bm.verts}
    else:
        vmap = {v: b.bm.verts.new(v.co) for v in bm.verts}
    for f in bm.faces:
        key = KEYS[f[layer]]
        if key == "vest":
            ctr = f.calc_center_median()
            key = stripe_key(ctr.x, ctr.y, ctr.z, f.normal.y >= 0)
        if key == "eyes":
            with b.glowing():
                b._face([vmap[v] for v in f.verts], p[key])
        else:
            b._face([vmap[v] for v in f.verts], p[key])
    bm.free()
    seed = str(p["seed"])
    if k == 1.0 and side == "r" and h == 1.0 and not seed:
        rig.add_zombie_clips(arm, HUNCH, idle=IDLE, shamble=SHAMBLE, walk=WALK, run=RUN, style=STYLE)
    else:
        duty = rig.LOCO_DUTY
        style = rig.Style(amount=STYLE.amount, drag=STYLE.drag, drag_side=side,
                          idle_look=STYLE.idle_look, idle_events=STYLE.idle_events, seed=seed)
        # Vyšší postava = větší měřítko kostry; v jejích osách jde pomaleji (1/h), ve světě
        # rychlostí REF_*, takže hra přehrává klipy stejně a nohy neklouzou.
        rig.add_zombie_clips(arm, HUNCH, idle=IDLE,
                             shamble=limp_gait(SHAMBLE, duty["shamble"], k, side),
                             walk=limp_gait(WALK, duty["walk"], k, side),
                             run=limp_gait(RUN, duty["run"], k, side), style=style,
                             speed_scale=1.0 / h)
        for clip in ("shamble", "walk", "run"):
            for name in (clip, clip + "_b"):
                if f"zdz_speed_{name}" in arm:
                    arm[f"zdz_speed_{name}"] = arm[f"zdz_speed_{name}"] * h
    arm["zdz_limp"] = k
    arm["zdz_limp_side"] = side
    arm["zdz_height"] = h
    arm["zdz_speed_mult"] = speed_mult(k)
    if h != 1.0:
        def scale_rig(obj):
            obj.scale = (h, h, h)
        b.after_object = scale_rig
    b.before_preview = lambda: rig.preview_pose(arm, "shamble", 6)


if __name__ == "__main__":  # import z paint_tripo.py a kontrol nespouští build
    run_generator("stavbar_zombie", build, DEFAULTS)
