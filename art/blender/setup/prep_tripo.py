"""Jednorázová příprava zdroje z Tripa: surový .glb → malý `<jméno>_base.npz` pro generátor.

Surový export z Tripa má ~100 MB a víc figur (turnaround se rozpadne na postavy vedle sebe),
do gitu nejde. Skript vezme jednu figuru, převede ji do os hry (hledí do +Y, chodidla z = 0,
střed v x = y = 0, výška 1,8 m), sloučí duplicitní vrcholy a zjednoduší ji na `--tris`
trojúhelníků. Výsledek (vrcholy float32, trojúhelníky int32) čte generátor postavy.

Export s texturou (Multiview) se nezjednodušuje: pořadí ploch musí zůstat, protože ke každé
ploše uloží `rgb` = barvy textury v `SAMPLES` bodech trojúhelníku (uint8, plochy × body × 3).
Textura slouží jen jako předloha, finální barvy z palety vybere generátor.

Stažený soubor je nedůvěryhodný, spouštěj v Blenderu na pozadí bez automatického
spouštění skriptů:

    blender -b --factory-startup --disable-autoexec -P art/blender/setup/prep_tripo.py -- \
        art/source/tripo/stavbar_zombie_mv.glb - art/source/tripo/stavbar_zombie_mv.npz

(`-` = jediný mesh v souboru; u turnaroundu se třemi figurami jméno uzlu, např. tripo_part_1.)
"""
import argparse
import sys
import time

import bpy
import bmesh
import numpy as np

HEIGHT = 1.8

# Body v trojúhelníku (barycentrické souřadnice), ve kterých se čte textura.
SAMPLES = ((1 / 3, 1 / 3, 1 / 3), (0.6, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.2, 0.6),
           (0.45, 0.45, 0.1), (0.45, 0.1, 0.45), (0.1, 0.45, 0.45))


def texture_of(obj):
    """Obrázek základní barvy materiálu (Image Texture napojená do Base Color), nebo None."""
    for slot in obj.material_slots:
        if slot.material and slot.material.node_tree:
            for node in slot.material.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image and any(
                        link.to_socket.name == "Base Color" for out in node.outputs for link in out.links):
                    return node.image
    return None


def sample_texture(me, img) -> np.ndarray:
    """Barvy textury v bodech SAMPLES každého trojúhelníku (uint8, sRGB jako v souboru)."""
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)  # u 8bit obrázku hodnoty souboru / 255, řádky odspodu
    px = px.reshape(h, w, 4)[:, :, :3]
    starts = np.empty(len(me.polygons), dtype=np.int32)
    me.polygons.foreach_get("loop_start", starts)
    if not np.array_equal(starts, np.arange(len(me.polygons)) * 3):
        raise SystemExit("Smyčky nejsou v pořadí ploch")
    uv = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)  # trojúhelníky: 3 smyčky na plochu, v pořadí ploch
    bary = np.array(SAMPLES, dtype=np.float32)  # body × 3
    pts = np.einsum("sk,fkd->fsd", bary, uv)  # plochy × body × 2
    u = np.clip((pts[..., 0] % 1.0) * w, 0, w - 1).astype(int)
    v = np.clip((pts[..., 1] % 1.0) * h, 0, h - 1).astype(int)
    return np.round(px[v, u] * 255).astype(np.uint8)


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
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if a.part == "-":
        if len(meshes) != 1:
            raise SystemExit(f"Soubor má {len(meshes)} meshů, zadej jméno uzlu")
        obj = meshes[0]
    else:
        obj = bpy.data.objects[a.part]
    me = obj.data
    img = texture_of(obj)
    if any(len(p.vertices) != 3 for p in me.polygons):
        raise SystemExit("Čekám jen trojúhelníky (export z Tripa)")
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

    tris = np.empty(len(me.polygons) * 3, dtype=np.int32)
    me.polygons.foreach_get("vertices", tris)
    if img is not None:
        # S texturou: bez zjednodušení, jen sloučené vrcholy (pořadí ploch = pořadí barev).
        rgb = sample_texture(me, img)
        _, first, inverse = np.unique(np.round(co / 1e-5).astype(np.int64), axis=0,
                                      return_index=True, return_inverse=True)
        faces = inverse.reshape(-1)[tris].reshape(-1, 3).astype(np.int32)
        keep = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
        np.savez_compressed(a.out, verts=co[first].astype(np.float32), faces=faces[keep],
                            rgb=rgb[keep])
        print(f"[prep] {obj.name}: {len(first)} vrcholů, {int(keep.sum())} trojúhelníků, textura "
              f"{img.size[0]}×{img.size[1]} → {a.out} ({time.time() - t0:.1f} s)")
        return

    mesh = bpy.data.meshes.new("base")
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
    print(f"[prep] {obj.name}: {len(out.vertices)} vrcholů, {len(out.polygons)} trojúhelníků "
          f"→ {a.out} ({time.time() - t0:.1f} s)")


main()
