# Loading the world — bake, threaded load and streaming

The world used to be built on the main thread at startup: 4.5–5.6 s of frozen
screen at LOW. This page describes the baked path and its limits.

## What is baked

`tools/bake_world.gd` builds the world once with the fixed seed
`20261223`, then writes:

| Output | Contents |
|---|---|
| `baked/core.scn` | ground, sea and swim zone, mountain bodies, every collision body, park and street furniture that is not part of a batch mesh |
| `baked/chunks/chunk_X_Z.scn` | one 120 m cell of batched meshes (`WorldGeo` surface per material) |
| `baked/manifest.json` | seed, chunk list, counts (meshes, triangles, bodies), apartments, byte size |

The crowd is **not** baked: it must animate and is cheap to rebuild. The sky,
sun, fog and the water reflection are **not** baked either, because a
`SubViewport` and a `ViewportTexture` cannot be saved in a scene; the loader
rebuilds them before the first chunk.

Bake output: **196 chunk scenes, 50.8 MB on disk (48.5 MiB), 2 090 meshes,
766 288 triangles, 65 collision objects**. That is over the 50 MB commit
limit, so `baked/` is in `.gitignore`. `tools/check.sh`, `tools/export_android.sh`
and the bake scene regenerate it; a fresh checkout plays from the runtime
build.

Rebuild after a world change:

```bash
godot --headless --path . tools/bake_world.tscn
godot --headless --path . tools/bake_world.tscn -- --verify --out=user://bake_check
```

`--verify` reloads every baked scene and compares meshes, triangles and
collision objects with the runtime build. Last result: **equal**.

## The threaded load

`WorldBuilder` looks for `res://baked/core.scn`. When it exists and
`use_baked` is true (the default):

1. `WorldEnvironmentRig` builds the sky and the sun, and `WorldLoadScreen`
   covers the screen with the menu palette, a glitched title and a progress bar.
2. `BakedWorldLoader` asks for the core with
   `ResourceLoader.load_threaded_request(..., use_sub_threads=true)` and polls
   the status every frame. The main thread never blocks on the disk.
3. Chunks inside the stream radius are requested one at a time; the bar fills
   as they appear. The NPC crowd spawns after the first batch.
4. The overlay fades out.

Measured cold start on this VM, LOW, headless: **2.08 s to ready, 35 chunks,
139 frames** (`tools/baked_start.tscn`). The target was 3 s. A phone will be
slower; this number is a floor, not a promise.

Without baked files the game builds on the main thread as before and the
loading screen does not appear. That keeps a fresh checkout playable.

## Shader warm-up

Godot 4.7 on Mobile can freeze the frame where a shader variant first appears.
The city chunk brings the ground, water, skin, cloth and glass shaders at once.
`scripts/world/material_warmup.gd` draws one 64 × 64 off-screen frame with one
quad per material behind the loading screen, before the core scene is
requested. The five materials are the same shader files the world and the crowd
use; the quads exist only for that frame.

The step waits for two `frame_post_draw` signals on a phone and returns `false`
at once on a headless run, where there is no renderer. The stall itself was
**not** measured: this VM has no GPU. Check on a phone that the first city frame
does not hitch, and compare `adb logcat` before and after.

## Streaming and interiors

While the player walks, every 1.5 s the loader compares chunk centres with the
view distance (LOW 300 m, MEDIUM 480 m, HIGH unlimited) plus 120 m. It queues
new chunks and frees chunks farther than that plus 240 m.

An apartment or house interior belongs to its 120 m chunk. When the chunk is
inside the radius its walls, furniture and collision are loaded; when it is
far, the whole chunk is freed. There is **no separate door-level streaming**:
the loader does not load a flat only when the player opens its door. Splitting
interiors out of the batch meshes would need the city and suburb builders to
place interior geometry in their own chunk group.

## The build-time gate

`tools/check.sh` now runs:

- `tools/bake_world.tscn -- --verify --out=user://bake_check` — counts must
  match, exit 1 otherwise;
- `tools/baked_start.tscn` — baked cold start must stay under 3 s on this VM;
- `tools/world_stats.tscn -- --check` — three LOW builds, the average build
  time is gated at **6.0 s** (5 s + 20 %) instead of one fixed 5.00 s run, so a
  noisy VM does not flip the gate. Triangles and draw calls keep their old
  gates.

The phase timings and the average are written to `STATS.md`.

## What was seen and what was not

Seen (headless): the bake runs, the counts match exactly, all 159 tests pass,
and the baked world loads in 2.08 s with 35 chunks and the crowd spawned. The
loading screen was exercised by a test (progress and finish), not by an eye.

Not seen: the loading screen layout, the glitch title, the fade, chunk pop-in
while walking, the reflection and water after a baked load, and the crowd in a
baked world. The VM has no GPU. Check on a real device:

1. Start a new world: does the loading screen show a moving bar and a clean
   fade, with no frozen frame?
2. Walk from the city to the beach: chunks should appear before they are
   visible, with no hole in the ground. The ground itself is in the core, so
   the road may be visible before its buildings.
3. Enter a flat: interior walls and furniture are part of the chunk, so they
   are there when the chunk is loaded. Walk 400 m away and back: they unload
   and reload.
4. F3: chunk count should fall when you leave an area.
