"""Ruční přemalba barev postavy z Tripa ve Vertex Paint (viz art/source/tripo/README.md).

    python tools/paint_asset.py stavbar_zombie           # připraví (poprvé) a otevře .blend
    python tools/paint_asset.py stavbar_zombie --save    # uloží přemalbu do <asset>_paint.npz
    python tools/paint_asset.py stavbar_zombie --reset   # .blend znovu z aktuálních barev

Pracovní .blend (`art/source/tripo/<asset>_paint.blend`) do gitu nejde, zdrojem pravdy je
malý `<asset>_paint.npz` (které plochy zdroje mají jakou barvu). Po uložení přemalby spusť
`python tools/build_assets.py <asset> --preview`.
"""
from __future__ import annotations

import argparse
import subprocess
import sys

from zdz_paths import ART, blender

SCRIPT = ART / "blender" / "setup" / "paint_tripo.py"


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("asset")
    ap.add_argument("--save", action="store_true", help="uložit přemalbu z .blend do .npz")
    ap.add_argument("--reset", action="store_true", help="připravit .blend znovu")
    args = ap.parse_args()
    bl = blender()
    blend = ART / "source" / "tripo" / f"{args.asset}_paint.blend"
    if args.save:
        if not blend.exists():
            sys.exit(f"{blend.name} neexistuje, nejdřív python tools/paint_asset.py {args.asset}")
        subprocess.run([bl, "-b", "--factory-startup", str(blend), "--python-exit-code", "1",
                        "--python", str(SCRIPT), "--", "save", args.asset], check=True)
        print(f"Teď: python tools/build_assets.py {args.asset} --preview")
        return
    if args.reset or not blend.exists():
        subprocess.run([bl, "-b", "--factory-startup", "--python-exit-code", "1",
                        "--python", str(SCRIPT), "--", "prepare", args.asset, str(blend)],
                       check=True)
    subprocess.Popen([bl, str(blend)])  # GUI, neblokuje terminál
    print(f"Otevírám {blend.name}. Návod je v Blenderu v textu NAVOD (Text Editor).")


if __name__ == "__main__":
    main()
