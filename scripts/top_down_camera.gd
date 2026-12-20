class_name TopDownCamera
extends Node3D
## Fixed-angle top-down follow camera.
##
## The rig never rotates. It only lerps its position to the player, or to the
## car while the player drives. The child [Camera3D] is placed at [member offset]
## and aims at the rig origin, so the view angle is constant.

@export var offset: Vector3 = Vector3(0.0, 18.0, 9.0)
@export var follow_smoothing: float = 10.0
@export var target_group: StringName = &"player"

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	_camera.position = offset
	_camera.look_at_from_position(offset, Vector3.ZERO, Vector3.UP)
	var target := _find_target()
	if target != null:
		global_position = target.global_position


func _physics_process(delta: float) -> void:
	var target := _find_target()
	if target == null:
		return
	var weight := clampf(follow_smoothing * delta, 0.0, 1.0)
	global_position = global_position.lerp(target.global_position, weight)


func _find_target() -> Node3D:
	for node: Node in get_tree().get_nodes_in_group(target_group):
		if node is SandboxPlayer:
			var player := node as SandboxPlayer
			if player.current_vehicle != null:
				return player.current_vehicle
			return player
	return null
