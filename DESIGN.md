# DESIGN.md — Payback-style sandbox on Godot 4.7

## 1. Vision

A small, dense 3D crime sandbox in the spirit of *Payback 2*: one city block
first, then a district. The player walks, steals cars, drives, and completes
one short mission.

The map is now one 1600 m square with four places in a line: city (north),
detached houses, forest, then beach and sea. Mountains close the land sides.
The player can walk into every tower, apartment, house, kiosk, cabin and toilet,
and the streets and paths carry NPCs built from the MPFB2 models. See
`docs/world/README.md` for the layout, the box counts and the open
measurements. Low-end Android hardware is the target, so the city is built
from modular kit pieces, not from one big mesh. Android APK is the shipping
target; desktop is the development target.

Non-goals for now: multiplayer, open ocean of content, photo-real rendering,
console builds.

## 2. Camera — decided: fixed-angle top-down

**Decision (Phase 1): one `Camera3D` that looks down at a steep angle and follows
either the player or the driven car. No `SpringArm3D`, no third-person chase
camera.** The high angle keeps the phone GPU cheap, shows enough of the street
to drive, and gives the Payback-like readable view. The player can turn the
view; the angle only changes when they ask for it.

- Rig: `Node3D` "CameraRig" with `scripts/top_down_camera.gd`; child `Camera3D`
  on a sphere around the rig, looking at the rig origin. Defaults: 62° down,
  18 m away. The rig never turns on its own: it only lerps its position to the
  target, and the camera orbits with the player's yaw and pitch.
- Camera input: drag on empty screen on the phone, two fingers to pinch-zoom;
  right mouse drag, mouse wheel and Q/E on desktop. Pitch is clamped to
  35°–80°. All numbers live in `resources/camera_tuning.tres`; the settings
  screen scales the drag speed through `Settings.camera_sensitivity`.
- The camera ignores a drag that starts on the HUD: `TouchControls` publishes
  its control rectangles for this (`blocks_point`).
- Follow target: the player on foot, the driven vehicle while driving. The rig
  reads it from the `player` group and `SandboxPlayer.current_vehicle`, so no
  scene wiring is needed.
- Smoothing: `follow_smoothing = 10.0` (exponential lerp per frame). No speed
  zoom, no FOV change.
- No occlusion handling yet. If a tall building hides the car, raise
  `offset.y`. A second camera for a minimap comes in Phase 3 (`SubViewport`).
- No camera add-on. `ramokz/phantom-camera` is not needed for a fixed angle.

## 3. Vehicle physics — decided: `RigidBody3D` + `RayCast3D` suspension

**Decision (Phase 1): `RigidBody3D` with our own `RayCast3D` suspension. Do not
use `VehicleBody3D`/`VehicleWheel3D`.** One ray per wheel, a spring plus damper
force at the contact point, arcade lateral grip, and a force-based motor. The
reference for the shape of the math is `DAShoe1/Godot-Easy-Vehicle-Physics`
(MIT): its raycast wheel loop and its arcade tuning values. Read it, do not copy
it. `Dechode/Godot-Advanced-Vehicle` (MIT) is the heavier tyre/slip model, kept
for Phase 3 if the arcade feel is too floaty.

Implementation notes:

- `scripts/raycast_wheel.gd` (`RaycastWheel extends RayCast3D`): ray length =
  spring rest 0.35 m + wheel radius 0.34 m; suspension force =
  `stiffness * compression - damping * wheel_vertical_velocity`, clamped to zero
  at full droop, plus a bump stop near full compression. Force is applied at the
  contact point, which gives weight transfer for free.
- `scripts/raycast_vehicle.gd` (`RaycastVehicle extends RigidBody3D`): throttle,
  steer, brake and handbrake are public properties, so input can come from the
  keyboard, from touch, or from a script. `speed` is the signed forward speed.
- Arcade tuning: all-wheel drive, lateral velocity is damped hard per contact
  point, steering angle shrinks with speed, low centre of mass (`y = -0.25`).
- Public interface for the rest of the game: `throttle`, `steer`, `handbrake`,
  `speed`, `input_enabled`, `set_driver()` / `release_driver()`.

### Physics tick rate (60 vs 120 Hz)

`physics/common/physics_ticks_per_second` is a project setting, default **60**.
To test 120 Hz, change that one number in Project Settings → Physics → Common;
the vehicle reads it only through `_physics_process`, so no code changes.
Measure before changing it permanently:

- Cost: `Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)` and
  `Engine.get_frames_per_second()` in the debug overlay.
- 120 Hz doubles the suspension ray count and Jolt solve steps. A 4-wheel car is
  4 rays per tick, so 8 rays per 60 Hz frame at 120 Hz. Watch the physics time
  on the phone; keep 60 Hz if the physics budget (≤ 4 ms) is exceeded.
- `physics/common/max_physics_steps_per_frame` stays at 8 so a slow phone drops
  simulation speed instead of freezing.

## 4. Performance budget

| Item | Budget |
|---|---|
| Draw calls / frame | ≤ 350 (gate: 400 including the shadow pass) |
| Triangles / frame | ≤ 300k (gate: 250k at LOW, both passes) |
| Unique materials per city block | ≤ 25 |
| Nodes in main scene | ≤ 3000 |
| Physics bodies awake | ≤ 60 |
| Shadow-casting lights | 1 directional + 2 |
| Texture memory | ≤ 150 MB |
| Target frame time | ≤ 16.6 ms at 60 FPS on a 4 GB-RAM, Mali-G52-class phone |
| Baked cold start | ≤ 3 s at LOW on this VM (phone measured later) |
| Runtime world build (gate) | average of 3 LOW runs ≤ 6 s (5 s + 20 %) |

Measured estimate (no GPU, `tools/world_stats.gd`): the top-down camera sees
only a small ground patch, so the visible frame at LOW is far under the budget.
The shadow pass costs more than the main view.

| Frame at LOW | City centre | Forest | Beach |
|---|---:|---:|---:|
| Main view triangles | 14 708 | 2 478 | 518 |
| Main view draw calls | 19 | 17 | 7 |
| Shadow pass triangles | 24 616 | 13 960 | 5 740 |
| Shadow pass draw calls | 40 | 46 | 36 |
| Worst frame (both passes) | 39 324 tris, 63 calls | | |

The whole map is 929k triangles at LOW, but only the 120 m chunks near the
camera draw. World quality (`scripts/world/world_detail.gd`) sets the chunk
draw distance (LOW 300 m, MEDIUM 480 m, HIGH unlimited), the sun shadow
distance (70/110/140 m) and the NPC density (1/2, 3/4, all). Android starts on
LOW, desktop on HIGH, and the player can change it on the settings screen.

Rules that protect the budget:

- City geometry from kit pieces + `MultiMesh` for repeats; merge static blocks
  with `MeshInstance3D` + shared materials, or a `GridMap` for the ground grid.
- Renderer Mobile; MSAA 2x at most, no SSR/GI, one directional light with a
  soft shadow (70/110/140 m by quality). AO comes from the ORM texture maps;
  SSAO is enabled only when the renderer is Forward+ or Compatibility, because
  the Mobile renderer rejects it. See `docs/world/LOOK.md`.
- Ground: two `GroundPatch` meshes (terrain, road overlay), one spatial shader,
  4 texture-array layers each. The arrays are imported WebP strips (albedo and
  ORM lossy, normal and height lossless) turned into VRAM-compressed
  `CompressedTexture2DArray` files (ETC2 on Android), so both patches hold
  ≈ 16 MiB instead of ≈ 80 MiB. Quality levels
  live in `scripts/terrain/ground_quality.gd`: Android defaults to LOW
  (2 layers, no height, no anti tiling, 6 samples), desktop to HIGH (4 layers,
  16 samples). The player can change it on the settings screen. Decals are
  capped at 8 per mesh in the Mobile renderer; the block uses 6. See
  `docs/terrain/README.md`.
- The world map is procedural: `scenes/world.tscn` holds a `WorldBuilder` that
  batches all geometry into one mesh per material and 120 m chunk
  (`scripts/world/`). The headless build is 766k triangles and 1 941 meshes for
  the whole map; the per-frame numbers are not measured yet. Trim city facades
  or add LOD if the phone sees too much.
- NPCs: 31 walkers on routes plus 16 tenants in flats, `scripts/npc/`. They
  have no physics body, hide beyond 130 m (45 m for tenants) and cost 6
  skinned meshes and 6.4–6.5 draw calls each: the five garments are merged into
  one surface with the tint baked into the vertex colour.
- Traffic and pedestrians: `CharacterBody3D` math, not `VehicleBody3D`, when
  there are more than 6 of them on screen.
- LOD and cull distance for props before Phase 3; measure on the phone, not on
  the desktop.

## 5. Add-ons and when to install them

| Add-on | Phase | Notes |
|---|---|---|
| bitwes/Gut 9.7.1 | **now (done)** | Tests. MIT, `godot_4_7` branch. |
| gdtoolkit 4.8.0 (gdlint/gdformat) | **now (done)** | Lint + format, pre-commit hook. |
| Coding-Solo/godot-mcp | **now (done)** | Editor control from an agent. |
| ahujasid/blender-mcp (`mcp-for-blender`) | **now (done)** | Blender bridge. GPL-3.0: dev tool only, never shipped. |
| TheDuckCow/godot-road-generator 0.9.3 | **trial branch done, decision open** | Loads on 4.7.2. Segment build is editor-driven; needs a real demo-scene trial before we commit to it. If it is too heavy for a small block: Kenney tiles + `GridMap`. |
| MarcoFazioRandom/Virtual-Joystick-Godot | **not installed: conflict** | Its `class_name VirtualJoystick` clashes with the **native** `VirtualJoystick` node added in Godot 4.7 (`Parse Error: Class "VirtualJoystick" hides a native class`). Use the built-in node; re-test the add-on only if the built-in lacks a needed option. |
| limbonaut/limboai | **Phase 2–3** | Behaviour trees + state machines for police, pedestrians, traffic, enemies. MIT. GDExtension build supports Android; tasks can be written in GDScript. |
| TokisanGames/Sky3D | **Phase 4** | Day/night cycle. Supports Mobile and Compatibility renderers. |
| ramokz/phantom-camera | **optional, Phase 2+** | Only if the simple `SpringArm3D` rig is not enough for on-foot/driving transitions. MIT. |

Built-ins we will **not** replace with add-ons:

- Ragdoll → `PhysicalBone3D` + `PhysicalBoneSimulator3D`.
- Minimap → `SubViewport` + a second `Camera3D`.
- Repeating props (lamps, bins, trees) → `MultiMesh`.
- Pathfinding → `NavigationServer3D`, `NavigationRegion3D`, `NavigationAgent3D`.
- Touch joystick → native `VirtualJoystick` node (Godot 4.7).

### Forked MCP servers — evaluate later, do not install now

Recorded per the setup request:

| Fork | License | Godot | Why not now |
|---|---|---|---|
| `shin2344234/godot-mcp` | check before use | 4.7+ | Live run, screenshots and profiler tools are useful for Phase-2 QA. 150+ tools overload a small model's context. |
| `tugcantopaloglu/godot-mcp` | check before use | 4.x | Same reason: too many tools for Phase 1. |
| `yanhuifair/Godot-MCP` | **AGPL-3.0** | 4.x | AGPL affects anything we link or distribute around it. Evaluate for QA only in Phase 2, never ship it. |

## 6. Roadmap

### Phase 1 — Drivable block

One city block, one car, one character, get in / get out, one delivery mission,
touch controls, Android export that runs.

Exit criteria: 60 FPS on the test phone in the block, a full mission loop
(start → steal a car → drive → deliver → reward), GUT tests green, APK installs.

Done: the block is replaced by the four-zone world map
(`docs/world/README.md`). Draw calls and frame time across the map are still
open; the phone measurement decides how much of the city needs LOD.

### Phase 2 — Weapons, damage, ragdoll, enemies

Hitscan weapon, health (`scripts/player_stats.gd` grows into a component),
`PhysicalBone3D` ragdolls, 2–3 enemy types with `limboai` or a hand-written
state machine, first wanted level (1 star).

### Phase 3 — Traffic, pedestrians, wanted, minimap

Traffic on a waypoint loop or the road generator's lane agents, pedestrians on
`NavigationAgent3D` paths (the first walkers exist today on fixed routes, see
`docs/world/README.md`), wanted level 1–5 with decay and police response,
minimap via `SubViewport`, wanted-level state machine reading `WantedSystem`
patterns from the reference repos.

### Phase 4 — Audio, FX, day/night, Android optimisation

Engine/tyre/horn audio, impact FX, `Sky3D` day/night, draw-call and shader
optimisation pass, texture streaming, APK size pass, phone profiling.

## 7. Menus and the opening flow

Scene order: `scenes/splash.tscn` → `scenes/menu/main_menu.tscn` → save slots
→ world creation → `scenes/main.tscn`. A full slot loads that world and opens
the playable block; a newly created world opens it at once.
`SaveManager.enter_slot` marks the running world and `active_record()` returns
its save. `--dev-start` and F6 still skip the menus.

- Autoloads: `SceneTransition` (the only scene changer, glitch cover shader),
  `SaveManager` (`user://saves/slot_N.json`, versioned, temp file + rename),
  `Settings` (`user://settings.cfg`: volumes, camera sensitivity, ground
  quality).
- Every screen is a `Control` under `MenuScreen`, anchored inside a
  `SafeAreaContainer`. Buttons are 64–96 px tall and take keyboard/gamepad
  focus. `TouchScreenButton`/`VirtualJoystick` in the game HUD are `Node2D`, so
  the HUD keeps code layout from the safe rect; the menus use anchors.
- Main menu: 3D set (black wall with irregular holes, additive fake light
  shafts, 24 dust particles, two shadowless spot lights, one character) with a
  `CanvasLayer` UI on top. Display font: Rubik Glitch (SIL OFL 1.1), one path
  constant in `scripts/ui/menu_fonts.gd`.
- Renderer budget: Mobile, no glow, no shadows in the menu. Volumetric fog is
  Forward+ only; the menu fakes shafts with additive quads. The menu uses the
  same ACES tone mapping as the world. Shaders are one pass with no loops:
  splash title, transition cover, glitch panel, light shaft.

## 8. Characters — decided: MPFB2 base mesh, one shared skeleton

**Decision: every human body comes from the MPFB2 (MakeHuman) base mesh,
driven by a JSON file. Nobody models a body from primitives.** The old menu
placeholder (capsule body, sphere head) was the reason the character read as a
child. It stays only as a fallback for a checkout without the GLB.

- Pipeline: `tools/blender/build_character.py` reads `characters/<name>.json`
  (macro sliders, extra targets, skin, hair, rig, texture limit, LOD budgets),
  builds the body, adds the MPFB `game_engine` rig, skin, eyes, eyebrows,
  eyelashes, hair, brief and the `Blink` shape key, then writes
  `<name>_high.glb`, `<name>_game.glb`, `<name>_lod1.glb`, `<name>_lod2.glb`
  and `report.json`. Same JSON in, same character out.
- Skeleton: MPFB `game_engine`, 53 bones, A-pose, same for hero and NPCs. Bone
  names stay untouched; `assets/characters/humanoid_bone_map.tres` maps them to
  `SkeletonProfileHumanoid` for retargeting.
- Animation: Quaternius Universal Animation Library Standard (CC0) clips
  `Idle`, `Walk`, `Jog_Fwd`, `Sprint`, `Sitting_Idle`, `Idle_Talking` and
  `Interact`, rebased from the Quaternius rest to the MPFB rest through the two
  BoneMaps (`tools/retarget_animations.gd`). No walk cycle is written in bone
  code. Player: `AnimationTree` with one `BlendSpace1D` on speed. Menu: plain
  player at 80 %, slow ±1.6° sway, blink by shape key. NPCs: plain player, walk
  speed follows the route speed, pose advances at 4 Hz past 45 m. The free set
  has no scratch clip, so the menu gesture is `Interact`.
- Player on foot: `resources/character_tuning.tres` holds walk 5 m/s at
  6 m/s², sprint 8 m/s at 4 m/s², stop at 9 m/s², turn 14 rad/s falling to
  6 rad/s at full speed. That is 0.83 s to walking speed and 1.39 m to stop from
  5 m/s; `test/test_character_tuning.gd` measures both. The hero mesh
  (`hero_game.glb`) is the visible player, with the blend tree on its speed.
- Blink: MPFB eye closure targets averaged into one shape key. It survives the
  triangle trim by copying vertex offsets to the nearest decimated vertices.
  No eyelid bones, no eyelid geometry, so the shape key is the only blink.
- Materials: MPFB `GAMEENGINE` material (texture + normal), never `ENHANCED_SSS`:
  subsurface scattering is too expensive on the Mobile renderer. Body and face
  textures are capped at 1K for the hero and 512 for NPCs before export.
- Triangle budgets: hero high 30k, LOD0 12k, LOD1 5k, LOD2 1.5k; NPC LOD0 6k,
  LOD1 2.5k, LOD2 800. All are measured in `report.json` and asserted in
  `test/test_characters.gd`. The hero brief is outside the body budget (4 352
  triangles), so the file carries 34 352.
- Underwear: a separate object with its own material, cut from a copy of the
  hip region and shrink-wrapped to the body. Since this round it copies the
  body's skin weights and follows the rig; before that it stayed behind when
  the body moved. `region_arms`, `region_torso` and
  `region_legs` vertex groups stay in the `.blend` for the clothes pass; glTF
  does not carry free vertex groups, so in game the clothes hide skin by being
  opaque and offset.
- Mobile: one material per body part, no SSS, no shadows in the menu. Hair is a
  solid mesh, so alpha-clip is not needed yet; if hair cards replace it, one
  alpha-clip material with `alpha_scissor_threshold` is the plan.
- Done since: the modular wardrobe. Four MPFB bodies, 18 real garments from
  the CC0 MakeHuman packs, a tintable fabric library, a catalog with colour and
  pattern variants, a live customization screen and the character profile
  (`docs/characters/WARDROBE.md`). A garment hides the skin under it with the
  body region shader, and the crowd uses one cloth material and one fabric
  atlas. The old cylinder clothing in `scripts/npc/npc_outfit.gd` is gone.
- Open: shared skin and face atlas for the crowd (each person still has its own
  body, eye, brow, lash and hair textures). The garments are merged into one
  skinned surface with the tint in the vertex colour, so a person costs 6
  meshes and 6.4–6.5 draw calls, down from 10.5. The LOW cold build is about
  5.0 s, just inside the 5 s goal. See `docs/world/LOOK.md` for the light and
  effects and `docs/world/STATS.md` for the numbers.

## 9. Findings from the reference repos (design input)

- **Wanted level** is simplest as a float "heat" 0–100 remapped to stars at
  thresholds (Sandbox uses 10/35/70 for 3 stars; GTA-mini uses 5 stars and a
  per-crime point table with a "witnessed" multiplier). Adopt: a crime table
  (`crime_id → points, witnessed_multiplier`), a cooldown against double
  counting, and decay only when police do **not** see the player.
- **Entering a vehicle**: find the nearest enterable vehicle within ~4.6 m, eject
  the driver if the car is occupied, lock the player controller, hide the player
  mesh, hand input to the vehicle. GTA-mini uses exactly this shape
  (`_nearest_enterable`, `_enter_vehicle`, `eject_driver`).
- **Exiting** is refused while moving: GTA-mini blocks exit above 6 m/s (and
  aircraft above 8 m/s or 3.5 m height). Adopt the same guard and show a HUD
  prompt.
- **Traffic waypoints**: a closed loop of ~30 m-spaced `Vector3` points per road
  loop, arrival distance ~6 m, "follow the car ahead" bands (match speed at
  12 m, stop at 8.5 m), a 2 s stun after a collision, and a 3 s stuck timer that
  skips a waypoint. That is the whole traffic AI we need at Phase 3.
- **Road graph**: a grid of intersections at 40 m spacing with `AStar2D` for
  routing gives a city that pathfinds without hand-placed nodes. `GridMap` or
  kit tiles provide the visuals.
