# Characters — report

## What was done

Every human body in this folder comes from **MPFB2** (MakeHuman for Blender) and
the CC0 MakeHuman system assets. No body is modelled from cubes, spheres or
cylinders. The JSON files in `characters/` are the only input: same JSON in,
same character out.

Delivered:

| Item | Count | Where |
|---|---|---|
| Hero (high + 3 LODs + report + renders) | 1 | `assets/characters/hero/`, `docs/renders/hero/` |
| NPCs (3 LODs + report + renders) | 8 | `assets/characters/npc_*/`, `docs/renders/npc/npc_*/` |
| JSON build descriptions | 9 | `characters/*.json` |
| Humanoid bone map for retargeting | 1 | `assets/characters/humanoid_bone_map.tres` |
| Build and render scripts | 2 | `tools/blender/build_character.py`, `tools/blender/render_character.py` |
| Tests (files exist, budgets, bone map) | 1 | `test/test_characters.gd` |

What the builder does per character:

1. Builds the body from MPFB macro sliders and extra MPFB targets.
2. Adds eyes, eyebrows, eyelashes and a hair mesh from the CC0 asset pack, and
   tints the hair texture.
3. Applies a CC0 `.mhmat` skin, with a warm multiply (0.60, 0.40, 0.30 at 0.85)
   so the skin is not chalk white.
4. Adds the `Blink` shape key for the hero from the MPFB eye closure targets.
5. Adds a separate brief with its own material.
6. Rigs with MPFB `game_engine` (A-pose) and skins the mesh.
7. Decimates to LOD0, LOD1 and LOD2, keeps `Blink` on the hero by transferring
   the vertex offsets to the nearest vertices of the decimated mesh.
8. Exports GLB with embedded textures, writes `report.json`.

## Measured numbers

From `assets/characters/<name>/report.json`. Height, head height, shoulder
width and leg length are read from the evaluated mesh with Blender.

| Character | Height | Heads tall | Shoulder / height | Legs / height | High tris | LOD0 | LOD1 | LOD2 | Bones | Materials |
|---|---|---|---|---|---|---|---|---|---|---|
| hero | 1.779 m | 7.74 | 0.228 | 0.533 | 25000 | 11497 | 4795 | 1445 | 53 | 5 |
| npc_man_28 | 1.591 m | 7.22 | 0.185 | 0.540 | – | 5794 | 2397 | 755 | 53 | 5 |
| npc_man_34 | 1.515 m | 7.07 | 0.193 | 0.518 | – | 5795 | 2395 | 754 | 53 | 5 |
| npc_man_45 | 1.599 m | 7.21 | 0.194 | 0.520 | – | 5795 | 2396 | 753 | 53 | 5 |
| npc_man_60 | 1.571 m | 7.05 | 0.196 | 0.520 | – | 5795 | 2398 | 755 | 53 | 5 |
| npc_woman_24 | 1.569 m | 6.71 | 0.211 | 0.527 | – | 5797 | 2395 | 757 | 53 | 5 |
| npc_woman_32 | 1.804 m | 7.25 | 0.210 | 0.540 | – | 5796 | 2395 | 753 | 53 | 5 |
| npc_woman_40 | 1.711 m | 7.09 | 0.216 | 0.536 | – | 5796 | 2394 | 755 | 53 | 5 |
| npc_woman_55 | 1.583 m | 6.55 | 0.217 | 0.529 | – | 5796 | 2395 | 756 | 53 | 5 |

Budgets: hero high ≤ 25k, LOD0 ≤ 12k, LOD1 ≤ 5k, LOD2 ≤ 1.5k; NPC LOD0 ≤ 6k,
LOD1 ≤ 2.5k, LOD2 ≤ 800. Every row is inside its budget, and
`test/test_characters.gd` reads these numbers again on every run.

Texture sets per character: body skin 1024², eyes 1024², hair 1024², eyebrows
512², eyelashes 512². Hero high and hero LOD0 are 5 materials; NPCs are the same
five kinds.

The 144 character PNG files are imported with `compress/mode=2` (VRAM
compressed: DXT5/BPTC on desktop, ETC2/ASTC on Android). They were imported
lossless (`compress/mode=0`), which kept a 1024² RGBA8 image at about 5.3 MiB
with mipmaps in VRAM; the compressed form is about a quarter of that and is what a
phone loads from the APK. Without this change the nine characters plus the
4K-wide ground strips could pass the 150 MB texture budget in `AGENTS.md`.

## Render files

Blender Cycles studio renders, one folder per character:

| Folder | Files |
|---|---|
| `docs/renders/hero/` | `front.png`, `back.png`, `side.png`, `three_quarter.png`, `face.png`, `body.png` (900 px, 24 samples) |
| `docs/renders/npc/npc_man_28/` … `npc_woman_55/` (8 folders) | `front.png`, `face.png` |

Rebuild a render with:

```bash
blender -b --python tools/blender/render_character.py -- \
  assets/characters/hero/raw/hero.blend docs/renders/hero 800 16
```

## What I saw and what I did not see

Saw, in the current renders:

- The hero stands in an A-pose, 7.74 heads tall, with the brief as a closed ring
  and the short02 hair mesh on the skull. The face reads as a man: square jaw,
  flat brow, thin lips. Fingers and toes are separate geometry.
- `npc_woman_40/front.png` shows the same A-pose, no brief, and hair that hangs
  over the eyes.

Did not see, and could not check here:

- any character **inside the game**: this VM has no GPU and no display server,
  so the GLB was never drawn by Godot, no LOD switch was watched, and the
  `Blink` key was never played;
- whether the five materials cost fewer draw calls than the budget in
  `AGENTS.md` allows; NPCs do not share one texture atlas, so a street full of
  them costs more draw calls than one;
- the face at gameplay distance, and the hair at grazing angles;
- the brief from behind and from below (only `front`, `face`, `back`, `side` and
  `three_quarter` exist for the hero, and only `front` and `face` for NPCs).

## Still open (same as before)

- The hero face uses square skull, jaw, brow, thin-lip and nose targets, but
  MPFB skins have no pore detail. The face stays smooth and stylised.
- Hair is a solid MPFB mesh, not alpha cards. `short02` with a lighter tint and
  a matte material (roughness 0.95, specular 0, glossy maps cut) shows the
  strand texture without the plastic crown highlight.
- The brief is its own ring mesh (32 × 8 quads) shrink-wrapped onto the hips, so
  the hems are straight and closed. It has no leg openings: a boxer brief, not a
  tailored garment.
- No clothes yet. `region_arms`, `region_torso` and `region_legs` vertex groups
  exist only in the `.blend` (glTF has no free vertex groups), for a later
  clothes pass.

## Licenses

| Thing | License | Where |
|---|---|---|
| MPFB2 2.0.18 (MakeHuman for Blender) | **GPL-3.0-or-later** | Build tool, installed in the user extensions folder. No add-on code is copied into the game. |
| MakeHuman system assets (`makehuman_system_assets_cc0.zip`, 280 MB) | **CC0** | Base mesh, targets, skins, eyes, hair, eyebrows, eyelashes. Installed into MPFB's data folder, **not committed**. |
| `assets/characters/**` (9 characters, bone map) | Made here from the CC0 base mesh and CC0 system assets | The GLBs, textures and `report.json` files are committed; the `.blend` files stay in gitignored `raw/`. |
| Blender 5.3.1 | GPL-3.0 (application) | Build tool only. |
| Renders in `docs/renders/` | Own work, CC0 | Cycles renders of the files above. |

Details and versions are in `THIRD_PARTY.md`.

## How to rebuild

Blender 5.3.1 with the MPFB extension installed, and the CC0 system assets in
MPFB's data folder. Nothing of that lives in this repo.

```bash
blender -b --python tools/blender/build_character.py -- characters/hero.json
blender -b --python tools/blender/render_character.py -- \
  assets/characters/hero/raw/hero.blend docs/renders/hero 800 16
```

NPCs follow the same two commands with `characters/npc_*.json`.

## What a JSON controls

| Key | Meaning |
|---|---|
| `macro` | MPFB macro sliders: gender, age, muscle, weight, proportions, height, race mix |
| `targets` | extra MPFB targets by folder and name, e.g. `torso/torso-muscle-pectoral-incr` |
| `rig` | MPFB rig name; `game_engine` for all characters so one skeleton is shared |
| `skin` | `.mhmat` skin from the CC0 pack |
| `eyes`, `hair`, `eyebrows`, `eyelashes` | `.mhclo` assets; `hair_color` tints the hair texture |
| `blink` | writes the `Blink` shape key from the MPFB eye closure targets |
| `undies` | adds the separate brief object with its own material |
| `texture_limit` | longest side of every texture, in pixels |
| `lod_triangles` | triangle target for `lod0`, `lod1`, `lod2` |

## Output files

| File | Use |
|---|---|
| `<name>_high.glb` | menu model: full shape key (`Blink`), highest triangle count |
| `<name>_game.glb` | game LOD0 |
| `<name>_lod1.glb`, `<name>_lod2.glb` | farther LODs |
| `report.json` | measured height, heads tall, shoulder ratio, triangles, bones, textures |
| `raw/<name>.blend` | Blender project, **gitignored**, in a folder Godot skips (`.gdignore`) |

The `.blend` stays in `raw/` for a later clothes pass. That folder has a
`.gdignore`, because Godot's import scan stops on `.blend` files when no Blender
path is set in the editor settings. Only the GLBs, the report and the JSON are
committed.

## Blink

MPFB ships eye closure targets. The builder loads both, averages them into one
`Blink` shape key, and keeps it through the LOD trim. The menu reads the shape
key from the imported GLB (`MenuCharacter.has_blink_shape()`).

## Skeleton and retargeting

The rig is MPFB `game_engine`, 53 bones, A-pose. Bone names stay as MPFB wrote
them, because renaming bones after skinning risks broken weights.
`assets/characters/humanoid_bone_map.tres` maps that skeleton to
`SkeletonProfileHumanoid` (53 bones: Hips, Spine, Chest, UpperChest, Neck, Head,
shoulders, arms, hands, three finger bones per finger, legs, toes). Regenerate
it with:

```bash
godot --headless --path . -s tools/make_bone_map.gd
```

In the GLB import dock, set the bone map for retargeting; animation from a
humanoid library then plays on this skeleton.
