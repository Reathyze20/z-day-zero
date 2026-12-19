"""Kontroly generátoru zbrush_postava na testovací dvojici (zbrush_fixture.py), běží v Blenderu.

    blender -b --factory-startup --python-exit-code 1 -P art/blender/tests/check_zbrush_postava.py

Postaví člověka i zombie z téže sítě (bez exportu a náhledu) a ověří stejné váhy, zářící oči
jen u zombie a chyby: jiná topologie, překročený rozpočet, skupina bez barvy, zombie bez očí.
"""
import importlib.util
import shutil
import sys
import tempfile
import traceback
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
GEN = HERE.parent / "generators" / "zbrush_postava.py"
_spec = importlib.util.spec_from_file_location("zbrush_postava_check", GEN)
gen = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gen)  # build je pod __main__, tady se nespustí

import zbrush_fixture as fx  # noqa: E402
import zdz_common as zc  # noqa: E402
import zdz_zbrush as zb  # noqa: E402

TMP = Path(tempfile.mkdtemp(prefix="zdz_zbrush_"))
fx.make_pair(TMP, "test")
COLORS = {"skin": "kuze", "hair": "mikina_seda", "jacket": "bunda_modra", "vest": "vesta_oranz",
          "reflective": "reflex_seda", "shirt": "tricko_bezove", "pants": "kalhoty_seda",
          "pads": "bunda_modra", "boots": "boty_hnede", "soles": "cerna", "eyes": "cerna"}
ZOMBIE = {"skin": "kuze_stavbar", "torn": "krev", "eyes": "oci_zare"}


def params(**kw) -> dict:
    return {**gen.DEFAULTS, "source": "test", "source_dir": str(TMP), "colors": COLORS,
            "zombie_colors": ZOMBIE, **kw}


def built(variant: str):
    """Postavený model: (mesh_body, počet zářících trojúhelníků)."""
    zc.reset_scene()
    b = zc.Builder()
    gen.build(params(variant=variant), b)
    root = b.to_object(f"zbrush_{variant}")
    body = next(o for o in zc.mesh_objects(root) if o.name.startswith("mesh_body"))
    glow = sum(1 for poly in body.data.polygons if poly.material_index == zc.GLOW_INDEX)
    return body, glow


def weights(obj) -> list[dict]:
    names = {g.index: g.name for g in obj.vertex_groups}
    return [{names[g.group]: round(g.weight, 4) for g in v.groups if g.weight > 1e-4}
            for v in obj.data.vertices]


def expect_error(exc_type, text: str, **kw) -> None:
    try:
        gen.build(params(**kw), zc.Builder())
    except exc_type as e:
        assert text in str(e), f"čekal jsem '{text}' ve zprávě: {e}"
        return
    raise AssertionError(f"build s {kw} měl skončit chybou {exc_type.__name__}")


def check_human_and_zombie_same_mesh_and_weights_zombie_eyes_glow():
    human, glow_h = built("clovek")
    wh = weights(human)
    n_h, tris_h = len(human.data.vertices), len(human.data.polygons)
    zombie, glow_z = built("zombie")
    assert (n_h, tris_h) == (len(zombie.data.vertices), len(zombie.data.polygons))
    assert tris_h <= gen.DEFAULTS["tris"]
    assert wh == weights(zombie), "člověk a zombie musí mít stejné váhy"
    assert all(w for w in wh), "každý vrchol musí mít váhu"
    assert glow_h == 0, "člověk nesvítí"
    assert glow_z > 0, "zombie má zářící oči"


def check_different_topology_is_error():
    dst = TMP / "bad"
    dst.mkdir(exist_ok=True)
    human = zb.parse_obj((TMP / "test_clovek.obj").read_text(encoding="utf-8"))
    zombie = zb.parse_obj((TMP / "test_zombie.obj").read_text(encoding="utf-8"))
    (dst / "test_clovek.obj").write_text(zb.format_obj(human), encoding="utf-8")
    zombie.faces[0] = tuple(reversed(zombie.faces[0][1:])) + zombie.faces[0][:1]   # otočená plocha
    (dst / "test_zombie.obj").write_text(zb.format_obj(zombie), encoding="utf-8")
    try:
        gen.build(params(source_dir=str(dst), variant="zombie"), zc.Builder())
    except zb.TopologyError as e:
        assert "README" in str(e)
    else:
        raise AssertionError("jiná topologie měla skončit TopologyError")
    zombie.verts.append((0.0, 0.0, 0.0))                                         # vrchol navíc
    (dst / "test_zombie.obj").write_text(zb.format_obj(zombie), encoding="utf-8")
    try:
        gen.build(params(source_dir=str(dst)), zc.Builder())
    except zb.TopologyError as e:
        assert "počet vrcholů" in str(e)
    else:
        raise AssertionError("vrchol navíc měl skončit TopologyError")


def check_budget_missing_color_and_missing_eyes_are_errors():
    expect_error(ValueError, "rozpočet", tris=1000)
    expect_error(ValueError, "'torn'", variant="zombie", zombie_colors={"eyes": "oci_zare"})
    expect_error(ValueError, "polygroup očí", variant="zombie", eye_group="oci")


def main():
    failed = 0
    checks = [(n, f) for n, f in globals().items() if n.startswith("check_") and callable(f)]
    for name, fn in checks:
        try:
            fn()
            print(f"  ok    {name}")
        except Exception:
            failed += 1
            print(f"  FAIL  {name}")
            traceback.print_exc()
    shutil.rmtree(TMP, ignore_errors=True)
    print(f"[zdz-check] zbrush_postava: {len(checks)} kontrol, {failed} selhalo")
    sys.exit(1 if failed else 0)


main()
