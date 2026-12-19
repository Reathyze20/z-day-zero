"""Postava ze ZBrushe: člověk nebo zombie z jedné sítě (rozhodnutí 2026-12-19, návod
art/source/zbrush/README.md).

Vstup je dvojice OBJ `<source>_clovek.obj` a `<source>_zombie.obj` (export ze ZBrushe po
ZRemesheru, stejná topologie, zombie = vrstva/morph). Generátor vždy načte obě:

1. ověří, že zombie je tatáž síť (stejný počet a pořadí vrcholů, stejné plochy), jinak chyba,
2. převede osy OBJ (Y nahoru, hledí +Z) na osy hry a obě sítě postaví na zem podle člověka
   (výška `height`), zombie si nechá svůj posun (shrbení), ale ne víc než `max_shift`,
3. polygroupy (`g`) převede na barvy palety: člověk podle `colors`, zombie podle `colors`
   přepsaných `zombie_colors` (roztržené oblečení, rány = jiné polygroupy),
4. trojúhelníky: žádný Decimate, čtyřúhelníky se dělí kratší úhlopříčkou člověka (obě varianty
   stejně), fasety; víc než `tris` trojúhelníků = chyba,
5. kostra `zdz_rig` (klouby a klipy podle `rig`), váhy se počítají na tvaru člověka, takže
   člověk i zombie mají stejné váhy; zombie má plochy skupiny `eye_group` zářící.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import zdz_rig as rig  # noqa: E402
import zdz_zbrush as zb  # noqa: E402
from zdz_common import ART_DIR, Builder, limit_weights, run_generator  # noqa: E402

ZBRUSH_DIR = ART_DIR / "source" / "zbrush"
ROOT = ART_DIR.parent

DEFAULTS = {
    "source": "",            # postava: <source_dir>/<source>_clovek.obj a <source>_zombie.obj
    "source_dir": "",        # prázdné = art/source/zbrush (jinak cesta od kořene repa nebo absolutní)
    "variant": "clovek",     # "clovek" | "zombie"
    "colors": {},            # polygroup → barva palety (člověk, základ i pro zombie)
    "zombie_colors": {},     # polygroup → barva palety jen u zombie (přepíše `colors`)
    "eye_group": "eyes",     # polygroup očí (zombie: svítí; musí být vpředu na hlavě)
    "tris": 4000,            # rozpočet trojúhelníků (art-style: postava < 4 000)
    "height": 1.8,           # výška člověka v metrech
    "max_shift": 0.3,        # největší dovolený posun vrcholu zombie proti člověku (m)
    "rig": "stavbar",        # "stavbar" (klouby a pohyby stavbaře) | "default" (sdílená kostra)
}
VARIANTS = ("clovek", "zombie")
EYES_MIN_Z = 0.75            # těžiště očí nad 75 % výšky a vpředu (y > 0), jinak jsou osy špatně


def source_paths(p) -> tuple[Path, Path]:
    if not p["source"]:
        raise ValueError("zbrush_postava: chybí parametr `source` (jméno postavy)")
    base = Path(p["source_dir"]) if p["source_dir"] else ZBRUSH_DIR
    if not base.is_absolute():
        base = ROOT / base
    return base / f"{p['source']}_clovek.obj", base / f"{p['source']}_zombie.obj"


def load_pair(p):
    """Člověk a zombie v osách hry, se shodnými plochami: (verts_h, verts_z, faces, groups_h,
    groups_z). Plochy jsou plochy člověka, skupiny zombie podle stejné plochy v jejím OBJ."""
    paths = source_paths(p)
    for path in paths:
        if not path.exists():
            raise FileNotFoundError(f"zbrush_postava: chybí {path} (export ze ZBrushe, viz "
                                    "art/source/zbrush/README.md)")
    human, zombie = (zb.parse_obj(path.read_text(encoding="utf-8")) for path in paths)
    order = zb.match_topology(human, zombie)
    vh = [zb.obj_to_game(v) for v in human.verts]
    vz = [zb.obj_to_game(v) for v in zombie.verts]
    zb.check_upright(vh)
    scale, offset = zb.normalize(vh, float(p["height"]))
    vh = zb.apply_transform(vh, scale, offset)
    vz = zb.apply_transform(vz, scale, offset)
    shift, at = zb.max_shift(vh, vz)
    if shift > float(p["max_shift"]):
        raise ValueError(f"zbrush_postava: vrchol {at} zombie je posunutý o {shift:.2f} m proti člověku "
                         f"(max_shift {p['max_shift']}). Jiné pořadí vrcholů, nebo moc velký morph "
                         "(velké změny pózy patří do animace, ne do tvaru).")
    groups_z = [zombie.groups[i] for i in order]
    return vh, vz, human.faces, human.groups, groups_z


def check_eyes(verts, faces, groups, eye_group: str, height: float, required: bool) -> list[int]:
    """Plochy očí. Zombie je mít musí (svítí); těžiště musí být vysoko a vpředu."""
    eyes = [i for i, g in enumerate(groups) if g == eye_group]
    if not eyes:
        if required:
            known = sorted(set(groups))
            raise ValueError(f"zbrush_postava: zombie nemá polygroup očí '{eye_group}' (skupiny: {known}). "
                             "V ZBrushi označ oči maskou a Ctrl+W, viz README.")
        return eyes
    pts = [verts[i] for f in (faces[k] for k in eyes) for i in f]
    cy = sum(v[1] for v in pts) / len(pts)
    cz = sum(v[2] for v in pts) / len(pts)
    if cz < EYES_MIN_Z * height or cy <= 0:
        raise ValueError(f"zbrush_postava: oči '{eye_group}' nejsou vpředu na hlavě (těžiště y = {cy:.2f}, "
                         f"z = {cz:.2f} m). Postava je otočená nebo jsou prohozené osy exportu.")
    return eyes


# Heat weighting v Blenderu občas nedá váhu pár vrcholům (malé ostrůvky, záhyby). Ty dostanou
# váhy od nejbližšího vrcholu, který je má; víc než tento podíl = síť je rozbitá, chyba.
MAX_FILLED = 0.02


def heat_skin(obj, arm) -> int:
    """Automatické váhy (heat) jako `zdz_common.auto_skin`, ale vrcholy bez váhy doplní od
    nejbližšího souseda s vahou. Vrací počet doplněných vrcholů."""
    import bpy
    from mathutils.kdtree import KDTree

    for o in bpy.context.scene.objects:
        o.select_set(False)
    obj.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    obj.select_set(False)
    arm.select_set(False)
    verts = obj.data.vertices
    weighted = [v for v in verts if any(g.weight > 1e-4 for g in v.groups)]
    missing = [v for v in verts if not any(g.weight > 1e-4 for g in v.groups)]
    if len(missing) > MAX_FILLED * len(verts):
        raise ValueError(f"{obj.name}: {len(missing)} z {len(verts)} vrcholů bez váhy kosti (heat selhal); "
                         "síť má díry nebo samostatné kusy, v ZBrushi ji před ZRemesherem slij Dynameshem")
    if missing:
        tree = KDTree(len(weighted))
        for i, v in enumerate(weighted):
            tree.insert(v.co, i)
        tree.balance()
        groups = obj.vertex_groups
        for v in missing:
            _co, i, _d = tree.find(v.co)
            for g in weighted[i].groups:
                if g.weight > 1e-4:
                    groups[g.group].add([v.index], g.weight, "REPLACE")
    limit_weights(obj)
    return len(missing)


def skin_on(rest):
    """Váhy spočítané na tvaru `rest` (člověk) a potom vrácené souřadnice (zombie)."""
    def skin(obj, arm):
        verts = obj.data.vertices
        current = [v.co.copy() for v in verts]
        for v, co in zip(verts, rest):
            v.co = co
        obj.data.update()
        filled = heat_skin(obj, arm)
        print(f"[zdz] váhy: heat na tvaru člověka, {filled} z {len(verts)} vrcholů doplněno od souseda")
        for v, co in zip(verts, current):
            v.co = co
        obj.data.update()
    return skin


def joints(rig_name: str) -> dict | None:
    """Klidové pozice kostí: stavbař (změřené na jeho tvaru z Tripa), jinak sdílená kostra."""
    if rig_name == "stavbar":
        import stavbar_zombie
        return stavbar_zombie._joints()
    return None


def add_clips(arm, rig_name: str, zombie: bool) -> None:
    if zombie:
        if rig_name == "stavbar":
            import stavbar_zombie as sz
            rig.add_zombie_clips(arm, sz.HUNCH, idle=sz.IDLE, shamble=sz.SHAMBLE, walk=sz.WALK,
                                 run=sz.RUN, style=sz.STYLE)
        else:
            rig.add_zombie_clips(arm)
        return
    import postava_hrac
    rig.add_clip(arm, "idle", rig.clip_frames(3.0), lambda u: rig.idle_pose(u, lean=0.02, arm_in=0.05))
    postava_hrac.gait_clips(arm)


def build(p, b: Builder):
    if p["variant"] not in VARIANTS:
        raise ValueError(f"zbrush_postava: variant '{p['variant']}', povolené {VARIANTS}")
    if p["rig"] not in ("stavbar", "default"):
        raise ValueError(f"zbrush_postava: rig '{p['rig']}', povolené ('stavbar', 'default')")
    zombie = p["variant"] == "zombie"
    vh, vz, faces, groups_h, groups_z = load_pair(p)
    groups = groups_z if zombie else groups_h
    verts = vz if zombie else vh
    colors = {**p["colors"], **p["zombie_colors"]} if zombie else dict(p["colors"])
    summary = zb.group_summary(zb.ObjMesh(verts, faces, groups))
    face_colors = zb.group_colors(groups, colors, f"zbrush_postava ({p['variant']})", summary)
    eyes = set(check_eyes(verts, faces, groups, p["eye_group"], float(p["height"]), zombie))

    tris, src = zb.triangulate(faces, vh)          # dělení podle člověka = stejné u zombie
    if len(tris) > int(p["tris"]):
        raise ValueError(f"zbrush_postava: {len(tris)} trojúhelníků, rozpočet {p['tris']} "
                         "(ZRemesher: menší Target Polygons Count, viz README)")

    arm = rig.make_armature(positions=joints(p["rig"]))
    b.skeleton = arm
    b.auto_skin = True                             # geometrie mimo díly = mesh_body s vahami
    used = zb.used_vertices(tris)
    index = {old: new for new, old in enumerate(used)}
    bverts = [b.bm.verts.new(verts[i]) for i in used]
    b.skin = skin_on([vh[i] for i in used])     # i člověk: heat s doplněním (viz heat_skin)
    for tri, fi in zip(tris, src):
        corners = [bverts[index[i]] for i in tri]
        if zombie and fi in eyes:
            with b.glowing():
                b._face(corners, face_colors[fi])
        else:
            b._face(corners, face_colors[fi])
    print(f"[zdz] zbrush_postava {p['source']} ({p['variant']}): {len(faces)} ploch ze ZBrushe → "
          f"{len(tris)} trojúhelníků, skupiny {sorted(set(groups))}")

    add_clips(arm, p["rig"], zombie)
    if zombie:
        b.before_preview = lambda: rig.preview_pose(arm, "shamble", 6)
    else:
        b.before_preview = lambda: rig.preview_pose(arm, "walk", round(rig.FPS * 0.5 * 0.55 * 0.45))


if __name__ == "__main__":
    run_generator("zbrush_postava", build, DEFAULTS)
