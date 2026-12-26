class_name DebugPanel
extends CanvasLayer
## Small performance strip for the phone: FPS, physics time, draw calls,
## rendered objects and triangles, world quality, drawn chunks, car speed,
## viewport size, safe area and stretch ratio.
##
## Open and close it with F3 on desktop, or with a three-finger tap on the
## phone. It starts closed. Sizes are in pixels; the font has a black outline
## so the text stays readable over the bright street.

const REFRESH_SECONDS: float = 0.25
const FONT_SIZE: int = 16
const MARGIN: float = 16.0
const PANEL_SIZE := Vector2(420.0, 340.0)
## Touches that must land at the same time to toggle the panel on the phone.
const FINGERS_TO_TOGGLE: int = 3

var _root: Control
var _label: Label
var _refresh: float = 0.0
var _touches: Dictionary = {}


func _ready() -> void:
	layer = 10
	_build()
	set_shown(false)


## Shows or hides the panel and returns the new state.
func toggle() -> bool:
	set_shown(not is_shown())
	return is_shown()


func set_shown(shown: bool) -> void:
	_root.visible = shown
	set_process(shown)
	if shown:
		_refresh = 0.0
		_update_text()


func is_shown() -> bool:
	return _root.visible


## The text on the panel right now. Used by the tests.
func text() -> String:
	return _label.text


func _process(delta: float) -> void:
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = REFRESH_SECONDS
	_update_text()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventScreenTouch:
		return
	var touch := event as InputEventScreenTouch
	if touch.pressed:
		_touches[touch.index] = true
	else:
		_touches.erase(touch.index)
	if _touches.size() >= FINGERS_TO_TOGGLE:
		_touches.clear()
		toggle()
		get_viewport().set_input_as_handled()


func _build() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var background := ColorRect.new()
	background.color = Color(0.0, 0.0, 0.0, 0.62)
	background.position = Vector2(MARGIN, MARGIN)
	background.size = PANEL_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(background)
	_label = Label.new()
	_label.position = Vector2(MARGIN + 10.0, MARGIN + 6.0)
	_label.size = PANEL_SIZE - Vector2(20.0, 12.0)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", Color(0.92, 1.0, 0.92))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_label)


func _update_text() -> void:
	var physics_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objects := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var triangles := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_label.text = (
		"FPS %d\nFizik %.2f ms\nDraw %d\nNesne %d\nÜçgen %d\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s"
		% [
			Engine.get_frames_per_second(),
			physics_ms,
			draw_calls,
			objects,
			triangles,
			_speed_line(),
			_world_line(),
			_ground_line(),
			_viewport_line(),
			_safe_line(),
			_stretch_line(),
			_renderer_line(),
			_effects_line(),
		]
	)


func _speed_line() -> String:
	var car := _first_vehicle()
	if car == null:
		return "Hız -"
	return "Hız %.1f m/s" % car.speed


func _world_line() -> String:
	return "Dünya %s, chunk %d" % [WorldDetail.level_name(Settings.world_quality), _drawn_chunks()]


func _drawn_chunks() -> int:
	var drawn := 0
	for node: Node in get_tree().get_nodes_in_group("world_chunks"):
		if (node as MeshInstance3D).is_visible_in_tree():
			drawn += 1
	return drawn


func _ground_line() -> String:
	return "Zemin %s" % GroundQuality.level_name(Settings.ground_quality)


func _viewport_line() -> String:
	var size := get_viewport().get_visible_rect().size
	var window := DisplayServer.window_get_size()
	return "Goruntu %dx%d\nPencere %dx%d" % [int(size.x), int(size.y), window.x, window.y]


func _safe_line() -> String:
	var safe := DisplayServer.get_display_safe_area()
	return "Safe %d,%d %dx%d" % [safe.position.x, safe.position.y, safe.size.x, safe.size.y]


func _stretch_line() -> String:
	var size := get_viewport().get_visible_rect().size
	var window := DisplayServer.window_get_size()
	if window.x <= 0 or size.x <= 0.0:
		return "Oran -"
	return "Oran %d%%" % int(round(float(window.x) / size.x * 100.0))


func _first_vehicle() -> RaycastVehicle:
	for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if node is RaycastVehicle:
			return node as RaycastVehicle
	return null


## Renderer and quality in one line: F3 on the phone and on the desktop.
func _renderer_line() -> String:
	var method := RenderingServer.get_current_rendering_method()
	var level := WorldDetail.default_level()
	var stored: Variant = Settings.get("world_quality")
	if stored != null:
		level = WorldDetail.clamp_level(int(stored))
	return "Renderer %s | Kalite %s" % [method, WorldDetail.level_name(level)]


## Which effects are on right now, by renderer and quality. True effects are
## marked "gerçek", the cheap stand-ins "sahte".
func _effects_line() -> String:
	var method := RenderingServer.get_current_rendering_method()
	var forward_plus := method == "forward_plus"
	var level := WorldDetail.default_level()
	var stored: Variant = Settings.get("world_quality")
	if stored != null:
		level = WorldDetail.clamp_level(int(stored))
	var parts: Array[String] = []
	parts.append("sis gerçek")
	parts.append("glow gerçek")
	parts.append("grade gerçek: %s" % Settings.look_profile_text())
	parts.append(
		(
			"SSAO gerçek"
			if forward_plus and level >= WorldDetail.Level.MEDIUM
			else "SSAO sahte (doku AO)"
		)
	)
	parts.append(
		(
			"hacimsel sis gerçek"
			if forward_plus and level >= WorldDetail.Level.MEDIUM
			else "hacimsel sis sahte (yükseklik sisi)"
		)
	)
	parts.append("yansıma gerçek" if level >= WorldDetail.Level.MEDIUM else "yansıma kapalı")
	parts.append(_god_ray_line())
	parts.append(
		(
			"GI gerçek (SDFGI)"
			if forward_plus and level == WorldDetail.Level.HIGH
			else "GI sahte (ortam ışığı)"
		)
	)
	return "Efekt: " + ", ".join(parts)


## The state of the cheap sun shafts, from the node the world builds.
func _god_ray_line() -> String:
	var node := get_tree().get_first_node_in_group(&"god_rays")
	if node is GodRays:
		return (node as GodRays).status_text()
	return "god ray yok"
