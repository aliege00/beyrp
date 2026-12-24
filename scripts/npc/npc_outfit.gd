class_name NpcOutfit
extends RefCounted
## Chooses a look for one NPC from the wardrobe catalog.
##
## The old box clothing is gone. A person gets a real modular body, real
## clothes and the shared crowd cloth material. The zone decides the family:
## suits and shirts in the city, casual tops in the houses, shorts at the
## beach and trousers in the forest. A seed picks the piece, the colour and the
## pattern, so a crowd is not one uniform.

const CATALOG := preload("res://resources/wardrobe_catalog.tres")
const SKIN_TONES: int = 6
const HAIR_COLOURS: int = 6
const HAIR_STYLES: Array[String] = ["short01", "bob01", "ponytail01", "afro01"]

## Where people live, not a colour table. The catalog holds the clothes.
const ZONES: Dictionary = {
	&"city": ["suit_tie", "suit_open", "suit_female", "polo", "blouse", "pants", "cargo"],
	&"suburb": ["tee", "shorts", "pants", "blouse", "skirt"],
	&"forest": ["tee", "polo", "pants", "cargo", "sweater"],
	&"beach": ["tee", "shorts", "skirt", "blouse"],
}


## A full profile for [param zone], seeded by [param variant].
static func pick(zone: StringName, variant: int, female: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = variant
	var look := CATALOG.seeded(zone, variant, female)
	var outfit := CATALOG.outfit_indices(look, variant)
	return {
		"gender": "female" if female else "male",
		"body": "athletic" if rng.randf() < 0.45 else "normal",
		"skin_tone": rng.randi_range(0, SKIN_TONES - 1),
		"hair_style": HAIR_STYLES[rng.randi_range(0, HAIR_STYLES.size() - 1)],
		"hair_colour": rng.randi_range(0, HAIR_COLOURS - 1),
		"head": rng.randi_range(0, 1),
		"outfit": outfit,
	}


## The item ids of a zone, for the tests and the docs.
static func ids_for_zone(zone: StringName) -> Array:
	return ZONES.get(zone, ZONES[&"city"])
