#!/usr/bin/env bash
# Forces the ground texture import settings the game needs on Android:
#   - VRAM compression (compress/mode=2 -> ETC2/ASTC when
#     rendering/textures/vram_compression/import_etc2_astc is on)
#   - mipmaps on (the ground is seen at a steep angle on a phone)
#   - normal maps imported as normal data, not as colour
# Run after adding a texture, then open the editor once to reimport.
set -euo pipefail
cd "$(dirname "$0")/.."

# The zone maps and the decals keep their own settings: the zone map is a
# mask and must not band, so it stays lossless.
for f in assets/textures/{grass,sand,dirt,gravel,asphalt,sidewalk,rock}/*.import; do
  case "$f" in
  *_normal_*) normal=1 ;;
  *) normal=0 ;;
  esac
  sed -i \
    -e 's|^compress/mode=.*|compress/mode=2|' \
    -e "s|^compress/normal_map=.*|compress/normal_map=$normal|" \
    -e 's|^mipmaps/generate=.*|mipmaps/generate=true|' \
    -e 's|^detect_3d/compress_to=.*|detect_3d/compress_to=0|' \
    "$f"
done
# World surfaces: same settings, but the four foliage maps keep lossless
# compression so the alpha cut-out of a leaf card stays clean.
for f in assets/textures/world/*.import; do
  case "$f" in
  *_normal.png.import) normal=1 ;;
  *) normal=0 ;;
  esac
  case "$f" in
  */leaves.png.import | */pine.png.import | */grass_tuft.png.import | */palm_frond.png.import)
    mode=0 ;;
  *) mode=2 ;;
  esac
  sed -i \
    -e "s|^compress/mode=.*|compress/mode=$mode|" \
    -e "s|^compress/normal_map=.*|compress/normal_map=$normal|" \
    -e 's|^mipmaps/generate=.*|mipmaps/generate=true|' \
    -e 's|^detect_3d/compress_to=.*|detect_3d/compress_to=0|' \
    "$f"
done

# Character cloth: mipmaps on, because a garment is small on a phone screen
# and shimmers without them. The maps stay lossless; they are small.
for f in assets/textures/fabric/*/*.import assets/textures/fabric/atlas_*.import; do
  case "$f" in
  */normal.png.import | */atlas_normal.png.import) normal=1 ;;
  *) normal=0 ;;
  esac
  sed -i \
    -e "s|^compress/normal_map=.*|compress/normal_map=$normal|" \
    -e 's|^mipmaps/generate=.*|mipmaps/generate=true|' \
    -e 's|^detect_3d/compress_to=.*|detect_3d/compress_to=0|' \
    "$f"
done

echo "set_texture_imports.sh: patched $(ls assets/textures/*/*.import assets/textures/world/*.import assets/textures/fabric/*/*.import assets/textures/fabric/atlas_*.import | wc -l) files"
