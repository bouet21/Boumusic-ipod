#!/usr/bin/env python3
"""Genera Icon.png (57x57) e Icon@2x.png (114x114) para iOS 4.2.1 usando solo stdlib."""
import math
import struct
import sys
import zlib
from pathlib import Path


def write_png(path: Path, width: int, height: int, rgba_bytes: bytes):
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        raw.extend(rgba_bytes[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def make_icon(size: int) -> bytes:
    buf = bytearray(size * size * 4)
    cx, cy = size * 0.5, size * 0.5
    for y in range(size):
        for x in range(size):
            nx = (x - cx) / (size * 0.5)
            ny = (y - cy) / (size * 0.5)
            # Fondo degradado oscuro cyberpunk -> purpura sutil
            t = max(0.0, min(1.0, (x + y) / (2.0 * size)))
            r = int(13 + t * 28)
            g = int(15 + t * 14)
            b = int(24 + t * 44)

            # Anillo neon cyan
            dist = math.hypot(nx, ny)
            if 0.68 <= dist <= 0.78:
                r, g, b = 0, 245, 212
            # Nota musical estilizada en el centro
            # Cabeza de la nota (ovalo inferior izquierdo)
            if math.hypot((nx + 0.14) / 0.22, (ny - 0.28) / 0.16) <= 1.0:
                r, g, b = 0, 245, 212
            # Mastil vertical
            if 0.0 <= nx <= 0.12 and -0.38 <= ny <= 0.28:
                r, g, b = 0, 245, 212
            # Bandera superior derecha
            if 0.0 <= nx <= 0.36 and -0.40 <= ny <= -0.22 and (ny + 0.38) >= (nx * 0.25):
                r, g, b = 123, 44, 191

            idx = (y * size + x) * 4
            buf[idx] = r
            buf[idx + 1] = g
            buf[idx + 2] = b
            buf[idx + 3] = 255
    return bytes(buf)


def main():
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
    out_dir.mkdir(parents=True, exist_ok=True)
    write_png(out_dir / "Icon.png", 57, 57, make_icon(57))
    write_png(out_dir / "Icon@2x.png", 114, 114, make_icon(114))
    print(f"Iconos generados en {out_dir}")


if __name__ == "__main__":
    main()
