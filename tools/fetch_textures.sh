#!/usr/bin/env bash
# Downloads the 1K ground PBR sets from Poly Haven into assets/textures/.
# Each set has four maps: albedo (diffuse), normal (GL), ORM (AO/rough/metal
# packed by Poly Haven as "arm") and a separate height map ("disp").
# All files are CC0. Re-run it to repair a checkout; it skips files it has.
set -euo pipefail
cd "$(dirname "$0")/.."

BASE="https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k"
# name used in the project -> Poly Haven asset slug
SETS="
grass:grass_ground
sand:coast_sand_04
dirt:brown_mud_03
gravel:rocky_gravel
asphalt:asphalt_02
sidewalk:concrete_pavers_02
rock:worn_rock_natural_01
"

mkdir -p assets/textures
for row in $SETS; do
  name="${row%%:*}"
  slug="${row##*:}"
  out="assets/textures/$name"
  mkdir -p "$out"
  for pair in albedo:diff normal:nor_gl orm:arm height:disp; do
    dst="${pair%%:*}"
    src="${pair##*:}"
    file="$out/${name}_${dst}_1k.jpg"
    if [ -f "$file" ]; then
      echo "skip $file"
      continue
    fi
    echo "get  $file"
    curl -sSfL -m 120 -A "Mozilla/5.0" -o "$file" "$BASE/$slug/${slug}_${src}_1k.jpg"
  done
  echo "{\"name\": \"$name\", \"poly_haven_slug\": \"$slug\", \"license\": \"CC0\"}" >"$out/source.json"
done
echo "fetch_textures.sh: done"
