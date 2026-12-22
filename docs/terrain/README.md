# Blended ground — how it works and what is measured

## Pipeline

```
assets/textures/<set>/            seven 1K Poly Haven sets (albedo, normal, ORM, height)
        |                         tools/fetch_textures.sh
        v
resources/ground_terrain.tres     4 layers: grass, sand, dirt, gravel
resources/ground_road.tres        2 layers: asphalt, pavement
        |
        v
scripts/terrain/ground_patch.gd   builds 4 Texture2DArrays, sets the uniforms
        |
        v
assets/shaders/ground_blend.gdshader
        ^
assets/textures/zones/*.png       tools/gen_zone_map.py, 240 x 240, 1 px = 1 m
```

`scenes/city_block.tscn` holds two `GroundPatch` meshes:

| Node | Plane | Zone map | Layers | Y |
|---|---|---|---|---|
| `Terrain` | 240 × 240 m | `terrain_zones.png` | grass / sand / dirt / gravel | 0.01 |
| `RoadSurface` | 240 × 240 m | `road_zones.png` | asphalt / pavement | 0.03 |

`cut_empty = true` on the road patch: pixels where both road channels are zero
are discarded, so the road overlay does not cover the terrain outside the ring.

`scripts/city_block.gd` no longer gives the road and sidewalk GridMap items a
mesh. Their collision stays; the visible surface is the shader. The building
boxes are unchanged.

## Zone map layout

The block in `city_block.gd` uses 4 m cells and `half_cells = 6`, so:

| Distance from the middle (`max(|x|, |z|)`) | Surface |
|---|---|---|
| 0 – 14 m | buildings (terrain is hidden) |
| 14 – 18 m | pavement |
| 18 – 26 m | asphalt road ring |
| 26 – 38 m | dirt shoulder, fading to grass |
| 38 m and out | grass |

The terrain map also has two sand dunes (north-east and south-west) and two
gravel patches. `tools/gen_zone_map.py` writes both PNGs; `test/test_ground.gd`
checks the pixels of every band.

## Shader behaviour

- **World-space UV.** `MODEL_MATRIX * VERTEX` gives the world position, so the
  material never stretches over a tile, and moving the mesh does not move the
  texture.
- **Zone blending.** The zone map is sampled by world position, then the four
  channels become the four layer weights.
- **Height blend.** Each layer's height map adds
  `(h - 0.5) * height_sharpness` to its weight, but only near the border
  (`smoothstep(0, blend_softness, weight)`), so the border follows the bumps of
  both materials. A flat mask would give a straight line.
- **Edge noise.** Two octaves of value noise move the zone lookup by up to
  `edge_warp_meters` (3 m on the terrain), so no border is a clean line.
- **Anti-tiling.** Every layer has its own rotation (0, 0.62, 1.41, 2.31 rad)
  and scale (1.0, 1.17, 0.83, 1.31 × `tile_meters`). A small noise offset
  (`grid_jitter`) breaks the grid, and a low-frequency brightness noise
  (`macro_strength`) hides the repeat. No extra texture tap is used, so the
  sample count stays low.
- **PBR.** ORM gives AO, roughness and metal; the four normal maps are blended
  as tangent-space vectors.
- 16 texture samples per pixel (4 albedo, 4 normal, 4 ORM, 4 height) plus the
  zone map and three noise lookups.

## Decals

Six `Decal` nodes in `scenes/city_block.tscn` (`Decals`): two oil stains, two
cracks, two tyre-wear strips. Textures come from
`tools/gen_decal_textures.py` (own work, CC0, 256 px).
`albedo_mix` is 0.55–0.9 so the asphalt and the crack detail stay visible under
the stain.

**Mobile limit (Godot 4.7 manual, `Decal` class):** decals work in Forward+ and
Mobile, **not** in Compatibility, and in the Mobile renderer only **8 decals per
mesh resource** are drawn; more flicker. All six sit on the single
`RoadSurface` mesh, so the block is under the limit. Adding a seventh decal to
the same mesh is the first thing to watch. A decal also only touches a mesh
whose AABB meets the decal's AABB — fine here, the ground AABB covers all of it.

## Memory

One 1K RGB8 layer with mipmaps is 4 MiB (1.33 MiB when VRAM compressed).

| Thing | Size |
|---|---|
| Terrain arrays: 4 × (albedo + normal + ORM) + 4 × R8 height | ≈ 53 MiB |
| Road arrays: 2 × (albedo + normal + ORM) + 2 × R8 height | ≈ 27 MiB |

The arrays are uncompressed in RAM because Godot's `Texture2DArray` is built
from images at run time. That is 80 MiB of the 150 MiB texture budget before
the characters. If a weak phone runs out, set `array_size_limit = 512` on both
`GroundPatch` nodes — the shader does not change and memory drops to a quarter.
The imported JPG/`.ctex` files stay VRAM compressed; they are only the source.

## Not measured

This VM has no GPU and no display server (no Vulkan, no Mesa, no Xvfb), so:

- the shader was never compiled by a real renderer;
- no FPS and no draw-call number was read from the F3 panel;
- the ground was never looked at.

To measure on the development machine:

1. Run `scenes/main.tscn` (F6).
2. Press **F3**: `FPS`, `Draw`, `Nesne` are on the panel.
3. Compare against the previous commit by hiding the two nodes
   `CityBlock/Terrain` and `CityBlock/RoadSurface` in the remote inspector and
   reading `Draw` again. Expected: the two ground meshes cost 2 draw calls and
   replace the road and sidewalk GridMap surfaces that are no longer drawn.
