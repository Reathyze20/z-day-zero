"""Snímky a krátké GIFy pro devlog. Ve hře: F12 = screenshot, Shift+F12 = start/stop záznamu snímků.

Použití:
    python tools/capture.py gif [složka_se_snímky] [--fps 10] [--keep]   # snímky → docs/devlog/media/<jméno>.gif
    python tools/capture.py list                                          # co je v docs/devlog/media/

Bez složky se vezme nejnovější záznam z `docs/devlog/media/_frames/`. Po převodu se surové snímky
smažou (`--keep` je nechá). Potřebuje Pillow (pip install pillow); ffmpeg není nutný.
Delší video natáčej mimo hru (OBS); do repa patří jen krátké GIFy a PNG.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from zdz_paths import ROOT

MEDIA = ROOT / "docs" / "devlog" / "media"
FRAMES = MEDIA / "_frames"
MAX_GIF_MB = 8.0


def frame_files(folder: Path) -> list[Path]:
    """Snímky `frame_NNNN.png` seřazené podle čísla. Čistá funkce (test)."""
    return sorted(folder.glob("frame_*.png"), key=lambda p: int(p.stem.split("_")[1]))


def newest_recording(frames_root: Path = FRAMES) -> Path | None:
    dirs = [d for d in frames_root.iterdir() if d.is_dir()] if frames_root.exists() else []
    return max(dirs, key=lambda d: d.stat().st_mtime) if dirs else None


def frame_duration_ms(fps: int) -> int:
    return max(int(round(1000 / max(fps, 1))), 20)  # GIF má časování po setinách s, méně než 20 ms prohlížeče stejně zvednou


def make_gif(folder: Path, out: Path, fps: int = 10) -> int:
    from PIL import Image  # import až tady: testy čisté logiky Pillow nepotřebují

    files = frame_files(folder)
    if not files:
        raise SystemExit(f"[zdz-capture] ve složce {folder} nejsou žádné snímky frame_*.png")
    frames = [Image.open(f).convert("RGB").quantize(colors=128, method=Image.Quantize.MEDIANCUT) for f in files]
    frames[0].save(out, save_all=True, append_images=frames[1:], duration=frame_duration_ms(fps), loop=0, optimize=True)
    return len(files)


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("gif")
    g.add_argument("folder", nargs="?", type=Path)
    g.add_argument("--fps", type=int, default=10)
    g.add_argument("--keep", action="store_true")
    sub.add_parser("list")
    args = ap.parse_args()

    if args.cmd == "list":
        files = sorted(p for p in MEDIA.iterdir() if p.is_file() and p.name != ".gitkeep") if MEDIA.exists() else []
        for p in files:
            print(f"{p.name}  {p.stat().st_size / 1024:.0f} kB")
        print(f"[zdz-capture] {len(files)} souborů v {MEDIA}")
        return

    folder = args.folder or newest_recording()
    if not folder or not folder.exists():
        raise SystemExit("[zdz-capture] žádný záznam. Ve hře stiskni Shift+F12, hraj pár sekund, Shift+F12 znovu.")
    out = MEDIA / f"{folder.name}.gif"
    n = make_gif(folder, out, args.fps)
    size_mb = out.stat().st_size / 1_048_576
    print(f"[zdz-capture] {n} snímků → {out} ({size_mb:.1f} MB)")
    if size_mb > MAX_GIF_MB:
        print(f"[zdz-capture] VAROVÁNÍ: GIF má přes {MAX_GIF_MB:.0f} MB, zkrať záznam (X i LFS mají limity)")
    if not args.keep:
        for f in frame_files(folder):
            f.unlink()
        folder.rmdir()


if __name__ == "__main__":
    main()
