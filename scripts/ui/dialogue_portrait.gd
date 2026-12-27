class_name DialoguePortrait
extends SubViewportContainer
## One face beside the dialogue text. A 256 x 256 [SubViewport] with its own
## camera sees only the two people of the talk, so the street behind them never
## fills the frame.
##
## The camera sits a little in front of the head bone and looks at it, which
## gives the close shot the owner asked for without a render texture per person.
## The viewport draws [constant UPDATE_HZ] times a second, only while the talk is
## open; outside a talk the node is invisible and costs nothing.
##
## No emotion shape key exists on the body, so the portrait shows the blink
## shape key and the head tilt the partner sets. That is a known gap, written in
## the report.

const SIZE: int = 256
const UPDATE_HZ: float = 15.0
## Layer 2 is free: layer 1 is the world, so the portrait can use it alone.
const PORTRAIT_LAYER: int = 2
const LAYER_BIT: int = 1 << PORTRAIT_LAYER
const CAMERA_DISTANCE: float = 0.55
const CAMERA_HEIGHT: float = 0.06
const FOV: float = 34.0

var actor: Node3D

var _viewport: SubViewport
var _camera: Camera3D
var _light: OmniLight3D
var _time: float = 0.0
## Original layer masks of the actor's meshes, restored when the talk ends.
var _saved_layers: Dictionary = {}


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIZE, SIZE)
	set_process(true)


## Points the camera at [param target]. Null clears the portrait.
func setup(target: Node3D) -> void:
	clear()
	actor = target
	if actor == null:
		visible = false
		return
	visible = true
	_build_viewport()
	_collect_meshes()
	_place_light()
	_update_camera()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Releases the viewport, the camera, the light and the layers.
func clear() -> void:
	visible = false
	# The light hangs on the actor, not in this container, so it needs its own
	# removal; otherwise every talk leaves one more light in the world.
	if _light != null and is_instance_valid(_light):
		_light.get_parent().remove_child(_light)
		_light.queue_free()
	_light = null
	actor = null
	for node: Node in get_children():
		remove_child(node)
		node.queue_free()
	_viewport = null
	_camera = null
	for node: Variant in _saved_layers.keys():
		var mesh := node as GeometryInstance3D
		if is_instance_valid(mesh):
			mesh.layers = int(_saved_layers[node])
	_saved_layers.clear()


func _process(delta: float) -> void:
	if actor == null or _viewport == null:
		return
	_time += delta
	if _time < 1.0 / UPDATE_HZ:
		return
	_time = 0.0
	_update_camera()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## True when the viewport is ready to draw. Used by the tests.
func is_ready() -> bool:
	return _viewport != null and _camera != null


func _build_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "PortraitViewport"
	_viewport.size = Vector2i(SIZE, SIZE)
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.world_3d = actor.get_world_3d()
	_viewport.own_world_3d = false
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.name = "PortraitCamera"
	_camera.fov = FOV
	_camera.near = 0.05
	_camera.far = 4.0
	_camera.cull_mask = LAYER_BIT
	_viewport.add_child(_camera)
	_camera.current = true


## Every mesh of the actor moves to the portrait layer. The main camera does not
## see that layer, so the two people disappear from the street view for a
## moment. That is the price of one shared skeleton and no duplicate body.
func _collect_meshes() -> void:
	for node: Node in actor.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as GeometryInstance3D
		if mesh == null:
			continue
		_saved_layers[mesh] = mesh.layers
		mesh.layers = mesh.layers | LAYER_BIT


func _place_light() -> void:
	_light = OmniLight3D.new()
	_light.name = "PortraitLight"
	_light.light_cull_mask = LAYER_BIT
	_light.omni_range = 2.2
	_light.light_energy = 1.4
	_light.light_color = Color(1.0, 0.96, 0.9)
	_light.position = Vector3(0.0, 1.7, 0.45)
	actor.add_child(_light)


func _update_camera() -> void:
	if _camera == null or actor == null or not is_instance_valid(actor):
		return
	var head := _head_position()
	# A Godot node faces -Z, so the camera goes in front on the -Z side; +Z
	# would put it behind the head and show the back of the hair.
	var forward := -actor.global_transform.basis.z.normalized()
	var camera_position := head + forward * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	_camera.global_position = camera_position
	_camera.look_at(head, Vector3.UP)


func _head_position() -> Vector3:
	if actor.has_method("head_position"):
		return actor.call("head_position")
	var skeleton := actor.find_child("Character", true, false) as ModularCharacter
	if skeleton != null and skeleton.skeleton != null:
		var index := CouplePose.bone_index(skeleton.skeleton, "head")
		if index >= 0:
			return (
				skeleton.skeleton.global_transform
				* skeleton.skeleton.get_bone_global_pose(index).origin
			)
	return actor.global_position + Vector3.UP * 1.6
