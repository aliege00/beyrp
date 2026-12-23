#!/usr/bin/env python3
"""Paint the zone map the world ground shader reads.

One pixel is one metre. The map covers x and z in [-800, 800] with the origin
at the top-left, exactly like `scripts/world/world_builder.gd` lays the world
out:

    north (z = -800)   mountains, then the city
    middle             detached houses, then the forest
    south (z = 600)    beach, then the sea

Channels follow `resources/ground_terrain.tres`:

    R = grass, G = sand, B = dirt, A = gravel

Run from the repo root:

    python3 tools/gen_world_zone_map.py
"""

from __future__ import annotations

import math
import random

from PIL import Image

SIZE = 1600
HALF = 800.0
CITY_Z = (-720.0, -360.0)
SUBURB_Z = (-360.0, -110.0)
FOREST_Z = (-110.0, 420.0)
BEACH_Z = (420.0, 600.0)
SEA_Z = 600.0
MOUNTAIN_X = 680.0
MOUNTAIN_NORTH_Z = -700.0

rng = random.Random(777)


def noise(x: float, z: float) -> float:
    """Cheap smoothed noise from three sine octaves."""
    return (
        math.sin(x * 0.021 + z * 0.013) * 0.5
        + math.sin(x * 0.047 - z * 0.031 + 1.7) * 0.3
        + math.sin(x * 0.11 + z * 0.091 + 4.1) * 0.2
    )


def mix_channel(a: float, b: float, t: float) -> float:
    return a + (b - a) * max(0.0, min(1.0, t))


def zone_at(x: float, z: float) -> tuple[int, int, int, int]:
    n = noise(x, z)
    grass = sand = dirt = gravel = 0.0

    if z < CITY_Z[1]:
        # City floor: grass verges between the blocks, dirt under the towers.
        grass = 1.0
        dirt = max(0.0, n - 0.25) * 0.4
    elif z < SUBURB_Z[1]:
        grass = 1.0
        dirt = max(0.0, n - 0.35) * 0.3
    elif z < FOREST_Z[1]:
        # Forest floor: grass with dirt patches and a gravel-free trail bed.
        grass = 1.0
        dirt = 0.35 + max(0.0, n) * 0.55
        if abs(x - math.sin(z * 0.012) * 90.0) < 4.0:
            gravel = 1.0
            grass = 0.0
            dirt = 0.0
    elif z < BEACH_Z[1]:
        # Promenade gets gravel, sand starts at z = 442.
        if z < 442.0:
            gravel = 1.0
            sand = max(0.0, n) * 0.2
        else:
            sand = 1.0
            gravel = max(0.0, n - 0.6) * 0.3
    else:
        sand = 1.0

    # Mountains on the west, east and north edges, with a noisy foot.
    edge = max(abs(x), -z)
    if edge > MOUNTAIN_X - 40.0:
        foot = min(1.0, (edge - (MOUNTAIN_X - 40.0)) / 40.0 + n * 0.25)
        gravel = max(gravel, foot)
        sand *= 1.0 - foot
        grass *= 1.0 - foot
        dirt *= 1.0 - foot
    if z < MOUNTAIN_NORTH_Z + 20.0 and abs(x) < MOUNTAIN_X:
        foot = min(1.0, (MOUNTAIN_NORTH_Z + 20.0 - z) / 30.0 + n * 0.25)
        gravel = max(gravel, foot)
        grass *= 1.0 - foot

    total = grass + sand + dirt + gravel
    if total < 0.001:
        return (255, 0, 0, 0)
    return (
        int(255 * grass / total),
        int(255 * sand / total),
        int(255 * dirt / total),
        int(255 * gravel / total),
    )


def main() -> None:
    image = Image.new("RGBA", (SIZE, SIZE))
    pixels = image.load()
    for py in range(SIZE):
        z = -HALF + py
        for px in range(SIZE):
            x = -HALF + px
            pixels[px, py] = zone_at(x, z)
    image.save("assets/textures/zones/world_zones.png", optimize=True)
    print("assets/textures/zones/world_zones.png")


if __name__ == "__main__":
    main()
