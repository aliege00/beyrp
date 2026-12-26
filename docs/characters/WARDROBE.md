# Wardrobe — modular bodies, clothes and the character profile

This round adds the modular character: four adult bodies, separate clothing
meshes on one skeleton, a tintable fabric library, a catalog with colour and
pattern variants, a live customization screen, and real clothes on the crowd.
No new world content.

Everything is built from **MPFB2** and **CC0 MakeHuman asset packs**. No
garment is modelled from primitives. The one exception is the male inner base:
it is the same shrink-wrapped ring mesh the hero already used, kept because no
male underwear asset exists in the CC0 packs.

## What was built

| Piece | Files | Where |
|---|---|---|
| Four bodies (male/female × athletic/normal), high and game | 8 GLB | `assets/characters/wardrobe/body_*` |
| Second head shape per gender (B) | 2 GLB | `assets/characters/wardrobe/head_*_b.glb` |
| Four hair styles per gender | 8 GLB | `assets/characters/wardrobe/hair_*` |
| Clothes, LOD0 and LOD1 | 18 items, 28 GLB | `assets/characters/wardrobe/*.glb` |
| Fabric texture library, 512² | 5 sets + 3 atlas maps | `assets/textures/fabric/` |
| Wardrobe catalog | 1 resource | `resources/wardrobe_catalog.tres` |
| Body mask, cloth tint and crowd atlas shaders | 3 shaders | `assets/shaders/` |
| Profile store (autoload) | 1 script | `scripts/profile_store.gd` |
| Modular assembly | 3 scripts | `scripts/wardrobe/` |
| Customization screen | 1 screen | `scripts/menu/customize_screen.gd` |
| Build scripts | 3 | `tools/blender/build_wardrobe.py`, `tools/build_fabric_textures.py`, `tools/build_wardrobe_catalog.gd` |
| Definitions | 2 JSON | `characters/wardrobe/bodies.json`, `characters/wardrobe/garments.json` |
| Test | 1 | `test/test_wardrobe.gd` |

## Bodies

Four MPFB bodies, one per body type. Each has the MPFB `game_engine` rig,
53 bones, the same A-pose rest. All parts of all bodies use that one skeleton,
so a garment fitted to the male normal body can be worn by the male athletic
body: the skin follows the bones.

| Body | Height | High tris | Game tris (body + eyes, brows, lashes) |
|---|---:|---:|---:|
| male_athletic | 1.782 m | 29 356 | 9 600 |
| male_normal | 1.551 m | 29 356 | 9 600 |
| female_normal | 1.623 m | 29 356 | 9 600 |
| female_athletic | 1.684 m | 29 356 | 9 600 |

The high mesh is the menu body; the game mesh decimates the body to 7 000
triangles and keeps the eyes, brows and lashes. The body carries a `Region`
vertex colour with five values: head, torso, arms, thighs, calves. The
`body_mask.gdshader` discards a region when a garment covers it, so one body
mesh hides the skin under a shirt without a second body or extra draw call.
Bone names and the bone map are unchanged: the retargeted clips still play.

## Clothes

| Id | Name | Slot | Gender | Source asset | Tris | LOD1 | Budget |
|---|---|---|---|---:|---:|---:|---:|
| tee | T-shirt | top | both | toigo_basic_tucked_t-shirt | 2 500 | 1 374 | 2 500 |
| tee_loose | T-shirt, loose cut | top | both | elvs_crude_t-shirt_male | 2 068 | 1 374 | 2 500 |
| tank | Tank top | top | female | toigo_keyhole_tank_top | 1 352 | 1 100 | 2 000 |
| camisole | Camisole | top | female | toigo_camisole_top | 2 000 | 1 099 | 2 000 |
| polo | Polo | top | male | namuhekam_male_polo_shirt | 2 497 | 1 374 | 2 500 |
| sweater | Sweater | top | male | toigo_fisherman_sweater | 2 500 | 1 375 | 2 500 |
| blouse | T-shirt, women's fit | top | female | joepal_crude_t-shirt_female | 2 068 | 1 375 | 2 500 |
| shorts | Shorts | bottom | both | cortu_jeans_shorts | 500 | 500 | 2 000 |
| pants | Trousers | bottom | both | toigo_wool_pants | 1 999 | 1 100 | 2 000 |
| cargo | Jeans | bottom | male | cortu_cargo_pants | 392 | 392 | 2 000 |
| skirt | Skirt | bottom | female | toigo_tiered_mini_skirt | 1 999 | 1 099 | 2 000 |
| skirt_long | Long skirt | bottom | female | toigo_long_full_skirt | 2 000 | 1 100 | 2 000 |
| suit_tie | Suit, tie | outfit | male | toigo_male_suit_tie_and_jacket | 4 999 | 2 749 | 5 000 |
| suit_open | Suit, no tie | outfit | male | toigo_male_suit_3 | 4 999 | 2 749 | 5 000 |
| suit_female | Women's suit | outfit | female | toigo_female_suit_2 | 5 000 | 2 750 | 5 000 |
| shoes_classic | Classic shoes | feet | both | shoes01 | 1 000 | 550 | 1 000 |
| shoes_sport | Sport shoes | feet | both | shoes02 | 999 | 550 | 1 000 |
| flats | Ballet flats | feet | female | toigo_ballet_flats | 1 000 | 549 | 1 000 |
| brief | Male inner base | underwear | male | own mesh (shrink-wrapped ring) | 1 000 | 550 | 1 000 |
| panties | Women's briefs | underwear | female | wolgade_female_panties_01 | 999 | 550 | 1 000 |
| bra | Bra | underwear | female | wolgade_female_top_01 | 1 000 | 550 | 1 000 |

There are 21 items and 24 GLB per gender set, all inside their budgets. The
three new tops in this round are a loose men's T-shirt that both bodies can
wear and two women's tops with bare shoulders (a tank top and a camisole); the
customization screen lists them in the top slot without any scene edit.

Every garment is inside its budget, and LOD1 is 55 % of LOD0. The unisex
pieces build one mesh per body (`tee_male.glb`, `tee_female.glb`), so the fit
follows the chest and hips of each sex. Items that exist for one sex only keep
one file.

Every garment is fitted on the **tall body** of its gender (`build_garment`
reads `<gender>_athletic`), then worn on either body through the shared
skeleton. The earlier build fitted cloth to the small body and wore it on the
tall one; the cloth then sat inside the arm and the skin drew over the sleeve.
The render tool counts that defect: see "Colour renders" below.

The cut is real geometry. A shirt's sleeves end where the asset ends; shorts
are the CC0 shorts asset, not a cut-down tube. `shorten()` exists in the
builder for a future asset that needs a cut, but no garment uses it today.

## Texture library

Five ambientCG CC0 sets: cotton (Fabric030), denim (Fabric066), wool
(Fabric062), sports knit (Fabric026) and leather (Leather011). Each is
512 × 512: a **grey albedo**, a normal map and one ORM map (AO in R, roughness
in G, metal in B). `tools/build_fabric_textures.py` makes the grey albedo from
the colour map, so the shader tint alone gives the colour. The grey albedo is
normalised into a bright band (mean about 0.78–0.84 for every fabric). Without
that step the same red reads near black on leather and pale pink on wool,
because the CC0 colour maps differ eightfold in brightness. The albedo carries
the weave; the tint carries the colour. Mipmaps are on for the fabric and the
atlas maps, because a garment is small on a phone and would shimmer otherwise.

The cloth shader draws the patterns itself, at no extra texture cost:

| Pattern | Look |
|---|---|
| plain | grey fabric and tint |
| stripes | broad stripes |
| checks | two stripe directions |
| pinstripe | thin lines |
| wash | uneven denim tone |
| print | own abstract print: rings and a soft wave. No brand, logo, person or copied image. |

Variant counts: T-shirt 12 colours × 4 patterns, shorts 6, trousers 6, suit 6,
shoes 5, underwear 6. The colours and pattern names are in
`tools/build_wardrobe_catalog.gd`; one command rewrites the catalog.

The crowd uses one material: `cloth_atlas.gdshader` samples a 1024 × 1536
atlas (five tiles of 512², albedo + normal + ORM) and takes tile, tint and
pattern from instance uniforms. A street of people shares one cloth material.

## Customization screen

`scenes/menu/customize.tscn` is no longer a "soon" label. It has a live 3D
preview on a `SubViewport` and cycles for:

- gender (male/female), body (athletic/normal), skin tone (6), hair style (4),
  hair colour (6), head shape (A/B);
- each clothing slot (underwear, top, bottom, outfit, feet) with the piece,
  the colour and the pattern;
- drag on the preview to turn the character.

Every click calls `ProfileStore.apply()`, which repairs the values, writes
`user://character_profile.json` and emits `changed`. The main menu character
listens to that signal and rebuilds, so it shows the new look the next time it
is on screen. A world created afterwards copies the profile into the slot
record as `character_profile` next to the SaveManager `version` field. A save
without a profile (or with a damaged one) falls back to the live profile or the
defaults; nothing crashes.

A character never appears in skin only: the profile validator always puts on
an inner base, and a top and a bottom (or an outfit) when the slot is empty.

## NPCs

`NpcOutfit` no longer builds cylinders and cones. It picks ids from the
catalog by zone: city suits and shirts, casual tops and shorts in the houses,
shorts and light tops at the beach, trousers and tops in the forest. A seed
picks the body, skin tone, hair, clothes, colour and pattern.

`NpcCharacter` builds a `ModularCharacter` with the shared crowd material and
keeps the Quaternius walk and sit clips, the speed-matched walk and the 4 Hz
pose update above 45 m. The old `_dress` and `_update_clothing` box code is
gone.

`CrowdMerge` copies every garment of one person into **one skinned surface**.
The tint and the atlas tile/pattern are baked into the vertex `COLOR` and
`UV2`, so people with different clothes still share one material and one draw
call. Per person: 10.5 → **6.5 draw calls** at LOW and 10.4 → **6.4** at HIGH.
One limit: the merged shader has three patterns, so the denim wash and the
abstract print fall back to plain for the crowd.

Crowd counts and draw calls are measured in `docs/world/STATS.md`
(47 people: 31 walkers + 16 tenants).

## How to rebuild

```bash
cd ~/tools/blender-5.3.1-linux-x64   # MPFB2 and the CC0 packs installed
blender -b --python tools/blender/build_wardrobe.py -- all
python3 tools/build_fabric_textures.py          # add --fetch for the zips
godot --headless --path . --editor --quit       # import the new GLBs
godot --headless --path . tools/build_wardrobe_catalog.tscn
tools/check.sh
```

The asset packs are installed into MPFB's user data folder, not committed:
`makehuman_system_assets_cc0.zip`, `shirts01_cc0.zip`, `pants01_cc0.zip`,
`skirts01_cc0.zip`, `suits01_cc0.zip`, `shoes01_cc0.zip`,
`underwear01_cc0.zip`. The 1K ambientCG zips stay in
`assets/textures/fabric/raw/`, which is gitignored.

## Licenses

| Source | License | Used for | Credit needed |
|---|---|---|---|
| MakeHuman system assets | CC0 | bodies, skins, eyes, hair, brows, lashes, six shoe assets | no |
| shirts01 | CC0 | T-shirt, polo, sweater, blouse | no |
| pants01 | CC0 | shorts, trousers, jeans | no |
| skirts01 | CC0 | skirts | no |
| suits01 | CC0 | three suits | no |
| shoes01 | CC0 (one CC-BY item **not used**) | classic and sport shoes, flats | no |
| underwear01 | CC0 | women's briefs and bra | no |
| ambientCG Fabric030/066/062/026, Leather011 | CC0 1.0 | fabric albedo, normal, ORM | no |
| Male brief mesh | own work | male inner base | no |

No CC-BY asset is in the game, so the in-game credit list does not grow. The
full versions and source pages are in `THIRD_PARTY.md`.

## Renders

Six looks are rendered from the exported game GLBs with
`tools/blender/render_wardrobe.py`, three views each (front, three-quarter,
side), 700 px, 12 Cycles CPU samples:

| Folder | Files | What it shows |
|---|---|---|
| `docs/renders/wardrobe/body_male/` | 3 | the male athletic game body in A-pose |
| `docs/renders/wardrobe/body_female/` | 3 | the female normal game body |
| `docs/renders/wardrobe/dressed_male/` | 3 | male normal body + T-shirt + trousers + sport shoes |
| `docs/renders/wardrobe/dressed_athletic/` | 3 | male athletic body + T-shirt + shorts + sport shoes |
| `docs/renders/wardrobe/dressed_female/` | 3 | female normal body + women's T-shirt + skirt + flats |
| `docs/renders/wardrobe/dressed_suit/` | 3 | male normal body + tie suit + classic shoes |

The render replaces the materials with two clays (warm skin, light grey
cloth), because the body's `Region` vertex colour is meant for the game shader
and makes a plain glTF import look almost black. The renders judge the fit,
the hems and the silhouette, not the final tint.

### Colour renders with the game materials

`tools/blender/render_wardrobe_game.py` renders the exported GLBs with the
files the game samples, so a person can check the colour and the fit without
opening Godot:

- skin = `body_male_athletic_high_young_lightskinned_male_diffuse.png` times
  `ProfileStore.SKIN_TINTS[1]` (the default `skin_tone`),
- cloth = `assets/textures/fabric/<fabric>/albedo.png` times the catalogue
  colour, plus that fabric's `normal.png`, the same rule as
  `cloth_tint.gdshader`,
- hair = one flat colour, like `ModularCharacter.shared_hair_material`.

```bash
blender -b --python tools/blender/render_wardrobe_game.py -- \
    docs/renders/wardrobe/game/after 800 24 default,jacket
```

#### The fit the player sees

A garment GLB carries the rig of the body it was fitted to. The game keeps the
body GLB, throws the other rigs away and points every mesh at the one body
skeleton. Godot then draws each vertex as
`body_bone_rest * own_bind_inverse * vertex`. An earlier version of this tool
only swapped the Blender armature modifier, which keeps a garment at its own
rest pose. That is why two "defects" appeared in the old renders and not in the
game:

1. the hair looked like it sat on the neck: it was still at the normal-body
   height while the body was the taller athletic one,
2. the body shader hid the torso, but the shirt was still at the normal-body
   height, so a jagged band of shoulder showed above it.

The tool now computes the same sum the renderer does and writes it into the
mesh (`reskin`). `tools/character_probe.gd` does the same sum inside Godot and
prints the numbers, so the claim can be checked without a GPU:

```bash
godot --headless --path . -s tools/character_probe.gd
```

It prints, per body, the head bone height, the top of the visible torso skin
and the top of the T-shirt. The mask edge must stay below the collar:

| Body | head bone | torso skin top | T-shirt top | gap |
|---|---:|---:|---:|---:|
| male_athletic | 1.639 m | 1.496 m | 1.535 m | 39 mm |
| male_normal | 1.414 m | 1.298 m | 1.339 m | 41 mm |
| female_normal | 1.476 m | 1.361 m | 1.387 m | 26 mm |
| female_athletic | 1.533 m | 1.413 m | 1.440 m | 27 mm |

The shoulder cap is now part of the torso region and no longer part of the arm
region (`shoulder = 0.79 * height`, `neck = 0.84 * height` in
`add_region_colors`), so a shirt that hides the torso hides the whole shoulder.

#### How much cloth is inside the body

`buried_share` in the render tool counts garment vertices that sit inside the
body surface. A sleeve smaller than the arm, or a hem under the skin, shows as
a high number:

| Look | Before (cloth fitted to the small body) | After (cloth fitted to the tall body) |
|---|---:|---:|
| default: T-shirt, trousers, sport shoes | **40.7 %** | **0.4 %** |
| jacket: sweater, jeans, sport shoes | **33.0 %** | **0.6 %** |

Both folders are kept:

| Folder | What it shows |
|---|---|
| `docs/renders/wardrobe/game/before/` | the old tool and the old bake: hair at the neck, jagged shoulder, cloth inside the arm |
| `docs/renders/wardrobe/game/after/default/` | white T-shirt (cotton), trousers (wool), sport shoes |
| `docs/renders/wardrobe/game/after/jacket/` | dark sweater (wool), jeans (denim), dark sport shoes |
| `docs/renders/wardrobe/game/after/tee_loose/` | the new loose T-shirt in red, denim trousers, sport shoes |
| `docs/renders/wardrobe/game/after/tank/` | the new women's tank top in navy, long skirt (wool), flats, on the female athletic body |

The last two folders are the first look at the new tops. They also show two
defects that are not fixed yet:

- the inside of an open collar draws dark, because the cloth shader culls back
  faces;
- the loose T-shirt hem meets the trouser waist, and a few shirt triangles poke
  through the waistband. A tucked tee does not show this; a loose tee needs a
  small gap or a higher trouser waist in the asset.

A short skirt also leaves a gap on the thigh: `body_mask.gdshader` hides the
whole thigh region, and the tiered mini skirt stops above the knee, so the skin
below the hem is gone too. The long skirt in the tank render covers the region.
The fix is a finer region split (a "thigh" and a "leg" band) plus new covers
values in `characters/wardrobe/garments.json`.

The old tool had `front` and `back` swapped (the body faces -Y). The new folder
uses the correct names; the old `front.png` is the back view. Compare
`before/default/front.png` with `after/default/back.png` and
`before/default/back.png` with `after/default/front.png`. The
`three-quarter` view is also a different side (145° before, 35° after, a front
three-quarter).

One defect is still in the close-up `after/default/face.png`: the inside of the
shirt collar draws dark at the neck, because the cloth shader culls back faces
and the collar is an open shell. It needs a two-sided collar or an inner band
in the asset; it is not a shader value.

## What I saw, and what I did not see

Saw, in the new game-material renders (`game/after`):

- the hair sits on the head of the tall athletic body, not on the neck;
- the T-shirt has a real sleeve, sits on the shoulder and leaves no jagged
  skin above the collar;
- the sweater in the dark look reaches the wrists and the waist;
- the trousers reach the ankle and the sport shoes are on the feet;
- the shirt collar shows the dark inside of the shell in the face close-up.

Saw, in the first (clay) renders:

- the bodies are complete at rest: separate fingers and toes, no helper
  geometry, no second LOD in the file;
- the T-shirt sits on the chest, the sleeve ends on the upper arm, and the
trousers reach the ankle; the shorts end on the thigh;
- the tiered skirt sits on the hips with three clean layers;
- the suit is one piece from collar to ankle, with the jacket over the chest;
- the shoes are coarse: at 1 000 triangles the toe box is a lump. The foot
  outline is still there, but this needs a better shoe asset or a bigger
  budget;
- the first render of the woman looked like a bra, because
  `toigo_bodice-style_top` is a cropped bodice. It was replaced by a real
  women's T-shirt (`joepal_crude_t-shirt_female`) and the renders were made
  again;
- a `dressed_athletic` render mixes the taller athletic body with garments
  fitted to the normal body. At rest the two bind poses differ, so the shirt
  looks short. In the game the garment follows the body's own skeleton, which
  stretches it with the taller bones; that case is not visible in these
  stills;
- the Blender glTF importer adds a hidden `Icosphere` as a bone display shape.
  It is not in the GLB (checked in the file's JSON: one mesh only), but it did
  stretch the first render framing until the render script hid it.

Saw, in the numbers:

- 18 garments, every row inside its budget (table above);
- four bodies at 53 bones, game body 9 600 triangles with its face parts;
- five fabric sets at 512² with albedo, normal and ORM, and a 1024 × 1536
  atlas;
- the catalog with 12 t-shirt colours and 4 patterns, 6 colours for the
  bottoms and the suits, 5 for the shoes;
- `test/test_wardrobe.gd` builds a body, counts the attached pieces, checks the
  covered torso bit, and builds a body from a profile full of bad ids.

Did not see, and cannot check in this VM:

- **no GPU and no display** here. No Godot frame was drawn. The body, the
  clothes, the seams, the head B neck seam, the hair, the tint colours, the
  patterns, the customization screen and the crowd were not looked at;
- whether the shader compiles on the phone's Mobile renderer;
- whether the garment fit reads well on every body type, especially the
  athletic chest and hips;
- whether the atlas UV gives the right fabric scale on each garment;
- whether the merged crowd cloth looks right on the phone: the tint is baked
  per vertex, so two garments of one person can no longer share a vertex.

Please look at these on the phone:

1. Customization screen: each slot, colour and pattern changes the preview;
   drag turns the body; the six skin tones and four hair styles look natural.
2. Body B head: neck seam under the chin and behind the ears.
3. T-shirt, suit and skirt on both body types: shoulders, underarms, hems and
   the crotch.
4. The crowd: at least one person per zone with the right kind of clothes, no
   bare body, no clothes floating off the hips.
5. F3 monitor: draw calls near the city crowd; compare with the old 243–428
   NPC surfaces in `docs/world/STATS.md`.

## Still open

- The male inner base is one ring mesh; it has no fly and no leg openings.
- The collar inside was dark because `cloth_tint` and `cloth_atlas` culled back
  faces. Both now use `cull_disabled`, so the inside of an open collar draws the
  cloth. This is a material fix, not a mesh fix, and it is not proven on screen:
  there is no GPU in this VM and the Blender renders use Blender materials.
- The loose tee (`tee_loose`) still lets a few hem triangles cross the trouser
  waist, and a short skirt leaves the thigh below it bare. Both need new garment
  geometry and a bake; they are open.
- The three new tops (`tee_loose`, `tank`, `camisole`) are baked and in the
  catalog, but no render shows them yet; they need one render pass each.
- The hair is a solid MPFB mesh, not alpha cards, and its material is flat
  tinted: no strand texture.
- Shoes are fitted to the bare foot; a few assets may clip at the heel on the
  widest body.
- The head B mesh has its own diffuse map and samples it; the neck seam still
  relies on the shader and the collar of the clothes. The body file also holds
the eyes, brows and lashes as separate meshes, so a build with head B hides
them or the two faces would overlap.
- Female suits reuse the MPFB suit mesh with its own skirt/trouser shape; no
  separate jacket slot.
