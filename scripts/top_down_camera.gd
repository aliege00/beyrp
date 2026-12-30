class_name TopDownCamera
extends Node3D
## Top-down follow camera the player can turn.
##
## The rig follows the player, or the car while the player drives. The child
## [Camera3D] sits on a sphere around the rig, so the view angle stays the same
## shape while the player turns it.
##
## Controls:
## - Touch: drag on empty screen turns the view; two fingers pinch to zoom.
## - Desktop: right mouse drag turns the view, mouse wheel zooms, Q/E turns.
## - The angle is clamped between [member CameraTuning.pitch_min_deg] and
##   [member CameraTuning.pitch_max_deg].
## A touch that starts on the HUD never turns the camera: [TouchControls]
## registers its rectangles in the `touch_controls` group.

## Closest near plane the camera may use, in metres.
const MIN_NEAR: float = 0.1
## How fast the wheel and pinch zoom eases to its target, per second. A pinch
## or a quick wheel flick used to jump the view in one frame; on a phone that
## is a new set of visible chunks in the same frame.
const ZOOM_SMOOTHING: float = 12.0

@export var tuning: CameraTuning
@export var target_group: StringName = &"player"

## Current turn of the view, in degrees, wrapped to [-180, 180].
var yaw_deg: float = 0.0
## Current angle above the ground, in degrees.
var pitch_deg: float = 62.0
## Current distance to the look-at point, in metres.
var distance: float = 18.0
## Distance the zoom is easing to. Never leaves zoom_min..zoom_max.
var zoom_target: float = 18.0
## Quality level the far plane follows; the world sets the same level.
var quality: int = -1
## Extra factor on the drag sensitivity. [Settings] writes it at runtime.
var sensitivity_scale: float = 1.0

var _camera: Camera3D
var _touches: Dictionary = {}
var _drag_touch: int = -1
var _mouse_drag: bool = false
var _pinch_start_px: float = 0.0
var _pinch_start_distance: float = 0.0


func _ready() -> void:
	add_to_group(&"camera_rig")
	if tuning == null:
		tuning = CameraTuning.new()
	_camera = get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		_camera.fov = 50.0
		_camera.far = WorldDetail.camera_far(quality)
		add_child(_camera)
	# A near plane under 0.1 m eats most of the depth buffer at a 1000 m far
	# plane: two walls close together then flicker. The camera never comes
	# nearer than 8 m to the player, so 0.1 m costs nothing visually.
	_camera.near = maxf(_camera.near, MIN_NEAR)
	sensitivity_scale = Settings.camera_sensitivity
	Settings.changed.connect(_on_settings_changed)
	quality = _resolved_quality()
	_camera.far = WorldDetail.camera_far(quality)
	apply_defaults()
	var target := _find_target()
	if target != null:
		global_position = target.global_position


func _on_settings_changed() -> void:
	sensitivity_scale = Settings.camera_sensitivity
	quality = _resolved_quality()
	if _camera != null:
		_camera.far = WorldDetail.camera_far(quality)


## The same level the world resolves: the saved setting, else the platform.
func _resolved_quality() -> int:
	var stored: Variant = Settings.get("world_quality")
	if stored != null:
		return WorldDetail.clamp_level(int(stored))
	return WorldDetail.default_level()


func _process(delta: float) -> void:
	if tuning == null:
		return
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		turn -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		turn += 1.0
	if turn != 0.0:
		turn_by(turn * tuning.keyboard_turn_deg_per_second * delta * sensitivity_scale)
	if not is_equal_approx(distance, zoom_target):
		distance = lerpf(distance, zoom_target, clampf(delta * ZOOM_SMOOTHING, 0.0, 1.0))
		if absf(distance - zoom_target) < 0.01:
			distance = zoom_target
		_place()


func _physics_process(delta: float) -> void:
	var target := _find_target()
	if target == null:
		return
	var weight := clampf(tuning.follow_smoothing * delta, 0.0, 1.0)
	global_position = global_position.lerp(target.global_position, weight)


## Puts the camera back at the angles in [member tuning].
func apply_defaults() -> void:
	if tuning == null:
		return
	yaw_deg = tuning.yaw_default_deg
	pitch_deg = clampf(tuning.pitch_default_deg, tuning.pitch_min_deg, tuning.pitch_max_deg)
	distance = clampf(tuning.distance, tuning.zoom_min, tuning.zoom_max)
	zoom_target = distance
	_place()


## Turns the view by [param degrees]. Positive turns the view to the right.
func turn_by(degrees: float) -> void:
	yaw_deg = wrapf(yaw_deg + degrees, -180.0, 180.0)
	_place()


## Tilts the view by [param degrees], clamped to the tuning limits.
func tilt_by(degrees: float) -> void:
	if tuning == null:
		return
	pitch_deg = clampf(pitch_deg + degrees, tuning.pitch_min_deg, tuning.pitch_max_deg)
	_place()


## Sets the zoom distance directly, clamped to the tuning limits.
func set_distance(value: float) -> void:
	if tuning == null:
		return
	distance = clampf(value, tuning.zoom_min, tuning.zoom_max)
	zoom_target = distance
	_place()


## Sets the zoom target; the distance eases to it in [method _process].
func zoom_to(value: float) -> void:
	if tuning == null:
		return
	zoom_target = clampf(value, tuning.zoom_min, tuning.zoom_max)


## Multiplies the zoom target by [param ratio] and clamps it. Hold the zoom at
## the far limit and the target stays there: the distance cannot run away.
func zoom_by(ratio: float) -> void:
	zoom_to(zoom_target * ratio)


## True when a touch or click at [param point] belongs to the HUD.
func is_hud_point(point: Vector2) -> bool:
	for node: Node in get_tree().get_nodes_in_group(&"touch_controls"):
		if node is TouchControls and (node as TouchControls).blocks_point(point):
			return true
	return false


func _place() -> void:
	if _camera == null:
		return
	var pitch := deg_to_rad(pitch_deg)
	var local := Vector3(0.0, sin(pitch), cos(pitch)) * distance
	local = local.rotated(Vector3.UP, deg_to_rad(yaw_deg))
	_camera.position = local
	_camera.look_at(global_position, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event as InputEventScreenTouch)
		return
	if event is InputEventScreenDrag:
		_on_drag(event as InputEventScreenDrag)
		return
	if event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
		return
	if event is InputEventMouseMotion and _mouse_drag:
		_rotate_by_pixels((event as InputEventMouseMotion).relative)


func _on_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		if is_hud_point(touch.position):
			return
		_touches[touch.index] = touch.position
		if _touches.size() == 1:
			_drag_touch = touch.index
		elif _touches.size() == 2:
			_begin_pinch()
		return
	_touches.erase(touch.index)
	if _drag_touch == touch.index:
		_drag_touch = -1
	if _touches.size() < 2:
		_pinch_start_px = 0.0


func _on_drag(drag: InputEventScreenDrag) -> void:
	if not _touches.has(drag.index):
		return
	_touches[drag.index] = drag.position
	if _touches.size() >= 2:
		_apply_pinch()
		return
	if drag.index != _drag_touch:
		return
	_rotate_by_pixels(drag.relative)


func _on_mouse_button(button: InputEventMouseButton) -> void:
	if button.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_drag = button.pressed and not is_hud_point(button.position)
		return
	if not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_UP and tuning != null:
		zoom_by(1.0 / tuning.wheel_zoom_step)
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and tuning != null:
		zoom_by(tuning.wheel_zoom_step)


func _rotate_by_pixels(relative: Vector2) -> void:
	if tuning == null:
		return
	var sensitivity := tuning.drag_sensitivity_deg_per_px * sensitivity_scale
	turn_by(-relative.x * sensitivity)
	tilt_by(relative.y * sensitivity)


func _begin_pinch() -> void:
	_pinch_start_px = _pinch_distance()
	_pinch_start_distance = zoom_target


func _apply_pinch() -> void:
	var current := _pinch_distance()
	if _pinch_start_px <= 0.0 or current <= 0.0:
		_begin_pinch()
		return
	zoom_to(_pinch_start_distance * _pinch_start_px / current)


func _pinch_distance() -> float:
	var points: Array = _touches.values()
	if points.size() < 2:
		return 0.0
	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	return first.distance_to(second)


func _find_target() -> Node3D:
	for node: Node in get_tree().get_nodes_in_group(target_group):
		if node is SandboxPlayer:
			var player := node as SandboxPlayer
			if player.current_vehicle != null:
				return player.current_vehicle
			return player
	return null
