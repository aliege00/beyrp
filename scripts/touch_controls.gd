class_name TouchControls
extends CanvasLayer
## The in-game touch HUD, rebuilt for a phone held in two hands.
##
## - Movement: [HudStick], floating by default. A thumb that lands in the left
##   (or right, in left-handed mode) 45 % of the screen puts the ring under it;
##   the ring is 22 % of the screen height and the dead zone is 10 %.
## - Buttons: [HudButton] on the bottom right, 13 % of the screen height each.
##   On foot: BİN (interact), KOŞ (sprint, held) and EYLEM. In a car: GAZ, FREN,
##   EL FRENİ and İN. Steering is the joystick's side to side motion or two
##   separate buttons, set in the settings screen.
## - Top left: money and the clock, with a reserved empty frame under them for
##   the minimap.
## - The mode follows the player's car signals, and every mode change releases
##   all actions, so nothing stays held.
##
## Every control is a Control that reads its own touch index: no Control focus,
## no single mouse pointer. Menus keep their normal Control buttons.

signal mode_changed(in_vehicle: bool)

enum Mode { ON_FOOT, IN_VEHICLE }

const BUTTON_RATIO: float = 0.13
const STICK_RATIO: float = 0.22
const MIN_BUTTON: float = 72.0
const MAX_BUTTON: float = 168.0
const MIN_STICK: float = 150.0
const MAX_STICK: float = 340.0
const MIN_BOTTOM_FRACTION: float = 0.08
const GAP_FRACTION: float = 0.02
const EDGE_MARGIN: float = 18.0
## Share of the screen width the floating joystick owns.
const STICK_REGION: float = 0.45

const COLOR_PANEL := Color(0.05, 0.07, 0.1, 0.72)
const COLOR_BORDER := Color(0.5, 0.62, 0.72, 0.85)
const COLOR_ACTION := Color(0.2, 0.45, 0.85, 0.62)
const COLOR_GO := Color(0.15, 0.65, 0.3, 0.62)
const COLOR_STOP := Color(0.75, 0.2, 0.2, 0.62)
const WARNING_TEXT: String = "Yavaşla"
const WARNING_SECONDS: float = 1.5
const CLOCK_ORIGIN_MINUTES: float = 8.0 * 60.0

## Current HUD mode.
var mode: Mode = Mode.ON_FOOT

var _stick: HudStick
var _primary: HudButton
var _secondary: HudButton
var _extra: HudButton
var _exit_button: HudButton
var _steer_left: HudButton
var _steer_right: HudButton
var _money: Label
var _clock: Label
var _minimap: Panel
var _warning: Label
var _warning_time: float = 0.0
var _rects: Dictionary = {}
var _player: SandboxPlayer


func _ready() -> void:
	add_to_group(&"touch_controls")
	_build()
	_connect_player()
	_connect_player.call_deferred()
	layout()
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(layout)
	Settings.changed.connect(layout)
	_apply_mode()


func _process(delta: float) -> void:
	if _warning_time > 0.0:
		_warning_time -= delta
		if _warning_time <= 0.0:
			_warning.visible = false
	if _money != null:
		_money.text = "%d $" % GameSession.money
	if _clock != null:
		_clock.text = (
			"%02d:%02d" % [int(GameSession.clock_minutes) / 60, int(GameSession.clock_minutes) % 60]
		)


## True while the "too fast to exit" warning is on screen.
func is_warning_visible() -> bool:
	return _warning != null and _warning.visible


func viewport_size() -> Vector2:
	var viewport := get_viewport()
	if viewport == null:
		return Vector2(1280.0, 720.0)
	return viewport.get_visible_rect().size


## Safe rectangle in canvas pixels, as on the phone.
func safe_area_for(size: Vector2) -> Rect2:
	var window := Vector2(DisplayServer.window_get_size())
	var safe_px := Rect2(DisplayServer.get_display_safe_area())
	if window.x <= 0.0 or window.y <= 0.0 or safe_px.size.x <= 0.0 or safe_px.size.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var factor := minf(window.x / maxf(size.x, 1.0), window.y / maxf(size.y, 1.0))
	if factor <= 0.0:
		return Rect2(Vector2.ZERO, size)
	return _clamp_rect(
		Rect2(safe_px.position / factor, safe_px.size / factor), Rect2(Vector2.ZERO, size)
	)


func layout() -> void:
	var size := viewport_size()
	layout_in(size, safe_area_for(size))


## Places every control for [param size] and [param safe], both in canvas pixels.
func layout_in(size: Vector2, safe: Rect2) -> void:
	var scale: float = Settings.hud_scale
	var button := clampf(size.y * BUTTON_RATIO * scale, MIN_BUTTON, MAX_BUTTON)
	var gap := maxf(size.y * GAP_FRACTION, 10.0)
	var margin := maxf(EDGE_MARGIN, size.y * 0.02)
	var bottom := safe.end.y - maxf(size.y * MIN_BOTTOM_FRACTION, 24.0)
	var step := button + gap
	var side := -1.0 if Settings.hud_left_handed else 1.0
	var anchor_x := safe.position.x + margin if Settings.hud_left_handed else safe.end.x - margin
	var primary := Rect2(Vector2(anchor_x - side * button, bottom - button), Vector2.ONE * button)
	var secondary := Rect2(
		Vector2(primary.position.x - side * step, bottom - button), Vector2.ONE * button
	)
	var extra := Rect2(Vector2(primary.position.x, primary.position.y - step), Vector2.ONE * button)
	var exit_rect := Rect2(
		Vector2(secondary.position.x, secondary.position.y - step), Vector2.ONE * button
	)
	var steer := button * 0.72
	var steer_right := Rect2(
		Vector2(secondary.position.x, exit_rect.position.y - step), Vector2.ONE * steer
	)
	var steer_left := Rect2(
		Vector2(secondary.position.x - side * (steer + gap), exit_rect.position.y - step),
		Vector2.ONE * steer
	)
	var stick_size := clampf(size.y * STICK_RATIO * scale, MIN_STICK, MAX_STICK)
	var stick_origin := Vector2(safe.position.x + margin, bottom - stick_size)
	if Settings.hud_left_handed:
		stick_origin.x = safe.end.x - margin - stick_size
	var stick := Rect2(stick_origin, Vector2.ONE * stick_size)
	_place(_stick, stick)
	_stick.floating = Settings.hud_floating_stick
	_stick.set_home(stick.get_center(), stick_size * 0.5)
	var region_left := safe.position.x
	var region_width := size.x * STICK_REGION
	if Settings.hud_left_handed:
		region_left = safe.end.x - region_width
	_stick.floating_region = Rect2(
		Vector2(region_left, safe.position.y), Vector2(region_width, safe.size.y)
	)
	_place(_primary, primary)
	_place(_secondary, secondary)
	_place(_extra, extra)
	_place(_exit_button, exit_rect)
	_place(_steer_left, steer_left)
	_place(_steer_right, steer_right)
	_place_label(
		_money,
		Rect2(Vector2(safe.position.x + margin, safe.position.y + margin), Vector2(240.0, 32.0))
	)
	_place_label(
		_clock,
		Rect2(
			Vector2(safe.position.x + margin, safe.position.y + margin + 30.0), Vector2(240.0, 30.0)
		)
	)
	var map_size := Vector2(220.0, 140.0)
	var map := Rect2(Vector2(safe.position.x + margin, safe.position.y + margin + 68.0), map_size)
	_minimap.position = map.position
	_minimap.size = map.size
	_rects = {
		"stick": stick,
		"primary": primary,
		"secondary": secondary,
		"extra": extra,
		"exit": exit_rect,
		"steer_left": steer_left,
		"steer_right": steer_right,
		"money":
		Rect2(Vector2(safe.position.x + margin, safe.position.y + margin), Vector2(240.0, 32.0)),
		"clock":
		Rect2(
			Vector2(safe.position.x + margin, safe.position.y + margin + 30.0), Vector2(240.0, 30.0)
		),
		"minimap": map,
	}
	if _warning != null:
		_warning.size = Vector2(safe.size.x, 64.0)
		_warning.position = Vector2(safe.position.x, safe.position.y + 24.0)


## Rectangles of every control after the last layout, in canvas pixels.
func control_rects() -> Dictionary:
	return _rects.duplicate()


## True when [param point] lands on something the thumb can press.
func blocks_point(point: Vector2) -> bool:
	for key: String in _rects.keys():
		if key == "money" or key == "clock" or key == "minimap":
			continue
		if (_rects[key] as Rect2).grow(10.0).has_point(point):
			return true
	return false


## Switches the HUD between on foot and in a car, and clears every action.
func set_mode(new_mode: Mode) -> void:
	if new_mode == mode:
		return
	mode = new_mode
	InputActions.release_all()
	_cancel_buttons()
	_apply_mode()
	mode_changed.emit(mode == Mode.IN_VEHICLE)


func _apply_mode() -> void:
	var driving := mode == Mode.IN_VEHICLE
	_primary.set_text("GAZ" if driving else "BİN")
	_primary.action = InputActions.ACCELERATE if driving else InputActions.INTERACT
	_primary.tint = COLOR_GO if driving else COLOR_ACTION
	_secondary.set_text("FREN" if driving else "KOŞ")
	_secondary.action = InputActions.BRAKE if driving else InputActions.SPRINT
	_secondary.tint = COLOR_STOP if driving else COLOR_PANEL
	_extra.set_text("EL FRENİ" if driving else "EYLEM")
	_extra.action = InputActions.HANDBRAKE if driving else &""
	_exit_button.visible = driving
	_steer_left.visible = driving and Settings.hud_steering_buttons
	_steer_right.visible = _steer_left.visible


func _cancel_buttons() -> void:
	for button: HudButton in [
		_primary, _secondary, _extra, _exit_button, _steer_left, _steer_right
	]:
		button.cancel()


func _connect_player() -> void:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var player := node as SandboxPlayer
		if player == null:
			continue
		_player = player
		if not player.vehicle_entered.is_connected(_on_vehicle_entered):
			player.vehicle_entered.connect(_on_vehicle_entered)
		if not player.vehicle_exited.is_connected(_on_vehicle_exited):
			player.vehicle_exited.connect(_on_vehicle_exited)
		if not player.exit_blocked.is_connected(_on_exit_blocked):
			player.exit_blocked.connect(_on_exit_blocked)
		_apply_mode()
		return


func _on_vehicle_entered(_vehicle: RaycastVehicle) -> void:
	set_mode(Mode.IN_VEHICLE)


func _on_vehicle_exited(_vehicle: RaycastVehicle) -> void:
	set_mode(Mode.ON_FOOT)


func _on_exit_blocked(_speed: float) -> void:
	_warning.visible = true
	_warning_time = WARNING_SECONDS


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size


func _place_label(control: Label, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size


func _clamp_rect(rect: Rect2, bounds: Rect2) -> Rect2:
	var out := rect
	out.position.x = clampf(
		out.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - out.size.x)
	)
	out.position.y = clampf(
		out.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - out.size.y)
	)
	return out


func _build() -> void:
	_stick = HudStick.new()
	_stick.name = "MoveStick"
	add_child(_stick)
	_primary = _button("Primary", "BİN", InputActions.INTERACT, COLOR_ACTION)
	_secondary = _button("Secondary", "KOŞ", InputActions.SPRINT, COLOR_PANEL)
	_extra = _button("Extra", "EYLEM", &"", COLOR_PANEL)
	_exit_button = _button("Exit", "İN", &"", COLOR_STOP)
	_exit_button.tapped.connect(_on_exit_tapped)
	_steer_left = _button("SteerLeft", "◀", InputActions.MOVE_LEFT, COLOR_PANEL)
	_steer_right = _button("SteerRight", "▶", InputActions.MOVE_RIGHT, COLOR_PANEL)
	_money = _label("Money", 24)
	_clock = _label("Clock", 20)
	_minimap = Panel.new()
	_minimap.name = "MinimapFrame"
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.07, 0.35)
	style.border_color = Color(0.4, 0.55, 0.65, 0.45)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	_minimap.add_theme_stylebox_override("panel", style)
	add_child(_minimap)
	_warning = Label.new()
	_warning.text = WARNING_TEXT
	_warning.visible = false
	_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning.add_theme_font_size_override("font_size", 44)
	_warning.add_theme_color_override("font_color", Color(1.0, 0.9, 0.25, 1.0))
	_warning.add_theme_color_override("font_outline_color", Color.BLACK)
	_warning.add_theme_constant_override("outline_size", 10)
	add_child(_warning)


func _button(node_name: String, text: String, action: StringName, tint: Color) -> HudButton:
	var button := HudButton.new()
	button.name = node_name
	button.text = text
	button.action = action
	button.tint = tint
	button.border = COLOR_BORDER
	add_child(button)
	return button


func _label(node_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	return label


func _on_exit_tapped() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var player := node as SandboxPlayer
		if player != null and player.current_vehicle != null:
			player.exit_vehicle()
			return
