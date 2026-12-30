# Characters

Every human body in this folder comes from **MPFB2** (MakeHuman for Blender) and
the CC0 MakeHuman system assets. No body is modelled from cubes, spheres or
cylinders. The JSON files in `characters/` are the only input: same JSON in,
same character out.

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

## Measured numbers (from `report.json`)

| Character | Height | Heads tall | Shoulder / height | High tris | LOD0 | LOD1 | LOD2 |
|---|---|---|---|---|---|---|---|
| hero | 1.779 m | 7.74 | 0.228 | 25000 | 11497 | 4795 | 1445 |
| npc_man_28 | 1.591 m | 7.22 | 0.185 | – | 5794 | 2397 | 755 |
| npc_man_34 | 1.515 m | 7.07 | 0.193 | – | 5795 | 2395 | 754 |
| npc_man_45 | 1.599 m | 7.21 | 0.194 | – | 5795 | 2396 | 753 |
| npc_man_60 | 1.571 m | 7.05 | 0.196 | – | 5795 | 2398 | 755 |
| npc_woman_24 | 1.569 m | 6.71 | 0.211 | – | 5797 | 2395 | 757 |
| npc_woman_32 | 1.804 m | 7.25 | 0.210 | – | 5796 | 2395 | 753 |
| npc_woman_55 | 1.583 m | 6.55 | 0.217 | – | 5796 | 2395 | 756 |

Budgets: hero high ≤ 25k, LOD0 ≤ 12k, LOD1 ≤ 5k, LOD2 ≤ 1.5k; NPC LOD0 ≤ 6k,
LOD1 ≤ 2.5k, LOD2 ≤ 800. All rows are inside their budget.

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

## Blink

MPFB ships eye closure targets. The builder loads both, averages them into one
`Blink` shape key, and keeps it through the LOD trim by transferring the vertex
offsets to the nearest vertices of the decimated mesh. The menu reads the shape
key from the imported GLB (`MenuCharacter.has_blink_shape()`).

## Underwear and body regions

The brief is a separate object with its own material, cut from a copy of the hip
region of the body and shrink-wrapped to it. glTF has no free vertex groups, so
`region_arms`, `region_torso`, `region_legs` exist only in the `.blend`; they are
there for the later clothes pass. In the game, clothes hide the skin because
they are opaque and offset outward.

## Known gaps

- The hero face uses square skull, jaw, brow, thin-lip and nose targets, so it
  reads as an adult man. It is still a smooth stylised face: the MPFB skins have
  no pore detail. The skin gets a warm multiply (0.60, 0.40, 0.30 at 0.85), so it
  is a healthy tan instead of chalk white.
- Hair is a solid MPFB mesh, not alpha cards. `short02` with a lighter tint and
  a matte material (roughness 0.95, specular 0, glossy maps cut) shows the strand
  texture without the plastic crown highlight.
- The brief is its own ring mesh (32 x 8 quads) shrink-wrapped onto the hips,
  so the hems are straight and closed. It has no leg openings: it reads as a
  boxer brief, not a tailored garment.
- NPCs share the rig and material *kinds*, but not one texture atlas, so a
  street full of them costs more draw calls than the budget note in the prompt
  asks for.
