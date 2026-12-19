"""Předávka postav přes ZBrush: vstup z Tripa a kontrola exportu (návod art/source/zbrush/README.md).

Použití:
    python -I tools/zbrush_prep.py stavbar              # Tripo .glb → art/source/zbrush/stavbar_vstup.obj
    python -I tools/zbrush_prep.py stavbar --preview    # + náhled art/previews/zbrush_stavbar_vstup.png
    python -I tools/zbrush_prep.py stavbar --groups art/source/zbrush/stavbar_clovek.obj
                                                        # skupiny exportu ze ZBrushe → návrh `colors`

Nastavení postav je v art/source/zbrush/prep.toml. Soubory z Tripa jsou nedůvěryhodné:
Blender běží jen na pozadí s `--factory-startup --disable-autoexec`, nástroj spouštěj s `-I`.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tomllib
from pathlib import Path

# `python -I` nepřidá složku skriptu do sys.path, proto ručně.
sys.path.insert(0, str(Path(__file__).resolve().parent))

from zdz_paths import ART, BLENDER_LIB, ROOT, blender  # noqa: E402

sys.path.insert(0, str(BLENDER_LIB))
import zdz_zbrush as zb  # noqa: E402

ZBRUSH_DIR = ART / "source" / "zbrush"
CONFIG = ZBRUSH_DIR / "prep.toml"
PREP_SCRIPT = ART / "blender" / "setup" / "zbrush_prep.py"
PREVIEWS = ART / "previews"


def load_config(name: str) -> dict:
    data = tomllib.loads(CONFIG.read_text(encoding="utf-8"))
    if name not in data:
        raise SystemExit(f"Postava '{name}' není v {CONFIG.relative_to(ROOT)}. Známé: {sorted(data)}")
    cfg = data[name]
    if not cfg.get("parts"):
        raise SystemExit(f"{name}: prázdné `parts` v prep.toml")
    return cfg


def prepare(name: str, preview: bool) -> int:
    cfg = load_config(name)
    glb = ROOT / cfg["glb"]
    if not glb.exists():
        raise SystemExit(f"Chybí {glb} (git lfs pull?)")
    out = ZBRUSH_DIR / f"{name}_vstup.obj"
    blender_cfg = {k: cfg[k] for k in ("facing", "height", "diffuse", "island", "parts") if k in cfg}
    cmd = [blender(), "-b", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1",
           "-P", str(PREP_SCRIPT), "--", str(glb), str(out), "--name", name,
           "--config", json.dumps(blender_cfg)]
    if preview:
        cmd += ["--preview", str(PREVIEWS / f"zbrush_{name}_vstup.png")]
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    for ln in proc.stdout.splitlines():
        if ln.startswith("[prep]") or ln.startswith("[zdz]"):
            print(ln)
    if proc.returncode != 0:
        print("\n".join((proc.stdout + proc.stderr).splitlines()[-25:]))
        return proc.returncode or 1
    return 0


def suggest(name: str, exported: Path) -> int:
    """Skupiny OBJ ze ZBrushe → díly vstupu podle polohy → návrh `colors` pro assets.toml."""
    cfg = load_config(name)
    ref_path = ZBRUSH_DIR / f"{name}_vstup.obj"
    if not ref_path.exists():
        raise SystemExit(f"Chybí {ref_path.relative_to(ROOT)}, nejdřív `python -I tools/zbrush_prep.py {name}`")
    ref = zb.parse_obj(ref_path.read_text(encoding="utf-8"))
    mesh = zb.parse_obj(exported.read_text(encoding="utf-8"))
    game = [zb.obj_to_game(v) for v in mesh.verts]
    game = zb.apply_transform(game, *zb.normalize(game, float(cfg.get("height", 1.8))))
    summary = zb.group_summary(mesh, game)                   # těžiště v metrech postavy na zemi
    lo, hi = zb.bounds(mesh.verts)
    print(f"{exported.name}: {len(mesh.verts)} vrcholů, {len(mesh.faces)} ploch, "
          f"výška (osa Y) {hi[1] - lo[1]:.3f}")
    colors = {}
    for g, (part, share) in zb.suggest_groups(ref, mesh).items():
        color = cfg["parts"].get(part, {}).get("color", "?")
        colors[g] = color
        info = summary[g]
        print(f"  {g:<16} {info['faces']:>5} ploch, těžiště z = {info['center'][2]:.2f} m "
              f"→ {part} ({share:.0%} ploch) → {color}")
    print("\nNávrh do assets.toml (zkontroluj, hlavně skupiny pod 70 %):")
    print("colors = { " + ", ".join(f'{g} = "{c}"' for g, c in colors.items()) + " }")
    return 0


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("name", help="postava (sekce v art/source/zbrush/prep.toml)")
    ap.add_argument("--preview", action="store_true", help="náhled vstupu do art/previews/")
    ap.add_argument("--groups", type=Path, help="OBJ exportovaný ze ZBrushe: navrhne mapování skupin")
    a = ap.parse_args()
    sys.exit(suggest(a.name, a.groups) if a.groups else prepare(a.name, a.preview))


if __name__ == "__main__":
    main()
