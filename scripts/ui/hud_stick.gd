class_name HudStick
extends Control
## The movement joystick.
##
## Floating by default: a thumb that lands in the left 45 % of the screen puts
## the joystick under itself, and it disappears on release. Fixed mode keeps it
## at a home point. The outer ring is 22 % of the screen height, the dead zone
## is 10 %.
##
## It tracks its own touch index and writes the four movement actions with a
## strength, so a diagonal walk keeps the right speed and the joystick never
## depends on the Control focus chain.

const DEAD_ZONE: float = 0.10
const TIP_RATIO: float = 0.42

## True: appears where the thumb lands. False: stays at [member home].
@export var floating: bool = true
## Radius of the outer ring, in canvas pixels.
@export var radius: float = 120.0
## Canvas rectangle a new floating touch may start in.
@export var floating_region: Rect2 = Rect2(0.0, 0.0, 0.6, 1.0)

## Current direction, length 0..1.
var vector: Vector2 = Vector2.ZERO

var _index: int = -1
var _home: Vector2 = Vector2.ZERO
var _tip: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home = size * 0.5
	_tip = _home


## Centre of the ring, in canvas pixels.
func home() -> Vector2:
	return _home


## Radius of the ring in pixels.
func ring_radius() -> float:
	return radius


## Finger index, or -1.
func touch_index() -> int:
	return _index


## Puts the ring at [param centre] and sets its radius.
func set_home(centre: Vector2, ring: float) -> void:
	_home = centre
	radius = ring
	_tip = centre
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _index < 0:
			if _accepts(touch.position):
				_index = touch.index
				if floating:
					_home = touch.position
					_tip = touch.position
				queue_redraw()
				get_viewport().set_input_as_handled()
			return
		if not touch.pressed and touch.index == _index:
			_index = -1
			vector = Vector2.ZERO
			_release_actions()
			_tip = _home
			queue_redraw()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index != _index:
			return
		_tip = drag.position
		var offset := _tip - _home
		if offset.length() > radius:
			_tip = _home + offset.normalized() * radius
			offset = _tip - _home
		var amount := offset.length() / maxf(radius, 1.0)
		vector = offset / maxf(radius, 1.0) if amount > DEAD_ZONE else Vector2.ZERO
		_apply_actions()
		queue_redraw()
		get_viewport().set_input_as_handled()


func _accepts(point: Vector2) -> bool:
	if floating:
		return floating_region.has_point(point)
	return point.distance_to(_home) <= radius * 1.1


func _apply_actions() -> void:
	Input.action_press(InputActions.MOVE_LEFT, maxf(-vector.x, 0.0))
	Input.action_press(InputActions.MOVE_RIGHT, maxf(vector.x, 0.0))
	Input.action_press(InputActions.MOVE_FORWARD, maxf(-vector.y, 0.0))
	Input.action_press(InputActions.MOVE_BACK, maxf(vector.y, 0.0))


func _release_actions() -> void:
	for action: StringName in InputActions.MOVEMENT:
		Input.action_release(action)


func _draw() -> void:
	if _index < 0 and floating:
		return
	var centre := _home - position
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(0.05, 0.07, 0.1, 0.35)
	ring.border_color = Color(0.55, 0.7, 0.8, 0.35)
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(int(radius))
	draw_style_box(ring, Rect2(centre - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))
	draw_circle(centre, radius * TIP_RATIO, Color(0.06, 0.09, 0.13, 0.55))
	draw_arc(centre, radius, 0.0, TAU, 64, Color(0.4, 0.85, 1.0, 0.55), 2.5)
	draw_arc(centre, radius * DEAD_ZONE, 0.0, TAU, 24, Color(1.0, 0.95, 0.4, 0.35), 2.0)
	var tip := _tip - position
	draw_circle(tip, radius * TIP_RATIO, Color(0.3, 0.8, 1.0, 0.55))
	draw_arc(tip, radius * TIP_RATIO, 0.0, TAU, 40, Color(0.8, 0.97, 1.0, 0.9), 3.0)
