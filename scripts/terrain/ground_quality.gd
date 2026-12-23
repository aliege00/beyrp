class_name GroundQuality
extends RefCounted
## Quality levels for `assets/shaders/ground_blend.gdshader`.
##
## The level changes three things: how many texture layers the shader samples,
## whether the height maps bend the borders, and whether the anti-tiling noise
## runs. LOW is for a weak Android phone; HIGH is the full look.
##
## Pick the default in one of two places:
##   * Project Settings → `ground/quality` = -1 (auto), 0 (LOW), 1 (MEDIUM)
##     or 2 (HIGH). -1 gives LOW on Android and HIGH everywhere else.
##   * The player picks a level on the settings screen; it is saved in
##     `user://settings.cfg` and wins over the project default.

enum Level { LOW = 0, MEDIUM = 1, HIGH = 2 }

const PROJECT_SETTING: String = "ground/quality"
const NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH"]
const LAYER_LIMITS: Array[int] = [2, 3, 4]


## Keeps a level inside LOW..HIGH.
static func clamp_level(value: int) -> int:
	return clampi(value, Level.LOW, Level.HIGH)


## How many of the four zone layers the shader may sample.
static func layer_limit(level: int) -> int:
	return LAYER_LIMITS[clamp_level(level)]


## LOW skips the four height samples; MEDIUM and HIGH keep them.
static func uses_height(level: int) -> bool:
	return clamp_level(level) != Level.LOW


## LOW turns off the per-layer rotation, the grid jitter and the macro noise.
static func uses_anti_tiling(level: int) -> bool:
	return clamp_level(level) != Level.LOW


## "LOW", "MEDIUM" or "HIGH"; used by the settings screen and the F3 panel.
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
