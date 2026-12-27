class_name SpouseProfile
extends RefCounted
## Builds the spouse's look from a gender, a style preset and the world seed.
##
## The look is a normal [Dictionary] profile, the same format the player and the
## crowd use, so [ModularCharacter] dresses the spouse with the wardrobe
## catalog. The style only picks a garment per slot; every id comes from the
## catalog, so a missing garment falls back to the default instead of an empty
## body.
##
## The save keeps the finished profile. A world created before this feature has
## no `spouse` block and gets no spouse at all, as the owner asked.

const CATALOG := preload("res://resources/wardrobe_catalog.tres")
const LOOKS: Array[String] = ["sade", "spor", "sik", "rahat"]
const LOOK_LABELS: Array[String] = ["Sade", "Spor", "Şık", "Rahat"]
## Slot order the style presets fill.
const SLOTS: Array[String] = ["top", "bottom", "outfit", "feet"]


## A repaired spouse profile. [param gender] is `male` or `female`.
static func make(gender: String, look: String, seed_value: int) -> Dictionary:
	var female := gender == "female"
	var profile := ProfileStore.defaults()
	profile["gender"] = gender
	profile["body"] = "normal" if posmod(seed_value, 2) == 0 else "athletic"
	profile["skin_tone"] = posmod(seed_value / 3, ProfileStore.SKIN_TINTS.size())
	profile["hair_colour"] = posmod(seed_value / 5, ProfileStore.HAIR_COLOURS.size())
	profile["head"] = posmod(seed_value / 7, ProfileStore.HEAD_VARIANTS)
	var styles: Array[String] = []
	for style: String in ProfileStore.HAIR_STYLES:
		if not female or style != "short01":
			styles.append(style)
	if styles.is_empty():
		styles = ProfileStore.HAIR_STYLES.duplicate()
	profile["hair_style"] = styles[posmod(seed_value, styles.size())]
	var slots: Dictionary = profile["outfit"]
	var preset := LOOKS.find(look)
	if preset < 0:
		preset = 0
	for slot: String in SLOTS:
		var choices := CATALOG.for_slot(slot, female)
		if choices.is_empty():
			continue
		var item := choices[posmod(seed_value / 11 + preset * 3 + SLOTS.find(slot), choices.size())]
		slots[slot] = {
			"id": item.id,
			"colour": posmod(seed_value + preset, maxi(1, item.colours.size())),
			"pattern": 0,
		}
	# A preset picks a whole outfit or a top and a bottom, never both empty.
	if preset == 2:
		var outfits := CATALOG.for_slot("outfit", female)
		if not outfits.is_empty():
			slots["outfit"] = {"id": outfits[0].id, "colour": 0, "pattern": 0}
	profile["outfit"] = slots
	return ProfileStore.validated(profile)


## The gender the spouse gets by default: the other one of the player's.
static func opposite(gender: String) -> String:
	return "female" if gender == "male" else "male"


## The style label of a look id, for the world creation screen and the save.
static func label(look: String) -> String:
	var index := LOOKS.find(look)
	return LOOK_LABELS[index] if index >= 0 else LOOK_LABELS[0]
