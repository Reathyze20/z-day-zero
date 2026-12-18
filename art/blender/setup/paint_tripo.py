"""Ruční přemalba barev postavy z Tripa (běží v Blenderu, spouští ho `tools/paint_asset.py`).

Nemaluje se bitmapa (art-style.md: žádné ručně malované textury). Každá plocha zdroje (40k) má
jeden klíč barvy z palety (kůže, vesta, chrániče…) a ruční úprava jen mění klíč u vybraných
ploch. Přemalba se ukládá na zdroj, ne na herní model, takže přežije změnu rozpočtu i decimaci.

    prepare <asset> <blend>   z generátoru vezme zdroj a barvy (automatika + dosavadní přemalba)
                              a uloží .blend: mesh `malovani` s atributem `barva` (Vertex Paint),
                              paleta štětců jen z klíčů postavy, návod v textu `NAVOD`
    save <asset>              běží nad uloženým .blend: barvu každé plochy přichytí k nejbližšímu
                              klíči a plochy, kde se liší od automatiky, zapíše do
                              `art/source/tripo/<asset>_paint.npz` (generátor je upřednostní)
    session <asset> <python>  v otevřeném GUI: panel ZDZ (barvy podle jména, Uložit do hry);
                              každé Ctrl+S udělá `save` a na pozadí build s náhledem,
                              náhled se ukáže dole v Image Editoru

Generátor musí mít `load_source`, `color_fine`, `apply_paint`, `load_paint`, `DEFAULTS`, `KEYS`,
`PAINT_KEYS` a `PAINT` a build spouštět jen pod `if __name__ == "__main__"`.
"""
import importlib.util
import json
import sys
from pathlib import Path

import bpy
import numpy as np

ART = Path(__file__).resolve().parents[2]
GENERATORS = ART / "blender" / "generators"
PALETTE_JSON = ART / "palette" / "palette.json"
OBJ = "malovani"
ATTR = "barva"
AUTO = "auto_klic"

NAVOD = """Přemalba barev postavy

1. Vpravo v panelu ZDZ (klávesa N, záložka ZDZ) klikni na barvu podle jména.
2. Maluj levým tlačítkem myši. F = velikost štětce, kolečko = zoom,
   prostřední tlačítko = otáčení. Na přesnosti tahu nezáleží: každá plocha
   se při uložení přichytí k nejbližší barvě z palety.
3. Ctrl+S (nebo tlačítko Uložit do hry). Přemalba se zapíše, model pro hru se
   postaví znovu a dole se ukáže nový náhled. Nic dalšího není potřeba.

Díly jako polygroupy v ZBrushi: Ctrl+Shift+klik na díl (bunda, kalhoty, bota…) ho označí,
další Ctrl+Shift+klik přidá další díl, klik na označený díl ho odebere. Totéž tlačítko
„Vybírat díly klikáním“ v panelu ZDZ (pravé tlačítko / Esc = konec). Díl je souvislá oblast
stejné barvy; „Zlom“ v panelu ho rozdělí i na ostrých hranách. „Jen označené“ schová zbytek.

Maska: v panelu ZDZ je u každé barvy šipka „označit“, která vybere všechny její plochy
(Shift = přidat k výběru). Štětec pak maluje jen na označené, Shift+K je vyplní celé.
C / B = výběr štětcem / obdélníkem, L = souvislý kus pod myší, Alt+A = nic, Ctrl+I = obrátit,
H = schovat označené, Alt+H = ukázat vše. Shift+X = nabrat barvu pod myší do štětce. Masku vypneš v panelu ZDZ.

Ctrl+Z vrací tahy. Plochu vrátíš automatice tak, že ji natřeš její původní barvou.
Z terminálu: python tools/paint_asset.py <asset> --reset (začít znovu z uložených barev).
"""

# Názvy klíčů v panelu (klíče jsou společné postavám z Tripa; neznámý klíč ukáže jméno z palety)
LABELS = {
    "skin": "Kůže", "skin_dark": "Kůže tmavá", "hair": "Vlasy, vousy", "vest": "Vesta",
    "reflective": "Reflexní pruhy", "jacket": "Bunda", "shirt": "Tričko", "pants": "Kalhoty",
    "pads": "Chrániče", "boots": "Boty", "dark": "Černá (popruhy)", "blood": "Krev",
    "eyes": "Oči (září)",
}


def load_generator(asset: str):
    spec = importlib.util.spec_from_file_location(f"gen_{asset}", GENERATORS / f"{asset}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def srgb_of(hex_color: str) -> np.ndarray:
    return np.array([int(hex_color[i:i + 2], 16) for i in (1, 3, 5)], np.float64) / 255.0


def to_linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c: np.ndarray) -> np.ndarray:
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def key_colors(gen) -> dict[str, np.ndarray]:
    """Klíč → barva sRGB 0..1 podle DEFAULTS a palette.json (jen klíče k malování)."""
    hexes = dict(json.loads(PALETTE_JSON.read_text(encoding="utf-8"))["colors"])
    return {k: srgb_of(hexes[gen.DEFAULTS[k]]) for k in gen.PAINT_KEYS}


def frame_views(verts: np.ndarray) -> None:
    """Natočí 3D pohledy na postavu zepředu (model hledí do +Y), ať se po otevření nemusí hledat."""
    from mathutils import Euler, Vector
    pts = np.asarray(verts, dtype=float)
    lo, hi = pts.min(axis=0), pts.max(axis=0)
    center = Vector(((lo + hi) / 2).tolist())
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.shading.type = "SOLID"
            space.shading.color_type = "VERTEX"
            space.overlay.show_floor = False
            space.overlay.show_paint_wire = True   # hranice ploch, ať je vidět, kde co končí
            r3d = space.region_3d
            r3d.view_perspective = "PERSP"
            r3d.view_location = center
            r3d.view_distance = float(hi[2] - lo[2]) * 1.6
            # pohled z +Y na -Y = zepředu
            r3d.view_rotation = Euler((1.5708, 0.0, 3.1416)).to_quaternion()


def prepare(asset: str, out: Path) -> None:
    gen = load_generator(asset)
    p = gen.DEFAULTS
    verts, faces, rgb = gen.load_source()
    auto = gen.color_fine(verts, faces, rgb, int(p["island"]), int(p["diffuse"]),
                          float(p["blood_share"]))
    shown = gen.apply_paint(auto, gen.load_paint(gen.PAINT, len(faces)))
    colors = key_colors(gen)

    mesh = bpy.data.meshes.new(OBJ)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    for poly in mesh.polygons:
        poly.use_smooth = False
    attr = mesh.color_attributes.new(ATTR, "BYTE_COLOR", "CORNER")
    lin = {k: to_linear(c) for k, c in colors.items()}
    loop_cols = np.ones((len(mesh.loops), 4))
    for poly in mesh.polygons:
        loop_cols[poly.loop_start:poly.loop_start + poly.loop_total, :3] = lin[shown[poly.index]]
    attr.data.foreach_set("color", loop_cols.ravel())
    mesh.color_attributes.active_color = attr
    mesh.color_attributes.render_color_index = mesh.color_attributes.find(ATTR)
    auto_attr = mesh.attributes.new(AUTO, "INT", "FACE")
    auto_attr.data.foreach_set("value", [gen.KEYS.index(k) for k in auto])
    mesh.use_paint_mask = True   # maska ploch: maluje se jen na označené (panel ZDZ)

    # Výchozí scéna Blenderu má kostku, kameru a světlo; k malování nepatří
    for extra in list(bpy.data.objects):
        bpy.data.objects.remove(extra, do_unlink=True)
    obj = bpy.data.objects.new(OBJ, mesh)
    bpy.context.scene.collection.objects.link(obj)
    frame_views(verts)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    palette = bpy.data.palettes.new(f"ZDZ {asset}")
    for k, c in colors.items():
        palette.colors.new().color = tuple(c)
    try:
        bpy.ops.object.mode_set(mode="VERTEX_PAINT")
    except RuntimeError as exc:  # na pozadí bez okna to nemusí jít, režim zapne Tomáš
        print(f"[paint] režim Vertex Paint nejde nastavit na pozadí: {exc}")
    vp = bpy.context.scene.tool_settings.vertex_paint
    if vp is not None:
        vp.palette = palette
    text = bpy.data.texts.new("NAVOD")
    text.write(NAVOD.replace("<asset>", asset))
    out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(out))
    painted = sum(a != s for a, s in zip(auto, shown))
    print(f"[paint] {out.name}: {len(faces)} ploch, z toho {painted} ručně přemalovaných")


def face_keys(colors: dict[str, np.ndarray], mesh) -> tuple[np.ndarray, list[str]]:
    """Index klíče pro každou plochu: barva rohů přichycená k nejbližšímu klíči, většinou rohů."""
    n = len(mesh.polygons)
    names = list(colors)
    protos = np.array([colors[k] for k in names])
    loop_cols = np.zeros(len(mesh.loops) * 4)
    mesh.color_attributes[ATTR].data.foreach_get("color", loop_cols)
    srgb = to_srgb(loop_cols.reshape(-1, 4)[:, :3])
    nearest = ((srgb[:, None, :] - protos[None]) ** 2).sum(-1).argmin(1)
    starts = np.zeros(n, np.int64)
    mesh.polygons.foreach_get("loop_start", starts)
    corners = np.stack([nearest[starts + i] for i in range(3)], 1)
    # Většina rohů plochy; když se všechny tři liší, rozhodne první.
    return np.where(corners[:, 1] == corners[:, 2], corners[:, 1], corners[:, 0]), names


def face_pairs(mesh) -> np.ndarray:
    """Dvojice sousedních ploch (sdílejí hranu), tvar (E, 2). Topologie se při malování nemění."""
    n = len(mesh.polygons)
    edge_of_loop = np.zeros(len(mesh.loops), np.int64)
    mesh.loops.foreach_get("edge_index", edge_of_loop)
    starts = np.zeros(n, np.int64)
    totals = np.zeros(n, np.int64)
    mesh.polygons.foreach_get("loop_start", starts)
    mesh.polygons.foreach_get("loop_total", totals)
    by_start = np.argsort(starts)
    face_of_loop = np.repeat(by_start, totals[by_start])
    order = np.argsort(edge_of_loop, kind="stable")
    edges, faces = edge_of_loop[order], face_of_loop[order]
    same = edges[1:] == edges[:-1]
    return np.stack([faces[:-1][same], faces[1:][same]], 1)


def part_faces(seed: int, pairs: np.ndarray, face_key, normals: np.ndarray, max_angle: float,
               visible: np.ndarray) -> np.ndarray:
    """Díl jako polygroupa v ZBrushi: souvislá oblast viditelných ploch od `seed`, která
    nepřekročí změnu barvy (když je `face_key`) ani zlom povrchu ostřejší než `max_angle`."""
    a, b = pairs[:, 0], pairs[:, 1]
    ok = visible[a] & visible[b]
    if face_key is not None:
        ok &= face_key[a] == face_key[b]
    if max_angle < np.pi - 1e-3:
        ok &= (normals[a] * normals[b]).sum(1) >= np.cos(max_angle)
    n = len(normals)
    src = np.concatenate([a[ok], b[ok]])
    order = np.argsort(src, kind="stable")
    dst = np.concatenate([b[ok], a[ok]])[order]
    start = np.searchsorted(src[order], np.arange(n + 1))
    part = np.zeros(n, bool)
    if not visible[seed]:
        return part
    part[seed] = True
    frontier = np.array([seed])
    while frontier.size:   # rozlévání po vlnách, každá vlna najednou v numpy
        lo, lens = start[frontier], start[frontier + 1] - start[frontier]
        idx = np.repeat(lo - np.cumsum(lens) + lens, lens) + np.arange(lens.sum())
        nb = np.unique(dst[idx])
        frontier = nb[~part[nb]]
        part[frontier] = True
    return part


def toggle_part(selected: np.ndarray, part: np.ndarray, seed: int) -> np.ndarray:
    """Klik na neoznačený díl ho přidá k výběru, klik na označený ho odebere."""
    return selected & ~part if selected[seed] else selected | part


def paint_from_mesh(gen, mesh) -> tuple[np.ndarray, list[str], int]:
    """Barvu každé plochy přichytí k nejbližšímu klíči; vrátí plochy odlišné od automatiky."""
    n = len(mesh.polygons)
    face_key, names = face_keys(key_colors(gen), mesh)
    auto = np.zeros(n, np.int64)
    mesh.attributes[AUTO].data.foreach_get("value", auto)
    keys = [names[i] for i in face_key]
    changed = [fi for fi in range(n) if keys[fi] != gen.KEYS[auto[fi]]]
    return np.array(changed, np.int32), [keys[fi] for fi in changed], n


def write_paint(gen, mesh) -> int:
    faces, keys, n = paint_from_mesh(gen, mesh)
    np.savez_compressed(gen.PAINT, faces=faces, keys=np.array(keys, dtype="<U16"),
                        n_faces=np.int64(n))
    print(f"[paint] {gen.PAINT.name}: {len(faces)} přemalovaných ploch z {n}")
    return len(faces)


def save(asset: str) -> None:
    write_paint(load_generator(asset), bpy.data.objects[OBJ].data)


# --- GUI session: panel ZDZ, Ctrl+S = uložit + postavit + ukázat náhled ---------------------

STATE: dict = {}


def _status(text: str) -> None:
    STATE["status"] = text
    print(f"[paint] {text}")
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            area.tag_redraw()


def _show_preview():
    """Načte (znovu) náhled a ukáže ho v dolní ploše, kterou přepne na Image Editor."""
    png = STATE["preview"]
    if not png.exists():
        return None
    img = bpy.data.images.get(png.name)
    if img is None:
        img = bpy.data.images.load(str(png), check_existing=True)
    else:
        img.reload()
    img.use_fake_user = False
    for win in bpy.context.window_manager.windows:
        areas = [a for a in win.screen.areas if a.type in ("IMAGE_EDITOR", "DOPESHEET_EDITOR")]
        for area in areas[:1]:
            if area.type != "IMAGE_EDITOR":
                # nový editor vznikne až při překreslení, obrázek se do něj dá v dalším kole
                area.type = "IMAGE_EDITOR"
                area.tag_redraw()
                bpy.app.timers.register(_show_preview, first_interval=0.3)
                return None
            area.spaces.active.image = img
            area.tag_redraw()
    return None


def _poll_build():
    proc = STATE.get("proc")
    if proc is None:
        return None
    if proc.poll() is None:
        return 0.5
    STATE["proc"] = None
    out = (proc.stdout.read() or b"").decode("utf-8", "replace") if proc.stdout else ""
    tri = [ln for ln in out.splitlines() if "trojúhelník" in ln]
    if proc.returncode == 0:
        _status("Hotovo, ve hře je nová verze. " + (tri[-1].strip() if tri else ""))
        _show_preview()
    else:
        _status("Build selhal, podrobnosti v konzoli (Window > Toggle System Console).")
        print(out[-3000:])
    return None


@bpy.app.handlers.persistent   # přežije File > Open / Revert, jinak by Ctrl+S tiše nic neudělal
def _on_save(filepath="", *_args) -> None:
    if not str(filepath).endswith("_paint.blend"):   # např. autosave nebo Uložit jako jinam
        return
    try:
        _save_and_build()
    except Exception as err:   # chyba musí být vidět v panelu, ne jen v konzoli
        import traceback
        traceback.print_exc()
        _status(f"Uložení do hry selhalo: {err}")


def _save_and_build() -> None:
    if STATE.get("proc") is not None:
        _status("Ještě běží předchozí build, uložím znovu po jeho konci (Ctrl+S).")
        return
    import subprocess
    gen = STATE["gen"]
    count = write_paint(gen, bpy.data.objects[OBJ].data)
    _status(f"Uloženo {count} přemalovaných ploch, stavím model a náhled…")
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    STATE["proc"] = subprocess.Popen(
        [STATE["python"], str(STATE["root"] / "tools" / "build_assets.py"), STATE["asset"],
         "--preview"],
        cwd=str(STATE["root"]), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        env={**__import__("os").environ, "PYTHONIOENCODING": "utf-8"}, creationflags=flags)
    bpy.app.timers.register(_poll_build, first_interval=0.5)


class ZDZ_OT_pick_color(bpy.types.Operator):
    """Nastaví štětci barvu z palety postavy"""
    bl_idname = "zdz.pick_color"
    bl_label = "Barva"
    key: bpy.props.StringProperty()

    def execute(self, context):
        vp = context.scene.tool_settings.vertex_paint
        vp.unified_paint_settings.use_unified_color = True
        vp.unified_paint_settings.color = tuple(STATE["colors"][self.key])
        if context.mode != "PAINT_VERTEX":
            bpy.ops.object.mode_set(mode="VERTEX_PAINT")
        STATE["picked"] = self.key
        return {"FINISHED"}


class ZDZ_OT_select_key(bpy.types.Operator):
    """Označí všechny plochy této barvy a zapne masku: štětec pak maluje jen na ně (Shift = přidat k výběru)"""
    bl_idname = "zdz.select_key"
    bl_label = "Označit barvu"
    bl_options = {"REGISTER", "UNDO"}
    key: bpy.props.StringProperty()
    extend: bpy.props.BoolProperty(default=False)

    def invoke(self, context, event):
        self.extend = event.shift
        return self.execute(context)

    def execute(self, context):
        obj = bpy.data.objects.get(OBJ)
        if obj is None:
            return {"CANCELLED"}
        mesh = obj.data
        face_key, names = face_keys(STATE["colors"], mesh)
        sel = face_key == names.index(self.key)
        found = int(sel.sum())
        if self.extend:
            old = np.zeros(len(mesh.polygons), bool)
            mesh.polygons.foreach_get("select", old)
            sel |= old
        mesh.polygons.foreach_set("select", sel)
        mesh.use_paint_mask = True
        mesh.update()
        if context.mode != "PAINT_VERTEX":
            bpy.ops.object.mode_set(mode="VERTEX_PAINT")
        label = STATE["labels"][self.key]
        _status(f"{label}: {found} ploch, označeno celkem {int(sel.sum())}." if self.extend
                else f"Označeno {found} ploch ({label}).")
        return {"FINISHED"}


def _view3d_under_mouse(context, event):
    """Oblast 3D pohledu pod myší: (region, region_3d, souřadnice v regionu) nebo None."""
    for area in context.window.screen.areas:
        if area.type != "VIEW_3D":
            continue
        for region in area.regions:
            if (region.type == "WINDOW" and region.x <= event.mouse_x < region.x + region.width
                    and region.y <= event.mouse_y < region.y + region.height):
                return region, region.data, (event.mouse_x - region.x, event.mouse_y - region.y)
    return None


def _face_under_mouse(obj, mesh, region, rv3d, coord, visible: np.ndarray):
    """Index viditelné plochy pod myší, nebo None (paprsek z pohledu proti modelu)."""
    from bpy_extras import view3d_utils
    from mathutils.bvhtree import BVHTree
    key = (len(mesh.polygons), hash(visible.tobytes()))
    if STATE.get("bvh_key") != key:   # strom se staví znovu jen po schování / ukázání ploch
        co = np.zeros(len(mesh.vertices) * 3)
        mesh.vertices.foreach_get("co", co)
        ids = np.flatnonzero(visible)
        polys = [tuple(mesh.polygons[i].vertices) for i in ids]
        STATE.update(bvh_key=key, bvh_ids=ids,
                     bvh=BVHTree.FromPolygons(co.reshape(-1, 3).tolist(), polys))
    origin = view3d_utils.region_2d_to_origin_3d(region, rv3d, coord)
    direction = view3d_utils.region_2d_to_vector_3d(region, rv3d, coord)
    inv = obj.matrix_world.inverted()
    hit = STATE["bvh"].ray_cast(inv @ origin, (inv.to_3x3() @ direction).normalized())
    return None if hit[2] is None else int(STATE["bvh_ids"][hit[2]])


def pick_part(context, event) -> bool:
    """Označí / odznačí díl pod myší a zapne masku. Vrací, jestli myš byla nad modelem."""
    obj = bpy.data.objects.get(OBJ)
    where = _view3d_under_mouse(context, event)
    if obj is None or where is None:
        return False
    mesh = obj.data
    n = len(mesh.polygons)
    hidden = np.zeros(n, bool)
    mesh.polygons.foreach_get("hide", hidden)
    seed = _face_under_mouse(obj, mesh, *where, ~hidden)
    if seed is None:
        _status("Pod myší není model. Výběr zruší Alt+A.")
        return False
    if STATE.get("pairs_n") != n:
        STATE.update(pairs=face_pairs(mesh), pairs_n=n)
    normals = np.zeros(n * 3)
    mesh.polygons.foreach_get("normal", normals)
    sc = context.scene
    face_key, names = face_keys(STATE["colors"], mesh)
    part = part_faces(seed, STATE["pairs"], face_key if sc.zdz_part_by_color else None,
                      normals.reshape(-1, 3), sc.zdz_part_angle, ~hidden)
    selected = np.zeros(n, bool)
    mesh.polygons.foreach_get("select", selected)
    removing = bool(selected[seed])
    selected = toggle_part(selected, part, seed)
    mesh.polygons.foreach_set("select", selected)
    mesh.use_paint_mask = True
    mesh.update()
    label = STATE["labels"][names[face_key[seed]]]
    _status(f"{'Odebrán' if removing else 'Označen'} díl {label} ({int(part.sum())} ploch), "
            f"označeno celkem {int(selected.sum())}.")
    return True


class ZDZ_OT_select_part(bpy.types.Operator):
    """Označí díl pod myší jako polygroupu v ZBrushi: souvislou oblast stejné barvy
    (Ctrl+Shift+klik; klik na označený díl ho odebere)"""
    bl_idname = "zdz.select_part"
    bl_label = "Označit díl pod myší"
    bl_options = {"REGISTER", "UNDO"}

    def invoke(self, context, event):
        if context.mode != "PAINT_VERTEX":
            bpy.ops.object.mode_set(mode="VERTEX_PAINT")
        return {"FINISHED"} if pick_part(context, event) else {"CANCELLED"}


class ZDZ_OT_part_mode(bpy.types.Operator):
    """Vybírání dílů klikáním: levé tlačítko označí / odebere díl, pravé tlačítko nebo Esc
    režim ukončí. Otáčení a zoom fungují dál"""
    bl_idname = "zdz.part_mode"
    bl_label = "Vybírat díly klikáním"

    def invoke(self, context, event):
        if STATE.get("part_mode"):
            STATE["part_mode"] = False   # druhý klik na tlačítko režim vypne
            return {"CANCELLED"}
        if context.mode != "PAINT_VERTEX":
            bpy.ops.object.mode_set(mode="VERTEX_PAINT")
        STATE["part_mode"] = True
        context.window_manager.modal_handler_add(self)
        context.workspace.status_text_set("Díly: levé = označit / odebrat díl, "
                                          "pravé nebo Esc = konec")
        _status("Klikej na díly. Pravé tlačítko nebo Esc = konec.")
        return {"RUNNING_MODAL"}

    def _end(self, context):
        STATE["part_mode"] = False
        context.workspace.status_text_set(None)
        _status("Maluj: štětec teď maluje jen na označené díly.")
        return {"FINISHED"}

    def modal(self, context, event):
        if not STATE.get("part_mode"):
            return self._end(context)
        if event.type in {"RIGHTMOUSE", "ESC"} and event.value == "PRESS":
            return self._end(context)
        if (event.type == "LEFTMOUSE" and event.value == "PRESS" and not event.alt
                and _view3d_under_mouse(context, event) is not None):
            if pick_part(context, event):
                bpy.ops.ed.undo_push(message="Označit díl")
            return {"RUNNING_MODAL"}   # levé tlačítko v režimu nemaluje
        return {"PASS_THROUGH"}         # navigace, panel, klávesy fungují dál


class ZDZ_OT_save_to_game(bpy.types.Operator):
    """Uloží .blend, zapíše přemalbu a postaví model pro hru s náhledem"""
    bl_idname = "zdz.save_to_game"
    bl_label = "Uložit do hry"

    def execute(self, context):
        bpy.ops.wm.save_mainfile()   # handler save_post udělá zbytek
        return {"FINISHED"}


class ZDZ_OT_open_preview(bpy.types.Operator):
    """Otevře náhled 2×2 velký v prohlížeči obrázků"""
    bl_idname = "zdz.open_preview"
    bl_label = "Náhled velký"

    def execute(self, context):
        import os
        if STATE["preview"].exists():
            os.startfile(str(STATE["preview"]))
        return {"FINISHED"}


class ZDZ_PT_paint(bpy.types.Panel):
    """Boční panel 3D pohledu (N), záložka ZDZ."""
    bl_label = "Přemalba postavy"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "ZDZ"

    def draw(self, context):
        lay = self.layout
        lay.label(text=STATE["asset"])
        col = lay.column(align=True)
        for key, rgb in STATE["colors"].items():
            row = col.row(align=True)
            sw = row.row(align=True)
            sw.ui_units_x = 1.5
            # vždy aktuální scéna: Ctrl+Z ji vymění a starý odkaz by Blender shodil
            if f"zdz_{key}" in context.scene:
                sw.prop(context.scene, f'["zdz_{key}"]', text="")
            row.operator("zdz.pick_color", text=STATE["labels"][key],
                         depress=STATE.get("picked") == key).key = key
            row.operator("zdz.select_key", text="", icon="RESTRICT_SELECT_OFF").key = key
        obj = bpy.data.objects.get(OBJ)
        if obj is not None:
            box = lay.box()
            box.prop(obj.data, "use_paint_mask", text="Maska: malovat jen označené")
            box.operator("zdz.part_mode", icon="RESTRICT_SELECT_OFF",
                         depress=bool(STATE.get("part_mode")))
            box.label(text="nebo Ctrl+Shift+klik na díl")
            row = box.row(align=True)
            row.prop(context.scene, "zdz_part_by_color", text="Podle barvy")
            row.prop(context.scene, "zdz_part_angle", text="Zlom")
            row = box.row(align=True)
            row.operator("paint.face_select_hide", text="Jen označené").unselected = True
            row.operator("paint.face_vert_reveal", text="Ukázat vše")
            row = box.row(align=True)
            row.operator("paint.face_select_all", text="Vše").action = "SELECT"
            row.operator("paint.face_select_all", text="Nic").action = "DESELECT"
            row.operator("paint.face_select_all", text="Obrátit").action = "INVERT"
            box.operator("paint.vertex_color_set", text="Vyplnit označené (Shift+K)",
                         icon="BRUSH_DATA")
        lay.separator()
        lay.operator("zdz.save_to_game", icon="FILE_TICK")
        lay.operator("zdz.open_preview", icon="IMAGE_DATA")
        lay.label(text=STATE.get("status", "Maluj, pak Ctrl+S."))


class ZDZ_PT_paint_props(bpy.types.Panel):
    """Totéž v záložce Tool (Properties vpravo i N panel), nahoře nad štětcem."""
    bl_label = "Přemalba postavy"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "Tool"
    bl_context = ".paint_common"   # tečka schválně: tak ho Properties > Tool ukáže v malování
    bl_order = -100
    draw = ZDZ_PT_paint.draw


def zbrush_navigation() -> None:
    """Ovládání pohledu blíž ZBrushi (přání režiséra 2026-12-18): Alt+levé = otáčení,
    Shift+Alt+levé = posun, Ctrl+Alt+levé = zoom; otáčení kolem postavy, zoom k myši.
    Jsou to globální předvolby Blenderu, proto se uloží natrvalo."""
    inputs = bpy.context.preferences.inputs
    wanted = {"use_mouse_emulate_3_button": True, "use_rotate_around_active": True,
              "use_zoom_to_mouse": True}
    if all(getattr(inputs, k) == v for k, v in wanted.items()):
        return
    for k, v in wanted.items():
        setattr(inputs, k, v)
    try:
        bpy.ops.wm.save_userpref()
    except RuntimeError as err:   # předvolby platí aspoň pro tohle spuštění
        print(f"ZDZ: předvolby se neuložily: {err}")


def session(asset: str, python: str) -> None:
    gen = load_generator(asset)
    colors = key_colors(gen)
    STATE.update(
        asset=asset, gen=gen, python=python, root=ART.parent, colors=colors,
        preview=ART / "previews" / f"{asset}.png",
        labels={k: LABELS.get(k, gen.DEFAULTS[k]) for k in colors},
        status="Vyber barvu, maluj, pak Ctrl+S.")
    # Barevné vzorky v panelu: vlastnosti na scéně (jen k zobrazení, uloží se s .blend)
    sc = bpy.context.scene
    for key, rgb in colors.items():
        sc[f"zdz_{key}"] = to_linear(rgb).tolist()
        sc.id_properties_ui(f"zdz_{key}").update(subtype="COLOR", min=0.0, max=1.0)
    obj = bpy.data.objects.get(OBJ)
    if obj is not None:
        obj.data.use_paint_mask = True   # i u .blend připravených dřív bez masky
    text = bpy.data.texts.get("NAVOD")
    if text is not None and text.as_string() != NAVOD.replace("<asset>", asset):
        text.from_string(NAVOD.replace("<asset>", asset))   # návod podle aktuální verze nástroje
    for cls in (ZDZ_OT_pick_color, ZDZ_OT_select_key, ZDZ_OT_select_part, ZDZ_OT_part_mode,
                ZDZ_OT_save_to_game, ZDZ_OT_open_preview, ZDZ_PT_paint, ZDZ_PT_paint_props):
        bpy.utils.register_class(cls)
    import math
    bpy.types.Scene.zdz_part_by_color = bpy.props.BoolProperty(
        default=True, description="Díl končí tam, kde se mění barva")
    bpy.types.Scene.zdz_part_angle = bpy.props.FloatProperty(
        subtype="ANGLE", default=math.pi, min=math.radians(5), max=math.pi,
        description="Díl končí i na ostřejším zlomu povrchu; 180° = zlom nerozhoduje")
    # Ctrl+Shift+klik = díl pod myší (jako polygroupy v ZBrushi); ve Vertex Paint je volné
    kc = bpy.context.window_manager.keyconfigs.addon
    if kc is not None:
        km = kc.keymaps.new("Vertex Paint", space_type="EMPTY")
        km.keymap_items.new("zdz.select_part", "LEFTMOUSE", "PRESS", ctrl=True, shift=True)
    if _on_save not in bpy.app.handlers.save_post:
        bpy.app.handlers.save_post.append(_on_save)
    print("[paint] session běží: Ctrl+S uloží přemalbu a postaví model")
    zbrush_navigation()

    def _layout():
        for win in bpy.context.window_manager.windows:
            for area in win.screen.areas:
                if area.type == "PROPERTIES":
                    area.spaces.active.context = "TOOL"
        # Krok undo po nastavení session, jinak by první Ctrl+Z vrátil i masku a návod
        win = bpy.context.window_manager.windows[0]
        with bpy.context.temp_override(window=win):
            try:
                bpy.ops.ed.undo_push(message="ZDZ přemalba")
            except RuntimeError as err:
                print(f"[paint] undo krok po startu nejde: {err}")
        _show_preview()
        return None
    bpy.app.timers.register(_layout, first_interval=0.3)


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) >= 3 and argv[0] == "prepare":
        prepare(argv[1], Path(argv[2]))
    elif len(argv) >= 2 and argv[0] == "save":
        save(argv[1])
    elif len(argv) >= 3 and argv[0] == "session":
        session(argv[1], argv[2])
    else:
        raise SystemExit("použití: -- prepare <asset> <blend> | -- save <asset> | "
                         "-- session <asset> <python>")


if __name__ == "__main__":   # Blender spouští --python skript jako __main__; testy jen importují
    main()
