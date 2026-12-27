class_name WorldDetail
extends RefCounted
## Quality levels for the whole world: how far a chunk draws, how many people
## walk the map and how far the sun casts a shadow.
##
## LOW is for a weak Android phone, MEDIUM for a normal phone and HIGH for the
## desktop. Android starts on LOW; any other platform starts on HIGH. The
## player can change it on the settings screen; the value is saved in
## `user://settings.cfg` and wins over the platform default.
##
## The numbers are a starting point, not a measurement: the per-frame triangle
## and draw-call budget has to be checked on a phone. `tools/world_stats.gd`
## estimates the visible frame with no GPU.

enum Level { LOW = 0, MEDIUM = 1, HIGH = 2 }

const PROJECT_SETTING: String = "world/quality"
const NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH"]
## Chunk draw distance in metres; 0 means "no limit, use the camera far plane".
## The owner asked for a longer view, so the numbers follow the camera far
## plane minus a margin: a chunk that would end outside the camera is money
## spent on nothing.
const VIEW_DISTANCES: Array[float] = [600.0, 1000.0, 0.0]
## Camera far plane in metres: HIGH reaches the mountains, LOW keeps the phone
## cheap. It is the same number the chunk draw distance follows.
const FAR_DISTANCES: Array[float] = [600.0, 1000.0, 1500.0]
## Share of the planned NPCs that spawn.
const NPC_DENSITY: Array[float] = [0.5, 0.75, 1.0]
## Shadow distance of the sun, in metres.
const SHADOW_DISTANCES: Array[float] = [70.0, 110.0, 140.0]
## Does a person draw into the sun's shadow map? One person is about 24 000
## triangles, so a dozen of them near the camera is a quarter of the LOW
## triangle budget, and only for a small shadow on the pavement. The desktop
## keeps the shadows; the phone does not.
const NPC_SHADOWS: Array[bool] = [false, false, true]


## Keeps a level inside LOW..HIGH.
static func clamp_level(value: int) -> int:
	return clampi(value, Level.LOW, Level.HIGH)


static func view_distance(level: int) -> float:
	return VIEW_DISTANCES[clamp_level(level)]


static func npc_density(level: int) -> float:
	return NPC_DENSITY[clamp_level(level)]


static func camera_far(level: int) -> float:
	return FAR_DISTANCES[clamp_level(level)]


static func shadow_distance(level: int) -> float:
	return SHADOW_DISTANCES[clamp_level(level)]


static func npc_cast_shadow(level: int) -> bool:
	return NPC_SHADOWS[clamp_level(level)]


static func level_name(level: int) -> String:
	return NAMES[clamp_level(level)]


## The level the project asks for, or the platform default when auto.
static func default_level() -> int:
	var raw := int(ProjectSettings.get_setting(PROJECT_SETTING, -1))
	if raw >= Level.LOW and raw <= Level.HIGH:
		return raw
	if OS.has_feature("android") or OS.has_feature("mobile"):
		return Level.LOW
	return Level.HIGH
