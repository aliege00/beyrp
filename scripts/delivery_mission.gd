class_name DeliveryMission
extends Node
## One delivery mission: pick the package up, drive to the drop point, get paid.
##
## The route is two fixed points. The pickup works on foot or in a car; the
## drop needs a car when [member require_vehicle_for_drop] is true, which makes
## the "drive" part real. A simple HUD line shows the stage and the distance in
## metres. No minimap, no traffic, no pedestrians.

signal stage_changed(stage: int)
signal mission_completed(reward_heat: float)

enum Stage {
	PICKUP,
	DELIVER,
	DONE,
}

## Where the package waits. Use the Inspector to move it.
@export var pickup_position: Vector3 = Vector3(4.0, 0.2, 6.0)
## Where the package must go.
@export var drop_position: Vector3 = Vector3(-20.0, 0.2, 14.0)
## Arrival distance for the pickup, in metres.
@export var pickup_radius_m: float = 6.0
## Arrival distance for the drop, in metres.
@export var drop_radius_m: float = 8.0
## True: the drop only counts while the player drives a car.
@export var require_vehicle_for_drop: bool = true
## Wanted heat removed on delivery, so a clean run pays twice.
@export var reward_heat_reduction: float = 25.0
## Seconds the "delivered" line stays on screen.
@export var done_seconds: float = 4.0

var stage: Stage = Stage.PICKUP

var _pickup_marker: MeshInstance3D
var _drop_marker: MeshInstance3D
var _label: Label
var _done_time: float = 0.0


func _ready() -> void:
	add_to_group(&"delivery_mission")
	_build_markers()
	_build_hud()
	_refresh_markers()


func _process(delta: float) -> void:
	if stage != Stage.DONE or _done_time <= 0.0:
		return
	_done_time -= delta
	if _done_time <= 0.0 and _label != null:
		_label.visible = false


func _physics_process(_delta: float) -> void:
	var player := _find_player()
	if player == null:
		return
	match stage:
		Stage.PICKUP:
			if flat_distance(player.global_position, pickup_position) <= pickup_radius_m:
				_enter_deliver()
		Stage.DELIVER:
			if not _can_drop(player):
				return
			if flat_distance(player.global_position, drop_position) <= drop_radius_m:
				_complete()


## Distance from the player to the current target, in metres. Used by the HUD
## and the tests; -1 when there is no player.
func distance_to_target() -> float:
	var player := _find_player()
	if player == null:
		return -1.0
	return flat_distance(player.global_position, _target_position())


## The HUD line right now. Used by the tests.
func hud_text() -> String:
	return _label.text if _label != null else ""


## True while the HUD line is on screen.
func hud_visible() -> bool:
	return _label != null and _label.visible


## Horizontal distance: the car sits above the ground, so y must not count.
static func flat_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x - to.x, from.z - to.z).length()


func _can_drop(player: SandboxPlayer) -> bool:
	return not require_vehicle_for_drop or player.current_vehicle != null


func _enter_deliver() -> void:
	stage = Stage.DELIVER
	_refresh_markers()
	stage_changed.emit(stage)


func _complete() -> void:
	stage = Stage.DONE
	_done_time = done_seconds
	_refresh_markers()
	_pay_reward()
	stage_changed.emit(stage)
	mission_completed.emit(reward_heat_reduction)


func _pay_reward() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"wanted_system"):
		if node is WantedSystem:
			var wanted := node as WantedSystem
			wanted.set_heat(wanted.heat - reward_heat_reduction)
			return


func _target_position() -> Vector3:
	return drop_position if stage == Stage.DELIVER else pickup_position


func _refresh_markers() -> void:
	if _pickup_marker == null or _drop_marker == null:
		return
	_pickup_marker.visible = stage == Stage.PICKUP
	_drop_marker.visible = stage == Stage.DELIVER
	_update_label()


func _update_label() -> void:
	if _label == null:
		return
	match stage:
		Stage.PICKUP:
			_label.text = "Paketi al: %d m" % int(distance_to_target())
			_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		Stage.DELIVER:
			_label.text = "Teslim et: %d m" % int(distance_to_target())
			_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5))
		Stage.DONE:
			_label.text = "Teslimat tamam"
			_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5))
	_label.visible = true


func _build_markers() -> void:
	_pickup_marker = _make_ring(Color(1.0, 0.8, 0.15), 6.0)
	_drop_marker = _make_ring(Color(0.2, 0.9, 0.35), 8.0)
	_pickup_marker.global_position = pickup_position + Vector3.UP * 0.1
	_drop_marker.global_position = drop_position + Vector3.UP * 0.1


func _make_ring(color: Color, radius: float) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.35
	mesh.outer_radius = radius
	mesh.rings = 24
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.4
	mesh.material = material
	var marker := MeshInstance3D.new()
	marker.mesh = mesh
	add_child(marker)
	return marker


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = 96.0
	_label.offset_bottom = 140.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(_label)
	_update_label()


func _find_player() -> SandboxPlayer:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		if node is SandboxPlayer:
			return node as SandboxPlayer
	return null
