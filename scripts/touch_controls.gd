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
## How near a car or a person has to be before its button appears.
const NEAR_RADIUS: float = 4.0
## How often the HUD looks for a car or a person, in seconds.
const PROBE_SECONDS: float = 0.2

## Current HUD mode.
var mode: Mode = Mode.ON_FOOT

var _stick: HudStick
## The big button: jump on foot, gas in a car.
var _primary: HudButton
var _chat: HudButton
var _horn: HudButton
var _secondary: HudButton
var _extra: HudButton
var _interact: HudButton
var _exit_button: HudButton
var _steer_left: HudButton
var _steer_right: HudButton
var _money: Label
var _clock: Label
var _minimap: Panel
var _warning: Label
## The health bar, a thin line under the money and the clock.
var _health_bar: ProgressBar
## Full-screen red, faded in on a hit.
var _hurt: ColorRect
## Full-screen black, faded in on death.
var _fade: ColorRect
var _warning_time: float = 0.0
var _rects: Dictionary = {}
var _probe_time: float = 0.0
var _shake_time: float = 0.0
var _near_vehicle: bool = false
var _near_npc: bool = false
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
	_probe_time -= delta
	if _probe_time <= 0.0:
		_probe_time = PROBE_SECONDS
		_probe_nearby()
	if _hurt != null and _hurt.modulate.a > 0.0:
		_hurt.modulate.a = maxf(0.0, _hurt.modulate.a - delta * 1.4)
	if _health_bar != null:
		var low := _health_bar.value < _health_bar.max_value * 0.3
		_health_bar.modulate.a = 1.0 if not low else 0.75 + 0.25 * sin(_shake_time * 9.0)
		_shake_time += delta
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


## Looks for a car and a person near the player, so the BİN and SOHBET
## buttons only show when they can do something. A button that cannot act is a
## dead button on a phone.
func _probe_nearby() -> void:
	var near_car := false
	var near_person := false
	if is_instance_valid(_player) and _player.current_vehicle == null:
		var here: Vector3 = _player.global_position
		for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
			var car := node as Node3D
			if car != null and car.global_position.distance_to(here) <= NEAR_RADIUS:
				near_car = true
				break
		if not near_car:
			for node: Node in get_tree().get_nodes_in_group(&"npc"):
				var person := node as Node3D
				if (
					person != null
					and person.global_position.distance_to(here) <= Dialogue.NEAR_RADIUS
				):
					near_person = true
					break
			if not near_person and Dialogue.can_talk_nearby():
				near_person = true
	if near_car != _near_vehicle or near_person != _near_npc:
		_near_vehicle = near_car
		_near_npc = near_person
		_apply_mode()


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
	# The arc: the big button at the corner, the rest on a quarter circle around
	# it, like the GTA phone layout. A chord between two slots is 1.58 steps, so
	# the buttons never touch.
	var radius := step * 1.75
	var centre := primary.get_center()
	var secondary := _arc_slot(centre, radius, 180.0, button, side)
	var extra := _arc_slot(centre, radius, 210.0, button, side)
	var interact_rect := _arc_slot(centre, radius, 240.0, button, side)
	var exit_rect := _arc_slot(centre, radius, 270.0, button, side)
	# In a car the steering pair takes the two free slots; on foot the chat
	# button takes the top one.
	var steer := button * 0.72
	# The steering pair sits one row above the top of the arc, so it cannot
	# reach the joystick or the other buttons on a narrow phone.
	var steer_y := exit_rect.position.y - steer - gap
	var steer_right := Rect2(Vector2(exit_rect.position.x, steer_y), Vector2.ONE * steer)
	var steer_left := Rect2(
		Vector2(exit_rect.position.x - side * (steer + gap), steer_y), Vector2.ONE * steer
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
	_place(_interact, interact_rect)
	_place(_chat, exit_rect)
	_place(_exit_button, exit_rect)
	_place(_horn, exit_rect)
	_place(_steer_left, steer_left)
	_place(_steer_right, steer_right)
	_place_label(
		_money,
		Rect2(Vector2(safe.position.x + margin, safe.position.y + margin), Vector2(240.0, 32.0))
	)
	var health_rect := Rect2(
		Vector2(safe.position.x + margin, safe.position.y + margin + 58.0), Vector2(180.0, 14.0)
	)
	if _health_bar != null:
		_health_bar.position = health_rect.position
		_health_bar.size = health_rect.size
	_rects["health"] = health_rect
	_place_label(
		_clock,
		Rect2(
			Vector2(safe.position.x + margin, safe.position.y + margin + 30.0), Vector2(240.0, 30.0)
		)
	)
	var map_size := Vector2(220.0, 140.0)
	var map := Rect2(Vector2(safe.position.x + margin, safe.position.y + margin + 86.0), map_size)
	_minimap.position = map.position
	_minimap.size = map.size
	_rects = {
		"stick": stick,
		"primary": primary,
		"secondary": secondary,
		"extra": extra,
		"interact": interact_rect,
		"chat": exit_rect,
		"exit": exit_rect,
		"horn": exit_rect,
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


## One button on the arc. [param degrees] runs from 180 (straight left of the
## big button) to 270 (straight above it); [param side] mirrors the arc for a
## left-handed player.
func _arc_slot(centre: Vector2, radius: float, degrees: float, size: float, side: float) -> Rect2:
	var angle := deg_to_rad(degrees)
	var offset := Vector2(cos(angle) * radius * side, sin(angle) * radius)
	return Rect2(centre + offset - Vector2.ONE * size * 0.5, Vector2.ONE * size)


## Switches the HUD between on foot and in a car, and clears every action.
func set_mode(new_mode: Mode) -> void:
	if new_mode == mode:
		return
	mode = new_mode
	InputActions.release_all()
	_cancel_buttons()
	_apply_mode()
	mode_changed.emit(mode == Mode.IN_VEHICLE)


## Texts, actions and visibility for the current mode. A dead button is hidden,
## not greyed: on a phone every visible button is a target.
func _apply_mode() -> void:
	var driving := mode == Mode.IN_VEHICLE
	_primary.set_text("GAZ" if driving else "ZIPLA")
	_primary.action = InputActions.ACCELERATE if driving else InputActions.JUMP
	_primary.tint = COLOR_GO if driving else COLOR_ACTION
	_secondary.set_text("FREN" if driving else "KOŞ")
	_secondary.action = InputActions.BRAKE if driving else InputActions.SPRINT
	_secondary.tint = COLOR_STOP if driving else COLOR_PANEL
	_secondary.visible = true
	_extra.set_text("EL FRENİ" if driving else "EYLEM")
	_extra.action = InputActions.HANDBRAKE if driving else &""
	_extra.visible = true
	_interact.set_text("BİN")
	_interact.action = InputActions.INTERACT
	_interact.tint = COLOR_ACTION
	_interact.visible = not driving and _near_vehicle
	_chat.set_text("SOHBET")
	_chat.action = &""
	_chat.tint = COLOR_PANEL
	_chat.visible = not driving and _near_npc
	_horn.set_text("KORNA")
	_horn.action = InputActions.HORN
	_horn.tint = COLOR_PANEL
	_horn.visible = driving
	_exit_button.visible = driving
	_steer_left.visible = driving and Settings.hud_steering_buttons
	_steer_right.visible = _steer_left.visible
	_strife_visible(driving)


## The sprint button is only useful on foot; the jump button only on foot.
func _strife_visible(driving: bool) -> void:
	if _primary != null:
		_primary.visible = true
	if _secondary != null:
		_secondary.visible = true
	_secondary.set_text("FREN" if driving else "KOŞ")


func _cancel_buttons() -> void:
	for button: HudButton in [
		_primary,
		_secondary,
		_extra,
		_interact,
		_chat,
		_horn,
		_exit_button,
		_steer_left,
		_steer_right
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
		_connect_health()
		return


## The bar follows the player's hit points, and a hit flashes the screen.
func _connect_health() -> void:
	if not is_instance_valid(_player) or _player.health == null or _health_bar == null:
		return
	if not _player.health.changed.is_connected(_on_health_changed):
		_player.health.changed.connect(_on_health_changed)
	_player.health.damaged.connect(_on_damaged, CONNECT_DEFERRED)
	_on_health_changed(_player.health.health, _player.health.max_health)


func _on_health_changed(current: float, maximum: float) -> void:
	if _health_bar == null:
		return
	_health_bar.max_value = maximum
	_health_bar.value = current
	var style := _health_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if style != null:
		style.bg_color = (
			Color(0.25, 0.75, 0.3) if current > maximum * 0.3 else Color(0.85, 0.2, 0.15)
		)


func _on_damaged(_amount: float) -> void:
	if _hurt != null:
		_hurt.modulate.a = minf(0.55, _hurt.modulate.a + 0.45)


## Black out the screen on death, then clear it when the player is back.
func show_death_fade(visible_now: bool) -> void:
	if _fade == null:
		return
	_fade.visible = visible_now
	_fade.modulate.a = 1.0 if visible_now else 0.0


func is_hurt_flashing() -> bool:
	return _hurt != null and _hurt.modulate.a > 0.05


func health_bar_value() -> float:
	return _health_bar.value if _health_bar != null else -1.0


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
	_primary = _button("Primary", "ZIPLA", InputActions.JUMP, COLOR_ACTION)
	_secondary = _button("Secondary", "KOŞ", InputActions.SPRINT, COLOR_PANEL)
	_extra = _button("Extra", "EYLEM", &"", COLOR_PANEL)
	_interact = _button("Interact", "BİN", InputActions.INTERACT, COLOR_ACTION)
	_interact.visible = false
	_chat = _button("Chat", "SOHBET", &"", COLOR_PANEL)
	_chat.tapped.connect(_on_chat_tapped)
	_chat.visible = false
	_horn = _button("Horn", "KORNA", InputActions.HORN, COLOR_PANEL)
	_horn.visible = false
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
	_health_bar = ProgressBar.new()
	_health_bar.name = "HealthBar"
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.show_percentage = false
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.06, 0.08, 0.7)
	back.border_color = Color(0.35, 0.4, 0.45, 0.8)
	back.set_border_width_all(2)
	back.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.25, 0.75, 0.3)
	fill.set_corner_radius_all(4)
	_health_bar.add_theme_stylebox_override("background", back)
	_health_bar.add_theme_stylebox_override("fill", fill)
	add_child(_health_bar)
	_hurt = ColorRect.new()
	_hurt.name = "Hurt"
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt.color = Color(0.8, 0.05, 0.05, 0.5)
	_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt.modulate.a = 0.0
	add_child(_hurt)
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false
	add_child(_fade)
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


## The SOHBET button: the same start the interact key uses.
func _on_chat_tapped() -> void:
	Dialogue.try_start_nearby()
