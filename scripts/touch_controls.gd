class_name TouchControls
extends CanvasLayer
## Touch HUD: the built-in [VirtualJoystick] for movement, plus gas, brake and
## interact buttons. Every control is placed inside the display safe area so a
## notch or a rounded corner cannot cover it.

## Touch target size in pixels. Bigger than the 44 px minimum on purpose.
const BUTTON_SIZE: float = 150.0
const STICK_SIZE: float = 220.0
const EDGE_MARGIN: float = 20.0

const COLOR_GAS := Color(0.15, 0.65, 0.3, 0.55)
const COLOR_BRAKE := Color(0.75, 0.2, 0.2, 0.55)
const COLOR_INTERACT := Color(0.2, 0.45, 0.85, 0.55)

@onready var _stick: VirtualJoystick = $MoveStick
@onready var _gas: TouchScreenButton = $Buttons/Gas
@onready var _brake: TouchScreenButton = $Buttons/Brake
@onready var _interact: TouchScreenButton = $Buttons/Interact


func _ready() -> void:
	_gas.texture_normal = _circle_texture(int(BUTTON_SIZE), COLOR_GAS)
	_brake.texture_normal = _circle_texture(int(BUTTON_SIZE), COLOR_BRAKE)
	_interact.texture_normal = _circle_texture(int(BUTTON_SIZE), COLOR_INTERACT)
	_add_label(_gas, "GAZ")
	_add_label(_brake, "FREN")
	_add_label(_interact, "BIN")
	layout(DisplayServer.window_get_size())
	get_viewport().size_changed.connect(_on_viewport_resized)


## Places every control. Called again on a window resize.
func layout(window_size: Vector2i) -> void:
	var safe := _safe_rect(window_size)
	var center_left := safe.position.x + EDGE_MARGIN + STICK_SIZE * 0.5
	_stick.size = Vector2(STICK_SIZE, STICK_SIZE)
	_stick.position = Vector2(
		safe.position.x + EDGE_MARGIN, safe.position.y + safe.size.y - STICK_SIZE - EDGE_MARGIN
	)
	_gas.position = Vector2(
		safe.end.x - EDGE_MARGIN - BUTTON_SIZE * 0.5, safe.end.y - EDGE_MARGIN - BUTTON_SIZE * 0.5
	)
	_brake.position = Vector2(_gas.position.x - BUTTON_SIZE - 20.0, _gas.position.y)
	_interact.position = Vector2(
		_brake.position.x - BUTTON_SIZE - 20.0, _gas.position.y - BUTTON_SIZE * 0.4
	)
	if safe.size.x <= 0.0:
		_stick.position = Vector2(center_left, window_size.y - STICK_SIZE)


func _on_viewport_resized() -> void:
	layout(DisplayServer.window_get_size())


func _safe_rect(window_size: Vector2i) -> Rect2:
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Rect2(Vector2.ZERO, Vector2(window_size))
	var safe_position := Vector2(safe.position)
	var safe_size := Vector2(safe.size)
	safe_position.x = clampf(safe_position.x, 0.0, float(window_size.x))
	safe_position.y = clampf(safe_position.y, 0.0, float(window_size.y))
	safe_size.x = clampf(safe_size.x, 0.0, float(window_size.x) - safe_position.x)
	safe_size.y = clampf(safe_size.y, 0.0, float(window_size.y) - safe_position.y)
	return Rect2(safe_position, safe_size)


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


func _add_label(button: Node2D, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.position = Vector2(-BUTTON_SIZE * 0.5, -12.0)
	label.size = Vector2(BUTTON_SIZE, 24.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_child(label)
