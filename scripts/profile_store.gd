extends Node
## Autoload "ProfileStore": the player's character, saved outside the slots.
##
## The profile lives in `user://character_profile.json` so the menu character
## looks the same before a world exists. On world creation the same dictionary
## is copied into the slot record under `character_profile`, next to the
## SaveManager `version` field. A missing, old or broken file is replaced by the
## defaults; a broken value inside it is clamped, never fatal.
##
## The catalog is the only source of ids. A profile that names a garment which
## does not exist is repaired here, so screens and NPC code never see a bad id.

signal changed

const PROFILE_PATH: String = "user://character_profile.json"
const PROFILE_VERSION: int = 1
const CATALOG := preload("res://resources/wardrobe_catalog.tres")
const SLOTS: Array[String] = ["underwear", "top", "bottom", "outfit", "feet"]
const GENDERS: Array[String] = ["male", "female"]
const BODIES: Array[String] = ["athletic", "normal"]
const HAIR_STYLES: Array[String] = ["short01", "bob01", "ponytail01", "afro01"]
const HEAD_VARIANTS: int = 2
const SKIN_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0),
	Color(0.98, 0.9, 0.82),
	Color(0.9, 0.78, 0.66),
	Color(0.78, 0.63, 0.5),
	Color(0.63, 0.48, 0.37),
	Color(0.47, 0.34, 0.26),
]
const HAIR_COLOURS: Array[Color] = [
	Color(0.06, 0.05, 0.045),
	Color(0.19, 0.12, 0.08),
	Color(0.42, 0.28, 0.13),
	Color(0.55, 0.36, 0.18),
	Color(0.62, 0.6, 0.57),
	Color(0.32, 0.07, 0.05),
]

## The live profile. Read it, change a copy, then call [method apply].
var profile: Dictionary = {}


func _ready() -> void:
	profile = load_profile()


## The default look: a man in a t-shirt, shorts and sport shoes.
func defaults() -> Dictionary:
	var outfit := CATALOG.defaults(false)
	var slots := {}
	for slot: String in SLOTS:
		var id := str(outfit.get(slot, ""))
		slots[slot] = {"id": id, "colour": 0, "pattern": 0}
	return {
		"version": PROFILE_VERSION,
		"gender": "male",
		"body": "athletic",
		"skin_tone": 1,
		"hair_style": "short01",
		"hair_colour": 1,
		"head": 0,
		"outfit": slots,
	}


## A repaired copy of [param candidate]: unknown ids and out of range indices
## fall back to the defaults. Never returns an invalid profile.
func validated(candidate: Dictionary) -> Dictionary:
	var result := defaults()
	if candidate is Dictionary:
		for key: String in ["gender", "body", "hair_style"]:
			if candidate.has(key):
				result[key] = str(candidate[key])
		for key: String in ["skin_tone", "hair_colour", "head"]:
			if candidate.has(key):
				result[key] = int(candidate[key])
		if candidate.get("outfit") is Dictionary:
			var slots: Dictionary = candidate["outfit"]
			for slot: String in SLOTS:
				if slots.get(slot) is Dictionary and result["outfit"].has(slot):
					result["outfit"][slot] = slots[slot].duplicate()
	if not GENDERS.has(result["gender"]):
		result["gender"] = "male"
	if not BODIES.has(result["body"]):
		result["body"] = "athletic"
	if not HAIR_STYLES.has(result["hair_style"]):
		result["hair_style"] = "short01"
	result["skin_tone"] = clampi(result["skin_tone"], 0, SKIN_TINTS.size() - 1)
	result["hair_colour"] = clampi(result["hair_colour"], 0, HAIR_COLOURS.size() - 1)
	result["head"] = clampi(result["head"], 0, HEAD_VARIANTS - 1)
	result["outfit"] = _valid_outfit(result["outfit"], result["gender"] == "female")
	result["version"] = PROFILE_VERSION
	return result


func _valid_outfit(outfit: Dictionary, female: bool) -> Dictionary:
	var result := {}
	for slot: String in SLOTS:
		var default_id := str(CATALOG.defaults(female).get(slot, ""))
		var entry: Dictionary = outfit.get(slot, {}) if outfit.get(slot) is Dictionary else {}
		var id := str(entry.get("id", default_id))
		# A full outfit is optional: an empty outfit id means "wear the top and
		# the bottom instead". resolve("") would hand back the first outfit of
		# the slot, so every body with the default look used to be put in a suit
		# over its shirt and trousers.
		if id.is_empty() and slot == "outfit":
			result[slot] = {"id": "", "colour": 0, "pattern": 0}
			continue
		var item := CATALOG.resolve(id, slot, female)
		if item == null:
			result[slot] = {"id": default_id, "colour": 0, "pattern": 0}
			continue
		result[slot] = {
			"id": item.id,
			"colour": clampi(int(entry.get("colour", 0)), 0, maxi(0, item.colours.size() - 1)),
			"pattern": clampi(int(entry.get("pattern", 0)), 0, maxi(0, item.patterns.size() - 1)),
		}
	# Always something on the body: an outfit, or a top and a bottom, and
	# always the inner base.
	if result["underwear"]["id"].is_empty():
		var underwear := CATALOG.resolve("", "underwear", female)
		result["underwear"]["id"] = underwear.id if underwear != null else ""
	if result["outfit"]["id"].is_empty():
		if result["top"]["id"].is_empty():
			var top := CATALOG.resolve("", "top", female)
			result["top"]["id"] = top.id if top != null else ""
		if result["bottom"]["id"].is_empty():
			var bottom := CATALOG.resolve("", "bottom", female)
			result["bottom"]["id"] = bottom.id if bottom != null else ""
	return result


## Reads the file. A missing or broken file gives the defaults.
func load_profile() -> Dictionary:
	if not FileAccess.file_exists(PROFILE_PATH):
		return defaults()
	var text := FileAccess.get_file_as_string(PROFILE_PATH)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if not parsed is Dictionary:
		return defaults()
	return validated(parsed)


## Stores [param candidate] after validation, writes it and tells the listeners.
func apply(candidate: Dictionary) -> Dictionary:
	profile = validated(candidate)
	save_profile()
	changed.emit()
	return profile


## Writes the live profile. Returns false when the file cannot be written.
func save_profile() -> bool:
	var file := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("ProfileStore: could not write %s" % PROFILE_PATH)
		return false
	file.store_string(JSON.stringify(profile, "\t"))
	file.close()
	return true


## The dictionary a save slot keeps. SaveManager adds its own `version`.
func for_save() -> Dictionary:
	return {"profile_version": PROFILE_VERSION, "character": profile.duplicate(true)}


## The profile a save slot holds, repaired. An old slot with no profile gets
## the live one, so the character looks the same as in the menu.
func from_save(record: Dictionary) -> Dictionary:
	var stored: Variant = record.get("character_profile", {})
	if stored is Dictionary and stored.get("character") is Dictionary:
		return validated(stored["character"])
	return profile if not profile.is_empty() else defaults()


## A short line for the save slot screen.
func summary(candidate: Dictionary = {}) -> String:
	var look: Dictionary = candidate if not candidate.is_empty() else profile
	var gender := "Erkek" if look.get("gender", "male") == "male" else "Kadın"
	var body := "atletik" if look.get("body", "athletic") == "athletic" else "normal"
	return "%s · %s" % [gender, body]
