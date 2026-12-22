# Vehicles — build pipeline, LODs and numbers

## Pipeline

```
assets/vehicles/raw/<model>.glb        raw download, gitignored
vehicles/<name>.json                   what to build, paint colour, name patterns
        |
        v
tools/blender/build_vehicle.py         split, materials, decimate, export
        |
        v
assets/vehicles/<name>/<name>_lod0.glb  game LOD0, full parts
assets/vehicles/<name>/<name>_lod1.glb  game LOD1
assets/vehicles/<name>/<name>_lod2.glb  game LOD2
assets/vehicles/<name>/report.json      numbers a human can check
        |
        v
scenes/vehicle.tscn + scripts/vehicle_visual.gd   shown in game
```

Run:

```bash
blender -b --python tools/blender/build_vehicle.py -- vehicles/sedan_compact.json
blender -b --python tools/blender/render_vehicle.py -- \
    assets/vehicles/sedan_compact/sedan_compact_lod0.glb docs/renders/vehicles/sedan_compact
```

## What the script does

1. Imports the raw file and drops the empty nodes.
2. Classifies every mesh by object name (and by material name) into body,
   wheel, glass, door, front light, rear light and interior. The table is in
   the docstring of `build_vehicle.py` and in `vehicles/<name>.json`.
3. Moves every wheel origin to the centre of its own bounding box, so a script
   can rotate the node to spin the wheel.
4. Turns the car so the nose points to Blender +Y, which the glTF exporter maps
   to -Z: forward in Godot.
5. Names the wheels `WheelFL`, `WheelFR`, `WheelRL`, `WheelRR` by their final
   position.
6. Materials, at most five: `paint`, `glass`, `glass_opaque`, `lights`,
   `interior`. LOD0 keeps the alpha-blended glass and the interior; LOD1 and
   LOD2 drop the interior and use a dark opaque glass.
7. Decimates each LOD, exports a GLB with embedded textures, writes the report.
8. Reports a part it did not find as `missing`. It never adds geometry that the
   raw model does not have.

## The fallback model: Kenney Car Kit sedan

`assets/vehicles/raw/kenney_sedan.glb` is the Kenney `sedan.glb` (CC0). A raw
vehicle model from the owner was not in the repo yet, so this is the trial run
of the pipeline on a kit car.

Measured, from `assets/vehicles/sedan_compact/report.json`:

| LOD | Triangles | Budget | Decimate ratio | Materials |
|---|---|---|---|---|
| LOD0 | 2032 | ≤ 15000 | 1.0 | 1 (`paint`) |
| LOD1 | 1016 | ≤ 6000 | 0.5 | 1 |
| LOD2 | 404 | ≤ 2000 | 0.2 | 1 |

| Wheel | Pivot error | Radius |
|---|---|---|
| WheelFL / FR / RL / RR | 0.000 m | 0.300 m |

Body size 1.50 × 2.55 × 1.30 m (width × length × height). Collision box for the
game: `(1.5, 1.3, 2.55)` m. Ground offset 0.0.

Renders: `docs/renders/vehicles/sedan_compact/` — front, rear, side,
three_quarter and detail for LOD0, plus the same five for LOD2
(`*_lod2.png`), rendered with Cycles on the CPU.

### What this source cannot give

The Kenney sedan is one body mesh and four wheels, all painted by one 512 px
atlas. The report says it plainly:

```json
"missing_parts": ["glass", "door", "light_front", "light_rear", "interior"]
```

- No separate glass, so there is nothing to make see-through.
- No doors, so a door cannot open later.
- No interior (no seats, no dashboard, no steering wheel).
- No light meshes: the headlights and tail lights are pixels in the atlas, so
  they cannot light up or switch to a brake state.
- One atlas for the whole body, so `paint` keeps the texture. A flat recolour
  is possible (`paint_color`), but it tints windows and lights too. A real paint
  parameter needs a raw model with its own paint surface.

The pipeline handles all of these parts when the raw model has them. This is a
limit of the trial source, not of the script.

## What is not measured

- The GLB was never opened in Godot with a GPU: this VM has no display server
  and no Vulkan. The numbers above come from Blender and from the GLB JSON.
- LOD switch distances are not set. `vehicle.tscn` uses LOD0 only.
- Triangle counts are Blender counts, before Godot's own mesh conversion.
