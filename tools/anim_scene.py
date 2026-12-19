"""Ruční animace stavbaře v Blenderu (návod: docs/animace-rucne.md).

    python tools/anim_scene.py              # připraví (poprvé) a otevře art/source/anim/stavbar_walk.blend
    python tools/anim_scene.py --reset      # scénu znovu od nuly (stará jde do *_zaloha.blend)
    python tools/anim_scene.py --refs       # znovu načte reference (procedurální, Tripo když je)
    python tools/anim_scene.py --refs --tripo-glb cesta.glb   # Tripo reference z jiného glb
    python tools/anim_scene.py --bake       # zapeče akci do stavbar_walk_rucni.json bez GUI
    python tools/anim_scene.py --build      # --bake a potom build stavbaře s náhledem

Jednorázové klipy (útok): `--clip <jméno> [--frames N]`, např.
    python tools/anim_scene.py --clip lunge --frames 36   # stavbar_lunge.blend, klip lunge_rucni
Kořen stojí, začátek i konec klipu jsou klidová póza (idle), klip se nesmyčkuje. Ostatní přepínače
(--reset, --bake, --build, --refs) platí pro vybraný klip; bez --clip je to chůze jako dosud.

V Blenderu je panel ZDZ (klávesa N, záložka ZDZ). Ctrl+S uloží scénu, zapeče klip na 16 herních
kostí a na pozadí postaví model stavbaře s klipem walk_rucni, terminál není potřeba.
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys

from zdz_paths import ART, ROOT, blender

sys.path.insert(0, str(ART / "blender" / "lib"))
import zdz_animrig as ar  # noqa: E402  (čistá logika, bez Blenderu)

SCRIPT = ART / "blender" / "setup" / "anim_scene.py"
BLEND = ART / "source" / "anim" / "stavbar_walk.blend"
ASSET = "stavbar_zombie"


def run_bg(bl: str, args: list[str], blend=None) -> None:
    cmd = [bl, "-b", "--factory-startup"]
    if blend is not None:
        cmd.append(str(blend))
    cmd += ["--python-exit-code", "1", "--python", str(SCRIPT), "--", *args]
    subprocess.run(cmd, check=True)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--reset", action="store_true", help="scénu znovu od nuly (se zálohou)")
    ap.add_argument("--refs", action="store_true", help="znovu načíst reference")
    ap.add_argument("--tripo-glb", help="glb s akcí walk_tripo (jinak se hledá ve stavbaři)")
    ap.add_argument("--bake", action="store_true", help="zapéct klip do JSON bez GUI")
    ap.add_argument("--build", action="store_true", help="zapéct a postavit model s náhledem")
    ap.add_argument("--clip", default=ar.WALK_CLIP,
                    help="jednorázový klip (např. lunge) místo chůze; vlastní stavbar_<jméno>.blend")
    ap.add_argument("--frames", type=int, default=None,
                    help=f"počet snímků jednorázového klipu při vzniku scény (výchozí "
                         f"{ar.DEFAULT_ONESHOT_FRAMES}, min. {ar.MIN_ONESHOT_FRAMES})")
    args = ap.parse_args()
    names = ar.clip_names(args.clip)
    if not names["oneshot"] and args.frames is not None:
        sys.exit("--frames platí jen s --clip (u chůze se délka nastavuje v panelu)")
    try:
        if names["oneshot"]:
            ar.check_oneshot_frames(args.frames or ar.DEFAULT_ONESHOT_FRAMES)
    except ValueError as err:
        sys.exit(str(err))
    BLEND = ART / "source" / "anim" / names["blend"]
    bl = blender()
    tripo = [args.tripo_glb] if args.tripo_glb else []
    create_args = ["--clip", args.clip, "--frames", str(args.frames or ar.DEFAULT_ONESHOT_FRAMES)] \
        if names["oneshot"] else []

    if args.bake or args.build:
        if not BLEND.exists():
            sys.exit(f"{BLEND.name} neexistuje, nejdřív python tools/anim_scene.py")
        run_bg(bl, ["bake"], BLEND)
        if args.build:
            subprocess.run([sys.executable, str(ROOT / "tools" / "build_assets.py"), ASSET,
                            "--preview"], check=True)
        return
    if args.reset and BLEND.exists():
        backup = BLEND.with_name(f"{BLEND.stem}_zaloha.blend")
        shutil.copy2(BLEND, backup)
        print(f"Záloha: {backup}")
    if args.reset or not BLEND.exists():
        run_bg(bl, ["create", str(BLEND), *tripo, *create_args])
    elif args.refs:
        run_bg(bl, ["refs", *tripo], BLEND)
    # GUI, neblokuje terminál; session přidá panel ZDZ a Ctrl+S rovnou do hry
    subprocess.Popen([bl, str(BLEND), "--python", str(SCRIPT), "--", "session", sys.executable])
    print(f"Otevírám {BLEND.name}: panel ZDZ (klávesa N), animuj a Ctrl+S.")


if __name__ == "__main__":
    main()
