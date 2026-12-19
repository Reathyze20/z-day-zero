"""Sdílená knihovna pro generátory modelů (běží uvnitř Blenderu).

Generátor typicky dělá:

    from zdz_common import Builder, run_generator

    def build(p, b: Builder):
        b.box((0, 0, 1), (2, 2, 2), "beton")

    run_generator("muj_asset", build, defaults={...})

Všechno se skládá do JEDNOHO meshe s jedním materiálem (paleta),
barva plochy = UV do středu políčka v palette.png. Výjimka: plochy postavené uvnitř
`with b.glowing():` (oči zombie, později lampy) dostanou druhý materiál `ZDZ_Glow`, který
svítí barvou z téže palety (emise `GLOW_STRENGTH`, v Godotu ji zvýrazní glow prostředí).
"""
from __future__ import annotations

import argparse
import contextlib
import json
import math
import sys
from pathlib import Path

import bpy  # bpy musí být první (pip balíček bpy zpřístupní bmesh až po něm)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector

LIB_DIR = Path(__file__).resolve().parent
ART_DIR = LIB_DIR.parent.parent
PALETTE_JSON = ART_DIR / "palette" / "palette.json"
PALETTE_PNG = ART_DIR / "palette" / "palette.png"

# Strany kvádru pro parametr `skip` (např. skip={"-y"} = nevytvářet zadní stěnu).
FACES = ("+x", "-x", "+y", "-y", "+z", "-z")

# Síla emise svítících ploch. Přes glTF jde jako KHR_materials_emissive_strength; glow v Godotu
# (look-dev: práh 1,3) chytí jen to, co je jasnější než práh, proto víc než 1.
GLOW_STRENGTH = 4.0
GLOW_INDEX = 1  # material_index svítících ploch (0 = paleta)


class Palette:
    def __init__(self, path: Path = PALETTE_JSON):
        data = json.loads(path.read_text(encoding="utf-8"))
        self.grid = int(data["grid"])
        self.index = {name: i for i, (name, _hex) in enumerate(data["colors"])}

    def uv(self, color: str) -> tuple[float, float]:
        if color not in self.index:
            raise KeyError(f"Barva '{color}' není v palette.json. Dostupné: {', '.join(self.index)}")
        i = self.index[color]
        col, row = i % self.grid, i // self.grid
        return (col + 0.5) / self.grid, 1.0 - (row + 0.5) / self.grid


class Builder:
    """Skládá geometrii z kvádrů a obdélníků do jednoho bmesh."""

    def __init__(self, palette: Palette | None = None):
        self.palette = palette or Palette()
        # Metadata exteriéru (dveře, patra…), zapíšou se do <asset>.meta.json.
        self.meta: dict = {}
        self._parts: dict[str, tuple] = {}
        self._current = ""
        self._ensure_part("")
        # Postavy: kostra (Armature objekt ze zdz_rig). Pak je každá `part` jedna kost.
        self.skeleton = None
        # Organický model (Tripo): geometrie mimo `part` se na kostru naváže plynulými
        # automatickými vahami (Blender „heat“), ne tuhými díly.
        self.auto_skin = False
        # Volitelná náhrada `auto_skin(obj, arm)` (např. váhy spočítané na jiném tvaru téže sítě,
        # zombie ze ZBrushe dostane váhy člověka).
        self.skin = None
        # Volitelný háček: nastaví pózu před renderem náhledu.
        self.before_preview = None
        self._glow = False

    def _ensure_part(self, name: str):
        if name not in self._parts:
            bm = bmesh.new()
            self._parts[name] = (bm, bm.loops.layers.uv.new("UVMap"))

    @property
    def bm(self):
        return self._parts[self._current][0]

    @property
    def uv_layer(self):
        return self._parts[self._current][1]

    @contextlib.contextmanager
    def part(self, name: str):
        """Všechno, co se uvnitř `with` postaví, patří do samostatného objektu `name`
        (např. `Floor_0`, `Roof`). Bez částí vznikne jeden mesh jako dřív."""
        previous = self._current
        self._ensure_part(name)
        self._current = name
        try:
            yield self
        finally:
            self._current = previous

    @contextlib.contextmanager
    def glowing(self):
        """Plochy vytvořené uvnitř `with` svítí (materiál `ZDZ_Glow`, barva z palety)."""
        previous = self._glow
        self._glow = True
        try:
            yield self
        finally:
            self._glow = previous

    @contextlib.contextmanager
    def rotated(self, pivot, axis: str, angle: float):
        """Vrcholy vytvořené uvnitř `with` se otočí kolem `pivot` o `angle` rad kolem osy
        `axis` ("X", "Y", "Z"). Jde zanořovat. Slouží k nakloněným dílům (předklon, ruce)."""
        bm = self.bm
        start = len(bm.verts)
        yield self
        new = list(bm.verts)[start:]
        bmesh.ops.rotate(bm, cent=Vector(pivot), matrix=Matrix.Rotation(angle, 3, axis), verts=new)

    # --- primitivy -------------------------------------------------------
    def box(self, center, size, color: str, skip: set[str] | frozenset = frozenset()):
        """Kvádr se středem `center` a rozměry `size` (x, y, z) v metrech."""
        cx, cy, cz = center
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        v = {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    v[(sx, sy, sz)] = self.bm.verts.new((cx + sx * hx, cy + sy * hy, cz + sz * hz))
        quads = {
            "+x": [(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)],
            "-x": [(-1, 1, -1), (-1, -1, -1), (-1, -1, 1), (-1, 1, 1)],
            "+y": [(1, 1, -1), (-1, 1, -1), (-1, 1, 1), (1, 1, 1)],
            "-y": [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)],
            "+z": [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)],
            "-z": [(-1, 1, -1), (1, 1, -1), (1, -1, -1), (-1, -1, -1)],
        }
        for side, keys in quads.items():
            if side not in skip:
                self._face([v[k] for k in keys], color)
        return self

    def frustum(self, center_xy, z0: float, z1: float, size0, size1, color: str,
                offset1=(0.0, 0.0), skip: set[str] | frozenset = frozenset()):
        """Komolý jehlan (zkosený kvádr): spodek z0 o rozměrech `size0` (x, y), vršek z1
        o rozměrech `size1`, střed vršku posunutý o `offset1` (x, y). Postavy: trup, nohy."""
        cx, cy = center_xy
        pts = []
        for z, (sx, sy), (ox, oy) in ((z0, size0, (0.0, 0.0)), (z1, size1, offset1)):
            for kx, ky in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                pts.append((cx + ox + kx * sx / 2, cy + oy + ky * sy / 2, z))
        faces = {"-z": (0, 1, 2, 3), "+z": (4, 5, 6, 7), "-y": (0, 1, 5, 4), "+x": (1, 2, 6, 5),
                 "+y": (2, 3, 7, 6), "-x": (3, 0, 4, 7)}
        return self.convex(pts, [f for side, f in faces.items() if side not in skip], color)

    def quad(self, corners, color: str):
        """Obdélník ze 4 rohů (proti směru hodinových ručiček při pohledu zepředu)."""
        self._face([self.bm.verts.new(c) for c in corners], color)
        return self

    def convex(self, points, faces, color: str):
        """Konvexní těleso z bodů a ploch (indexy do `points`). Orientaci ploch
        (ven od těžiště) hlídá Builder sám, takže na pořadí vrcholů nezáleží."""
        pts = [Vector(p) for p in points]
        centroid = sum(pts, Vector()) / len(pts)
        verts = [self.bm.verts.new(p) for p in pts]
        for idx in faces:
            corners = [pts[i] for i in idx]
            normal = (corners[1] - corners[0]).cross(corners[2] - corners[0])
            face_center = sum(corners, Vector()) / len(corners)
            order = list(idx) if normal.dot(face_center - centroid) >= 0 else list(reversed(idx))
            self._face([verts[i] for i in order], color)
        return self

    def _face(self, verts, color: str):
        face = self.bm.faces.new(verts)
        if self._glow:
            face.material_index = GLOW_INDEX
        u, v = self.palette.uv(color)
        for loop in face.loops:
            loop[self.uv_layer].uv = (u, v)

    # --- výstup ----------------------------------------------------------
    def to_object(self, name: str) -> bpy.types.Object:
        """Bez částí vrátí jeden mesh. S částmi vrátí kořenový Empty `name`
        s dětmi (jedno dítě = jedna část; geometrie mimo `part` je `Body`)."""
        used = [n for n, (bm, _uv) in self._parts.items() if len(bm.faces)]
        if self.skeleton is None and used in ([], [""]):
            return self._mesh_object(name, self._parts[""][0])
        if self.skeleton is not None:
            return self._rigged_object(name, used)
        root = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(root)
        for part in used:
            child = self._mesh_object(part or "Body", self._parts[part][0])
            child.parent = root
        for part, (bm, _uv) in self._parts.items():
            if part not in used:
                bm.free()
        return root

    def _rigged_object(self, name: str, used: list[str]) -> bpy.types.Object:
        """Tuhý skinning: díl `part` = mesh `part` se všemi vrcholy ve vertex group téže kosti
        (váha 1) a s Armature modifikátorem. Mesh je dítětem kostry. S `auto_skin` je
        geometrie mimo `part` mesh `mesh_body` s automatickými vahami."""
        arm = self.skeleton
        arm.name = name
        bones = set(arm.data.bones.keys())
        if self.auto_skin and "" in used:
            used = [p for p in used if p]
            (self.skin or auto_skin)(self._mesh_object("mesh_body", self._parts[""][0]), arm)
        for part in used:
            if part not in bones:
                raise ValueError(f"Díl '{part}' nemá kost. Kosti: {sorted(bones)}")
            obj = self._mesh_object(f"mesh_{part}", self._parts[part][0])
            obj.parent = arm
            group = obj.vertex_groups.new(name=part)
            group.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
            mod = obj.modifiers.new("Armature", "ARMATURE")
            mod.object = arm
        for part, (bm, _uv) in self._parts.items():
            if part not in used:
                bm.free()
        return arm

    def _mesh_object(self, name: str, bm) -> bpy.types.Object:
        mesh = bpy.data.meshes.new(name)
        glows = any(f.material_index == GLOW_INDEX for f in bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        for poly in mesh.polygons:
            poly.use_smooth = False
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mesh.materials.append(palette_material())
        if glows:  # druhý materiál jen tam, kde se svítí; ostatní assety beze změny
            mesh.materials.append(glow_material())
        return obj


def auto_skin(obj: bpy.types.Object, arm: bpy.types.Object) -> None:
    """Naváže mesh na kostru automatickými vahami (heat), stejně jako Ctrl+P → With Automatic
    Weights. Když heat pro nějakou kost selže, Blender to jen ohlásí; proto kontrola, že každý
    vrchol nějakou váhu dostal (jinak by ve hře zůstal viset v klidové pozici)."""
    for o in bpy.context.scene.objects:
        if o is not None:
            o.select_set(False)
    obj.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    obj.select_set(False)
    arm.select_set(False)
    unweighted = [v.index for v in obj.data.vertices if not any(g.weight > 1e-4 for g in v.groups)]
    if unweighted:
        raise ValueError(f"{obj.name}: {len(unweighted)} vrcholů bez váhy kosti (heat selhal)")
    limit_weights(obj)


MAX_INFLUENCES = 4  # glTF i Godot berou max 4 kosti na vrchol


def limit_weights(obj: bpy.types.Object, limit: int = MAX_INFLUENCES) -> None:
    """Nechá každému vrcholu jen `limit` nejsilnějších kostí a váhy znormalizuje.
    Exportér glTF by to udělal taky, ale až v souboru; takhle náhled z Blenderu
    odpovídá tomu, co uvidí hra."""
    groups = obj.vertex_groups
    for v in obj.data.vertices:
        all_ws = [(g.weight, g.group) for g in v.groups]
        ws = sorted((wg for wg in all_ws if wg[0] > 1e-4), reverse=True)
        for _, gi in ws[limit:] + [wg for wg in all_ws if wg[0] <= 1e-4]:
            groups[gi].remove([v.index])
        keep = ws[:limit]
        total = sum(w for w, _ in keep)
        for w, gi in keep:
            groups[gi].add([v.index], w / total, "REPLACE")


def palette_material() -> bpy.types.Material:
    mat = bpy.data.materials.get("ZDZ_Palette")
    if mat:
        return mat
    mat = bpy.data.materials.new("ZDZ_Palette")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 1.0
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(PALETTE_PNG), check_existing=True)
    tex.interpolation = "Closest"
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def glow_material() -> bpy.types.Material:
    """Svítící varianta palety: barva i emise z palette.png, síla GLOW_STRENGTH."""
    mat = bpy.data.materials.get("ZDZ_Glow")
    if mat:
        return mat
    mat = palette_material().copy()
    mat.name = "ZDZ_Glow"
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    tex = next(n for n in nodes if n.type == "TEX_IMAGE")
    links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = GLOW_STRENGTH
    return mat


def mesh_objects(obj: bpy.types.Object) -> list[bpy.types.Object]:
    """Meshe objektu: on sám, nebo jeho děti (model složený z částí)."""
    return [obj] if obj.type == "MESH" else [c for c in obj.children if c.type == "MESH"]


def world_bounds(objs: list[bpy.types.Object]) -> tuple[Vector, Vector]:
    corners = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    return lo, hi


def triangle_count(objs: list[bpy.types.Object]) -> int:
    return sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)


DOOR_FACINGS = ("+x", "-x", "+y", "-y")


def validate_meta(meta: dict, part_names: list[str]) -> None:
    """Zkontroluje metadata exteriéru proti postaveným částem. Chyba = ValueError."""
    for key in ("asset", "footprint", "floor_height", "floors", "doors"):
        if key not in meta:
            raise ValueError(f"meta: chybí '{key}'")
    width, depth = meta["footprint"]["width"], meta["footprint"]["depth"]
    if width <= 0 or depth <= 0 or meta["floor_height"] <= 0:
        raise ValueError("meta: rozměry musí být kladné")
    floors = meta["floors"]
    wanted = {f"Floor_{i}" for i in range(floors)}
    present = {n for n in part_names if n.startswith("Floor_")}
    if floors < 1 or present != wanted:
        raise ValueError(f"meta: floors={floors}, ale části pater jsou {sorted(present)}")
    ids = set()
    for door in meta["doors"]:
        if door["id"] in ids:
            raise ValueError(f"meta: duplicitní dveře '{door['id']}'")
        ids.add(door["id"])
        if not 0 <= door["floor"] < floors:
            raise ValueError(f"meta: dveře '{door['id']}' mají patro mimo rozsah")
        x, y = door["pos"]
        if abs(x) > width / 2 + 0.01 or abs(y) > depth / 2 + 0.01:
            raise ValueError(f"meta: dveře '{door['id']}' jsou mimo půdorys")
        if door["facing"] not in DOOR_FACINGS or door["width"] <= 0:
            raise ValueError(f"meta: dveře '{door['id']}' mají špatný směr nebo šířku")


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(path: Path, animated: bool = False):
    """Export do .glb. `animated=True` (postavy): kostra, skin a animační klipy z NLA stop
    (jméno stopy = jméno klipu). Modifikátory se neaplikují (`export_apply` by u skinu
    mohl zapéct pózu), geometrie je beze změn."""
    path.parent.mkdir(parents=True, exist_ok=True)
    opts = dict(
        filepath=str(path),
        export_format="GLB",
        use_selection=False,
        export_apply=not animated,
        export_yup=True,
    )
    if animated:
        # extras: vlastnosti kostry (`zdz_clips`, `zdz_len_*`, `zdz_cycles_*`, `zdz_step_phase`)
        # jdou do glb, hra z nich čte fázi kroku (pravidlo 47).
        opts.update(export_animations=True, export_animation_mode="NLA_TRACKS",
                    export_skins=True, export_def_bones=False, export_extras=True)
    else:
        opts.update(export_animations=False)
    bpy.ops.export_scene.gltf(**opts)


# Pohledy náhledu: název → směr kamery (od středu modelu) a typ projekce.
# Budovy mají průčelí na -Y, takže „zepředu“ je kamera na -Y. Postavy s kostrou
# se dívají do +Y (glTF -Z = vpřed v Godotu), u nich render_preview pohledy
# zepředu/zezadu prohodí (front_y=+1), aby popisky seděly.
PREVIEW_VIEWS = (
    ("zepředu", Vector((0.0, -1.0, 0.12))),
    ("zezadu", Vector((0.0, 1.0, 0.12))),
    ("shora", Vector((0.0, -0.001, 1.0))),
    ("izometricky", Vector((-1.0, -1.25, 0.95))),
)


def render_preview(obj: bpy.types.Object, path: Path, tile=(640, 480), samples=24,
                   front_y: float = -1.0):
    """Náhled modelu do jednoho PNG 2×2: zepředu, zezadu, shora, izometricky.

    `front_y` je znaménko osy Y, kam model kouká (budovy -1, postavy +1).

    Cycles na CPU (funguje i bez GPU). Dílčí snímky se skládají přes bpy.data.images,
    takže nepotřebujeme Pillow.
    """
    import numpy as np

    scene = bpy.context.scene
    lo, hi = world_bounds(mesh_objects(obj))
    dims = hi - lo
    radius = max(dims) * 0.5
    center = (lo + hi) / 2

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(dims) * 1.55
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    sun_data = bpy.data.lights.new("PreviewSun", "SUN")
    sun_data.energy = 3.5
    sun_data.angle = math.radians(8)
    sun = bpy.data.objects.new("PreviewSun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    scene.collection.objects.link(sun)

    world = bpy.data.worlds.new("PreviewWorld")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.62, 0.66, 0.70, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world

    ground = Builder()
    ground.box((center.x, center.y, -0.05), (max(dims) * 4, max(dims) * 4, 0.1), "trava")
    ground.to_object("PreviewGround")

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = tile
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    path.parent.mkdir(parents=True, exist_ok=True)

    tiles = []
    for i, (label, direction) in enumerate(PREVIEW_VIEWS):
        if label in ("zepředu", "zezadu") and front_y > 0:
            direction = Vector((direction.x, -direction.y, direction.z))
        cam.location = center + direction.normalized() * radius * 4
        # Při pohledu shora nesmí být „nahoru“ rovnoběžné s osou pohledu.
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        tmp = path.with_name(f"{path.stem}.tile{i}.png")
        scene.render.filepath = str(tmp)
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(str(tmp))
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(h, w, 4))
        bpy.data.images.remove(img)
        tmp.unlink()

    # Pixely v Blenderu jdou odspodu nahoru → horní řada 2×2 je v poli druhá.
    top = np.concatenate([tiles[0], tiles[1]], axis=1)
    bottom = np.concatenate([tiles[2], tiles[3]], axis=1)
    grid = np.concatenate([bottom, top], axis=0)
    out = bpy.data.images.new("PreviewGrid", grid.shape[1], grid.shape[0])
    out.pixels.foreach_set(np.ascontiguousarray(grid).ravel())
    out.filepath_raw = str(path)
    out.file_format = "PNG"
    out.save()


def _args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, help="cílový .glb")
    parser.add_argument("--params", default="{}", help="JSON s parametry")
    parser.add_argument("--preview", default="", help="volitelně PNG náhled")
    return parser.parse_args(argv)


def run_generator(name: str, build, defaults: dict):
    """Společný vstupní bod: načte parametry, postaví model, exportuje, případně vyrenderuje náhled."""
    args = _args()
    params = {**defaults, **json.loads(args.params)}
    # Ručně animované klipy z animační scény (docs/animace-rucne.md), JSON v art/source/anim/.
    hand_clips = params.pop("hand_clips", []) if "hand_clips" not in defaults else []
    unknown = set(params) - set(defaults)
    if unknown:
        raise SystemExit(f"Neznámé parametry pro {name}: {sorted(unknown)}. Povolené: {sorted(defaults)}")
    reset_scene()
    builder = Builder()
    build(params, builder)
    if hand_clips:
        if builder.skeleton is None:
            raise SystemExit(f"{name}: hand_clips potřebují kostru (zdz_rig)")
        import zdz_animrig_bl
        zdz_animrig_bl.add_hand_clips(builder.skeleton, hand_clips, ART_DIR / "source")
    obj = builder.to_object(name)
    meshes = mesh_objects(obj)
    arm_data = builder.skeleton.data if builder.skeleton is not None else None
    if arm_data is not None:  # rozměry v klidové pozici, ne v posledním snímku klipu
        arm_data.pose_position = "REST"
        bpy.context.view_layer.update()
    lo, hi = world_bounds(meshes)
    dims = hi - lo
    if arm_data is not None:
        arm_data.pose_position = "POSE"
        bpy.context.view_layer.update()
    tris = triangle_count(meshes)
    export_glb(Path(args.out), animated=builder.skeleton is not None)
    print(f"[zdz] {name}: {tris} trojúhelníků, {dims.x:.1f}×{dims.y:.1f}×{dims.z:.1f} m → {args.out}")
    if builder.skeleton is not None:
        arm = builder.skeleton
        clips = ", ".join(f"{c} {arm['zdz_len_' + c]:.2f} s" for c in arm["zdz_clips"])
        print(f"[zdz] kostra: {len(arm.data.bones)} kostí; klipy: {clips}")
    if builder.meta:
        builder.meta["asset"] = Path(args.out).stem
        validate_meta(builder.meta, [m.name for m in meshes])
        meta_path = Path(args.out).with_suffix(".meta.json")
        meta_path.write_text(json.dumps(builder.meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"[zdz] metadata → {meta_path}")
    if args.preview:
        if builder.before_preview:
            builder.before_preview()
        front_y = 1.0 if builder.skeleton is not None else -1.0
        render_preview(obj, Path(args.preview), front_y=front_y)
        print(f"[zdz] náhled → {args.preview}")
