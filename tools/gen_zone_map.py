#!/usr/bin/env python3
"""Writes the two world-space zone maps the ground shader reads.

Size: 1 pixel = 1 metre, 240 x 240 pixels, covering x and z from -120 to 120.
The layout copies `scripts/city_block.gd`: road ring at |edge| >= 18 m,
pavement at 14..18 m, buildings inside 14 m.

  terrain_zones.png  R = grass, G = sand, B = dirt, A = gravel
  road_zones.png     R = asphalt, G = sidewalk paving

Both files are made here, so they are CC0. Run this script again after the
block layout changes:

    python3 tools/gen_zone_map.py
"""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

EXTENT = 240
HALF = EXTENT // 2
ROAD_INNER = 18.0
ROAD_OUTER = 26.0
PAVEMENT_INNER = 14.0


def smoothstep(edge0: float, edge1: float, value: float) -> float:
    if edge0 == edge1:
        return 0.0
    t = max(0.0, min(1.0, (value - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def blob(x: float, z: float, cx: float, cz: float, radius: float, soft: float) -> float:
    """1 inside the circle, 0 outside, smooth over `soft` metres."""
    distance = math.hypot(x - cx, z - cz)
    return 1.0 - smoothstep(radius - soft, radius, distance)


def write_png(path: Path, width: int, height: int, rows: list[bytes]) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = b"".join(b"\x00" + row for row in rows)
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


def terrain_pixel(x: float, z: float) -> bytes:
    edge = max(abs(x), abs(z))
    grass = 1.0
    sand = blob(x, z, 74.0, -66.0, 44.0, 26.0)
    # A second, smaller dune on the south side so the effect is visible twice.
    sand = max(sand, blob(x, z, -58.0, 84.0, 24.0, 16.0))
    dirt = 0.0
    if edge > ROAD_OUTER:
        dirt = smoothstep(ROAD_OUTER, ROAD_OUTER + 4.0, edge) * (
            1.0 - smoothstep(ROAD_OUTER + 12.0, ROAD_OUTER + 26.0, edge)
        )
    dirt = max(dirt, blob(x, z, -20.0, -48.0, 26.0, 18.0) * 0.9)
    gravel = max(
        blob(x, z, -86.0, 62.0, 30.0, 18.0),
        blob(x, z, 96.0, 96.0, 20.0, 12.0),
    ) * 0.85
    grass *= 1.0 - max(sand, dirt, gravel)
    return bytes(
        (
            int(round(min(1.0, grass) * 255.0)),
            int(round(sand * 255.0)),
            int(round(dirt * 255.0)),
            int(round(gravel * 255.0)),
        )
    )


def road_pixel(x: float, z: float) -> bytes:
    edge = max(abs(x), abs(z))
    asphalt = 0.0
    pavement = 0.0
    if ROAD_INNER <= edge <= ROAD_OUTER:
        asphalt = 1.0
    elif PAVEMENT_INNER <= edge < ROAD_INNER:
        pavement = 1.0
    return bytes((int(asphalt * 255.0), int(pavement * 255.0), 0, 0))


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    out = root / "assets" / "textures" / "zones"
    terrain_rows: list[bytes] = []
    road_rows: list[bytes] = []
    for row in range(EXTENT):
        z = HALF - row - 0.5
        terrain_line = bytearray()
        road_line = bytearray()
        for column in range(EXTENT):
            x = column - HALF + 0.5
            terrain_line += terrain_pixel(x, z)
            road_line += road_pixel(x, z)
        terrain_rows.append(bytes(terrain_line))
        road_rows.append(bytes(road_line))
    write_png(out / "terrain_zones.png", EXTENT, EXTENT, terrain_rows)
    write_png(out / "road_zones.png", EXTENT, EXTENT, road_rows)
    print(f"gen_zone_map.py: wrote {out}/terrain_zones.png and road_zones.png")


if __name__ == "__main__":
    main()
