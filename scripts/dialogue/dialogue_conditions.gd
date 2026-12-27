class_name DialogueConditions
extends RefCounted
## Tests one condition dictionary against a conversation context.
##
## A condition is data: `{"zone": "beach", "hour_min": 18, "love_min": 70}`.
## Every key that is present must match; an unknown key is ignored, so an old
## save with a new condition name still opens the conversation.
##
## Context keys: `zone`, `hour`, `personality`, `mood`, `married`, `love`,
## `trust`, `flags` (Array of strings).


## True when every check in [param condition] matches [param context].
static func matches(condition: Variant, context: Dictionary) -> bool:
	if not condition is Dictionary:
		return true
	var checks: Dictionary = condition
	for key: String in checks.keys():
		if not _matches_one(key, checks[key], context):
			return false
	return true


static func _matches_one(key: String, wanted: Variant, context: Dictionary) -> bool:
	var matched := true
	match key:
		"zone":
			matched = str(context.get("zone", "")) == str(wanted)
		"personality":
			matched = str(context.get("personality", "")) == str(wanted)
		"mood":
			matched = str(context.get("mood", "")) == str(wanted)
		"married":
			matched = bool(context.get("married", false)) == bool(wanted)
		"hour_min":
			matched = _hour(context) >= int(wanted)
		"hour_max":
			matched = _hour(context) <= int(wanted)
		"love_min":
			matched = float(context.get("love", 0.0)) >= float(wanted)
		"love_max":
			matched = float(context.get("love", 0.0)) <= float(wanted)
		"trust_min":
			matched = float(context.get("trust", 0.0)) >= float(wanted)
		"trust_max":
			matched = float(context.get("trust", 0.0)) <= float(wanted)
		"flag":
			matched = _has_flag(context, str(wanted))
		"not_flag":
			matched = not _has_flag(context, str(wanted))
	return matched


static func _hour(context: Dictionary) -> int:
	return clampi(int(context.get("hour", 12)), 0, 23)


static func _has_flag(context: Dictionary, wanted: String) -> bool:
	var flags: Variant = context.get("flags", [])
	if not flags is Array:
		return false
	for flag: Variant in flags:
		if str(flag) == wanted:
			return true
	return false
