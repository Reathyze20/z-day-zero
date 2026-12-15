"""Vyrobí art/palette/palette.png z art/palette/palette.json.

Bez závislostí – PNG se zapisuje ručně (zlib), aby nebylo potřeba Pillow.
Použití: python tools/make_palette.py
"""
from __future__ import annotations

import json
import struct
import zlib

from zdz_paths import PALETTE_JSON, PALETTE_PNG


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16)


def write_png(path, width: int, height: int, rows: list[bytes]) -> None:
    raw = b"".join(b"\x00" + row for row in rows)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    path.write_bytes(png)


def main() -> None:
    data = json.loads(PALETTE_JSON.read_text(encoding="utf-8"))
    grid, cell = data["grid"], data["cell_px"]
    colors = data["colors"]
    if len(colors) > grid * grid:
        raise SystemExit(f"Paleta má {len(colors)} barev, vejde se max {grid * grid}.")
    size = grid * cell
    fallback = (255, 0, 255)  # nepoužitá políčka = magenta, ať jsou chyby vidět
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            idx = (y // cell) * grid + (x // cell)
            rgb = hex_to_rgb(colors[idx][1]) if idx < len(colors) else fallback
            row += bytes(rgb)
        rows.append(bytes(row))
    PALETTE_PNG.parent.mkdir(parents=True, exist_ok=True)
    write_png(PALETTE_PNG, size, size, rows)
    print(f"✔ {PALETTE_PNG.relative_to(PALETTE_PNG.parents[2])} ({len(colors)} barev)")


if __name__ == "__main__":
    main()
