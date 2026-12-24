extends Node
## Writes `resources/wardrobe_catalog.tres` from the build report.
##
## Run headless after `tools/blender/build_wardrobe.py`:
##
##   godot --headless --path . tools/build_wardrobe_catalog.tscn
##
## The catalog holds the ids, names, slots, meshes, fabrics and the colour and
## pattern variants. The colour palettes are here, not in the game, so a new
## palette needs one command and no scene edit.

const REPORT_PATH: String = "res://assets/characters/wardrobe/report.json"
const CATALOG_PATH: String = "res://resources/wardrobe_catalog.tres"
const MESH_DIR: String = "res://assets/characters/wardrobe/"

## Twelve t-shirt colours. The rest of the clothes use the first N of these.
const PALETTE: Array[Color] = [
	Color(0.86, 0.86, 0.84),
	Color(0.09, 0.1, 0.12),
	Color(0.16, 0.22, 0.36),
	Color(0.55, 0.12, 0.12),
	Color(0.12, 0.38, 0.3),
	Color(0.62, 0.5, 0.2),
	Color(0.42, 0.44, 0.47),
	Color(0.74, 0.68, 0.56),
	Color(0.26, 0.34, 0.48),
	Color(0.7, 0.43, 0.47),
	Color(0.32, 0.24, 0.2),
	Color(0.5, 0.56, 0.6),
]

const TOP_COLOURS: int = 12
const BOTTOM_COLOURS: int = 6
const OUTFIT_COLOURS: int = 6
const FEET_COLOURS: int = 5
const UNDERWEAR_COLOURS: int = 6
const TOP_PATTERNS: Array[String] = ["plain", "stripes", "checks", "print"]
const BOTTOM_PATTERNS: Array[String] = ["plain", "stripes", "pinstripe", "wash"]
const OUTFIT_PATTERNS: Array[String] = ["plain", "pinstripe", "checks"]
const FEET_PATTERNS: Array[String] = ["plain", "wash"]
const UNDERWEAR_PATTERNS: Array[String] = ["plain"]


func _ready() -> void:
	var report := _read(REPORT_PATH)
	var garments: Dictionary = report.get("garments", {})
	var catalog := WardrobeCatalog.new()
	for id: String in garments.keys():
		var row: Dictionary = garments[id]
		var item := WardrobeItem.new()
		item.id = id
		item.display_name = str(row.get("name", id))
		item.slot = str(row.get("slot", "top"))
		item.gender = str(row.get("gender", "unisex"))
		var files: Dictionary = row.get("files", {})
		var lod1_files: Dictionary = row.get("lod1_files", {})
		var male_file := str(files.get("male", files.get("female", "")))
		var female_file := str(files.get("female", ""))
		item.mesh_path = MESH_DIR + male_file if not male_file.is_empty() else ""
		item.mesh_path_female = (
			MESH_DIR + female_file
			if not female_file.is_empty() and female_file != male_file
			else ""
		)
		item.lod1_path = MESH_DIR + str(lod1_files.get("male", lod1_files.get("female", "")))
		item.fabric = str(row.get("fabric", "cotton"))
		item.covers = PackedStringArray(row.get("covers", []))
		item.triangles = int(row.get("triangles", 0))
		item.colours = _colours(item.slot)
		item.patterns = _patterns(item.slot)
		catalog.items.append(item)
	var error := ResourceSaver.save(catalog, CATALOG_PATH)
	print(
		(
			"catalog: %d items, %d materials, error %d"
			% [catalog.items.size(), ClothMaterial.FABRICS.size(), error]
		)
	)


func _colours(slot: String) -> PackedColorArray:
	var count := TOP_COLOURS
	match slot:
		"top":
			count = TOP_COLOURS
		"bottom":
			count = BOTTOM_COLOURS
		"outfit":
			count = OUTFIT_COLOURS
		"feet":
			count = FEET_COLOURS
		"underwear":
			count = UNDERWEAR_COLOURS
	var colours := PackedColorArray()
	for index: int in range(count):
		colours.append(PALETTE[index % PALETTE.size()])
	return colours


func _patterns(slot: String) -> PackedStringArray:
	match slot:
		"top":
			return PackedStringArray(TOP_PATTERNS)
		"bottom":
			return PackedStringArray(BOTTOM_PATTERNS)
		"outfit":
			return PackedStringArray(OUTFIT_PATTERNS)
		"feet":
			return PackedStringArray(FEET_PATTERNS)
	return PackedStringArray(UNDERWEAR_PATTERNS)


func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return parsed as Dictionary if parsed is Dictionary else {}
