class_name DialogueText
extends RefCounted
## The one reader of `assets/dialogue/tr.json`: every line the dialogue, the
## small talk and the spouse menu show comes from that file.
##
## The file is read once and kept in a static cache. A missing key returns the
## caller's fallback, so a broken line can never blank a screen or crash a
## conversation. The tests call [method reset] to read the file again.

const PATH: String = "res://assets/dialogue/tr.json"

static var _data: Dictionary = {}


## The whole file, read on first use.
static func data() -> Dictionary:
	if not _data.is_empty():
		return _data
	if not FileAccess.file_exists(PATH):
		push_warning("DialogueText: %s is missing" % PATH)
		return {}
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if parsed is Dictionary:
		_data = parsed
	else:
		push_warning("DialogueText: %s is not a JSON object" % PATH)
	return _data


## Forgets the cached file. Used by the tests after a data change.
static func reset() -> void:
	_data = {}


## The nested section named by [param keys], or an empty dictionary.
static func section(keys: Array[String]) -> Variant:
	var current: Variant = data()
	for key: String in keys:
		if not current is Dictionary:
			return {}
		current = (current as Dictionary).get(key, {})
	return current


## The text at [param keys], or [param fallback] when it is missing.
static func line(keys: Array[String], fallback: String = "") -> String:
	var value: Variant = section(keys)
	if value is String and not (value as String).is_empty():
		return value
	return fallback


## One of the strings in a list at [param keys], picked with [param index].
static func pick(keys: Array[String], index: int, fallback: String = "") -> String:
	var value: Variant = section(keys)
	if not value is Array or (value as Array).is_empty():
		return fallback
	var list: Array = value
	return str(list[posmod(index, list.size())])


## Every string in a list at [param keys]. A missing list gives an empty one.
static func strings(keys: Array[String]) -> Array[String]:
	var value: Variant = section(keys)
	var out: Array[String] = []
	if not value is Array:
		return out
	for item: Variant in value:
		out.append(str(item))
	return out


## A line with `{name}` and `{money}` filled in.
static func format(keys: Array[String], values: Dictionary, fallback: String = "") -> String:
	var text := line(keys, fallback)
	for key: String in values.keys():
		text = text.replace("{%s}" % key, str(values[key]))
	return text
