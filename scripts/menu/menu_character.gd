class_name MenuCharacter
extends Node3D
## The character that poses on the main menu.
##
## The real model is `res://assets/characters/hero/hero_high.glb`, built from
## MPFB by `tools/blender/build_character.py`. The pose is a real clip from the
## Quaternius Universal Animation Library, retargeted onto the MPFB skeleton by
## `tools/retarget_animations.tscn`: the idle loop at 80% speed, so the weight
## shift reads as calm, plus a very slow sway of the whole body. No bone is
## posed by hand here.
##
## The eyes close with the `Blink` shape key that the builder writes into the
## GLB. Scratching plays the library's `Interact` clip, because the free
## Standard set has no scratch clip. When the file is missing, the old
## primitive placeholder is built instead, so the menu never breaks.

const HERO_MODEL_PATH: String = "res://assets/characters/hero/hero_high.glb"
const BLINK_SHAPE: String = "Blink"

const BLINK_SECONDS: float = 0.16
const BLINK_MIN_SECONDS: float = 3.0
const BLINK_MAX_SECONDS: float = 6.0
const SCRATCH_MIN_SECONDS: float = 10.0
const SCRATCH_MAX_SECONDS: float = 20.0
## The idle clip at four fifths of its speed, for a slow, heavy stand.
const IDLE_SPEED: float = 0.8
## Degrees the whole body sways to each side, over [constant SWAY_SECONDS].
const SWAY_DEGREES: float = 1.6
const SWAY_SECONDS: float = 11.0

var _root: Node3D
var _animator: CharacterAnimator
var _skeleton: Skeleton3D
var _eyes: Array[MeshInstance3D] = []
var _blink_meshes: Array[MeshInstance3D] = []
var _blink_indices: Array[int] = []
var _blink_weight: float = 0.0
var _time: float = 0.0
var _blink_left: float = 0.0
var _blink_timer: float = BLINK_MIN_SECONDS
var _scratch_left: float = 0.0
var _scratch_timer: float = SCRATCH_MIN_SECONDS


func _ready() -> void:
	_root = get_node_or_null("Rig") as Node3D
	if _root == null:
		_build_model()
	if _root == null:
		_build_placeholder()
	_blink_timer = randf_range(BLINK_MIN_SECONDS, BLINK_MAX_SECONDS)
	_scratch_timer = randf_range(SCRATCH_MIN_SECONDS, SCRATCH_MAX_SECONDS)
	play_idle()


## True when the real model is in the scene and has the blink shape key.
func has_blink_shape() -> bool:
	return not _blink_indices.is_empty()


## True when a retargeted clip is playing, so the tests can see the real pose.
func has_animation() -> bool:
	return _animator != null and _animator.player != null


## The clip that is playing, or an empty name for the placeholder body.
func current_clip() -> StringName:
	if _animator == null:
		return &""
	return _animator.current_clip()


func _process(delta: float) -> void:
	_time += delta
	if _root != null:
		# A very slow weight shift, on top of the idle clip's own motion.
		_root.rotation.y = deg_to_rad(SWAY_DEGREES) * sin(_time * TAU / SWAY_SECONDS)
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
	_animate_blink(delta)
	if _scratch_left > 0.0:
		_scratch_left -= delta


## True while the eyes are shut. Used by the tests.
func eyes_closed() -> bool:
	return _blink_left > 0.0


## True while the character scratches. Used by the tests.
func is_scratching() -> bool:
	return _scratch_left > 0.0


func play_idle() -> void:
	if _animator == null:
		return
	_animator.play(&"idle")
	if _animator.player != null:
		_animator.player.speed_scale = IDLE_SPEED


func play_blink() -> void:
	_blink_left = BLINK_SECONDS


## Plays the one gesture clip in the free library that reads as a scratch.
func play_scratch() -> void:
	if not has_animation() or not _animator.player.has_animation(&"interact"):
		return
	_scratch_left = _animator.player.get_animation(&"interact").length
	_animator.player.speed_scale = 1.0
	_animator.play(&"interact")
	_animator.player.animation_finished.connect(_on_gesture_finished, CONNECT_ONE_SHOT)


func _on_gesture_finished(_clip: StringName) -> void:
	_scratch_left = 0.0
	play_idle()


## Loads the GLB under a Rig node, so the sway turns the whole body.
func _build_model() -> void:
	if not ResourceLoader.exists(HERO_MODEL_PATH):
		return
	var scene := load(HERO_MODEL_PATH) as PackedScene
	if scene == null:
		return
	_root = Node3D.new()
	_root.name = "Rig"
	add_child(_root)
	_root.add_child(scene.instantiate())
	_skeleton = _find_skeleton(_root)
	_collect_blink(_root)
	if _skeleton != null:
		_animator = CharacterAnimator.new()
		_animator.name = "Animator"
		add_child(_animator)
		_animator.setup(_skeleton, false)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


## Shape keys live on the skinned mesh, not on the skeleton.
func _collect_blink(node: Node) -> void:
	if node is MeshInstance3D:
		_read_blink_shape(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_blink(child)


func _read_blink_shape(instance: MeshInstance3D) -> void:
	var array_mesh := instance.mesh as ArrayMesh
	if array_mesh == null:
		return
	for index: int in range(array_mesh.get_blend_shape_count()):
		if array_mesh.get_blend_shape_name(index) == BLINK_SHAPE:
			_blink_meshes.append(instance)
			_blink_indices.append(index)
			return


## Closes both eyelids with the shape key, or the placeholder eye spheres.
func _animate_blink(delta: float) -> void:
	var target := 1.0 if _blink_left > BLINK_SECONDS * 0.5 else 0.0
	_blink_weight = move_toward(_blink_weight, target, delta * 12.0)
	for slot: int in range(_blink_indices.size()):
		_blink_meshes[slot].set_blend_shape_value(_blink_indices[slot], _blink_weight)
	if not _blink_indices.is_empty():
		return
	for eye: MeshInstance3D in _eyes:
		eye.scale.y = lerpf(1.0, 0.12, _blink_weight)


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
	_add_capsule(_root, Vector3(0.32, 1.02, 0.0), 0.08, 0.62, Color(0.2, 0.24, 0.34))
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
