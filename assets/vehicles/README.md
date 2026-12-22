# assets/vehicles/ — game vehicles

```
assets/vehicles/
├── raw/                    # the owner's raw models, GITIGNORED
└── sedan_compact/          # built by tools/blender/build_vehicle.py
    ├── sedan_compact_lod0.glb
    ├── sedan_compact_lod1.glb
    ├── sedan_compact_lod2.glb
    └── report.json
```

## Rules

- A raw model goes in `raw/`, never in Git. `assets/**/raw/` is in `.gitignore`.
- The built GLB may be committed only when its license allows it. CC0 and own
  work: yes. A purchased or "personal use" model: no.
- No real brand logo or name. The pipeline does not remove a logo, so check the
  renders in `docs/renders/vehicles/` before shipping.
- Put the build recipe in `vehicles/<name>.json` and run
  `tools/blender/build_vehicle.py`.

## Current models

| Folder | Source | License | Notes |
|---|---|---|---|
| `sedan_compact/` | Kenney Car Kit `sedan.glb` | CC0 1.0 | Trial run of the pipeline. One atlas, no glass, doors, interior or light meshes. See `docs/vehicles/README.md`. |

## Adding a model

1. Copy the raw file to `assets/vehicles/raw/`.
2. Copy an existing JSON from `vehicles/`, change `name`, `source`, `out_dir`
   and `paint_color`. Keep the name patterns unless the model uses other words.
3. Name the parts in the raw file so the script can find them: anything with
   `wheel` becomes a wheel; `glass`, `door`, `light` + `front`/`rear`,
   `seat`, `steer`, `dash`, `interior` are recognised.
4. Run the builder, read `report.json`, and look at the renders.
