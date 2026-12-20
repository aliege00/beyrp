# assets/ — folder map and download links

The owner downloads the packs by hand. This file says where each pack goes and
what its license is. Nothing here is committed until it is downloaded; large
packs stay out of Git (see `.gitignore`, `*.zip`/`*.pck`).

```
assets/
├── kenney/                  # Kenney kits: city blocks and vehicles
│   ├── city_roads/
│   ├── city_commercial/
│   ├── city_suburban/
│   ├── city_industrial/
│   ├── car_kit/
│   └── blaster_kit/         # Phase 2 weapons
├── models/                   # KayKit, Quaternius, characters, props
├── textures/                 # ambientCG PBR sets
├── hdri/                     # Poly Haven HDRIs (create when used)
├── audio/                    # engine, tyre, horn, UI (Phase 4)
└── test/                     # throwaway MCP / import test files
```

Keep one folder per pack. Put the original `.zip` outside the repo, keep the
unpacked `.glb`/`.gltf` + textures inside, and import through the Godot editor so
`.import` files land next to them.

## Kenney (CC0, no credit required)

| Pack | Link | License | Phase |
|---|---|---|---|
| City Kit — Roads | https://kenney.nl/assets/city-kit-roads | CC0 | 1 |
| City Kit — Commercial | https://kenney.nl/assets/city-kit-commercial | CC0 | 1 |
| City Kit — Suburban | https://kenney.nl/assets/city-kit-suburban | CC0 | 1 |
| City Kit — Industrial | https://kenney.nl/assets/city-kit-industrial | CC0 | 3 |
| Car Kit | https://kenney.nl/assets/car-kit | CC0 | 1 |
| Blaster Kit | https://kenney.nl/assets/blaster-kit | CC0 | 2 |

The Car Kit includes police, ambulance and fire vehicles. Prefer its GLB files.

## KayKit (CC0 on the free packs)

- Index: https://kaylousberg.itch.io/ (or https://kaylousberg.com/game-assets)
- License: CC0, no credit, no resale of unmodified copies.
- Phase 1–3: characters, props, city pieces that match the Kenney style.

## Quaternius (CC0 on most packs — check each pack page)

- Index: https://quaternius.com/
- License: pack pages say CC0; a QAL v1.0 license (28 Aug 2026) applies to some
  newer packs and forbids redistributing the assets as assets. Read the pack
  page before you download.
- Phase 1–3: modular city kit, animated characters, vehicles.

## Poly Haven (CC0)

- Index: https://polyhaven.com/ (models, textures, HDRIs)
- License: CC0, no credit. Phase 4 for HDRIs and hero props.

## ambientCG (CC0)

- Index: https://ambientcg.com/
- License: CC0 1.0. Phase 1 for road/asphalt/concrete/wall PBR sets, 512 px or
  1K resolution only — 4K textures waste phone memory.

## Rules

- Verify the license of each downloaded pack and add a row to `THIRD_PARTY.md`.
- Downscale textures to 512/1024 px and compress before import.
- One material atlas per kit piece. No per-object materials.
