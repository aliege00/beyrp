extends Node
## Autoload "SaveManager": the three save slots in `user://saves`.
##
## A slot is one JSON file, `slot_N.json`. Every file carries a `version`
## field so a later format can be migrated. Writes go to a temporary file
## first and are then renamed, so a full disk or a killed app cannot leave half
## a save behind. A broken or unknown file is reported as corrupt; it never
## crashes the game and it can be deleted from the slot screen.

const SAVE_DIR: String = "user://saves"
const SAVE_VERSION: int = 5
const SLOT_COUNT: int = 3
const STATE_EMPTY: String = "empty"
const STATE_FULL: String = "full"
const STATE_CORRUPT: String = "corrupt"

## Folder of the save files. The tests point this at a temporary folder.
var save_dir: String = SAVE_DIR
## Slot the player picked on the slot screen, read by world creation. -1 = none.
var pending_slot: int = -1
## Slot the running world was loaded from. -1 = the game is not in a world.
var active_slot: int = -1


func _ready() -> void:
	ensure_dir()


## True when [param index] is a slot the game can use, 0-based.
func is_valid_slot(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT


## Path of the save file of [param index], 0-based.
func slot_path(index: int) -> String:
	return "%s/slot_%d.json" % [save_dir, index]


## Path of the temporary file used while a save is written.
func temp_path(index: int) -> String:
	return "%s.tmp" % slot_path(index)


## Creates the save folder when it is missing.
func ensure_dir() -> void:
	if DirAccess.dir_exists_absolute(save_dir):
		return
	var error := DirAccess.make_dir_recursive_absolute(save_dir)
	if error != OK:
		push_error("SaveManager: could not create %s (error %d)" % [save_dir, error])


## True when a save file exists for [param index], broken or not.
func has_save(index: int) -> bool:
	return is_valid_slot(index) and FileAccess.file_exists(slot_path(index))


## Writes [param data] into [param index] with a version stamp and the creation
## time (kept from [param data] when it already has `created_at`).
## Returns false for a bad slot or a failed write.
func save_slot(index: int, data: Dictionary) -> bool:
	if not is_valid_slot(index):
		return false
	ensure_dir()
	var record: Dictionary = data.duplicate(true)
	record["version"] = SAVE_VERSION
	if not record.has("created_at"):
		record["created_at"] = int(Time.get_unix_time_from_system())
	var temp := temp_path(index)
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: could not write %s" % temp)
		return false
	file.store_string(JSON.stringify(record, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(temp, slot_path(index))
	if error != OK:
		DirAccess.remove_absolute(slot_path(index))
		error = DirAccess.rename_absolute(temp, slot_path(index))
	if error != OK:
		push_error("SaveManager: could not move %s into place (error %d)" % [temp, error])
		DirAccess.remove_absolute(temp)
		return false
	return true


## Reads [param index]. Returns an empty dictionary when the slot is empty, the
## file is broken, or its version is unknown.
func load_slot(index: int) -> Dictionary:
	if not has_save(index):
		return {}
	var text := FileAccess.get_file_as_string(slot_path(index))
	if text.is_empty():
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	if not json.data is Dictionary:
		return {}
	var record: Dictionary = json.data
	var version := int(record.get("version", 0))
	if version <= 0 or version > SAVE_VERSION:
		return {}
	return migrate(record)


## Brings an older record up to [constant SAVE_VERSION]. Version 1 had no
## `state` block; version 2 adds the player and car position, money, clock and
## the car damage; version 3 adds the player health, and a version 2 save loads
## with full health; version 4 adds the marriage, the spouse look and the
## day counter; version 5 adds the dialogue bookkeeping, so the talk counts and
## the cooldowns survive a reload. An old married save gets a spouse with the
## default numbers, an old single save gets nothing and keeps running alone.
## the inventory ids. A copy is written back on the next save, so a migrated
## slot needs no separate step and an old file stays readable.
func migrate(record: Dictionary) -> Dictionary:
	var out := record.duplicate(true)
	# Ascending: a version 1 file has to pass through 2 before 3, or the
	# inventory block that version 2 adds never appears.
	if int(out.get("version", 1)) < 2 and not out.get("state") is Dictionary:
		out["state"] = {"inventory": out.get("weapons", [])}
	if int(out.get("version", 1)) < 3:
		var state: Dictionary = out.get("state", {}) if out.get("state") is Dictionary else {}
		var player_state: Dictionary = (
			state.get("player", {}) if state.get("player") is Dictionary else {}
		)
		if not player_state.has("health"):
			player_state["health"] = -1.0
			state["player"] = player_state
		out["state"] = state
	if int(out.get("version", 1)) < 4:
		if not out.get("relationship") is Dictionary:
			out["relationship"] = {}
		if not out.get("spouse_profile") is Dictionary:
			out["spouse_profile"] = {}
		if not out.has("day"):
			out["day"] = 1
	if int(out.get("version", 1)) < 5:
		if not out.get("dialogue") is Dictionary:
			out["dialogue"] = {}
	out["version"] = SAVE_VERSION
	return out


## Makes the saved world at [param index] the running one. Returns false for an
## empty, broken or out of range slot, so a caller can show the reason.
func enter_slot(index: int) -> bool:
	var record := load_slot(index)
	if record.is_empty():
		return false
	pending_slot = index
	active_slot = index
	return true


## The record of the running world, or an empty dictionary outside a world.
func active_record() -> Dictionary:
	if not is_valid_slot(active_slot):
		return {}
	return load_slot(active_slot)


## True when a file exists for [param index] but cannot be read.
func is_corrupt(index: int) -> bool:
	return has_save(index) and load_slot(index).is_empty()


## State of all slots, in slot order. Each entry is
## `{"index": int, "state": "empty" | "full" | "corrupt", "save": Dictionary}`.
func list_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for index: int in range(SLOT_COUNT):
		var record := load_slot(index)
		var state := STATE_EMPTY
		if has_save(index):
			state = STATE_CORRUPT if record.is_empty() else STATE_FULL
		slots.append({"index": index, "state": state, "save": record})
	return slots


## Removes the save file of [param index]. Returns false when there was none or
## the file could not be removed.
func delete_slot(index: int) -> bool:
	if not has_save(index):
		return false
	var error := DirAccess.remove_absolute(slot_path(index))
	if error != OK:
		push_error("SaveManager: could not delete %s (error %d)" % [slot_path(index), error])
		return false
	return true
