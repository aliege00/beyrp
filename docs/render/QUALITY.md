# Render look by renderer and quality

Godot 4.7 renderer page: <https://docs.godotengine.org/en/4.7/tutorials/rendering/renderers.html>
Depth of field: <https://docs.godotengine.org/en/4.7/classes/class_cameraattributespractical.html>

`project.godot`: `rendering/renderer/rendering_method="forward_plus"`,
`rendering/renderer/rendering_method.mobile="mobile"`.
Desktop (this machine, editor, Windows/Linux export) = **Forward+**.
Android = **Mobile**. The Compatibility renderer is not used.

## Effect table

gerçek = the engine effect. sahte = a cheap stand-in that is on screen now.
kapalı = off.

| Effect | Forward+ LOW | Forward+ MED | Forward+ HIGH | Mobile LOW | Mobile MED | Mobile HIGH |
| --- | --- | --- | --- | --- | --- | --- |
| Fog, depth + height | gerçek | gerçek | gerçek | gerçek | gerçek | gerçek |
| Aerial perspective | gerçek 0.5 | gerçek 0.5 | gerçek 0.5 | gerçek 0.5 | gerçek 0.5 | gerçek 0.5 |
| Volumetric fog | kapalı | gerçek 0.002 | gerçek 0.004 | yok (engine) | sahte: height fog | sahte: height fog |
| God rays / light shafts | gerçek 0.35 (ekran) | gerçek 0.55 (ekran) | gerçek 0.8 (ekran) | gerçek 0.35 (ekran) | gerçek 0.55 (ekran) | gerçek 0.8 (ekran) |
| SSAO | kapalı | gerçek | gerçek | yok (engine) | sahte: ORM AO | sahte: ORM AO |
| SDFGI | kapalı | kapalı | gerçek | yok (engine) | sahte: sky ambient | sahte: sky ambient |
| SSIL | kapalı | kapalı | kapalı | yok | yok | yok |
| VoxelGI | kullanılmıyor | kullanılmıyor | kullanılmıyor | yok | yok | yok |
| LightmapGI | yok | yok | yok (açık dünya) | yok | yok | yok |
| Planar water reflection | kapalı | düşük çözünürlük | yüksek çözünürlük | kapalı | düşük | yüksek |
| SSR (ıslak asfalt, cam) | kapalı | kapalı | kapalı | yok | yok | yok |
| Glow | gerçek 0.6 | gerçek 0.6 | gerçek 0.6 | gerçek | gerçek | gerçek |
| Adjustments (grade) | gerçek | gerçek | gerçek | gerçek | gerçek | gerçek |
| Depth of field | kapalı | kapalı | kapalı | kapalı | kapalı | kapalı |
| Shadow distance | 70 m | 110 m | 140 m | 70 m | 110 m | 140 m |
| Camera far | 600 m | 1000 m | 1500 m | 600 m | 1000 m | 1500 m |

SSIL, VoxelGI and SSR are off on every level: the map is 1600 m of open
street, and none of the three pays off there. They are listed so the table
matches the engine.

### God rays

`assets/shaders/god_ray.gdshader` + `scripts/world/god_rays.gd`. One 2×2 quad
is put on the whole screen by the vertex stage, so the effect is **one additive
pass and one draw call**, with no depth texture, no blur and no texture read.
The streaks are an analytic sine around the sun's screen position, bent by one
value-noise tap. A raycast toward the sun every 0.2 s hides the shafts when a
building or a hill stands between the camera and the sun, and the shafts fade
out when the sun is below the horizon or off screen. The strength per quality
level is 0.35 / 0.55 / 0.8 (LOW / MEDIUM / HIGH) and the streak count is
8 / 11 / 14. F3 shows the live strength and the state: on, off (sun hidden),
calm or missing. Picture: [`docs/screens/look/god_ray.png`](../screens/look/god_ray.png)
(HIGH, camera turned into the sun).

## Ground brightness

The Poly Haven asphalt and soil maps are close to real reflectance, so under
the ACES grade the ground read almost black once the thick fog was gone. Two
knobs fix it:

- `albedo_gain` in `assets/shaders/ground_blend.gdshader` (default 1.7) lifts
the blended ground albedo. `GroundPatch.albedo_gain` sets it.
- `tint` in `WorldMaterials.TEXTURED` lifts the flat road and pavement meshes:
asphalt 1.5, sidewalk 1.35.

The grade's ambient colour now reaches the scene: the ambient source is the
sky with `ambient_light_sky_contribution = 0.7`, so the remaining 30 % is the
profile's `ambient` colour. Before this, `ambient_light_color` was ignored and
a night grade kept the day sky's fill light.

Before/after, same camera, LOW, grade 0:
[`docs/screens/look/fog_before.png`](../screens/look/fog_before.png) and
[`docs/screens/look/fog_after.png`](../screens/look/fog_after.png).

## Grades (5)

`scripts/world/look_profiles.gd`. Each grade sets fog colour and density,
ambient light, contrast, saturation, brightness, exposure and glow. They are
Environment Adjustments, so a phone shows the same grade as the desktop.

| Index | Name | Used automatically |
| --- | --- | --- |
| 0 | Doğal | day, suburb and forest |
| 1 | Sıcak gün batımı | 16:30 to 21:00 |
| 2 | Soğuk gece | 21:00 to 05:30 |
| 3 | Gri-mavi şehir | day, city |
| 4 | Canlı plaj | any hour, beach |

Settings → Görünüm picks one look, or "Otomatik" follows the clock and the
zone. The change blends over about 2 s.

## Cost

Measured on this machine (CPU Vulkan, lavapipe): one 1280×720 still of the
built world takes 60–180 s. That number says nothing about a phone, so the
frame budget gate in `tools/check.sh` and the F3 line are the real numbers.

Not measured: triangle and draw-call counts per quality with the new far
plane. Run F3 on the phone at LOW, then at MEDIUM.

## F3 line

`FPS`, physics time, draw calls, objects, triangles, car speed, world quality,
then two new lines:

- `Renderer forward_plus | Kalite HIGH`
- `Efekt: sis gerçek, glow gerçek, grade gerçek: otomatik, SSAO gerçek,
  god ray gerçek (ekran ışını) % 70, 11 çizgi, ...`

The effect list is built from the renderer name and the quality level, so it
says "sahte" whenever the engine cannot do the effect.

## What is still missing

- **Baked AO in the vertex colour.** Not done. Mobile AO is the ORM map and
  the ambient light only.
- **Window shafts, sunrise radial blur and dust particles.** Not done. The
  sun shafts themselves are done (see above).
- **Depth of field.** Not done; the engine supports it in Mobile, but no
  camera attributes are set yet.
- **Procedural detail normals and macro colour noise** on ground and walls.
  Not done.
- **SSR on wet asphalt and car glass.** Not done.
- **LightmapGI.** Scene not prepared; see `tools/bake_lightmaps.md`.
