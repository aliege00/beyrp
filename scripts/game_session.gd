extends Node
## Autoload "GameSession": the one source of truth of the running world.
##
## A session starts when the player picks a full slot or creates a new world.
## It reads the slot record once, turns the world options into a spawn point, a
## starting car, money, a clock and a police level, and keeps them in memory
## while the game runs. The pause menu writes the live values back into the same
## slot through [method save].
##
## Nothing here builds a node; [GameBoot] moves the player and the car into the
## session's points after the scene is ready.
##
## The save format is the one [SaveManager] owns. This script only adds the
## `state` block: player and car position, money, clock and the inventory ids.

signal session_started
signal session_cleared
## The session could not start. [param message] is ready to show to the player.
signal load_failed(message: String)

const STARTS: WorldStarts = preload("res://resources/world_starts.tres")
const GAME_SCENE: String = "res://scenes/main.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"
## Seconds between two automatic saves while the game runs.
const AUTOSAVE_SECONDS: float = 120.0
## Game minutes that pass in one real second. 1.0 means one minute per second.
const CLOCK_MINUTES_PER_SECOND: float = 1.0
## Clock of a new world: 08:00.
const START_CLOCK_MINUTES: float = 480.0
## Money of a world whose slot has no money field.
const FALLBACK_MONEY: int = 250
## Colour of the starting car per car id. There is one car model; the colour is
## what tells the choices apart.
const CAR_COLOURS: Dictionary = {
	"sedan": Color(0.72, 0.13, 0.13),
	"kamyonet": Color(0.2, 0.28, 0.5),
	"spor": Color(0.95, 0.75, 0.1),
	"motosiklet": Color(0.15, 0.15, 0.17),
}

## True while a world is running.
var active: bool = false
## Save slot of the running world; -1 outside a world.
var slot: int = -1
## The record the running world was read from.
var record: Dictionary = {}
## World options, as the creation screen wrote them.
var world_settings: Dictionary = {}
## The character profile the player wears in this world.
var profile: Dictionary = {}
var money: int = 0
## Clock in game minutes since midnight, 0..1440.
var clock_minutes: float = START_CLOCK_MINUTES
## Day counter, 1 on the first day. The spouse cap and the fights use it.
var day: int = 1
## The marriage of the running world. A single world keeps the default and
## never reads it.
var relationship: Relationship = Relationship.new()
## The look of the spouse, built at world creation and saved with the world.
var spouse_profile: Dictionary = {}
## Where the spouse stands. Zero means "the home spawn".
var spouse_position: Vector3 = Vector3.ZERO
## Police level chosen at world creation. The wanted system reads it later.
var max_wanted: int = 0
## Where the player starts, before the world is ready.
var spawn_position: Vector3 = Vector3.ZERO
var spawn_yaw: float = 0.0
## True when the spawn point still has to be read from the world's flat list.
var spawn_from_world: bool = false
var vehicle_id: String = ""
var vehicle_position: Vector3 = Vector3.ZERO
var vehicle_yaw: float = 0.0
## Damage the car carries. There is no damage model yet, so it stays 0.
var vehicle_damage: float = 0.0
## True when the save was written while the player was inside the car.
var inside_vehicle: bool = false
## Health the save file holds; -1 means "not stored", so the load starts full.
var player_health: float = -1.0
## Why the last start or save failed, in Turkish.
var last_error: String = ""

var _autosave: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta: float) -> void:
	if not active:
		return
	var previous := clock_minutes
	clock_minutes = fposmod(clock_minutes + delta * CLOCK_MINUTES_PER_SECOND, 1440.0)
	if clock_minutes < previous:
		day += 1
	_autosave += delta
	if _autosave >= AUTOSAVE_SECONDS:
		_autosave = 0.0
		save(false)


## Starts the saved world at [param index]. Returns false and fills
## [member last_error] when the slot is broken, so the caller can stay in the
## menu and show the reason.
func start_from_slot(index: int) -> bool:
	var loaded := SaveManager.load_slot(index)
	if loaded.is_empty():
		return _fail("Kayıt açılamadı. Dosya bozuk olabilir.")
	var home := STARTS.home_for(str(loaded.get("home", "")))
	if home == null:
		return _fail("Kayıttaki ev seçeneği bulunamadı.")
	record = loaded
	slot = index
	world_settings = {
		"world_name": str(loaded.get("world_name", "Dünya")),
		"difficulty": str(loaded.get("difficulty", "Normal")),
		"police_level": int(loaded.get("police_level", 0)),
		"weapons": _string_list(loaded.get("weapons", [])),
		"home": home.id,
		"home_label": home.label,
		"car": str(loaded.get("car", "sedan")),
		"job": str(loaded.get("job", "issiz")),
		"marital_status": str(loaded.get("marital_status", "Bekar")),
		"spouse_gender": str(loaded.get("spouse_gender", "female")),
		"spouse_look": str(loaded.get("spouse_look", "sade")),
	}
	profile = ProfileStore.from_save(loaded)
	max_wanted = clampi(int(world_settings["police_level"]), 0, 5)
	money = int(loaded.get("money", STARTS.start_money(str(world_settings["job"]))))
	spawn_position = home.spawn
	spawn_yaw = home.yaw()
	spawn_from_world = home.is_apartment()
	vehicle_id = str(world_settings["car"])
	vehicle_position = home.vehicle_spawn
	vehicle_yaw = home.yaw()
	vehicle_damage = 0.0
	inside_vehicle = false
	_read_state(loaded)
	clock_minutes = clampf(float(loaded.get("clock_minutes", START_CLOCK_MINUTES)), 0.0, 1439.0)
	day = maxi(1, int(loaded.get("day", 1)))
	relationship = Relationship.from_dict(loaded.get("relationship", {}))
	spouse_profile = (
		(loaded["spouse_profile"] as Dictionary).duplicate(true)
		if loaded.get("spouse_profile") is Dictionary
		else {}
	)
	spouse_position = _unpack(loaded.get("spouse_position", []), Vector3.ZERO)
	var dialogue := get_node_or_null("/root/Dialogue")
	if dialogue != null and dialogue.has_method("from_dict"):
		dialogue.call("from_dict", loaded.get("dialogue", {}))
	active = true
	last_error = ""
	_autosave = 0.0
	SaveManager.active_slot = index
	session_started.emit()
	_log("session", "slot %d, %s, %s" % [index + 1, world_settings["world_name"], home.label])
	return true


## Starts a session without a save slot, for `--dev-start` and the tests.
func begin_dev_session() -> void:
	record = {}
	slot = -1
	world_settings = {
		"world_name": "Geliştirici",
		"difficulty": "Normal",
		"police_level": 0,
		"weapons": [] as Array[String],
		"home": "",
		"home_label": "",
		"car": "sedan",
		"job": "issiz",
		"marital_status": "Bekar",
		"spouse_gender": "female",
		"spouse_look": "sade",
	}
	profile = (
		ProfileStore.profile if not ProfileStore.profile.is_empty() else ProfileStore.defaults()
	)
	money = FALLBACK_MONEY
	max_wanted = 0
	spawn_position = Vector3(13.0, 0.3, -540.0)
	spawn_yaw = 0.0
	spawn_from_world = false
	vehicle_id = "sedan"
	vehicle_position = Vector3(0.0, 0.8, -540.0)
	vehicle_yaw = 0.0
	vehicle_damage = 0.0
	inside_vehicle = false
	clock_minutes = START_CLOCK_MINUTES
	day = 1
	relationship = Relationship.new()
	spouse_profile = {}
	spouse_position = Vector3.ZERO
	active = true
	last_error = ""
	_autosave = 0.0
	SaveManager.active_slot = -1
	session_started.emit()


## Ends the session and clears every running value.
func stop() -> void:
	active = false
	slot = -1
	record = {}
	world_settings = {}
	profile = {}
	money = 0
	max_wanted = 0
	clock_minutes = START_CLOCK_MINUTES
	day = 1
	relationship = Relationship.new()
	spouse_profile = {}
	spouse_position = Vector3.ZERO
	spawn_position = Vector3.ZERO
	spawn_from_world = false
	vehicle_id = ""
	vehicle_position = Vector3.ZERO
	vehicle_damage = 0.0
	inside_vehicle = false
	SaveManager.active_slot = -1
	_autosave = 0.0
	session_cleared.emit()


## The home entry of the running world, or null.
func home() -> HomeDefinition:
	return STARTS.home_for(str(world_settings.get("home", "")))


## The spouse gender id, `male` or `female`.
func spouse_gender() -> String:
	var value := str(world_settings.get("spouse_gender", "female"))
	return value if value == "male" or value == "female" else "female"


## The spouse style id, one of `sade`, `spor`, `sik`, `rahat`.
func spouse_look() -> String:
	return str(world_settings.get("spouse_look", "sade"))


## True when the running world was created as married.
func is_married() -> bool:
	return str(world_settings.get("marital_status", "Bekar")) == "Evli"


## The difficulty entry of the running world, or null.
func difficulty() -> DifficultyDefinition:
	return STARTS.difficulty_for(str(world_settings.get("difficulty", "")))


## The cost of dying: a tenth of the money, at least ten, never below zero.
## The player wakes up at home with full health.
func take_death_penalty() -> int:
	var cut := maxi(10, int(round(float(money) * 0.1)))
	cut = mini(cut, money)
	money -= cut
	return cut


## Starting money table value of [param job].
func start_money_for(job: String) -> int:
	return STARTS.start_money(job)


## Car body colour of the chosen car id.
func vehicle_colour() -> Color:
	return CAR_COLOURS.get(vehicle_id, Color(0.72, 0.13, 0.13))


## Spawn point for [param home]. A flat's living room is used for the apartment
## kind, so the player stands on that flat's floor and never inside a wall. Falls
## back to the resource point when the world has no flats.
func resolve_spawn(entry: HomeDefinition, world: WorldBuilder) -> Vector3:
	if entry == null:
		return Vector3(13.0, 0.3, -540.0)
	if not entry.is_apartment() or world == null or world.apartments.is_empty():
		return entry.spawn
	var best := entry.spawn
	var best_distance := INF
	for flat: Dictionary in world.apartments:
		var living: Vector3 = flat.get("living", Vector3.ZERO)
		var distance := Vector2(living.x - entry.spawn.x, living.z - entry.spawn.z).length()
		if distance < best_distance:
			best_distance = distance
			best = living + Vector3(0.0, 0.25, 0.0)
	return best


## Writes the live values into the slot. [param announce] adds a log line.
## Returns false outside a world or when the file cannot be written.
func save(announce: bool = true) -> bool:
	if not active:
		return false
	if not SaveManager.is_valid_slot(slot):
		if announce:
			last_error = "Bu dünya bir slota bağlı değil."
		return false
	var spouse_controller := get_tree().get_first_node_in_group(&"spouse_controller")
	if spouse_controller != null and spouse_controller.has_method("sync_session"):
		spouse_controller.call("sync_session")
	_capture_state()
	record["money"] = money
	record["clock_minutes"] = int(clock_minutes)
	record["day"] = day
	record["relationship"] = relationship.to_dict()
	record["spouse_profile"] = spouse_profile.duplicate(true)
	record["spouse_position"] = _pack(spouse_position)
	# The talk counts, the cooldowns and the flags of a conversation live in the
	# Dialogue autoload; without this block a loaded world greets everyone from
	# the start again.
	var dialogue := get_node_or_null("/root/Dialogue")
	if dialogue != null and dialogue.has_method("to_dict"):
		record["dialogue"] = dialogue.call("to_dict")
	if not SaveManager.save_slot(slot, record):
		last_error = "Kayıt yazılamadı."
		_log("save", "failed on slot %d" % (slot + 1))
		return false
	last_error = ""
	record = SaveManager.load_slot(slot)
	if announce:
		_log("save", "slot %d written" % (slot + 1))
	return true


## Copies the player and the car into [member record]. Called by [method save].
func _capture_state() -> void:
	var player := _group_node("player") as Node3D
	var car := _group_node("vehicles") as Node3D
	var state: Dictionary = record.get("state", {}) if record.get("state") is Dictionary else {}
	if player != null:
		var body := player as SandboxPlayer
		state["player"] = {
			"position": _pack(player.global_position),
			"yaw": player.rotation.y,
			"health": body.health.health if body != null and body.health != null else -1.0,
		}
	if car != null:
		state["vehicle"] = {
			"id": vehicle_id,
			"position": _pack(car.global_position),
			"yaw": car.rotation.y,
			"damage": vehicle_damage,
			"occupied": inside_vehicle,
		}
	state["inventory"] = world_settings.get("weapons", [] as Array[String]).duplicate()
	state["money"] = money
	state["clock_minutes"] = int(clock_minutes)
	record["state"] = state


## Reads the `state` block of [param loaded] into the session values.
func _read_state(loaded: Dictionary) -> void:
	if not loaded.get("state") is Dictionary:
		return
	var state: Dictionary = loaded["state"]
	var player_state: Variant = state.get("player", {})
	if player_state is Dictionary and (player_state as Dictionary).get("position") is Array:
		spawn_position = _unpack(player_state["position"], spawn_position)
		spawn_yaw = float(player_state.get("yaw", spawn_yaw))
		player_health = float(player_state.get("health", -1.0))
		spawn_from_world = false
	var car_state: Variant = state.get("vehicle", {})
	if car_state is Dictionary and not str(car_state.get("id", "")).is_empty():
		vehicle_id = str(car_state["id"])
		vehicle_position = _unpack(car_state.get("position", []), vehicle_position)
		vehicle_yaw = float(car_state.get("yaw", vehicle_yaw))
		vehicle_damage = float(car_state.get("damage", 0.0))
		inside_vehicle = bool(car_state.get("occupied", false))


func _group_node(group: StringName) -> Node:
	return get_tree().get_first_node_in_group(group)


## Stores a Vector3 as three numbers, so the JSON file stays readable and an
## older Godot cannot change the format.
static func _pack(value: Vector3) -> Array:
	return [snappedf(value.x, 0.01), snappedf(value.y, 0.01), snappedf(value.z, 0.01)]


## Reads a packed Vector3, or gives [param fallback] for a broken value.
static func _unpack(value: Variant, fallback: Vector3) -> Vector3:
	if not value is Array or (value as Array).size() < 3:
		return fallback
	var parts: Array = value
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


func _string_list(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if not value is Array:
		return out
	for item: Variant in value:
		out.append(str(item))
	return out


func _fail(message: String) -> bool:
	last_error = message
	active = false
	slot = -1
	record = {}
	_log("session", "failed: " + message)
	load_failed.emit(message)
	return false


func _log(scope: String, message: String) -> void:
	var diagnostics := get_node_or_null("/root/Diagnostics")
	if diagnostics != null:
		diagnostics.call("log_line", scope, message)
