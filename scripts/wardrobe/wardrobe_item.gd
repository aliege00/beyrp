class_name WardrobeItem
extends Resource
## One piece of clothing in the wardrobe catalog.

## Slot names. An outfit replaces a top and a bottom at the same time.
const SLOT_TOP: String = "top"
const SLOT_BOTTOM: String = "bottom"
const SLOT_OUTFIT: String = "outfit"
const SLOT_FEET: String = "feet"
const SLOT_UNDERWEAR: String = "underwear"

@export var id: String = ""
@export var display_name: String = ""
@export var slot: String = SLOT_TOP
## `male`, `female` or `unisex`.
@export var gender: String = "unisex"
## Game mesh, relative to `res://`. Empty means the file is missing.
@export var mesh_path: String = ""
## Female fit, when the piece is built once per body. Empty means the same mesh
## works for both.
@export var mesh_path_female: String = ""
@export var lod1_path: String = ""
## Texture set name under `assets/textures/fabric/`.
@export var fabric: String = "cotton"
## Body regions this piece hides. Names match the body shader bits.
@export var covers: PackedStringArray = PackedStringArray()
## Colours the tint can take. The index is what the profile stores.
@export var colours: PackedColorArray = PackedColorArray()
## Pattern names: plain, stripes, checks, pinstripe, wash, print.
@export var patterns: PackedStringArray = PackedStringArray()
@export var triangles: int = 0


## True when [param female] may wear this piece.
func fits(female: bool) -> bool:
	return gender == "unisex" or gender == ("female" if female else "male")


## The mesh for a body, fitted to that sex when a female fit exists.
func mesh_for(female: bool) -> String:
	if female and not mesh_path_female.is_empty():
		return mesh_path_female
	return mesh_path


## Colour at [param index], clamped, so a bad profile value cannot crash.
func colour(index: int) -> Color:
	if colours.is_empty():
		return Color(0.6, 0.6, 0.6)
	return colours[clampi(index, 0, colours.size() - 1)]


## Pattern at [param index], clamped. Unknown names fall back to plain.
func pattern(index: int) -> String:
	if patterns.is_empty():
		return "plain"
	return patterns[clampi(index, 0, patterns.size() - 1)]
