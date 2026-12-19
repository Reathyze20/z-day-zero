"""Příprava vstupu pro ZBrush z exportu Tripa (spouští `tools/zbrush_prep.py`, ne ručně).

Z Tripo .glb udělá `<postava>_vstup.obj`: osy a měřítko pro ZBrush (Y nahoru, postava hledí
do +Z, 1 jednotka = 1 m, chodidla na nule), svařené vrcholy (Tripo je má rozdělené podle UV)
a plochy rozdělené do skupin `g` podle dílů oblečení. Díl plochy určí textura: každý ze 7 bodů
plochy hlasuje nejbližším odstínem dílu (`parts.<díl>.tex`), díl smí mít zónu (z, |x|, y
v metrech hry), hlasy se rozlijí po síti a malé ostrůvky převezme okolí (stejná myšlenka jako
`ZONES` u stavbaře). Polypaint (`#MRGB`) nese barvu palety dílu jako zálohu.

Volitelně vyrenderuje náhled (plochy obarvené barvou dílu z palety, `render_preview`).
Soubor z Tripa je nedůvěryhodný: Blender jen na pozadí s `--factory-startup --disable-autoexec`.
"""
import argparse
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import zdz_zbrush as zb  # noqa: E402
from zdz_common import PALETTE_JSON, Builder, Palette, render_preview  # noqa: E402

# Body v trojúhelníku (barycentrické souřadnice), ve kterých se čte textura (jako prep_tripo.py).
SAMPLES = ((1 / 3, 1 / 3, 1 / 3), (0.6, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.2, 0.6),
           (0.45, 0.45, 0.1), (0.45, 0.1, 0.45), (0.1, 0.45, 0.45))

# Kam figura po importu glTF do Blenderu hledí → otočení kolem Z, aby hleděla do +Y (osy hry).
FACING_YAW = {"+y": 0.0, "+x": math.pi / 2, "-y": math.pi, "-x": -math.pi / 2}


def _hex(h: str) -> tuple[int, int, int]:
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def texture_of(obj):
    for slot in obj.material_slots:
        if slot.material and slot.material.node_tree:
            for node in slot.material.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image:
                    return node.image
    raise SystemExit("glb nemá texturu (Tripo export s texture=true)")


def load_tripo(path: str, facing: str, height: float):
    """Jediný mesh z glb v osách hry, svařené vrcholy, trojúhelníky a barvy textury v SAMPLES."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if len(meshes) != 1:
        raise SystemExit(f"glb má {len(meshes)} meshů, čekám jeden")
    obj = meshes[0]
    me = obj.data
    if any(len(p.vertices) != 3 for p in me.polygons):
        raise SystemExit("Čekám jen trojúhelníky (export z Tripa)")
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    mw = np.array(obj.matrix_world)
    co = co @ mw[:3, :3].T + mw[:3, 3]
    yaw = FACING_YAW[facing]
    c, s = math.cos(yaw), math.sin(yaw)
    co = co @ np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]]).T
    scale, offset = zb.normalize([tuple(v) for v in co], height)
    co = (co + np.array(offset)) * scale

    tris = np.empty(len(me.polygons) * 3, dtype=np.int64)
    me.polygons.foreach_get("vertices", tris)
    tris = tris.reshape(-1, 3)
    # Textura: UV smyček v pořadí ploch (3 smyčky na trojúhelník).
    img = texture_of(obj)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)[:, :, :3]
    uv = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    pts = np.einsum("sk,fkd->fsd", np.array(SAMPLES, np.float32), uv)
    u = np.clip((pts[..., 0] % 1.0) * w, 0, w - 1).astype(int)
    v = np.clip((pts[..., 1] % 1.0) * h, 0, h - 1).astype(int)
    rgb = np.round(px[v, u] * 255).astype(np.int32)   # plochy × body × 3

    # Svaření vrcholů podle polohy (Tripo dělí vrcholy na švech UV).
    _, first, inverse = np.unique(np.round(co / 1e-5).astype(np.int64), axis=0,
                                  return_index=True, return_inverse=True)
    order = np.argsort(first)               # pořadí vrcholů podle prvního výskytu
    rank = np.empty_like(order)
    rank[order] = np.arange(len(order))
    faces = rank[inverse.reshape(-1)][tris]
    keep = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
    verts = co[first[order]]
    for o in list(bpy.data.objects):   # Tripo mesh ve scéně nechceme (náhled)
        bpy.data.objects.remove(o)
    return [tuple(map(float, p)) for p in verts], [tuple(map(int, f)) for f in faces[keep]], rgb[keep]


def in_zone(part: dict, center) -> bool:
    """Díl smí být jen v zóně: `z`, `ax` (|x|), `y` = [od, do] v metrech hry. `zones` = seznam
    takových zón, stačí jedna (např. kůže = hlava nebo ruce)."""
    if "zones" in part:
        return any(in_zone(zone, center) for zone in part["zones"])
    x, y, z = center
    for key, val in (("z", z), ("ax", abs(x)), ("y", y)):
        if key in part and not part[key][0] <= val <= part[key][1]:
            return False
    return True


def classify(verts, faces, rgb, parts: dict, passes: int, island: int) -> list[str]:
    """Díl každé plochy: hlasy bodů textury (nejbližší odstín dílu povoleného v místě plochy),
    rozlití po síti, ostrůvky menší než `island` převezme okolí."""
    names = list(parts)
    protos, owner = [], []
    for k, name in enumerate(names):
        for hx in parts[name].get("tex", []):
            protos.append(_hex(hx))
            owner.append(k)
    protos = np.array(protos, np.float32)
    owner = np.array(owner)
    centers = [tuple(sum(verts[i][a] for i in f) / 3 for a in range(3)) for f in faces]
    d = ((rgb[:, :, None, :].astype(np.float32) - protos[None, None]) ** 2).sum(-1)  # f × s × p
    votes = []
    for fi, c in enumerate(centers):
        allowed = np.array([in_zone(parts[names[k]], c) for k in owner])
        row = [0.0] * len(names)
        if not allowed.any():
            votes.append(row)
            continue
        df = np.where(allowed[None], d[fi], np.inf)
        for p in df.argmin(-1):
            row[owner[p]] += 1.0 / len(SAMPLES)
        votes.append(row)
    adj = zb.face_adjacency(faces)
    votes = zb.diffuse(votes, adj, passes)
    keys = []
    for fi, row in enumerate(votes):
        ok = [k for k, n in enumerate(names) if in_zone(parts[n], centers[fi])]
        keys.append(names[max(ok, key=lambda k: row[k])] if ok else names[int(np.argmax(row))])
    keep = {n for n in names if parts[n].get("keep_small")}
    return zb.clean_islands(keys, adj, island, keep)


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("glb")
    ap.add_argument("out")
    ap.add_argument("--config", required=True, help="JSON: facing, height, diffuse, island, parts")
    ap.add_argument("--name", default="postava")
    ap.add_argument("--preview", default="")
    ap.add_argument("--dump", default="", help="ladění: vrcholy, plochy a barvy textury do .npz")
    a = ap.parse_args(argv)
    cfg = json.loads(a.config)
    parts = cfg["parts"]

    verts, faces, rgb = load_tripo(a.glb, cfg.get("facing", "+y"), float(cfg.get("height", 1.8)))
    if a.dump:
        np.savez(a.dump, verts=np.array(verts), faces=np.array(faces), rgb=rgb)
    keys = classify(verts, faces, rgb, parts, int(cfg.get("diffuse", 3)), int(cfg.get("island", 4)))

    hexes = dict(json.loads(PALETTE_JSON.read_text(encoding="utf-8"))["colors"])
    for name in parts:
        Palette().uv(parts[name]["color"])  # neznámá barva = chyba se seznamem dostupných
    # Plochy seřazené podle dílů: v OBJ je každá skupina jedním blokem `g` (pořadí vrcholů stejné).
    rank = {n: i for i, n in enumerate(parts)}
    order = sorted(range(len(faces)), key=lambda i: rank[keys[i]])
    faces = [faces[i] for i in order]
    keys = [keys[i] for i in order]
    obj_mesh = zb.ObjMesh([zb.game_to_obj(v) for v in verts], faces, keys)
    vkeys = zb.vertex_majority(faces, keys, len(verts))
    vcol = [_hex(hexes[parts[k]["color"]]) if k else (128, 128, 128) for k in vkeys]
    header = [f"Z Day Zero: vstup pro ZBrush ({a.name}) z {Path(a.glb).name}, tools/zbrush_prep.py",
              "Osy: Y nahoru, postava hledi do +Z, 1 jednotka = 1 m, chodidla na Y = 0.",
              "Skupiny g = dily obleceni (polygroupy), #MRGB = barva palety dilu (polypaint).",
              "Skupiny: " + ", ".join(f"{n}={parts[n]['color']}" for n in parts)]
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text(zb.format_obj(obj_mesh, header, vcol), encoding="utf-8", newline="\n")

    summary = zb.group_summary(obj_mesh, verts)
    lo, hi = zb.bounds(verts)
    print(f"[prep] {a.name}: {len(verts)} vrcholů, {len(faces)} trojúhelníků, "
          f"{hi[0] - lo[0]:.2f} × {hi[1] - lo[1]:.2f} × {hi[2] - lo[2]:.2f} m → {a.out}")
    for g in parts:
        info = summary.get(g)
        if info:
            print(f"[prep]   {g:<11} {info['faces']:>5} ploch, těžiště z = {info['center'][2]:.2f} m "
                  f"→ {parts[g]['color']}")
        else:
            print(f"[prep]   {g:<11}     0 ploch (díl se v textuře nenašel)")

    if a.preview:
        b = Builder()
        bverts = [b.bm.verts.new(v) for v in verts]
        for f, k in zip(faces, keys):
            b._face([bverts[i] for i in f], parts[k]["color"])
        obj = b.to_object(f"{a.name}_vstup")
        render_preview(obj, Path(a.preview), front_y=1.0)
        print(f"[prep] náhled → {a.preview}")


main()
