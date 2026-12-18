"""Jednorázová příprava zdroje z Tripa: surový .glb → malý `<jméno>_base.npz` pro generátor.

Surový export z Tripa má ~100 MB a víc figur (turnaround se rozpadne na postavy vedle sebe),
do gitu nejde. Skript vezme jednu figuru, převede ji do os hry (hledí do +Y, chodidla z = 0,
střed v x = y = 0, výška 1,8 m), sloučí duplicitní vrcholy a zjednoduší ji na `--tris`
trojúhelníků. Výsledek (vrcholy float32, trojúhelníky int32) čte generátor postavy.

Stažený soubor je nedůvěryhodný, spouštěj v Blenderu na pozadí bez automatického
spouštění skriptů:

    blender -b --factory-startup --disable-autoexec -P art/blender/setup/prep_tripo.py -- \
        art/source/tripo/stavbar_zombie.glb tripo_part_1 art/source/tripo/stavbar_zombie_base.npz
"""
import argparse
import sys
import time

import bpy
import bmesh
import numpy as np

HEIGHT = 1.8


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("part", help="jméno uzlu figury v .glb (např. tripo_part_1)")
    ap.add_argument("out")
    ap.add_argument("--tris", type=int, default=40000)
    ap.add_argument("--facing", choices=["-y", "+y"], default="-y",
                    help="kam figura v Blenderu po importu hledí (hra chce +Y)")
    a = ap.parse_args(argv)

    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=a.src)
    obj = bpy.data.objects[a.part]
    me = obj.data
    co = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    mw = np.array(obj.matrix_world)
    co = co @ mw[:3, :3].T + mw[:3, 3]
    if a.facing == "-y":  # otočení o 180° kolem Z
        co[:, 0] *= -1
        co[:, 1] *= -1
    lo, hi = co.min(0), co.max(0)
    co[:, 0] -= (lo[0] + hi[0]) / 2
    co[:, 1] -= (lo[1] + hi[1]) / 2
    co[:, 2] -= lo[2]
    co *= HEIGHT / (hi[2] - lo[2])

    mesh = bpy.data.meshes.new("base")
    tris = np.empty(sum(len(p.vertices) for p in me.polygons), dtype=np.int32)
    me.polygons.foreach_get("vertices", tris)
    mesh.from_pydata(co.tolist(), [], tris.reshape(-1, 3).tolist())
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(mesh)
    bm.free()
    work = bpy.data.objects.new("work", mesh)
    bpy.context.scene.collection.objects.link(work)
    dec = work.modifiers.new("dec", "DECIMATE")
    dec.ratio = min(1.0, a.tris / len(mesh.polygons))
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(work.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(out)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(out)
    bm.free()

    verts = np.empty(len(out.vertices) * 3, dtype=np.float32)
    out.vertices.foreach_get("co", verts)
    faces = np.empty(len(out.polygons) * 3, dtype=np.int32)
    out.polygons.foreach_get("vertices", faces)
    np.savez_compressed(a.out, verts=verts.reshape(-1, 3), faces=faces.reshape(-1, 3))
    print(f"[prep] {a.part}: {len(out.vertices)} vrcholů, {len(out.polygons)} trojúhelníků "
          f"→ {a.out} ({time.time() - t0:.1f} s)")


main()
