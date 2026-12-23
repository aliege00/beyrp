# assets/textures/ — ground PBR sets

Seven 1K sets from **Poly Haven** (CC0). `tools/fetch_textures.sh` downloads them
and writes the `source.json` next to each set. Every set has four maps:

| File | Map | Channels |
|---|---|---|
| `<name>_albedo_1k.jpg` | base colour | sRGB RGB |
| `<name>_normal_1k.jpg` | tangent normal | OpenGL (+Y up), RGB |
| `<name>_orm_1k.jpg` | packed AO / roughness / metal | R = AO, G = roughness, B = metal |
| `<name>_height_1k.jpg` | height (displacement) | greyscale in RGB |

Poly Haven calls the packed map `arm` (ambient/roughness/metal); the fetch
script saves it as `orm` so the shader and the code use one name.

| Folder | Look | Poly Haven asset |
|---|---|---|
| `grass/` | patchy moss-grass | `grass_ground` |
| `sand/` | coarse pale sand | `coast_sand_04` |
| `dirt/` | wet mud / bare soil | `brown_mud_03` |
| `gravel/` | red-brown loose gravel | `rocky_gravel` |
| `asphalt/` | dark cracked asphalt | `asphalt_02` |
| `sidewalk/` | grey concrete pavers | `concrete_pavers_02` |
| `rock/` | weathered stone | `worn_rock_natural_01` |

`zones/` holds the RGBA maps the ground shader reads (see
`docs/terrain/README.md` and `docs/world/README.md`). They are made here by
`tools/gen_zone_map.py` and `tools/gen_world_zone_map.py`, not downloaded.

`world/` holds the surfaces of the world map: building facades, wood, roof
tiles, stucco, painted walls, floor tiles, bark, awning canvas, four foliage
alpha maps and a normal map for each. They are made by
`tools/gen_world_textures.py`, except the three `facade_*` images, which came
from the image tool. `tools/set_texture_imports.sh` also patches their import
settings.

## Import settings (Android)

`tools/set_texture_imports.sh` sets every map to:

- `compress/mode=2` — VRAM compressed.
- `compress/normal_map=1` on `*_normal_*` — normal data, not colour.
- `mipmaps/generate=true` — the ground is seen at a shallow angle on a phone.
- `detect_3d/compress_to=0` — no surprise re-import when the texture is used in 3D.

The project setting `rendering/textures/vram_compression/import_etc2_astc=true`
makes the importer write **ETC2/ASTC** blocks for Android as well as S3TC for
desktop. Godot's ProjectSettings page says this is an override that forces
ETC2 (low quality / normal maps) and ASTC 4×4 (high quality) blocks. Confirmed
in the generated `.import` files:

```text
metadata={"imported_formats": ["s3tc_bptc", "etc2_astc"], "vram_texture": true}
```

Memory at 1K with mipmaps, VRAM compressed: 1.33 MiB per RGBA texture, so one
set (albedo + normal + ORM + height) is about 5.3 MiB. The height maps are not
in a texture array and are only loaded by the terrain material.
