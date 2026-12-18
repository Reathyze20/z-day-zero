"""Vyrobí šablony pro sochání postav: art/templates/sochani_muz.blend a sochani_zena.blend.

    blender -b --factory-startup --disable-autoexec --python-exit-code 1 \\
        -P art/blender/setup/sculpt_template.py -- [kontrolni_prefix.png]

Základ těla je z balíku Human Base Meshes v1.4.1 (Blender Studio, CC0). Balík není v gitu
(49 MB), stáhni ho do art/source/vendor/ (viz README tamtéž).

Obsah šablony:
- `Telo`: realistické tělo v A-póze, hledí do +Y (jako `zdz_rig`), chodidla na zemi.
  Muž je přeškálovaný na 1,8 m (výška kostry `zdz_rig`), žena má 1,64 m.
- Sochání: workspace Sculpting, symetrie X, voxel remesh (Ctrl+R) 1 cm.
- `Fasety_nahled` vedle sochy (1,4 m vpravo): stejná síť přes Decimate a ostré hrany,
  živý náhled fasetovaného low-poly vzhledu. Finální topologii dělá tým, tohle je jen kontrola.
- `Mira`: svislé měřítko po 10 cm (nejde vybrat).
- `Kamera_hra_18m` a `Kamera_hra_8m`: herní kamera (FOV 40°, sklon 55°), Numpad 0
  ukáže, jak velká postava ve hře bude.

Šablona je nástroj, ne asset: do hry nic nejde.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
BUNDLE = ROOT / "art" / "source" / "vendor" / "human-base-meshes-bundle-v1.4.1" / "human_base_meshes_bundle.blend"
OUT_DIR = ROOT / "art" / "templates"

# šablona → (kolekce v balíku, objekt těla, cílová výška v m nebo None = beze změny)
TEMPLATES = {
    "sochani_muz": ("Body Male - Realistic", "GEO-body_male_realistic", 1.80),
    "sochani_zena": ("Body Female - Realistic", "GEO-body_female_realistic", None),
}

VOXEL_SCULPT = 0.01      # Ctrl+R při sochání
FACET_TRIS = 3000        # náhled faset: cílový počet trojúhelníků
FACET_OFFSET = 1.4       # náhled stojí vedle sochy (m, +X)
GAME_FOV = 40.0          # camera_rig.gd / main.tscn
GAME_PITCH = 55.0


def load_body(collection: str, body_name: str, height: float | None) -> bpy.types.Object:
    """Připojí tělo z balíku (bez očí), otočí ho čelem do +Y a postaví na zem."""
    with bpy.data.libraries.load(str(BUNDLE), link=False) as (_src, dst):
        dst.objects = [body_name]
    obj = dst.objects[0]
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = None
    obj.name = obj.data.name = "Telo"
    for mod in list(obj.modifiers):      # multires z balíku nepotřebujeme, sochá se na síti
        obj.modifiers.remove(mod)
    if obj.data.shape_keys:
        obj.shape_key_clear()

    # Zapéct transformaci, otočit o 180° (balík hledí do -Y), vycentrovat, chodidla na z = 0.
    mesh = obj.data
    mesh.transform(obj.matrix_world)
    obj.matrix_world.identity()
    for v in mesh.vertices:
        v.co.x, v.co.y = -v.co.x, -v.co.y
    xs, ys, zs = ([getattr(v.co, a) for v in mesh.vertices] for a in "xyz")
    shift = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)))
    s = height / (max(zs) - min(zs)) if height else 1.0
    for v in mesh.vertices:
        v.co = (v.co - shift) * s
    mesh.update()

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    if hasattr(mesh, "shade_smooth"):
        mesh.shade_smooth()
    mesh.remesh_voxel_size = VOXEL_SCULPT
    if hasattr(mesh, "use_mirror_x"):
        mesh.use_mirror_x = True
    return obj


def make_facet_preview(body: bpy.types.Object) -> bpy.types.Object:
    """Živý náhled faset vedle sochy: sdílí síť s `Telo`, přes ni Decimate a ostré hrany.
    Po každém tahu (i po Ctrl+R) se přepočítá sám."""
    obj = bpy.data.objects.new("Fasety_nahled", body.data)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = (FACET_OFFSET, 0, 0)
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    deci = obj.modifiers.new("Decimate", "DECIMATE")
    deci.ratio = min(1.0, FACET_TRIS / tris)
    split = obj.modifiers.new("Ostre_hrany", "EDGE_SPLIT")
    split.split_angle = 0.0
    obj.hide_select = True
    return obj


def make_ruler(height: float) -> None:
    x = -0.7
    verts, edges = [(x, 0, 0), (x, 0, height)], [(0, 1)]
    for i in range(int(height * 10 + 1e-6) + 1):
        w = 0.08 if i % 5 == 0 else 0.04
        verts += [(x, 0, i * 0.1), (x + w, 0, i * 0.1)]
        edges.append((len(verts) - 2, len(verts) - 1))
    mesh = bpy.data.meshes.new("Mira")
    mesh.from_pydata(verts, edges, [])
    obj = bpy.data.objects.new("Mira", mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.hide_select = True


def make_camera(name: str, distance: float) -> bpy.types.Object:
    cam = bpy.data.cameras.new(name)
    cam.sensor_fit = "VERTICAL"
    cam.angle_y = math.radians(GAME_FOV)
    obj = bpy.data.objects.new(name, cam)
    bpy.context.scene.collection.objects.link(obj)
    target = Vector((0, 0, 0.9))
    pitch, yaw = math.radians(GAME_PITCH), math.radians(20)   # zepředu, mírně z boku
    direction = Vector((math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)))
    obj.location = target + direction * distance
    obj.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    return obj


def setup_ui() -> None:
    sculpt_ws = bpy.data.workspaces.get("Sculpting")
    for window in bpy.context.window_manager.windows:
        if sculpt_ws:
            window.workspace = sculpt_ws
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                if space.type == "VIEW_3D":
                    space.shading.type = "SOLID"
                    space.shading.light = "MATCAP"
                    space.shading.show_cavity = True
                    space.shading.cavity_type = "BOTH"


def check_render(path: Path) -> None:
    """Kontrolní obrázek zepředu (jen pro tým, do šablony se neukládá)."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.show_cavity = True
    scene.render.resolution_x, scene.render.resolution_y = 1000, 700
    cam = bpy.data.cameras.new("tmp")
    cam.type = "ORTHO"
    cam.ortho_scale = 3.4
    obj = bpy.data.objects.new("tmp_cam", cam)
    scene.collection.objects.link(obj)
    scene.camera = obj
    obj.location = (FACET_OFFSET / 2, 6, 0.9)
    obj.rotation_euler = (math.radians(90), 0, math.radians(180))
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def build(name: str, collection: str, body_name: str, height: float | None, check: str | None) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.render.resolution_x, scene.render.resolution_y = 1920, 1080

    body = load_body(collection, body_name, height)
    facets = make_facet_preview(body)
    make_ruler(max(v.co.z for v in body.data.vertices))
    scene.camera = make_camera("Kamera_hra_18m", 18.0)
    make_camera("Kamera_hra_8m", 8.0)
    sculpt = scene.tool_settings.sculpt
    if hasattr(sculpt, "use_symmetry_x"):
        sculpt.use_symmetry_x = True
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    setup_ui()
    bpy.ops.object.mode_set(mode="SCULPT")

    deps = bpy.context.evaluated_depsgraph_get()
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    ftris = sum(len(p.vertices) - 2 for p in facets.evaluated_get(deps).data.polygons)
    d = body.dimensions
    out = OUT_DIR / f"{name}.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out), compress=True)
    print(f"[sculpt_template] {name}: {tris} tri, fasety {ftris} tri, "
          f"{d.x:.2f} × {d.y:.2f} × {d.z:.2f} m, režim {body.mode}, {out.stat().st_size // 1024} kB")

    if check:
        bpy.ops.object.mode_set(mode="OBJECT")
        base = Path(check)
        check_render(base.with_name(f"{base.stem}_{name}{base.suffix}"))


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not BUNDLE.exists():
        raise SystemExit(f"Chybí balík {BUNDLE} – viz art/source/vendor/README.md")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, (collection, body_name, height) in TEMPLATES.items():
        build(name, collection, body_name, height, argv[0] if argv else None)


main()
