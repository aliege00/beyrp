# docs/world/ — the world map

The game opens on one 1200 m × 1200 m map. It has four places in a line from
north to south, and mountains close the land sides.

| Band (Z) | Place | What is there |
|---|---|---|
| −600 … −280 | **City** | 18 towers and apartment blocks, 154 floors, 272 apartments, shops, a bus stop, street lamps, crossings |
| −280 … −80 | **Detached houses** | 14 houses with gardens, fences, garages, patios and sheds |
| −80 … 320 | **Forest** | 260 trees, 1 359 tall-grass tufts, 69 rocks, logs, a camp clearing, a gravel trail |
| 320 … 470 | **Beach** | Wooden promenade, 4 drink kiosks, 3 public toilets, 4 showers, 20 parasols and sun beds, 2 lifeguard towers, a volleyball court, 21 palms |
| 470 … 600 | **Sea** | Water shader, shallow shore, swim volume, buoy line |

The mountains stand at `|x| > 500` and `z < −520`. The lower 26 m of a ridge is
walkable; above that the wall is steeper than the player's 45° floor angle, so
the climb stops there by geometry, not by an invisible wall.

`scripts/world/world_layout.gd` is the single source for these numbers.
`tools/gen_world_zone_map.py` paints the zone map the ground shader reads, and
`assets/shaders/water.gdshader` draws the sea.

## How the map is built

`scenes/world.tscn` holds one `WorldBuilder` node. It builds everything in
`_ready()` and returns counts for the debug panel:

- `scripts/world/world_builder.gd` — ground, sea, roads, mountains, street
  furniture, and the zone builders.
- `scripts/world/world_geo.gd` — batches every box, quad and cylinder into one
  mesh per material and 120 m chunk. Thousands of small pieces become a few
  draw calls.
- `scripts/world/world_materials.gd` — one shared material per surface.
- `scripts/world/building_kit.gd` — walls with window openings, doors, floor
  slabs, stairs, railings and furniture.
- `scripts/world/city_builder.gd`, `suburb_builder.gd`, `forest_builder.gd`,
  `beach_builder.gd`, `nature_kit.gd` — one builder per zone.

Current build report, from the headless probe
(`tools/probe_world.tscn`, Godot 4.7.2, no GPU):

```text
World triangles: roads 1450, city 482236, suburb 87108, forest 104826,
                 beach 21994, rest 14344
World: 711958 triangles, 955 batched meshes
city  {towers 18, floors 154, units 272}
suburb{houses 14}
forest{trees 260, grass 1359, rocks 69}
beach {kiosks 4, toilets 3, umbrellas 20, palms 21}
```

The build takes about 4 s headless. The whole map is 712k triangles, so
frustum culling has to do its job on the phone: the design budget in
`DESIGN.md` (≤ 300k triangles, ≤ 350 draw calls) is a **per-frame** budget and
has not been measured yet, because this VM has no GPU.

## Interiors

Every tower has an enterable lobby on the ground floor, a corridor per floor,
two apartments per floor, a stair core the player can climb and a roof with AC
units, a water tank and an antenna. An apartment has a hallway, a kitchen run,
a living room with sofa, table, TV, chairs and rug, a bedroom with bed and
wardrobe, and a bathroom with toilet, sink and shower.

The stair core is a real, walkable switchback: a 1.1 m walkway along the
corridor wall, a landing at each end of the shaft, and one straight flight per
floor that changes direction every level. The steps are drawn as steps and
collide as one ramp, because a capsule walks up a ramp.

Houses are one storey with a hallway, living room, kitchen, two bedrooms, a
bathroom, a pitched roof, a garage, a fenced garden with flowers, a patio and a
shed. Kiosks and toilets on the beach are enterable too, with counters, fridges,
crates, stalls and sinks.

## Who lives where (NPC pass, not coded yet)

The apartments are placeholders today: no characters are spawned. When the NPC
pass starts, every apartment gets one household type:

- single man (bachelor)
- single woman (bachelor)
- married couple
- group of friends sharing the flat

Clothing is planned per zone, not per person:

| Zone | Planned look |
|---|---|
| City | suits, office wear, casual street clothes |
| Detached houses | the most revealing everyday clothes |
| Forest | open, light outdoor clothes |
| Beach / sea | men in shorts, women in bikinis |

This table is the note the design asked for. It is data for the later NPC
work; there is no clothing or NPC code in this change.

## Ground and textures

The ground is one `GroundPatch` over the whole map with the same four Poly
Haven sets as before, and a new 1200 × 1200 zone map
(`assets/textures/zones/world_zones.png`): R grass, G sand, B dirt, A gravel.

All other surfaces use `assets/textures/world/`:

- `tools/gen_world_textures.py` makes wood, roof tiles, stucco, painted wall,
  floor tiles, bark, awning canvas, concrete, plus four alpha maps (leaves,
  pine needles, tall grass, palm fronds) and a normal map for each surface.
  Every texture is tileable and deterministic.
- `facade_concrete.png`, `facade_glass.png` and `facade_brick.png` came from the
  image tool and are described in `THIRD_PARTY.md`.
- `tools/set_texture_imports.sh` sets VRAM compression, mipmaps and normal-map
  import. The four foliage maps stay lossless so the alpha cut-out stays clean.

To rebuild after a change:

```bash
python3 tools/gen_world_textures.py
python3 tools/gen_world_zone_map.py
tools/set_texture_imports.sh
godot --headless --path . --editor --quit
godot --headless --path . tools/probe_world.tscn --quit-after 2
```

## Water and swimming

`WorldBuilder` adds an `Area3D` in the `water` group over the sea.
`SandboxPlayer` floats inside it: buoyancy holds the player near the surface and
gravity is off. The sea floor slopes from the sand to −1.7 m. A swim animation
and an oxygen rule are part of the character pass, not this one.

## What is not checked

- No GPU in this VM. The map was built and counted headless; it was **not
  looked at**. Colours, seams, lighting, the water shader and the stair climb
  need a run on a real machine (F5) and on the phone.
- Draw calls and frame time were not measured.
- The 712k-triangle total is above the per-frame design budget if the camera
  can see most of the map; expect to trim the city facades or add LOD after the
  first phone measurement.
