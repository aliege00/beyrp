# Blended ground — how it works, quality levels and what is measured

## Pipeline

```
assets/textures/<set>/            seven 1K Poly Haven sets (albedo, normal, ORM, height)
        |                         tools/fetch_textures.sh
        v
resources/ground_terrain.tres     4 layers: grass, sand, dirt, gravel
resources/ground_road.tres        2 layers: asphalt, pavement
        |
        |  tools/build_ground_arrays.gd  (one strip per map type, once)
        v
assets/textures/arrays/<set>.webp
   terrain_albedo / terrain_normal / terrain_orm / terrain_height   4 slices, 4096 x 1024
   road_albedo / road_normal / road_orm / road_height               2 slices, 2048 x 1024
        |
        |  Godot import: "2d_array_texture" -> CompressedTexture2DArray
        v
scripts/terrain/ground_patch.gd   binds the arrays and the quality uniforms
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

## Quality levels

`scripts/terrain/ground_quality.gd` has three levels. The shader has one
variant; two `bool` uniforms (`height_enabled`, `anti_tiling`) and the existing
`layer_count` switch the work on and off per material.

| Level | Layers | Height blend | Anti tiling | Where it comes from |
|---|---|---|---|---|
| LOW | 2 | no | no | default on Android |
| MEDIUM | 3 | yes | yes | settings screen |
| HIGH | 4 | yes | yes | default on desktop |

- **Project setting:** `ground/quality` in Project Settings, `-1` = auto (LOW on
  Android/mobile, HIGH elsewhere), `0`/`1`/`2` = LOW/MEDIUM/HIGH.
- **Player setting:** the settings screen has a "Zemin kalitesi" picker. The
  choice is saved as `ground_quality` in `user://settings.cfg` and wins over
  the project setting.
- **Per node:** `GroundPatch.quality` = -1 follows the two above; 0/1/2 forces a
  level for that mesh only.
- The F3 panel shows the level as `Zemin LOW`, `Zemin MEDIUM` or `Zemin HIGH`.

The two `bool` uniforms are uniform branches: the GPU takes the same path for
every pixel, but the sampled instructions are still inside the shader. LOW
therefore saves fill rate, not shader size. The layer cap is the bigger win:
`layer_count` 2 means two albedo, two normal and two ORM samples instead of
four, and no height samples at all.

## VRAM-compressed texture arrays

`Image.compress()` is **editor-build only**: the Godot 4.7 class reference says
it "always returns `ERR_UNAVAILABLE`" in an exported project. So compressing
the arrays in GDScript at run time is not possible on a phone.

The documented path is the importer. Godot 4.7's image importer has a
**Texture2DArray** import type ("Import the image as a collection of
2-dimensional textures", *Importing images*), handled by
`ResourceImporterLayeredTexture` with the options `slices/horizontal`,
`slices/vertical`, `compress/mode` and `mipmaps/generate`. A strip image with
one tile per layer therefore becomes a `CompressedTexture2DArray` with VRAM
compression and mipmaps, imported once on the build machine.

That is what this project does:

1. `tools/build_ground_arrays.gd` reads the four `Texture2D` lists of each
   `GroundLayers` resource, puts the tiles in one row per map type and saves
   WebP (`assets/textures/arrays/*.webp`, 18.4 MiB for all eight).

   The lossy flag differs per map type (`LOSSY_MAPS` in the builder):
   `Image.save_webp(path, lossy, quality)` takes the *lossy* flag as its second
   argument, not the first. Albedo and ORM are lossy VP8 at quality 0.9, which
   is invisible after the importer turns them into ETC2 anyway. Normal and
   height pass `lossy = false` and keep every pixel: the builder passed `true`
   for them at first, so they came out as quality-0.75 VP8 and would have shown
   banded noise on the ground. An all-lossless build was 29 MB; the split is
   18.4 MiB: albedo 2.5, ORM 2.0, normal 8.8, height 5.1.
2. The script also writes the `.import` file: `importer="2d_array_texture"`,
   `compress/mode=2`, `mipmaps/generate=true`, `slices/horizontal=<layers>`.
3. `godot --headless --path . --editor --quit` imports them. The result is
   `CompressedTexture2DArray`, with a `.s3tc.ctexarray` (DXT1/BPTC) and a
   `.etc2.ctexarray` (ETC2/ASTC) file, because
   `rendering/textures/vram_compression/import_etc2_astc` is on.

`GroundLayers.albedo_array` / `normal_array` / `orm_array` / `height_array` hold
the four imported arrays. They are typed `TextureLayered`, because the importer
makes `CompressedTexture2DArray`, which is *not* a `Texture2DArray` (both are
`TextureLayered`). A `ShaderMaterial` takes either one for a `sampler2DArray`
uniform.

If a layer set has no imported arrays, `GroundPatch` falls back to the old
run-time build from the JPGs. That path is uncompressed and exists for tests
and for a new texture set before the strip builder has run.

## Memory

Measured with `GroundPatch.array_memory_bytes()` on the imported arrays
(1024 × 1024 tiles, mipmaps, DXT1 = 4 bits per pixel):

| Thing | Before (run-time RGB8/R8) | Now (imported, VRAM compressed) |
|---|---|---|
| Terrain: 4 layers × 4 map types | ≈ 53 MiB | 10.67 MiB |
| Road: 2 layers × 4 map types | ≈ 27 MiB | 5.33 MiB |
| **Total** | **≈ 80 MiB** | **16 MiB** |

The sprites are stored once: the `.webp` is the source, the `.ctexarray` in
`.godot/imported/` is what loads. LOW and MEDIUM still hold all four layers in
VRAM (a compressed array cannot be cropped at run time); they save sampling
work, not memory. For a weak phone the run-time path still honours
`array_size_limit`, but the imported path has no such switch: import a smaller
strip instead.

## Height in the ORM or albedo alpha channel?

It is possible, and it would save one array and four samples:

- The albedo sheets are opaque, so their alpha channel is free. The ORM sheets
  are JPG, so they have no alpha; they would have to become RGBA8 first.
- One RGBA array layer is the same size as one RGB array layer under VRAM
  compression (both 4 bits per pixel with ETC2), so packing height into alpha
  would remove the whole separate height array: about 2.7 MiB on the terrain
  and 1.3 MiB on the road, plus four fewer samples at HIGH.
- The cost is a pack step: `Image.blit_rect` cannot copy a single channel, so
  the strip builder would need a per-pixel GDScript loop over 4.2 M pixels per
  map type, and the four height JPGs would no longer be usable on their own.

Not done: the saving is real but small next to the 64 MiB the imported arrays
already removed, and packing in GDScript is slow and adds a second source of
truth for the height data. If the ground budget ever gets tight, this is the
next step, and it happens in `tools/build_ground_arrays.gd`, not in the shader.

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
- HIGH: 16 texture samples per pixel (4 albedo, 4 normal, 4 ORM, 4 height) plus
  the zone map and three noise lookups. MEDIUM: 12 (3 + 3 + 3 + 3). LOW: 6
  samples (2 + 2 + 2), no height and no noise. Every sample of layer 1, 2 and 3
  is inside an `if (layer_count > n)` block, so a dropped layer costs no sample.
  That was not true before an audit of this report: the old shader read all four
  layers and multiplied the unused ones by a zero weight.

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

## Not measured

This VM has no GPU and no display server (no Vulkan, no Mesa, no Xvfb), so:

- the shader was never compiled by a real renderer;
- no FPS and no draw-call number was read from the F3 panel;
- the ground was never looked at, at any quality level;
- the ETC2/ASTC `.ctexarray` files were imported and their size and format were
  read back (`DXT1` in the headless run), but no phone read them.

To measure on the development machine:

1. Run `scenes/main.tscn` (F6).
2. Press **F3**. `FPS`, `Draw`, `Nesne` and `Zemin <level>` are on the panel.
3. Switch the level on the settings screen (or set `ground_quality` in
   `user://settings.cfg`) and compare `FPS` and `Draw` at HIGH and LOW.
4. On the weakest Android phone, set `ground/quality` to `-1` or `0`, run the
   game, and record FPS, `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` and the
   texture memory from the editor's Monitor tab in `DESIGN.md`.
