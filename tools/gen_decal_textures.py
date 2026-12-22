#!/usr/bin/env python3
"""Makes the three road-wear decal textures.

All three are 256 x 256 RGBA PNGs with a transparent border, made from code,
so they are CC0. They are used by Decal nodes on the asphalt ring:

  decal_oil_stain.png  dark wet patch, soft edge
  decal_crack.png      branching crack, thin dark lines
  decal_wear.png       two faint tyre-polish strips

    python3 tools/gen_decal_textures.py
"""

from __future__ import annotations

import math
import random
import struct
import zlib
from pathlib import Path

SIZE = 256


def value_noise(seed: int):  # type: ignore[no-untyped-def]
    rng = random.Random(seed)
    grid = [[rng.random() for _ in range(9)] for _ in range(9)]

    def sample(x: float, y: float) -> float:
        x = (x * 8.0) % 7.999
        y = (y * 8.0) % 7.999
        xi, yi = int(x), int(y)
        fx, fy = x - xi, y - yi
        ux = fx * fx * (3.0 - 2.0 * fx)
        uy = fy * fy * (3.0 - 2.0 * fy)
        a = grid[yi][xi] * (1 - ux) + grid[yi][xi + 1] * ux
        b = grid[yi + 1][xi] * (1 - ux) + grid[yi + 1][xi + 1] * ux
        return a * (1 - uy) + b * uy

    return sample


def write_png(path: Path, rows: list[bytes]) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = b"".join(b"\x00" + row for row in rows)
    header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


def oil_stain() -> list[bytes]:
    noise = value_noise(7)
    rows = []
    for py in range(SIZE):
        row = bytearray()
        for px in range(SIZE):
            u = (px + 0.5) / SIZE
            v = (py + 0.5) / SIZE
            dx, dy = u - 0.5, v - 0.5
            angle = math.atan2(dy, dx)
            radius = math.hypot(dx, dy)
            # Blobby edge, not a circle.
            edge = 0.30 + 0.06 * math.sin(angle * 3.0) + 0.04 * math.sin(angle * 7.0)
            edge += (noise(u * 1.4, v * 1.4) - 0.5) * 0.10
            mask = max(0.0, min(1.0, (edge - radius) / 0.09))
            grain = 0.82 + 0.18 * noise(u * 6.0, v * 6.0)
            colour = int(max(0.0, min(1.0, 0.06 * grain)) * 255.0)
            alpha = int(mask * mask * 210.0)
            row += bytes((colour, colour, colour, alpha))
        rows.append(bytes(row))
    return rows


def crack() -> list[bytes]:
    rng = random.Random(19)
    noise = value_noise(23)
    lines: list[list[tuple[float, float]]] = []

    def grow(x: float, y: float, angle: float, length: int, width: float) -> None:
        points = [(x, y)]
        for _ in range(length):
            angle += rng.uniform(-0.45, 0.45)
            x += math.cos(angle) * 0.018
            y += math.sin(angle) * 0.018
            points.append((x, y))
            if len(points) > 4 and rng.random() < 0.10:
                grow(x, y, angle + rng.choice((-0.9, 0.9)), length // 2, width * 0.6)
        lines.append(points)

    grow(0.5, 0.5, rng.uniform(0.0, 6.28), 34, 1.0)
    for _ in range(4):
        start_x = rng.uniform(0.15, 0.85)
        start_y = rng.uniform(0.15, 0.85)
        grow(start_x, start_y, rng.uniform(0.0, 6.28), 18, 0.7)

    rows = []
    distances = [[10.0] * SIZE for _ in range(SIZE)]
    for points in lines:
        for index in range(len(points) - 1):
            ax, ay = points[index]
            bx, by = points[index + 1]
            width = 0.011 * (1.0 - index / (len(points) + 2))
            for py in range(SIZE):
                v = (py + 0.5) / SIZE
                for px in range(SIZE):
                    u = (px + 0.5) / SIZE
                    # Distance from a point to the segment.
                    vx, vy = bx - ax, by - ay
                    wx, wy = u - ax, v - ay
                    length_sq = vx * vx + vy * vy
                    t = 0.0 if length_sq == 0 else max(0.0, min(1.0, (wx * vx + wy * vy) / length_sq))
                    qx, qy = ax + vx * t, ay + vy * t
                    d = math.hypot(u - qx, v - qy) / max(width, 1e-4)
                    if d < distances[py][px]:
                        distances[py][px] = d
    for py in range(SIZE):
        row = bytearray()
        for px in range(SIZE):
            mask = max(0.0, min(1.0, 1.0 - distances[py][px]))
            mask *= mask
            grain = 0.75 + 0.25 * noise(px / SIZE * 5.0, py / SIZE * 5.0)
            colour = int(0.10 * grain * 255.0)
            row += bytes((colour, colour, colour, int(mask * 235.0)))
        rows.append(bytes(row))
    return rows


def wear() -> list[bytes]:
    noise = value_noise(41)
    rows = []
    for py in range(SIZE):
        row = bytearray()
        for px in range(SIZE):
            u = (px + 0.5) / SIZE
            v = (py + 0.5) / SIZE
            # Two soft strips along the V axis, a bit of wobble.
            wobble = (noise(u, v * 0.3) - 0.5) * 0.03
            d = min(abs(u - (0.36 + wobble)), abs(u - (0.64 + wobble)))
            strip = max(0.0, 1.0 - d / 0.055)
            strip *= strip
            fade = math.sin(v * math.pi) ** 0.6
            grain = 0.7 + 0.3 * noise(u * 4.0, v * 9.0)
            colour = int(0.14 * grain * 255.0)
            row += bytes((colour, colour, colour, int(strip * fade * 120.0)))
        rows.append(bytes(row))
    return rows


def main() -> None:
    out = Path(__file__).resolve().parent.parent / "assets" / "textures" / "decals"
    write_png(out / "decal_oil_stain.png", oil_stain())
    write_png(out / "decal_crack.png", crack())
    write_png(out / "decal_wear.png", wear())
    print(f"gen_decal_textures.py: wrote three 256 px decals into {out}")


if __name__ == "__main__":
    main()
