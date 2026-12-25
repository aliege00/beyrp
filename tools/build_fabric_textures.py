"""Build the small fabric library from ambientCG CC0 material zips.

    python3 tools/build_fabric_textures.py --fetch
    python3 tools/build_fabric_textures.py

Each fabric gets a grey albedo, a normal map and one ORM map (R ambient
occlusion, G roughness, B metal), 512 x 512, under
`assets/textures/fabric/<name>/`. The grey albedo is what the cloth shader
tints, so one texture set gives every colour.

The five sets are combined into one 2 x 3 atlas (`atlas_*.png`), which the NPC
cloth material samples with a tile index. That keeps one texture and one
material for the whole crowd.

`--fetch` downloads the 1K JPG zips from ambientCG (CC0) into
`assets/textures/fabric/raw/`, which is gitignored. The licence and source of
each set are written to `source.json`.
"""

import json
import os
import sys
import zipfile
import urllib.request

from PIL import Image, ImageEnhance, ImageOps

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "assets", "textures", "fabric")
RAW = os.path.join(OUT, "raw")
SIZE = 512
ATLAS_COLUMNS = 2
ATLAS_ROWS = 3
# Every fabric albedo lands inside this band, so the tint is the colour.
TARGET_LOW = 0.62
TARGET_HIGH = 0.98

FABRICS = [
    ("cotton", "Fabric030", "Fabric 030", "cotton weave"),
    ("denim", "Fabric066", "Fabric 066", "denim twill"),
    ("wool", "Fabric062", "Fabric 062", "wool suiting"),
    ("sports", "Fabric026", "Fabric 026", "sports knit"),
    ("leather", "Leather011", "Leather 011", "shoe leather"),
]


def fetch(asset):
    os.makedirs(RAW, exist_ok=True)
    path = os.path.join(RAW, asset + ".zip")
    if os.path.exists(path):
        return path
    url = "https://ambientcg.com/get?file=%s_1K-JPG.zip" % asset
    print("download", url)
    urllib.request.urlretrieve(url, path)
    return path


def find_member(names, token):
    for name in names:
        base = os.path.basename(name)
        if token.lower() in base.lower() and base.lower().endswith(".jpg"):
            return name
    return None


def extract(asset, token, destination):
    path = os.path.join(RAW, asset + ".zip")
    with zipfile.ZipFile(path) as archive:
        member = find_member(archive.namelist(), token)
        if member is None:
            raise SystemExit("%s: no %s map" % (asset, token))
        with archive.open(member) as handle:
            image = Image.open(handle).convert("RGB")
    image = image.resize((SIZE, SIZE), Image.LANCZOS)
    image.save(destination)
    return image


def grey(image):
    """A bright grey albedo, so one texture set can take any colour.

    The CC0 colour maps differ a lot in brightness: leather is about eight
    times darker than wool. A tinted albedo must not carry that difference, or
    the same red reads as near black on leather and pale pink on wool. The
    weave is kept and squeezed into one bright band, so the tint alone decides
    the colour.
    """
    grey_image = image.convert("L")
    grey_image = ImageEnhance.Contrast(grey_image).enhance(1.15)
    grey_image = ImageOps.autocontrast(grey_image, cutoff=1)
    low = int(TARGET_LOW * 255)
    high = int(TARGET_HIGH * 255)
    grey_image = grey_image.point(lambda value: low + (high - low) * value // 255)
    return grey_image.convert("RGB")


def build_orm(asset, folder):
    try:
        ao = extract(asset, "AmbientOcclusion", os.path.join(folder, "ao.png"))
    except SystemExit:
        ao = Image.new("RGB", (SIZE, SIZE), (255, 255, 255))
    rough = extract(asset, "Roughness", os.path.join(folder, "roughness.png"))
    orm = Image.merge("RGB", (ao.convert("L"), rough.convert("L"), Image.new("L", (SIZE, SIZE), 0)))
    orm.save(os.path.join(folder, "orm.png"))
    if os.path.exists(os.path.join(folder, "ao.png")):
        os.remove(os.path.join(folder, "ao.png"))
    os.remove(os.path.join(folder, "roughness.png"))
    return orm


def build_atlas(images, name):
    atlas = Image.new("RGB", (SIZE * ATLAS_COLUMNS, SIZE * ATLAS_ROWS), (128, 128, 128))
    for index, image in enumerate(images):
        column = index % ATLAS_COLUMNS
        row = index // ATLAS_COLUMNS
        atlas.paste(image, (column * SIZE, row * SIZE))
    atlas.save(os.path.join(OUT, name))
    return atlas


def main():
    should_fetch = "--fetch" in sys.argv
    os.makedirs(OUT, exist_ok=True)
    albedos = []
    normals = []
    orms = []
    for name, asset, title, _description in FABRICS:
        folder = os.path.join(OUT, name)
        os.makedirs(folder, exist_ok=True)
        if should_fetch:
            fetch(asset)
        if not os.path.exists(os.path.join(RAW, asset + ".zip")):
            raise SystemExit("missing %s.zip; run with --fetch" % asset)
        colour = extract(asset, "Color", os.path.join(folder, "source_albedo.png"))
        albedo = grey(colour)
        albedo.save(os.path.join(folder, "albedo.png"))
        os.remove(os.path.join(folder, "source_albedo.png"))
        normal = extract(asset, "NormalGL", os.path.join(folder, "normal.png"))
        orm = build_orm(asset, folder)
        albedos.append(albedo)
        normals.append(normal)
        orms.append(orm)
        with open(os.path.join(folder, "source.json"), "w", encoding="utf-8") as handle:
            json.dump(
                {
                    "name": name,
                    "ambientcg": title,
                    "asset_id": asset,
                    "url": "https://ambientcg.com/view?id=%s" % asset,
                    "download": "https://ambientcg.com/get?file=%s_1K-JPG.zip" % asset,
                    "license": "CC0 1.0",
                    "maps": {"albedo": "albedo.png", "normal": "normal.png", "orm": "orm.png"},
                    "size": [SIZE, SIZE],
                    "note": "Grey albedo is made here from the CC0 Color map so the "
                    "cloth shader can tint it; normal and ORM come from the same pack.",
                },
                handle,
                indent=2,
            )
        print("built", name)
    build_atlas(albedos, "atlas_albedo.png")
    build_atlas(normals, "atlas_normal.png")
    build_atlas(orms, "atlas_orm.png")
    with open(os.path.join(OUT, "atlas.json"), "w", encoding="utf-8") as handle:
        json.dump(
            {
                "size": [SIZE * ATLAS_COLUMNS, SIZE * ATLAS_ROWS],
                "tile": [SIZE, SIZE],
                "columns": ATLAS_COLUMNS,
                "rows": ATLAS_ROWS,
                "order": [name for name, _asset, _title, _description in FABRICS],
                "license": "CC0 1.0 (ambientCG)",
            },
            handle,
            indent=2,
        )
    print("atlas", SIZE * ATLAS_COLUMNS, "x", SIZE * ATLAS_ROWS)


main()
