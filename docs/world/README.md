# docs/world/ — the world map

The game opens on one 1600 m × 1600 m map. It has four places in a line from
north to south, and mountains close the land sides.

| Band (Z) | Place | What is there |
|---|---|---|
| −720 … −360 | **City** | 17 towers and apartment blocks, 119 floors, 204 apartments, shops, a park with a fountain and a playground, a bus stop, street lamps, crossings, a café terrace, billboards; every tower also has drainpipes, bollards, bins and a lit sign box at the entrance |
| −360 … −110 | **Detached houses** | 26 houses with a full floor plan, gardens, fences, garages, patios, sheds, mailboxes, basketball hoops |
| −110 … 420 | **Forest** | 330 trees, 1 952 tall-grass tufts, ferns, mushrooms, 89 rocks, logs, a pond with a jetty and a boat, a lookout deck, a camp clearing, a gravel trail |
| 420 … 600 | **Beach** | Wooden promenade, 5 drink kiosks, 3 public toilets, 4 showers, 3 changing cabins, a tiki bar, a pier over the sea, 26 parasols and sun beds, 2 lifeguard towers, 2 volleyball courts, 25 palms, 14 flags |
| 600 … 800 | **Sea** | Water shader, shallow shore, swim volume, buoy line |

The mountains stand at `|x| > 680` and `z < −700`. The lower 26 m of a ridge is
walkable; above that the wall is steeper than the player's 45° floor angle, so
the climb stops there by geometry, not by an invisible wall.

`scripts/world/world_layout.gd` is the single source for these numbers.
`tools/gen_world_zone_map.py` paints the zone map the ground shader reads, and
`assets/shaders/water.gdshader` draws the sea. Sky, sun, fog and the sea
reflection are in `scripts/world/world_environment.gd`; see
[`LOOK.md`](LOOK.md) for the full look list and the Mobile limits.

## How the map is built

`scenes/world.tscn` holds one `WorldBuilder` node. It builds everything in
`_ready()` and returns counts for the debug panel:

- `scripts/world/world_builder.gd` — ground, sea, roads, park, mountains,
  street furniture and the zone builders.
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
World triangles: roads 1598, city 370414, suburb 191944, forest 152152,
                 beach 32796, rest 16696
World: 765600 triangles, 1941 batched meshes
city  {towers 17, floors 119, units 204}
suburb{houses 26}
forest{trees 330, grass 1952, rocks 89}
beach {kiosks 5, toilets 3, umbrellas 26, palms 25}
npcs  {walkers 31, tenants 16,
       by_zone {city 10, suburb 6, forest 5, beach 10}}
```

The static map is 766k triangles in 2 090 chunk meshes; with the NPC crowd at
LOW it is 929k. The build takes 3.8 s headless at LOW (city 1.7 s, houses 0.7 s,
forest 0.7 s).

## Chunks, quality and budget

- `WorldGeo` makes one mesh per material and per 120 m chunk. A floor longer
  than a chunk (a road, the promenade, a sidewalk) is cut into chunk-sized
  tiles, so no single mesh spans the map and blocks frustum culling.
- `scripts/world/world_detail.gd` sets the quality: chunk draw distance
  (LOW 300 m, MEDIUM 480 m, HIGH unlimited), sun shadow distance (70/110/140 m)
  and NPC density (1/2, 3/4, all). Android starts on LOW, desktop on HIGH; the
  settings screen has a "Dünya kalitesi" picker.
- Distant chunk meshes get `visibility_range_end`, so the phone drops them.
  There are no `MultiMesh` nodes yet: the batching already gives one draw call
  per material and chunk.
- The world is **not baked**. It is still built at startup. Baking it into
  packed chunk scenes and loading them with `ResourceLoader` is not done,
  because the measured build (3.8 s) is under the 5 s budget; it waits for a
  real phone measurement.
- Interiors are **not** loaded on demand. Every apartment and house room is
  part of the same city or house chunk mesh and draws whenever that chunk is in
  range. The distance cull keeps them cheap; a door-based load is future work.
- `tools/check.sh` runs `tools/world_stats.tscn -- --check`, which fails the gate
  when the LOW worst frame is over 250k triangles or 400 draw calls (main view
  plus shadow pass), or the average of three LOW builds is over 6 s (5 s + 20 %).
- The static world can be baked into `baked/` and loaded threaded behind a
  loading screen. See [`LOADING.md`](LOADING.md). A fresh checkout without the
  bake files builds on the main thread, as before.

Measured estimate at LOW, from `docs/world/STATS.md` (main view + shadow pass):

| Camera place | Main triangles | Main calls | Shadow triangles | Shadow calls | Both |
|---|---:|---:|---:|---:|---:|
| City centre | 14 708 | 19 | 24 616 | 40 | 39 324 tris, 59 calls |
| Forest | 2 478 | 17 | 13 960 | 46 | 16 438 tris, 63 calls |
| Beach | 518 | 7 | 5 740 | 36 | 6 258 tris, 43 calls |

These are counted without a GPU: the camera frustum is real, but fill rate,
overdraw, texture memory and the real frame time are not measured. The full
table for all three levels is in `docs/world/STATS.md`.

## NPCs

The people on the map are modular MPFB2 characters, not boxes:
`assets/characters/wardrobe/body_*` (four body types, 53-bone skeleton, about
9.6k triangles with the face parts) and real clothes from
`resources/wardrobe_catalog.tres`. The old `npc_man_*` files remain for the
older screenshots but the crowd no longer loads them.

- `scripts/npc/npc_population.gd` spawns the crowd: 31 walkers on routes and
  16 tenants in apartments.
- `scripts/npc/npc_routes.gd` holds the routes: the avenue and two cross
  streets in the city, both verges of the suburb street, the forest trail, the
  promenade and two lines on the wet sand. Every point is on a walkable strip,
  because NPCs have no physics body.
- `scripts/npc/npc_outfit.gd` picks garment ids from the wardrobe catalog by
  zone: suits and shirts in the city, casual tops and shorts in the houses,
  shorts and light tops at the beach, trousers and tops in the forest. The seed
  picks the body, skin tone, hair, clothes, colour and pattern.
- `scripts/npc/npc_character.gd` walks, pauses and looks around with the same
  retargeted Quaternius clips the player uses. The crowd uses the garment LOD1
  meshes and the shared fabric atlas material. `CrowdMerge` joins the five
garments into one skinned surface with the tint and the tile in the vertex
data: 6 skinned meshes and 6.4–6.5 draw calls per person, down from 10.5. The
exact crowd numbers are in `docs/world/STATS.md`.

Each person hides and stops moving when the player is more than 130 m away
(45 m for tenants, who stay in their flat). That keeps the draw-call cost of a
crowd near the player only.

Households in the apartments follow the design note: a single man, a single
woman, a married couple or a group of friends. Only every 18th apartment is
filled today (16 people), so the node and draw-call count stays low; the rest
wait for the door-opening pass.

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

A house has a real floor plan: a 2.2 m hallway from the front door, a living
room with sofa, coffee table and TV, a kitchen with a dining table and four
chairs, two bedrooms with beds and wardrobes, a bathroom, a storage room with
shelves and a washing machine, a ceiling with lights in every room, and open
door leaves at the interior doors. Outside: a pitched roof, a garage, a fenced
garden with flowers, a patio, a shed, a dog house, a mailbox and — on some
plots — a basketball hoop and a tricycle.

Kiosks, toilets, changing cabins, the tiki bar and the pier are enterable too,
with counters, fridges, crates, stalls, sinks and benches.

## Ground and textures

The ground is one `GroundPatch` over the whole map with the same four Poly
Haven sets as before, and a 1600 × 1600 zone map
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
  looked at**. Colours, seams, lighting, the water shader, the stair climb, the
  tree crowns and the NPC bodies and clothes need a run on a real machine (F5)
  and on the phone. The new sky clouds, caustics, planar reflection, soft
  shadows, Fresnel rim and ACES grade are equally unseen; see
  [`LOOK.md`](LOOK.md) for the per-effect check list.
- Draw calls and frame time were not measured on a device. The CPU-side
  estimate is in `docs/world/STATS.md`; `docs/world/CHECKS.md` holds the
  headless mesh, material, floor and spawn checks.
- The NPC walk cycle and the clothes were checked by numbers only: the crowd
  builds, every garment is inside its triangle budget and every person has an
  outfit. Whether the clothes fit and the walk reads right needs eyes on the
  screen. See `docs/characters/WARDROBE.md`.
- NPCs have no physics body and no collision with the player. The routes are
  laid on sidewalks and paths, so they should not walk into a wall.
- The 766k-triangle total is above the per-frame design budget if the camera
  can see most of the map; expect to trim the city facades or add LOD after the
  first phone measurement.
- [`DENSITY.md`](DENSITY.md): what stands in each 100 m cell and the heat map.

## Density pass

The forest floor is a meadow of ground plants drawn with one MultiMesh per
160 m cell (`scripts/world/plant_field.gd`), about 400 plants per hectare over
27 000 instances. The cells carry the `Batch_` name, so the bake puts them in
the chunk scenes and the loader culls them like any other chunk. A plant casts
no shadow.

The crowd follows the same rule as the meadow: a person is about 24 000
triangles, so at LOW and MEDIUM a person is drawn but not put into the sun's
shadow map (`WorldDetail.npc_cast_shadow`). The walkers on the main avenue
start at their distance along the route, not at a route corner, so 100 m of
street carries 5 - 8 people at LOW.

`tools/density_report.gd` builds the map twice in one process, with and without
`WorldBuilder.density_baseline`, and writes the before and after into
[`DENSITY.md`](DENSITY.md).
