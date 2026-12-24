class_name WardrobeCatalog
extends Resource
## Every garment the game can put on a body: id, name, slot, mesh and variants.
##
## The file is `resources/wardrobe_catalog.tres`, written by
## `tools/build_wardrobe_catalog.tscn` from `characters/wardrobe/garments.json`
## and `assets/characters/wardrobe/report.json`. Nothing in this class reads a
## texture: `ClothMaterial` does that from the `fabric` name.

@export var items: Array[WardrobeItem] = []


## The item with [param id], or null.
func find(id: String) -> WardrobeItem:
	for item: WardrobeItem in items:
		if item.id == id:
			return item
	return null


## Items a body can wear in [param slot], in catalog order.
func for_slot(slot: String, female: bool) -> Array[WardrobeItem]:
	var found: Array[WardrobeItem] = []
	for item: WardrobeItem in items:
		if item.slot == slot and item.fits(female):
			found.append(item)
	return found


## A valid item for [param id] in [param slot], or the first item of the slot.
func resolve(id: String, slot: String, female: bool) -> WardrobeItem:
	var item := find(id)
	if item != null and item.slot == slot and item.fits(female):
		return item
	var choices := for_slot(slot, female)
	return choices[0] if not choices.is_empty() else null


## The default look for one body. Always returns an underwear and a top or an
## outfit and a bottom, so a character never appears in skin only.
func defaults(female: bool) -> Dictionary:
	var outfit := {
		"underwear": _default_id("underwear", female),
		"top": _default_id("top", female),
		"bottom": _default_id("bottom", female),
		"outfit": "",
		"feet": _default_id("feet", female),
	}
	return outfit


func _default_id(slot: String, female: bool) -> String:
	var choices := for_slot(slot, female)
	return choices[0].id if not choices.is_empty() else ""


## A seeded choice for a crowd. [param zone] picks the family of clothes:
## city suits, casual homes, beach shorts and forest trousers.
func seeded(zone: StringName, seed_value: int, female: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var look := defaults(female)
	match zone:
		&"city":
			if rng.randf() < 0.55:
				look["outfit"] = _pick("outfit", female, rng)
			else:
				look["top"] = _pick("top", female, rng)
				look["bottom"] = _pick("bottom", female, rng)
			look["feet"] = _pick("feet", female, rng)
		&"beach":
			look["top"] = _pick("top", female, rng)
			look["bottom"] = _id("shorts", "bottom", female)
			look["feet"] = ""
		_:
			look["top"] = _pick("top", female, rng)
			look["bottom"] = _pick("bottom", female, rng)
			look["feet"] = _pick("feet", female, rng)
	return look


## A full profile outfit with the colour and pattern index of each slot.
func outfit_indices(look: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result := {}
	for slot: String in ["underwear", "top", "bottom", "outfit", "feet"]:
		var id := str(look.get(slot, ""))
		var item := find(id)
		if item == null:
			result[slot] = {"id": "", "colour": 0, "pattern": 0}
			continue
		result[slot] = {
			"id": id,
			"colour": rng.randi_range(0, maxi(0, item.colours.size() - 1)),
			"pattern": rng.randi_range(0, maxi(0, item.patterns.size() - 1)),
		}
	return result


func _pick(slot: String, female: bool, rng: RandomNumberGenerator) -> String:
	var choices := for_slot(slot, female)
	if choices.is_empty():
		return ""
	return choices[rng.randi_range(0, choices.size() - 1)].id


func _id(id: String, slot: String, female: bool) -> String:
	var item := resolve(id, slot, female)
	return item.id if item != null else ""
