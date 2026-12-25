# World look — light, sky, water and the frame budget

This page lists every visual effect in the open world, the shader or engine
feature behind it, and the quality level that turns it on. The world runs the
**Mobile** renderer, so two effects have a fallback: true volumetric fog and
SSAO do not exist there.

Read the code in `scripts/world/world_environment.gd`,
`scripts/world/planar_reflection.gd`, `assets/shaders/sky_clouds.gdshader`,
`assets/shaders/water.gdshader` and `scripts/world/world_materials.gd`.

| Effect | How it is made | LOW | MEDIUM | HIGH |
|---|---|:--:|:--:|:--:|
| Procedural noise | Value noise / FBM in the sky, water, cloth and body shaders; the ground already used it for the zone border and tiling | yes | yes | yes |
| Normal mapping | Normal maps on ground, buildings, props and clothes; the water normal is analytic | yes | yes | yes |
| Roughness map | ORM maps on the natural texture sets (asphalt, sidewalk, grass, sand, rock, dirt, gravel) and on cloth | yes | yes | yes |
| Ambient occlusion | Texture AO from the same ORM map (R channel). SSAO only in Forward+/Compatibility | texture AO | texture AO | texture AO + SSAO on desktop |
| Soft directional shadows | `shadow_blur`, sun angular size 0.15°–0.45°, 2 shadow splits at LOW, 4 at MEDIUM/HIGH, 2048 shadow map, soft filter quality 2 | yes | yes | yes |
| Planar reflection | Mirrored camera in a `SubViewport` under the water plane; the water samples it | off | 384×216, every 2nd frame | 512×288, every frame |
| Water caustics | Two moving noise layers in the water shader, shallow band only | off | 0.55 | 0.55 |
| Fresnel rim light | Fresnel term added to body, cloth, crowd-cloth and water shaders | yes | yes | yes |
| Volumetric fog | `Environment.volumetric_fog_*`; **Forward+ only**, so the Mobile build uses height fog + aerial perspective instead | height fog | height fog | height fog; volumetric on Forward+ |
| ACES filmic tone mapping | `Environment.TONE_MAPPER_ACES`, white 6.0; the menu uses the same grade | yes | yes | yes |

## The sky

`assets/shaders/sky_clouds.gdshader` draws the gradient, the sun disk and four
octaves of value-noise clouds on a plane above the camera. A slow drift moves
the clouds. There is no sky texture, so the sky costs no texture memory; the
shader runs once per frame on the sky, not per object.

## Water

The sea is one plane. The shader adds the swell in the vertex stage, then in
the fragment stage:

- a two-layer analytic normal,
- foam on the crests and at the shoreline,
- caustic lines on the shallow band (MEDIUM and HIGH),
- a Fresnel term that mixes the analytic sky colour with the reflection image,
- a thin bright rim on the crests.

The reflection pass is off at LOW: `reflection_strength` is 0, the shader never
samples a texture and the `SubViewport` does not render.

The reflection is a mirrored camera, not a real mirror: the water samples the
image at the screen coordinate with a small normal offset. That is an
approximation. A big wave can show a smeared reflection. It is cheap and it
reads well from the beach.

## Ambient occlusion

The world materials load `<set>_orm_1k.jpg` (R AO, G roughness, B metal) and
use it for both `roughness_texture` and `ao_texture`, so one texture sample
feeds two channels. The facade and prop sets have no ORM file; they keep a
plain roughness value.

The engine refuses SSAO in the Mobile renderer (`Screen-space ambient occlusion
is only available when using the Forward+ or Compatibility renderers`). The rig
asks for SSAO only when the renderer is Forward+ or Compatibility, so the
Mobile build does not print that error. On desktop Forward+ HIGH adds SSAO.

## Performance work in this step

- **Crowd clothes merged into one surface.** `CrowdMerge` copies every garment
  of one NPC into one mesh. The tint, atlas tile and pattern are baked into the
  vertex `COLOR` and `UV2`, so people with different clothes share one draw
  call. Per person: **10.5 → 6.5 draw calls** at LOW, **10.4 → 6.4** at HIGH.
  Crowd surfaces at LOW: 283 → 175; at HIGH: 488 → 300.
- **Fewer shadow splits at LOW** (2 instead of 4) and a 2048 shadow map.
- **Reflection and caustics off at LOW.**
- The LOW cold build fell from **5.5 s to about 5.0 s** (4.98 s in the last
  run). This is inside the 5 s goal but close to it; a second run can cross the
  line. The gate still checks triangles and draw calls, not build time.

The numbers are in [`STATS.md`](STATS.md).

## What was seen and what was not

Seen: the headless numbers above, the shader files, the material settings, the
GUT tests (157) and the full `tools/check.sh` gate. The crowd merge was
measured on the built scene: 6.5 draw calls per person at LOW.

Not seen: any pixel of this. The VM has no GPU. The sky clouds, the caustics,
the reflection, the soft shadow edge, the Fresnel rim, the ACES grade, the
SSAO on desktop and the water colours were **not looked at**. A real frame on a
phone can differ from the settings here.

What to check on the phone:

1. The sky: do the clouds move, and is the horizon clean?
2. The sea: reflection follows the camera, no upside-down image, caustics not
   too bright, shoreline foam.
3. Shadow edges: soft but not blurry; no shadow acne on the ground.
4. The crowd up close: one cloth surface per person, colours and patterns still
   different. Wash and print patterns fall back to plain in the merged crowd,
   because the merged shader has three patterns.
5. Frame time at HIGH (reflection every frame) versus LOW; watch
   `Performance.RENDER_DRAW_CALLS_IN_FRAME`.

## Changing the numbers

The quality levels live in `scripts/world/world_detail.gd` and
`scripts/world/world_environment.gd`. The settings screen already exposes the
world quality; a new world picks it up at build time. The reflection size and
update rate are in `planar_reflection.gd`; the caustic and reflection strength
are in `world_environment.gd`; the sun, the exposure and the fog are in
`world_environment.gd`.

If the reflection is too expensive on a phone, set its `update_every` higher,
lower the viewport size, or drop the reflection from MEDIUM. If the build time
matters more, merge the body face parts as well (eyebrow, lashes and head) —
they keep separate materials today.
