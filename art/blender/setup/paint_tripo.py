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

NAVOD = """Přemalba barev postavy (Vertex Paint)

1. Režim Vertex Paint (Ctrl+Tab), v hlavičce zapni masku ploch (ikona krychle s plochou).
2. Vyber plochy: klik, Shift+klik, B obdélník, C štětec výběru, L souvislá oblast.
3. V panelu Tool > Palette klikni na barvu (jsou tam jen barvy této postavy).
4. Shift+K vyplní vybrané plochy barvou štětce. Malovat jde i tahem, mezibarvy se
   při uložení přichytí k nejbližší barvě z palety.
5. Ctrl+S, pak v terminálu: python tools/paint_asset.py <asset> --save
6. python tools/build_assets.py <asset> --preview

Chceš-li plochu vrátit automatice, natři ji zpátky její původní barvou.
"""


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
    mesh.use_paint_mask = True

    obj = bpy.data.objects.new(OBJ, mesh)
    bpy.context.scene.collection.objects.link(obj)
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


def save(asset: str) -> None:
    gen = load_generator(asset)
    mesh = bpy.data.objects[OBJ].data
    n = len(mesh.polygons)
    colors = key_colors(gen)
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
    face_key = np.where(corners[:, 1] == corners[:, 2], corners[:, 1], corners[:, 0])
    auto = np.zeros(n, np.int64)
    mesh.attributes[AUTO].data.foreach_get("value", auto)
    keys = [names[i] for i in face_key]
    changed = [fi for fi in range(n) if keys[fi] != gen.KEYS[auto[fi]]]
    np.savez_compressed(gen.PAINT, faces=np.array(changed, np.int32),
                        keys=np.array([keys[fi] for fi in changed], dtype="<U16"),
                        n_faces=np.int64(n))
    print(f"[paint] {gen.PAINT.name}: {len(changed)} přemalovaných ploch z {n}")


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) >= 3 and argv[0] == "prepare":
        prepare(argv[1], Path(argv[2]))
    elif len(argv) >= 2 and argv[0] == "save":
        save(argv[1])
    else:
        raise SystemExit("použití: -- prepare <asset> <blend> | -- save <asset>")


main()
