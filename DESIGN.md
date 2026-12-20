# DESIGN.md — Payback-style sandbox on Godot 4.7

## 1. Vision

A small, dense 3D crime sandbox in the spirit of *Payback 2*: one city block
first, then a district. The player walks, steals cars, drives, and completes
one short mission. Low-end Android hardware is the target, so the city is built
from modular kit pieces, not from one big mesh. Android APK is the shipping
target; desktop is the development target.

Non-goals for now: multiplayer, open ocean of content, photo-real rendering,
console builds.

## 2. Camera — recommendation

**Default: third-person chase camera.** It sells car scale, shows the road
ahead, and fits a small phone screen better than an angled top-down view.

- `SpringArm3D` (length 5.5 m, height 2.2 m, collision mask on the world) on a
  pivot behind the player or car. `Camera3D` at the spring's end.
- Two presets, blended in 0.25 s: `ON_FOOT` (5.5 m back, 2.2 m up, FOV 65) and
  `DRIVING` (7.5 m back, 3.0 m up, FOV 70). Faster vehicles add up to +1.5 m of
  distance with speed.
- A separate **top-down** mode (camera at 45 m, straight down, orthographic-ish
  FOV 40) stays available for debugging city layout and for a future minimap
  style. Keep it as an inspector toggle, not a second game mode.
- No camera add-on yet. If the on-foot/driving blend and the speed zoom are not
  enough, evaluate `ramokz/phantom-camera` (MIT) at Phase 2.

## 3. Vehicle physics — recommendation

Use **`VehicleBody3D` first, and treat it as the shipping choice** until a
measurement says otherwise.

| Approach | Good | Bad |
|---|---|---|
| `VehicleBody3D` + `VehicleWheel3D` | Built into Godot, stable on 60 Hz, easy arcade tuning (engine force, brake, steering, suspension) | Wheel physics is simplified; no tyre slip curve |
| `RigidBody3D` + custom raycast suspension | Full control of tyre model, easy to fake arcade grip | Every stability fix is yours; more CPU and more tuning time |
| `CharacterBody3D` driving math (used by the `malvern-gta-game` reference) | Cheapest, very stable on weak hardware, no jitter | Not real physics, collisions look arcade |

Plan:

1. Phase 1 ships `VehicleBody3D` with one `VehicleWheel3D` per wheel, tuned in an
   arcade direction (high engine force, strong linear/angular damping, low
   center of mass via a `CollisionShape3D` offset).
2. Keep the vehicle behind one script interface (`drive_input`, `speed`,
   `steer`, `handbrake`) so a raycast model can replace it later without
   touching the rest of the game.
3. Use `DAShoe1/Godot-Easy-Vehicle-Physics` (MIT) as the **main reference** for
   arcade vs simcade settings and for the raycast variant. Read it, do not copy.
4. `Dechode/Godot-Advanced-Vehicle` (MIT) is the reference for a more realistic
   tyre/transmission model, if the arcade model feels too floaty at Phase 3.

## 4. Performance budget

| Item | Budget |
|---|---|
| Draw calls / frame | ≤ 350 |
| Triangles / frame | ≤ 300k |
| Unique materials per city block | ≤ 25 |
| Nodes in main scene | ≤ 3000 |
| Physics bodies awake | ≤ 60 |
| Shadow-casting lights | 1 directional + 2 |
| Texture memory | ≤ 150 MB |
| Target frame time | ≤ 16.6 ms at 60 FPS on a 4 GB-RAM, Mali-G52-class phone |

Rules that protect the budget:

- City geometry from kit pieces + `MultiMesh` for repeats; merge static blocks
  with `MeshInstance3D` + shared materials, or a `GridMap` for the ground grid.
- Renderer Mobile; MSAA 2x at most, no SSAO/SSR/GI, one directional light with a
  120 m shadow distance.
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

### Phase 2 — Weapons, damage, ragdoll, enemies

Hitscan weapon, health (`scripts/player_stats.gd` grows into a component),
`PhysicalBone3D` ragdolls, 2–3 enemy types with `limboai` or a hand-written
state machine, first wanted level (1 star).

### Phase 3 — Traffic, pedestrians, wanted, minimap

Traffic on a waypoint loop or the road generator's lane agents, pedestrians with
`NavigationAgent3D`, wanted level 1–5 with decay and police response, minimap
via `SubViewport`, wanted-level state machine reading `WantedSystem` patterns
from the reference repos.

### Phase 4 — Audio, FX, day/night, Android optimisation

Engine/tyre/horn audio, impact FX, `Sky3D` day/night, draw-call and shader
optimisation pass, texture streaming, APK size pass, phone profiling.

## 7. Findings from the reference repos (design input)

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
