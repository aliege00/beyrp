class_name TouchControls
extends CanvasLayer
## Touch HUD: the built-in [VirtualJoystick] for movement, plus gas, brake and
## interact buttons. Every control is placed inside the display safe area so a
## notch or a rounded corner cannot cover it.
##
## Why the layout is code and not anchors: [TouchScreenButton] and
## [VirtualJoystick] are [Node2D], so Control anchors do not apply to them. The
## math below takes the same two inputs an anchor-based HUD would use: the
## viewport size in canvas pixels and the safe rectangle in canvas pixels. A
## screen space (physical pixels) safe area is converted with the same stretch
## factor Godot uses, so a stretch of `canvas_items` does not move the HUD off
## the screen.

const BUTTON_SIZE: float = 168.0
const STICK_SIZE: float = 240.0
const EDGE_MARGIN: float = 24.0
const BUTTON_GAP: float = 16.0
## Smallest distance between the bottom row and the bottom safe edge, as a
## share of the screen height. 0.08 = 8 percent.
const MIN_BOTTOM_FRACTION: float = 0.08
## Extra pixels around a control that also count as "on the HUD" for the camera.
const TOUCH_SLOP: float = 10.0

const COLOR_GAS := Color(0.15, 0.65, 0.3, 0.55)
const COLOR_BRAKE := Color(0.75, 0.2, 0.2, 0.55)
const COLOR_INTERACT := Color(0.2, 0.45, 0.85, 0.55)

## Text of the warning shown when the exit is refused for too much speed.
const WARNING_TEXT: String = "Yavaşla"
## How long the warning stays on screen, in seconds.
const WARNING_SECONDS: float = 1.5

var _warning: Label
var _warning_time: float = 0.0
var _rects: Dictionary = {}

@onready var _stick: VirtualJoystick = $MoveStick
@onready var _gas: TouchScreenButton = $Buttons/Gas
@onready var _brake: TouchScreenButton = $Buttons/Brake
@onready var _interact: TouchScreenButton = $Buttons/Interact


func _ready() -> void:
	add_to_group(&"touch_controls")
	_gas.texture_normal = _circle_texture(int(BUTTON_SIZE), COLOR_GAS)
	_brake.texture_normal = _circle_texture(int(BUTTON_SIZE), COLOR_BRAKE)
	_interact.texture_normal = _circle_texture(int(BUTTON_SIZE), COLOR_INTERACT)
	_add_label(_gas, "GAZ")
	_add_label(_brake, "FREN")
	_add_label(_interact, "BIN")
	_warning = _make_warning()
	add_child(_warning)
	_connect_player()
	layout()
	get_viewport().size_changed.connect(layout)


func _process(delta: float) -> void:
	if _warning_time <= 0.0:
		return
	_warning_time -= delta
	if _warning_time <= 0.0:
		_warning.visible = false


## True while the "too fast to exit" warning is on screen.
func is_warning_visible() -> bool:
	return _warning != null and _warning.visible


## Canvas size of the whole screen, the space every control is placed in.
func viewport_size() -> Vector2:
	var viewport := get_viewport()
	if viewport == null:
		return Vector2(1280.0, 720.0)
	return viewport.get_visible_rect().size


## Safe rectangle in canvas pixels for [param size]. Uses the display safe area
## divided by the stretch factor, or the whole screen when the display reports
## none (desktop, headless).
func safe_area_for(size: Vector2) -> Rect2:
	var window := Vector2(DisplayServer.window_get_size())
	var safe_px := Rect2(DisplayServer.get_display_safe_area())
	if window.x <= 0.0 or window.y <= 0.0 or safe_px.size.x <= 0.0 or safe_px.size.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var factor := minf(window.x / maxf(size.x, 1.0), window.y / maxf(size.y, 1.0))
	if factor <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var safe := Rect2(safe_px.position / factor, safe_px.size / factor)
	return _clamp_rect(safe, Rect2(Vector2.ZERO, size))


## Places every control from the current viewport and display safe area.
func layout() -> void:
	var size := viewport_size()
	layout_in(size, safe_area_for(size))


## Places every control for an explicit screen size and safe rectangle. Both
## are in canvas pixels. Public so the layout test can try phone sizes.
func layout_in(size: Vector2, safe: Rect2) -> void:
	var bottom_margin := maxf(EDGE_MARGIN, size.y * MIN_BOTTOM_FRACTION)
	var half := BUTTON_SIZE * 0.5
	var right := safe.end.x - EDGE_MARGIN
	var bottom := safe.end.y - bottom_margin
	var gas_center := Vector2(right - half, bottom - half)
	var gas := _fit_rect(Rect2(gas_center - Vector2(half, half), Vector2.ONE * BUTTON_SIZE), safe)
	var brake := _fit_rect(
		Rect2(
			Vector2(gas.position.x - BUTTON_SIZE - BUTTON_GAP, gas.position.y),
			Vector2.ONE * BUTTON_SIZE
		),
		safe
	)
	var interact := _fit_rect(
		Rect2(
			Vector2(brake.position.x - BUTTON_SIZE - BUTTON_GAP, gas.position.y - half * 0.7),
			Vector2.ONE * BUTTON_SIZE
		),
		safe
	)
	var stick := _fit_rect(
		Rect2(
			Vector2(safe.position.x + EDGE_MARGIN, safe.end.y - bottom_margin - STICK_SIZE),
			Vector2.ONE * STICK_SIZE
		),
		safe
	)
	_apply(_gas, gas, true)
	_apply(_brake, brake, true)
	_apply(_interact, interact, true)
	_apply(_stick, stick, false)
	_rects["gas"] = gas
	_rects["brake"] = brake
	_rects["interact"] = interact
	_rects["stick"] = stick
	if _warning != null:
		_warning.size = Vector2(safe.size.x, 64.0)
		_warning.position = Vector2(safe.position.x, safe.position.y + 24.0)


## Rectangles of every control after the last layout, in canvas pixels.
func control_rects() -> Dictionary:
	return _rects.duplicate()


## True when [param point] lands on a HUD control. The camera uses this so a
## drag that starts on the joystick or a button never turns the view.
func blocks_point(point: Vector2) -> bool:
	for rect: Rect2 in _rects.values():
		if rect.grow(TOUCH_SLOP).has_point(point):
			return true
	return false


func _apply(control: CanvasItem, rect: Rect2, centered: bool) -> void:
	if control == null:
		return
	control.position = rect.get_center() if centered else rect.position


func _fit_rect(rect: Rect2, safe: Rect2) -> Rect2:
	return _clamp_rect(rect, safe)


func _clamp_rect(rect: Rect2, bounds: Rect2) -> Rect2:
	var out := rect
	var max_x := maxf(bounds.position.x, bounds.end.x - out.size.x)
	var max_y := maxf(bounds.position.y, bounds.end.y - out.size.y)
	out.position.x = clampf(out.position.x, bounds.position.x, max_x)
	out.position.y = clampf(out.position.y, bounds.position.y, max_y)
	return out


func _circle_texture(diameter: int, color: Color) -> ImageTexture:
	var image := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var radius := float(diameter) * 0.5
	var center := Vector2(radius, radius)
	for y: int in range(diameter):
		for x: int in range(diameter):
			var point := Vector2(float(x) + 0.5, float(y) + 0.5)
			if point.distance_to(center) <= radius - 1.0:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


func _connect_player() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		if node is SandboxPlayer:
			(node as SandboxPlayer).exit_blocked.connect(_on_exit_blocked)
			return


func _on_exit_blocked(_speed_ms: float) -> void:
	_warning.visible = true
	_warning_time = WARNING_SECONDS


func _make_warning() -> Label:
	var label := Label.new()
	label.text = WARNING_TEXT
	label.visible = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 44)
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.25, 1.0))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 10)
	return label


func _add_label(button: Node2D, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.position = Vector2(-BUTTON_SIZE * 0.5, -14.0)
	label.size = Vector2(BUTTON_SIZE, 28.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	button.add_child(label)
