extends Node
## Autoload "SaveManager": the three save slots in `user://saves`.
##
## A slot is one JSON file. Every file carries a version so a later format can
## be read with a migration. Writes go to a temporary file first and are then
## renamed, so a full disk or a killed app cannot leave half a save behind.
## The full save/load code arrives with the slot screen.

const SAVE_DIR: String = "user://saves"
const SAVE_VERSION: int = 1
const SLOT_COUNT: int = 3

## Slot the player picked on the slot screen, read by world creation. -1 = none.
var pending_slot: int = -1


## Path of the save file of [param index], 0-based.
func slot_path(index: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, index]


## True when [param index] is a slot the game can use.
func is_valid_slot(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT


## Creates the save folder when it is missing.
func ensure_dir() -> void:
	if DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	var error := DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	if error != OK:
		push_error("SaveManager: could not create %s (error %d)" % [SAVE_DIR, error])
