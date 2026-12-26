# Godot notes for the agent

Lessons from the godogen engine guide (MIT, https://github.com/htdt/godogen,
read only: `references/godogen/skills/engine-guide/godot-gdscript.md`). Only the
parts that matter on this project are kept. The guide is a reference; nothing
from its `publish.sh` was run (it needs .NET, a paid API key and makes a new
repo).

## How to check work

Godogen's loop is the same one this project uses: build, run headless, capture,
look at the picture, then judge. The rule that follows from it:

- A build that exits 0 proves nothing. **Read the log.**
- A runtime `SCRIPT ERROR` stops only the function it is in. The engine keeps
  going and the exit code stays 0. Grep the log for `SCRIPT ERROR`, `Parse
  Error` and `Invalid` after every headless run.
- Pictures beat numbers for looks. Numbers beat pictures for cost.
- Say what you saw, and say what you did not see.

## Traps that pass a build and fail at runtime

- **Types are the only compile step in GDScript.** An untyped declaration is
  not checked. `:=` refuses a value the parser cannot type (a call on an
  untyped receiver, `abs`, `clamp`, `min`, `max`, a read from an untyped array
  or dictionary). Annotate the variable or use the typed call (`absf`,
  `clampf`, `lerpf`, `maxi`).
- **A new `class_name` is invisible until the editor has scanned it**:
  `godot --headless --path . --editor --quit` after adding or renaming one, or
  other scripts cannot resolve it.
- **`SurfaceTool.generate_normals()` is required** for a procedural mesh to
  receive shadows. `CULL_DISABLED` as a safety net hides a winding bug and
  loses the shadow too. Fix the winding.
- **MultiMeshInstance3D + GLB loses the mesh on save.** Use single instances,
  or a procedural `ArrayMesh`.
- **`material_override` on a node inside a GLB does not serialize.** Set the
  material on an outer node or a procedural mesh.
- **Raycasts do not reliably hit a `ConcavePolygonShape3D`** (trimesh). Use a
  shape query, or sample the terrain height from the data.
- **Frame-rate-independent damping:** `speed *= exp(-rate * delta)`, not
  `speed *= (1.0 - drag)` per tick.
- **`.gdignore` silently drops a folder from the importer.** Never in
  `assets/`.
- **Building a scene in code:** every node needs `owner` set to the root or it
  is not saved. Do not walk into an instantiated GLB or `.tscn` (a non-empty
  `scene_file_path`), or the meshes are inlined and the file explodes.
- **Attach a script before setting its exported properties**, or `set()` drops
  them without a warning.
- **A node outside the tree** ignores `look_at()` and treats `global_position`
  as a local offset. Set local transforms in a builder.
- **Validate a packed scene:** count the nodes before packing, instantiate the
  result, count again. A silent drop looks like success.
- **On macOS a fatal error hangs** in a modal that `--headless` cannot close.
  Run every Godot call under `timeout`; exit 124 is the failure. (Linux here,
  but the timeout habit is free.)

## Capture without a GPU

- Godogen: stills work on **software** Vulkan (lavapipe) or llvmpipe OpenGL;
  video needs hardware Vulkan. Slow is fine.
- Deterministic capture: `--write-movie <path>/frame.png --fixed-fps 30
  --quit-after N`, then `ffmpeg` to join the frames. `--fixed-fps` makes motion
  repeatable; the first frame renders before `_process`, so place the camera in
  `_initialize()`.
- A `--headless` run cannot render to a texture on some builds; if that
  happens, run under `xvfb-run` with a real (virtual) window and save the
  viewport image from a script.
- Read back pixels with `get_viewport().get_texture().get_image()` **after**
  `RenderingServer.frame_post_draw`, not before.

## The working recipe on this VM (no root, no GPU)

This worked, in this order:

1. `apt-get -o Dir::State::lists=$HOME/apt/lists -o Dir::Cache=$HOME/apt/cache update`
   then `download` for `xvfb x11-xkb-utils xkb-data libxkbfile1 libunwind8
   libgl1-mesa-dri mesa-vulkan-drivers libvulkan1 libllvm20 libxcursor1
   libxrandr2 libxi6 libxinerama1 libxext6 libxrender1 libxfixes3`.
2. `dpkg -x <deb> ~/tools/gfxroot` for each package. Nothing touches the system.
3. Xvfb calls `/usr/bin/xkbcomp` by an absolute path. Without root that file
   does not exist, so the display dies with "Failed to compile keymap". The fix
   is a user namespace with an overlay over `/usr/bin`:
   `unshare -rm sh -c 'mount -t overlay overlay -o lowerdir=/usr/bin,
   upperdir=...,workdir=... /usr/bin && cp ~/tools/gfxroot/usr/bin/xkbcomp
   /usr/bin/ && exec ~/tools/gfxroot/usr/bin/Xvfb :99 -screen 0 1280x720x24
   -xkbdir ~/tools/gfxroot/usr/share/X11/xkb +extension GLX'`
4. `VK_ICD_FILENAMES=~/tools/gfxroot/usr/share/vulkan/icd.d/lvp_icd.json`
   with `LD_LIBRARY_PATH` on the unpacked libraries. Godot then prints
   `Vulkan 1.4.318 - Forward Mobile - Using Device #0: llvmpipe`, so the shots
   come from the **Mobile** renderer, not Compatibility. `libvulkan_lvp.so`
   needs `libLLVM.so.20.1`; without it the ICD fails and Godot reports
   "VK_KHR_surface not found".
5. `tools/shot.sh` runs Godot windowed on that display, waits for the baked
   world, reads the viewport after `frame_post_draw` and writes a PNG. A still
   takes about a minute: slow, but real.
6. OpenGL (`gl_compatibility` + `opengl3`) does **not** work here: Xvfb has no
   GLX FBConfig, so the context is null and Godot crashes. Vulkan lavapipe is
   the path that works.

## What this project takes from the guide

- Log-gated headless runs, on top of `tools/check.sh`.
- `docs/screens/auto/` screenshots taken by `tools/shot.sh`, so a look is a
  file and not a memory.
- The trap list above, applied when a mesh, a GLB or a generated scene changes.
