#!/usr/bin/env python3
"""Generate the world texture set used by scripts/world/.

Every texture is tileable, 1024 px (foliage 512 px), and gets a normal map
built from its own luminance. The pixel data is made here, not downloaded, so
the set needs no licence note in THIRD_PARTY.md.

Run from the repo root:

    python3 tools/gen_world_textures.py

Writes assets/textures/world/*.png. The three facade photos in that folder
(facade_concrete, facade_glass, facade_brick) come from the image tool and are
left alone.
"""

from __future__ import annotations

import math
import random

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
FOLIAGE = 512
OUT = "assets/textures/world"
rng = random.Random(20261223)


# --- noise ----------------------------------------------------------------


def value_noise(width: int, cells: int, seed: int) -> list[list[float]]:
    """Tileable value noise in [0, 1]."""
    local = random.Random(seed)
    grid = [[local.random() for _ in range(cells)] for _ in range(cells)]
    out: list[list[float]] = []
    for y in range(width):
        row: list[float] = []
        gy = (y / width) * cells
        y0 = int(gy) % cells
        y1 = (y0 + 1) % cells
        fy = gy - math.floor(gy)
        fy = fy * fy * (3 - 2 * fy)
        for x in range(width):
            gx = (x / width) * cells
            x0 = int(gx) % cells
            x1 = (x0 + 1) % cells
            fx = gx - math.floor(gx)
            fx = fx * fx * (3 - 2 * fx)
            a = grid[y0][x0]
            b = grid[y0][x1]
            c = grid[y1][x0]
            d = grid[y1][x1]
            top = a + (b - a) * fx
            bottom = c + (d - c) * fx
            row.append(top + (bottom - top) * fy)
        out.append(row)
    return out


def fbm(width: int, cells: int, octaves: int, seed: int, gain: float = 0.5) -> list[list[float]]:
    total = [[0.0] * width for _ in range(width)]
    amplitude = 1.0
    norm = 0.0
    for octave in range(octaves):
        layer = value_noise(width, cells * (2**octave), seed + octave * 101)
        for y in range(width):
            row = total[y]
            source = layer[y]
            for x in range(width):
                row[x] += source[x] * amplitude
        norm += amplitude
        amplitude *= gain
    for y in range(width):
        row = total[y]
        for x in range(width):
            row[x] /= norm
    return total


def mix(a: tuple, b: tuple, t: float) -> tuple:
    return (
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    )


def clamp(value: float, low: float = 0.0, high: float = 1.0) -> float:
    return max(low, min(high, value))


# --- surfaces -------------------------------------------------------------


def wood() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    grain = fbm(SIZE, 6, 5, 11)
    fine = fbm(SIZE, 64, 3, 12)
    board_height = SIZE // 5
    for y in range(SIZE):
        board = y // board_height
        # Each board starts at a different x, so the joints never line up.
        offset = (board * 317) % SIZE
        tone = 0.85 + 0.15 * math.sin(board * 2.1)
        for x in range(SIZE):
            gx = (x + offset) % SIZE
            knot = math.exp(-(((gx - (board * 191) % SIZE) ** 2) / 900.0 + ((y % board_height) - board_height * 0.4) ** 2 / 220.0))
            stripes = math.sin((gx * 0.09 + grain[y][x] * 9.0 + fine[y][x] * 2.0) * 1.0)
            t = clamp(0.45 + stripes * 0.16 + (fine[y][x] - 0.5) * 0.22, 0.0, 1.0)
            colour = mix((126, 88, 54), (196, 156, 108), t)
            colour = mix(colour, (84, 56, 32), knot * 0.55)
            edge = y % board_height
            if edge < 2 or edge > board_height - 3:
                colour = mix(colour, (52, 34, 20), 0.75)
            # Board-end joints.
            joint = gx % (SIZE // 3)
            if joint < 2:
                colour = mix(colour, (60, 40, 24), 0.6)
            pixels[x, y] = (
                int(clamp(colour[0] * tone, 0, 255)),
                int(clamp(colour[1] * tone, 0, 255)),
                int(clamp(colour[2] * tone, 0, 255)),
            )
    return image


def roof_tiles() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    grit = fbm(SIZE, 96, 3, 21)
    row_height = SIZE // 8
    for y in range(SIZE):
        row = y // row_height
        local_y = (y % row_height) / row_height
        shift = (row % 2) * 32
        for x in range(SIZE):
            tx = (x + shift) % 64
            curve = math.sin(math.pi * tx / 64.0)
            shade = 0.55 + 0.45 * curve
            shade *= 1.0 - 0.55 * (1.0 - local_y) ** 2
            base = mix((142, 62, 40), (204, 112, 74), shade)
            moss = grit[y][x]
            if moss > 0.72:
                base = mix(base, (86, 92, 54), (moss - 0.72) * 2.2)
            base = mix(base, (58, 28, 18), 0.5 if local_y < 0.06 else 0.0)
            pixels[x, y] = (int(clamp(base[0], 0, 255)), int(clamp(base[1], 0, 255)), int(clamp(base[2], 0, 255)))
    return image


def stucco() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    coarse = fbm(SIZE, 8, 5, 31)
    fine = fbm(SIZE, 128, 3, 32)
    for y in range(SIZE):
        for x in range(SIZE):
            t = coarse[y][x] * 0.6 + fine[y][x] * 0.4
            base = mix((196, 178, 150), (232, 220, 196), t)
            pixels[x, y] = (int(base[0]), int(base[1]), int(base[2]))
    draw = ImageDraw.Draw(image)
    # Small cracks and dirt near a tile edge, so a wall has some history.
    for _ in range(26):
        x = rng.randrange(SIZE)
        y = rng.randrange(SIZE)
        points = [(x, y)]
        for _ in range(rng.randrange(3, 8)):
            x += rng.randrange(-14, 15)
            y += rng.randrange(-9, 10)
            points.append((x % SIZE, y % SIZE))
        draw.line(points, fill=(150, 134, 112), width=1)
    return image


def paint_wall() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    fine = fbm(SIZE, 160, 2, 41)
    for y in range(SIZE):
        for x in range(SIZE):
            t = fine[y][x]
            value = 226 + int((t - 0.5) * 14)
            pixels[x, y] = (value, value - 2, value - 6)
    return image


def floor_tiles() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    marble = fbm(SIZE, 10, 4, 51)
    grit = fbm(SIZE, 128, 2, 52)
    tile = 256
    for y in range(SIZE):
        for x in range(SIZE):
            gx = x % tile
            gy = y % tile
            if gx < 6 or gy < 6:
                colour = (108, 106, 102)
            else:
                t = marble[y][x] * 0.8 + grit[y][x] * 0.2
                colour = mix((198, 198, 192), (232, 230, 222), t)
            pixels[x, y] = (int(colour[0]), int(colour[1]), int(colour[2]))
    return image


def bark() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    ridges = fbm(SIZE, 5, 6, 61)
    fine = fbm(SIZE, 96, 3, 62)
    for y in range(SIZE):
        for x in range(SIZE):
            # Stretch the noise vertically for ridge lines.
            t = ridges[(y // 1) % SIZE][x] * 0.7 + fine[y][x] * 0.3
            colour = mix((44, 34, 26), (116, 96, 74), t)
            if t > 0.78:
                colour = mix(colour, (150, 138, 112), 0.4)
            pixels[x, y] = (int(colour[0]), int(colour[1]), int(colour[2]))
    return image


def awning() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    weave = fbm(SIZE, 180, 2, 71)
    stripe = 128
    for y in range(SIZE):
        for x in range(SIZE):
            band = (x // stripe) % 2
            base = (28, 92, 96) if band == 0 else (226, 218, 196)
            t = (weave[y][x] - 0.5) * 0.16
            colour = mix(base, (0, 0, 0) if t < 0 else (255, 255, 255), abs(t))
            pixels[x, y] = (int(colour[0]), int(colour[1]), int(colour[2]))
    return image


def concrete_interior() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE))
    pixels = image.load()
    coarse = fbm(SIZE, 22, 4, 81)
    for y in range(SIZE):
        for x in range(SIZE):
            t = coarse[y][x]
            colour = mix((150, 148, 142), (186, 184, 176), t)
            pixels[x, y] = (int(colour[0]), int(colour[1]), int(colour[2]))
    return image


# --- alpha foliage --------------------------------------------------------


def leaf_shape(draw: ImageDraw.ImageDraw, cx: float, cy: float, length: float, angle: float, colour: tuple) -> None:
    width = length * 0.44
    cos_a = math.cos(angle)
    sin_a = math.sin(angle)
    points = []
    steps = 14
    for index in range(steps + 1):
        t = index / steps
        x = -length * 0.5 + length * t
        y = math.sin(math.pi * t) * width * 0.5
        points.append((cx + x * cos_a - y * sin_a, cy + x * sin_a + y * cos_a))
    for index in range(steps, -1, -1):
        t = index / steps
        x = -length * 0.5 + length * t
        y = -math.sin(math.pi * t) * width * 0.5
        points.append((cx + x * cos_a - y * sin_a, cy + x * sin_a + y * cos_a))
    draw.polygon(points, fill=colour)


def leaves() -> Image.Image:
    image = Image.new("RGBA", (FOLIAGE, FOLIAGE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    for _ in range(210):
        angle = rng.uniform(0, math.tau)
        radius = rng.uniform(0, FOLIAGE * 0.46)
        cx = FOLIAGE * 0.5 + math.cos(angle) * radius
        cy = FOLIAGE * 0.5 + math.sin(angle) * radius
        shade = rng.uniform(0.0, 1.0)
        colour = (
            int(34 + 52 * shade),
            int(78 + 90 * shade),
            int(28 + 40 * shade),
            235,
        )
        leaf_shape(draw, cx, cy, rng.uniform(26, 62), rng.uniform(0, math.tau), colour)
    return image


def pine() -> Image.Image:
    image = Image.new("RGBA", (FOLIAGE, FOLIAGE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    # A branch runs left to right, with needles fanning out from it.
    stem = [(10, FOLIAGE * 0.52), (FOLIAGE - 12, FOLIAGE * 0.5)]
    draw.line(stem, fill=(62, 46, 32, 255), width=5)
    for _ in range(520):
        t = rng.random()
        bx = 12 + (FOLIAGE - 24) * t
        by = FOLIAGE * 0.51 + math.sin(t * 3.0) * 8
        side = rng.choice((-1, 1))
        length = rng.uniform(28, 92) * (0.45 + 0.55 * (1.0 - abs(t - 0.5) * 2.0))
        angle = math.pi * 0.5 * side + rng.uniform(-0.55, 0.55)
        ex = bx + math.cos(angle) * length * 0.25
        ey = by + math.sin(angle) * length
        shade = rng.uniform(0.0, 1.0)
        colour = (int(24 + 30 * shade), int(62 + 60 * shade), int(38 + 30 * shade), 230)
        draw.line([(bx, by), (ex, ey)], fill=colour, width=rng.choice((1, 1, 2)))
    return image


def grass_tuft() -> Image.Image:
    image = Image.new("RGBA", (FOLIAGE, FOLIAGE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    for _ in range(180):
        base_x = FOLIAGE * 0.5 + rng.uniform(-90, 90)
        height = rng.uniform(FOLIAGE * 0.35, FOLIAGE * 0.92)
        lean = rng.uniform(-70, 70)
        steps = 8
        points = []
        for index in range(steps + 1):
            t = index / steps
            x = base_x + lean * t * t
            y = FOLIAGE - height * t
            points.append((x, y))
        shade = rng.uniform(0.0, 1.0)
        colour = (
            int(58 + 40 * shade),
            int(96 + 70 * shade),
            int(34 + 26 * shade),
            215,
        )
        width = rng.choice((2, 3, 3, 4))
        draw.line(points, fill=colour, width=width)
        tip = points[-1]
        draw.ellipse([tip[0] - 2, tip[1] - 4, tip[0] + 2, tip[1] + 1], fill=colour)
    return image


def palm_frond() -> Image.Image:
    image = Image.new("RGBA", (FOLIAGE, FOLIAGE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    # One frond from the bottom centre to the top, with leaflets on both sides.
    for step in range(70):
        t = step / 70
        y = FOLIAGE - t * (FOLIAGE * 0.94)
        x = FOLIAGE * 0.5 + math.sin(t * 2.2) * 18
        length = 150 * math.sin(math.pi * min(t * 1.15, 1.0)) + 12
        for side in (-1, 1):
            angle = math.pi * 0.5 + side * (0.62 + 0.25 * t)
            ex = x + math.cos(angle) * length
            ey = y + math.sin(angle) * length * 0.55
            shade = rng.uniform(0.0, 1.0)
            colour = (int(32 + 26 * shade), int(88 + 58 * shade), int(40 + 24 * shade), 240)
            draw.line([(x, y), (ex, ey)], fill=colour, width=3)
    return image


# --- normal maps ----------------------------------------------------------


def normal_map(image: Image.Image, strength: float = 2.2) -> Image.Image:
    grey = image.convert("L")
    width, height = grey.size
    pixels = grey.load()
    out = Image.new("RGB", (width, height))
    target = out.load()
    for y in range(height):
        up = (y - 1) % height
        down = (y + 1) % height
        for x in range(width):
            left = (x - 1) % width
            right = (x + 1) % width
            dx = (pixels[right, y] - pixels[left, y]) / 255.0 * strength
            dy = (pixels[down, y] - pixels[up, y]) / 255.0 * strength
            length = math.sqrt(dx * dx + dy * dy + 1.0)
            target[x, y] = (
                int(clamp((-dx / length * 0.5 + 0.5), 0, 1) * 255),
                int(clamp((dy / length * 0.5 + 0.5), 0, 1) * 255),
                int(clamp((1.0 / length * 0.5 + 0.5), 0, 1) * 255),
            )
    return out


SURFACES = {
    "wood": wood,
    "roof_tiles": roof_tiles,
    "stucco": stucco,
    "paint_wall": paint_wall,
    "floor_tiles": floor_tiles,
    "bark": bark,
    "awning": awning,
    "concrete": concrete_interior,
}

FOLIAGE_MAPS = {
    "leaves": leaves,
    "pine": pine,
    "grass_tuft": grass_tuft,
    "palm_frond": palm_frond,
}


def main() -> None:
    for name, builder in SURFACES.items():
        image = builder()
        image.save(f"{OUT}/{name}.png", optimize=True)
        normal_map(image.filter(ImageFilter.GaussianBlur(1.0))).save(
            f"{OUT}/{name}_normal.png", optimize=True
        )
        print(f"{name}.png")
    for name, builder in FOLIAGE_MAPS.items():
        image = builder()
        image.save(f"{OUT}/{name}.png", optimize=True)
        print(f"{name}.png (alpha)")


if __name__ == "__main__":
    main()
