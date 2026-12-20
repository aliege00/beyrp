class_name MenuCharacter
extends Node3D
## The character that poses on the main menu.
##
## Replace this scene with a rigged .glb: add it as a child of the root and, if
## it has an [AnimationPlayer] with `idle`, `blink` and `scratch` animations,
## those are played instead of the procedural motion. With no art, a simple
## placeholder is built from primitives.
##
## The public interface is [method play_idle], [method play_blink] and
## [method play_scratch]. Breathing runs all the time; blinks and scratches
## happen on their own at random.

const BLINK_SECONDS: float = 0.16
const SCRATCH_SECONDS: float = 1.4
const BLINK_MIN_SECONDS: float = 3.0
const BLINK_MAX_SECONDS: float = 6.0
const SCRATCH_MIN_SECONDS: float = 10.0
const SCRATCH_MAX_SECONDS: float = 20.0

@export var breath_speed: float = 1.4
@export var breath_amount: float = 0.018

var _root: Node3D
var _arm: Node3D
var _eyes: Array[MeshInstance3D] = []
var _anim: AnimationPlayer
var _time: float = 0.0
var _blink_left: float = 0.0
var _blink_timer: float = BLINK_MIN_SECONDS
var _scratch_left: float = 0.0
var _scratch_timer: float = SCRATCH_MIN_SECONDS


func _ready() -> void:
	_anim = get_node_or_null("AnimationPlayer") as AnimationPlayer
	_root = get_node_or_null("Rig") as Node3D
	if _root == null:
		_build_placeholder()
	_blink_timer = randf_range(BLINK_MIN_SECONDS, BLINK_MAX_SECONDS)
	_scratch_timer = randf_range(SCRATCH_MIN_SECONDS, SCRATCH_MAX_SECONDS)
	play_idle()


func _process(delta: float) -> void:
	_time += delta
	if _root != null:
		_root.scale.y = 1.0 + sin(_time * breath_speed) * breath_amount
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		play_blink()
		_blink_timer = randf_range(BLINK_MIN_SECONDS, BLINK_MAX_SECONDS)
	if _blink_left > 0.0:
		_blink_left -= delta
	_scratch_timer -= delta
	if _scratch_timer <= 0.0:
		play_scratch()
		_scratch_timer = randf_range(SCRATCH_MIN_SECONDS, SCRATCH_MAX_SECONDS)
	_animate_scratch(delta)


## True while the eyes are shut. Used by the tests.
func eyes_closed() -> bool:
	return _blink_left > 0.0


## True while the character scratches. Used by the tests.
func is_scratching() -> bool:
	return _scratch_left > 0.0


func play_idle() -> void:
	if _anim != null and _anim.has_animation(&"idle"):
		_anim.play(&"idle")


func play_blink() -> void:
	_blink_left = BLINK_SECONDS
	if _anim != null and _anim.has_animation(&"blink"):
		_anim.play(&"blink")


func play_scratch() -> void:
	_scratch_left = SCRATCH_SECONDS
	if _anim != null and _anim.has_animation(&"scratch"):
		_anim.play(&"scratch")


func _animate_scratch(delta: float) -> void:
	var closed_eyes := 0.12 if _blink_left > 0.0 else 1.0
	for eye: MeshInstance3D in _eyes:
		eye.scale.y = closed_eyes
	if _arm == null:
		return
	if _scratch_left > 0.0:
		_scratch_left -= delta
		var raise := clampf(
			1.0 - absf(_scratch_left - SCRATCH_SECONDS * 0.5) / (SCRATCH_SECONDS * 0.5), 0.0, 1.0
		)
		_arm.rotation.z = lerpf(_arm.rotation.z, -2.1 + sin(_time * 16.0) * 0.28, raise)
	else:
		_arm.rotation.z = move_toward(_arm.rotation.z, 0.0, delta * 5.0)


func _build_placeholder() -> void:
	_root = Node3D.new()
	_root.name = "Rig"
	add_child(_root)
	_add_capsule(_root, Vector3(0.0, 0.95, 0.0), 0.25, 0.9, Color(0.16, 0.2, 0.3))
	var head := _add_sphere(_root, Vector3(0.0, 1.62, 0.0), 0.22, Color(0.72, 0.68, 0.62))
	head.name = "Head"
	_eyes.append(_add_sphere(head, Vector3(-0.075, 0.03, 0.19), 0.035, Color(0.95, 0.97, 1.0)))
	_eyes.append(_add_sphere(head, Vector3(0.075, 0.03, 0.19), 0.035, Color(0.95, 0.97, 1.0)))
	_add_capsule(_root, Vector3(-0.32, 1.02, 0.0), 0.08, 0.62, Color(0.2, 0.24, 0.34))
	var arm := Node3D.new()
	arm.name = "ArmR"
	arm.position = Vector3(0.32, 1.28, 0.0)
	_root.add_child(arm)
	_add_capsule(arm, Vector3(0.0, -0.3, 0.0), 0.08, 0.62, Color(0.2, 0.24, 0.34))
	_arm = arm
	_add_capsule(_root, Vector3(-0.13, 0.25, 0.0), 0.1, 0.5, Color(0.11, 0.12, 0.16))
	_add_capsule(_root, Vector3(0.13, 0.25, 0.0), 0.1, 0.5, Color(0.11, 0.12, 0.16))


func _add_capsule(
	parent: Node3D, position: Vector3, radius: float, height: float, color: Color
) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	return _add_mesh(parent, mesh, position, color)


func _add_sphere(parent: Node3D, position: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _add_mesh(parent, mesh, position, color)


func _add_mesh(parent: Node3D, mesh: Mesh, position: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.75
	instance.material_override = material
	parent.add_child(instance)
	return instance
