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
| God rays / light shafts | kapalı | kapalı | hacimsel sisin içinde | kapalı | kapalı | kapalı |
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
- `Efekt: sis gerçek, glow gerçek, grade gerçek: otomatik, SSAO gerçek, ...`

The effect list is built from the renderer name and the quality level, so it
says "sahte" whenever the engine cannot do the effect.

## What is still missing

- **Baked AO in the vertex colour.** Not done. Mobile AO is the ORM map and
  the ambient light only.
- **Fake god rays** (additive shaft toward the sun, window shafts, sunrise
  radial blur, dust particles). Not done.
- **Depth of field.** Not done; the engine supports it in Mobile, but no
  camera attributes are set yet.
- **Procedural detail normals and macro colour noise** on ground and walls.
  Not done.
- **SSR on wet asphalt and car glass.** Not done.
- **LightmapGI.** Scene not prepared; see `tools/bake_lightmaps.md`.
