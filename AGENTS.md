# AGENTS.md — rules for every agent and human on this repo

Read this file before you change anything. It is the short contract for the
whole project.

## Engine and language

- **Godot 4.7.x only.** Pinned: `4.7.2-stable` (`ed1daf0bf`). Do **not** upgrade
  to 4.8, and do not use the .NET build. The Android export templates must match
  the editor version.
- **GDScript, always typed.** Write `var speed: float = 0.0`,
  `func enter(car: Vehicle) -> bool:`, `Array[Node3D]`. Untyped code becomes
  untyped data on mobile and hides errors until runtime.
- **Godot 3 syntax is forbidden.** No `onready`, no `yield`, no
  `export var`, no `Spatial`/`KinematicBody`, no `instance()`. Godot 4 spellings:
  `@onready`, `await`, `@export`, `Node3D`, `CharacterBody3D`, `instantiate()`.
- **Renderer: Mobile.** The project uses `rendering_method.mobile`. Test the
  Compatibility renderer separately on the weakest Android phone; do not switch
  the main project to Compatibility without a decision in `DESIGN.md`.

## Git

- **Push `main` after every finished step.** The owner removed the old
  "no direct push to main" rule: a step is done when `tools/check.sh` passes,
  then `git push origin main`.
- Always name the branch in the push command: `git push origin <branch>`.
  Spell the name out. `git push origin main` is the normal case now.
- **Force push is forbidden.** If a push is rejected, pull and merge; never
  rewrite a published branch.
- Before every push, run `git branch --show-current` and check that the name is
  the branch you mean.
- Put a backup branch before each big step, so the owner has a way back:
  `git branch backup/pre-<step> && git push origin backup/pre-<step>`.
  Tags stay local: `git push origin <tag>` needs credentials this setup does not
  have, and a pushed tag is easy to mistake for a branch. A branch always
  reaches the remote.

## Physics

- Physics engine is **Jolt** (`physics/3d/physics_engine="Jolt Physics"`).
- Measure physics cost on the phone: run
  `Engine.get_frames_per_second()` and `Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)`
  in a debug overlay, and write the numbers into `DESIGN.md` when the scene grows.
- Physics runs at 60 Hz. Do not raise the tick rate without a measurement.

## Quality gate after every working feature

1. `gdlint scripts test` — no problems.
2. `gdformat --check scripts test` — clean.
3. `godot --headless --path . -s addons/gut/gut_cmdln.gd -gexit` — all tests pass.
4. `godot --headless --path . --editor --quit` — no script errors in the log.
5. `git commit` with a message that says *why*.

A commit that skips this gate is a bug. Put the commands in one line when you can:

```bash
gdlint scripts test && gdformat --check scripts test && \
  godot --headless --path . -s addons/gut/gut_cmdln.gd -gexit
```

`pre-commit install` is already configured (`.pre-commit-config.yaml`, local
gdtoolkit hooks). It runs gdlint and gdformat on every `.gd` file you stage.

## Add-ons

- **Ask the owner before adding any add-on.** One add-on at a time: install,
  open the project headless, commit only if the log is clean.
- Read the add-on's current README. Check the license, the last commit date and
  the supported Godot version, then write all three into `THIRD_PARTY.md`.
- **No LICENSE file means no code copy.** Read such a repo; never paste from it.
- Pin every add-on to a release tag or a commit SHA. Never track a moving branch.
- Do not put a battle-tested built-in behind an add-on:
  ragdoll → `PhysicalBone3D`, minimap → `SubViewport`, repeated props →
  `MultiMesh`, pathfinding → `NavigationServer3D`, touch joystick → the built-in
  `VirtualJoystick` node (new in 4.7).

## Budgets (hard stops for a mid-range Android phone)

| Item | Budget | Why |
|---|---|---|
| Draw calls in the visible frame | ≤ 350 | Each call is CPU time on a phone |
| Triangles in one frame | ≤ 300k | Street blocks are boxes, not sculpts |
| Unique materials in a street block | ≤ 25 | Batching breaks with every new material |
| Nodes in the main scene | ≤ 3000 | Scene-tree walks get slow |
| Physics bodies awake at once | ≤ 60 | Jolt is fast, the phone is not |
| Lights that cast shadows | 1 directional + 2 omni/spot | Shadow maps are per-light |
| Texture memory | ≤ 150 MB | Shared mid-range GPUs |
| Shader variants per material | 1 | Recompiles cause hitches |
| Frame time on target phone | ≤ 16.6 ms | 60 FPS, with 20% headroom |

Count them with the editor's Monitor tab (`Game → Performance`) and with
`Performance.get_monitor(Performance.RENDER_DRAW_CALLS_IN_FRAME)`.

## Touch first

- Every control is designed for a thumb **from the start**: left joystick,
  right-side accelerate/brake/shoot buttons, ≥ 44 px touch targets, safe-area
  insets for notches.
- Never design for keyboard/mouse and "add touch later".

## Roles

| Role | Owns |
|---|---|
| Designer | `DESIGN.md`: vision, phases, budgets, fun-loop decisions |
| Godot programmer | Scenes, GDScript, physics, exports the project runs |
| 3D modeler | `assets/`, Blender sources, `.glb` exports, LODs, poly budget |
| QA | GUT tests, headless smoke runs, phone measurements, bug reports |

Ask a role owner before changing their file. The Designer owns `DESIGN.md`, QA
owns `test/`.

## Safety

- MCP servers for Blender and Godot can run arbitrary code. **Commit before you
  let a tool act on the project.**
- Never run `curl | sh`. Install from a downloaded file you can check, or from a
  package manager with a pinned version.
- Never commit secrets. Asset and tool keys live outside the repo.
