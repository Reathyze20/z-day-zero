"""Sdílená knihovna pro generátory modelů (běží uvnitř Blenderu).

Generátor typicky dělá:

    from zdz_common import Builder, run_generator

    def build(p, b: Builder):
        b.box((0, 0, 1), (2, 2, 2), "beton")

    run_generator("muj_asset", build, defaults={...})

Všechno se skládá do JEDNOHO meshe s jedním materiálem (paleta),
barva plochy = UV do středu políčka v palette.png.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import bpy  # bpy musí být první (pip balíček bpy zpřístupní bmesh až po něm)
import bmesh  # noqa: E402
from mathutils import Vector

LIB_DIR = Path(__file__).resolve().parent
ART_DIR = LIB_DIR.parent.parent
PALETTE_JSON = ART_DIR / "palette" / "palette.json"
PALETTE_PNG = ART_DIR / "palette" / "palette.png"

# Strany kvádru pro parametr `skip` (např. skip={"-y"} = nevytvářet zadní stěnu).
FACES = ("+x", "-x", "+y", "-y", "+z", "-z")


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
        self.bm = bmesh.new()
        self.uv_layer = self.bm.loops.layers.uv.new("UVMap")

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

    def quad(self, corners, color: str):
        """Obdélník ze 4 rohů (proti směru hodinových ručiček při pohledu zepředu)."""
        self._face([self.bm.verts.new(c) for c in corners], color)
        return self

    def _face(self, verts, color: str):
        face = self.bm.faces.new(verts)
        u, v = self.palette.uv(color)
        for loop in face.loops:
            loop[self.uv_layer].uv = (u, v)

    # --- výstup ----------------------------------------------------------
    def to_object(self, name: str) -> bpy.types.Object:
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for poly in mesh.polygons:
            poly.use_smooth = False
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mesh.materials.append(palette_material())
        return obj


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


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(path: Path):
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_yup=True,
    )


# Pohledy náhledu: název → směr kamery (od středu modelu) a typ projekce.
# Model se dívá do +Y směrem „zepředu“ je kamera na -Y.
PREVIEW_VIEWS = (
    ("zepředu", Vector((0.0, -1.0, 0.12))),
    ("zezadu", Vector((0.0, 1.0, 0.12))),
    ("shora", Vector((0.0, -0.001, 1.0))),
    ("izometricky", Vector((-1.0, -1.25, 0.95))),
)


def render_preview(obj: bpy.types.Object, path: Path, tile=(640, 480), samples=24):
    """Náhled modelu do jednoho PNG 2×2: zepředu, zezadu, shora, izometricky.

    Cycles na CPU (funguje i bez GPU). Dílčí snímky se skládají přes bpy.data.images,
    takže nepotřebujeme Pillow.
    """
    import numpy as np

    scene = bpy.context.scene
    dims = obj.dimensions
    radius = max(dims) * 0.5
    center = obj.matrix_world @ (sum((Vector(c) for c in obj.bound_box), Vector()) / 8)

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
    unknown = set(params) - set(defaults)
    if unknown:
        raise SystemExit(f"Neznámé parametry pro {name}: {sorted(unknown)}. Povolené: {sorted(defaults)}")
    reset_scene()
    builder = Builder()
    build(params, builder)
    obj = builder.to_object(name)
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    export_glb(Path(args.out))
    print(f"[zdz] {name}: {tris} trojúhelníků, {obj.dimensions.x:.1f}×{obj.dimensions.y:.1f}×{obj.dimensions.z:.1f} m → {args.out}")
    if args.preview:
        render_preview(obj, Path(args.preview))
        print(f"[zdz] náhled → {args.preview}")
