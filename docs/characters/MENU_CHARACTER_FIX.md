# The menu character — what was wrong and what changed

Date: 2026-12-24. Everything below was measured in this VM. The VM has no GPU
and no display server, so **no Godot frame of the menu was ever drawn**. The
pictures are Blender Cycles renders of the exported GLB, and the numbers come
from headless Godot tools.

## Symptom

The owner reported: "the inside of the character looks tangled, and it does not
pose". Two separate faults, found one by one.

## a) Are LOD0, LOD1 and LOD2 visible at the same time?

No. `tools/character_audit.tscn` lists every node of the imported
`hero_high.glb`: one scene root, one `hero_rig` node, one `Skeleton3D`, and six
`MeshInstance3D` nodes (body, brief, eyes, eyebrows, eyelashes, hair). There is
no `_lod1` or `_lod2` node in the menu scene, and the player uses
`hero_game.glb` only. The LODs are separate files that the game chooses between;
Godot's own automatic LOD (`meshes/generate_lods=true`) lives inside one mesh and
never draws two levels.

## b) Helper geometry and overlapping parts

The export holds exactly the five materials in `report.json` plus the brief:
skin, eyes (`high-poly`), eyebrows, eyelashes, hair (`short02`). There is no
proxy mesh, no teeth, no tongue, no MPFB helper "diaphragm" geometry and no
second body. `remove_helpers()` still removes 5 778 helper vertices at build
time. So the overlap the owner saw was not stray helper geometry.

What did overlap the body: the **brief was exported without a skin**. The audit
showed `hero_briefs | skin=false`, and in the GLB it was a root node next to
`hero_rig`. The body moved with the bones, the brief did not, so the hips and
the brief crossed each other as soon as a clip or the breathing scale moved the
body. **Fixed** in `tools/blender/build_character.py` (`skin_briefs`): each brief
vertex copies the weights of the nearest body vertex and the brief gets an
armature modifier. The audit now reports `hero_briefs | skin=true`.

## c) Did the 25k trim break shape keys, UVs or weights?

The trim ran, and the `Blink` shape key survived by nearest-vertex transfer. It
is not exact: every trimmed vertex took the offsets of a different vertex. That
is a real risk on the face, where the eyes are. The budget is now **30 000**
(`characters/hero.json: high_budget`), the body is only decimated from about
33k to 30k, and the skin-key transfer touches far fewer vertices. Full triangle
count in the file: **34 352**, because the brief (4 352) is outside the body
budget that `report.json` measures. The brief is not decimated on purpose: it is
a small ring and trimming it would only make the hems ragged.

## d) Skeleton and bone map

The skeleton has 53 bones, and the audit walks the skin with its bind poses:

- rest skinned box: 1.157 × 1.790 × 0.435 m
- box after rotating every bone by 0.9 rad: 0.456 × 1.203 × 0.563 m
- posed / rest diagonal: 0.76 (limit for "the skin and skeleton disagree": 2.0)
- **RESULT: PASS** — the bind poses and the skeleton rest agree.

The four bone names the old menu script posed (`upperarm_r`) also map correctly.

## e) GLB round trip in Blender

`tools/blender/render_glb_roundtrip.py` imports the exported GLB into an empty
Blender scene and renders six views with Cycles on the CPU:

`docs/renders/hero_roundtrip/front.png`, `side.png`, `back.png`,
`three_quarter.png`, `face.png`, `body.png`.

Seen in those renders: an intact body in the A-pose, correct proportions, the
hair cap on the skull, separate fingers and toes, the brief as a closed ring.
Seen and **not** fixed, because it is not in this round's scope:

- the eyebrows are thin dark strokes that float a little above the brow line;
- the eyelashes read as dark lines at close range;
- the hair has a green tint at the parting, from the tint multiply;
- no clothes at all: the model is body, brief, hair and face parts.

## The pose

There were no animation clips in the GLB and no `AnimationPlayer` in the menu
scene, so `play_idle()` did nothing and the body stayed in its A-pose. That is
"it does not pose". The menu now plays a real retargeted idle clip (see
`docs/characters/README.md`), so the arms hang down and the weight shifts.

## Reproduce

```bash
godot --headless --path . tools/character_audit.tscn -- \
  res://assets/characters/hero/hero_high.glb docs/characters/HERO_AUDIT.md
blender -b --python tools/blender/render_glb_roundtrip.py -- \
  assets/characters/hero/hero_high.glb docs/renders/hero_roundtrip
```
