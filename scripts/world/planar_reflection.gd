class_name PlanarReflection
extends Node3D
## A cheap planar reflection for the sea.
##
## A second camera sits under the water plane, mirrored from the player camera.
## It draws the same world into a small [SubViewport]; the water shader samples
## that image with the screen coordinate. The mirror is one extra pass and one
## small render target, so it is only on at HIGH and MEDIUM.
##
## The viewport is a child of this node, so it goes with the world. The water
## mesh is left out of the pass with a cull mask, otherwise the sea would draw
## itself into the reflection.

## Height of the water plane in world space.
@export var plane_y: float = 0.06
## Screen layer that the reflection pass must skip (the water is on layer 1).
@export_flags_3d_render var skip_layers: int = 1

var viewport: SubViewport
var camera: Camera3D
var enabled: bool = false
var update_every: int = 1

var _frame: int = 0
var _level: int = WorldDetail.Level.HIGH


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.name = "ReflectionViewport"
	viewport.size = Vector2i(512, 288)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	camera = Camera3D.new()
	camera.name = "MirrorCamera"
	camera.cull_mask = 0xFFFFF & ~skip_layers
	viewport.add_child(camera)
	camera.current = true
	set_quality(_level)


## Turns the pass on or off and sets its size. LOW turns it off, so the water
## falls back to its analytic sky colour and cost nothing extra.
func set_quality(level: int) -> void:
	_level = WorldDetail.clamp_level(level)
	if viewport == null:
		return
	match _level:
		WorldDetail.Level.LOW:
			enabled = false
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			update_every = 0
		WorldDetail.Level.MEDIUM:
			enabled = true
			viewport.size = Vector2i(384, 216)
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			update_every = 2
		WorldDetail.Level.HIGH:
			enabled = true
			viewport.size = Vector2i(512, 288)
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			update_every = 1


## The image the water shader samples. Null when the pass is off.
func reflection_texture() -> Texture2D:
	if viewport == null or not enabled:
		return null
	return viewport.get_texture()


func _process(_delta: float) -> void:
	if not enabled or update_every <= 0:
		return
	_frame += 1
	if _frame % update_every != 0:
		return
	var source := get_viewport().get_camera_3d()
	if source == null:
		return
	_sync(source)


## Mirrors [param source] across the water plane: the position goes below the
## plane and the pitch flips sign. Yaw stays, so the reflection looks at the
## mirrored scene from the same side.
func _sync(source: Camera3D) -> void:
	var source_transform := source.global_transform
	var position := source_transform.origin
	position.y = plane_y * 2.0 - position.y
	var basis := source_transform.basis
	var euler := basis.get_euler()
	var mirrored := Basis.from_euler(Vector3(-euler.x, euler.y, -euler.z))
	camera.global_transform = Transform3D(mirrored, position)
	camera.fov = source.fov
	camera.near = source.near
	camera.far = source.far
	camera.keep_aspect = source.keep_aspect
	camera.projection = source.projection
	camera.current = true
