"""Asset pipeline: art/assets.toml → Blender (na pozadí) → game/assets/models/*.glb

Použití:
    python tools/build_assets.py                    # všechny assety
    python tools/build_assets.py panelak_8p         # jen vybrané
    python tools/build_assets.py --preview          # + PNG náhledy do art/previews/
    python tools/build_assets.py --bpy              # místo Blenderu použije pip balíček `bpy`
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
import tomllib

import make_palette
from zdz_paths import ART, ASSETS_TOML, GENERATORS, MODELS_OUT, PALETTE_PNG, ROOT, blender

PREVIEWS = ART / "previews"


def load_assets() -> list[dict]:
    data = tomllib.loads(ASSETS_TOML.read_text(encoding="utf-8"))
    assets = data.get("asset", [])
    names = [a["name"] for a in assets]
    dupes = {n for n in names if names.count(n) > 1}
    if dupes:
        raise SystemExit(f"Duplicitní jména v assets.toml: {sorted(dupes)}")
    sets = data.get("motion_set", {})
    for a in assets:
        params = a.get("params", {})
        for set_name in params.pop("motion_sets", []):
            if set_name not in sets:
                raise SystemExit(f"{a['name']}: motion_set '{set_name}' v assets.toml není, jsou: {sorted(sets)}")
            params["motion_clips"] = list(params.get("motion_clips", [])) + [dict(c) for c in sets[set_name]["clips"]]
    return assets


def build_one(asset: dict, use_bpy: bool, preview: bool) -> bool:
    need = asset.get("requires")        # zdroj mimo git (např. Mixamo): bez něj se asset přeskočí
    if need and not (ART / "source" / need).exists():
        print(f"- {asset['name']}: přeskočeno, chybí art/source/{need} (zdroj mimo git)")
        return True
    gen = GENERATORS / asset["generator"]
    if not gen.exists():
        print(f"✘ {asset['name']}: generátor {gen.name} neexistuje")
        return False
    out = MODELS_OUT / f"{asset['name']}.glb"
    gen_args = ["--", "--out", str(out), "--params", json.dumps(asset.get("params", {}))]
    if preview:
        gen_args += ["--preview", str(PREVIEWS / f"{asset['name']}.png")]
    if use_bpy:
        cmd = [sys.executable, str(gen), *gen_args]
    else:
        cmd = [blender(), "-b", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1", "-P", str(gen), *gen_args]

    start = time.time()
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    zdz_lines = [ln for ln in proc.stdout.splitlines() if ln.startswith("[zdz]")]
    if proc.returncode != 0 or not out.exists():
        print(f"✘ {asset['name']} (exit {proc.returncode})")
        print("\n".join((proc.stdout + proc.stderr).splitlines()[-25:]))
        return False
    for ln in zdz_lines:
        print("  " + ln[6:])
    print(f"✔ {asset['name']} ({time.time() - start:.1f} s) → {out.relative_to(ROOT)}")
    return True


def main() -> None:
    # Windows konzole (cp1250) neumí šipky a háčky z výpisu generátorů.
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*", help="jména assetů (prázdné = všechny)")
    parser.add_argument("--preview", action="store_true", help="vyrenderovat PNG náhledy")
    parser.add_argument("--bpy", action="store_true", help="použít python modul bpy místo Blenderu")
    args = parser.parse_args()

    if not PALETTE_PNG.exists():
        make_palette.main()

    assets = load_assets()
    if args.names:
        known = {a["name"] for a in assets}
        missing = set(args.names) - known
        if missing:
            raise SystemExit(f"Neznámé assety: {sorted(missing)}. Známé: {sorted(known)}")
        assets = [a for a in assets if a["name"] in args.names]

    ok = sum(build_one(a, args.bpy, args.preview) for a in assets)
    print(f"\n{ok}/{len(assets)} assetů hotovo")
    sys.exit(0 if ok == len(assets) else 1)


if __name__ == "__main__":
    main()
