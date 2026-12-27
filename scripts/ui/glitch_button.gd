class_name GlitchButton
extends Button
## A reusable menu button: a shader-glitched panel behind thick, outlined text.
##
## The panel is a child [TextureRect] drawn behind the button text. Replace
## [member panel_texture] with a PNG to use your own art; with no texture a
## generated dark panel with a light border is used. At rest the panel glitches
## now and then. On hover, focus or press the glitch gets strong.
## The button keeps keyboard and gamepad focus, because it is a real [Button].

const PANEL_SHADER := preload("res://assets/shaders/glitch_panel.gdshader")
const PLACEHOLDER_SIZE := Vector2(256.0, 96.0)
const IDLE_GLITCH: float = 0.18
const HOVER_GLITCH: float = 0.95
const PULSE_GLITCH: float = 0.45

## Optional art for the panel. null uses the generated placeholder.
@export var panel_texture: Texture2D:
	set(value):
		panel_texture = value
		if _panel != null:
			_panel.texture = value if value != null else _placeholder_texture()
## Seconds between two small idle glitches.
@export var pulse_seconds_min: float = 2.0
@export var pulse_seconds_max: float = 5.5

var _panel: TextureRect
var _material: ShaderMaterial
var _intensity: float = IDLE_GLITCH
var _target: float = IDLE_GLITCH
var _pulse_timer: float = 3.0
var _burst_timer: float = 0.0
var _hovered: bool = false
var _strong: bool = false


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(440.0, 96.0)
	focus_mode = Control.FOCUS_ALL
	flat = true
	for style: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	add_theme_font_override("font", MenuFonts.display())
	add_theme_font_size_override("font_size", 34)
	add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	add_theme_color_override("font_pressed_color", Color(0.75, 0.95, 1.0))
	add_theme_color_override("font_focus_color", Color(1.0, 1.0, 1.0))
	add_theme_color_override("font_outline_color", Color(0.0, 0.04, 0.07))
	add_theme_constant_override("outline_size", 10)
	_material = ShaderMaterial.new()
	_material.shader = PANEL_SHADER
	_panel = TextureRect.new()
	_panel.name = "Panel"
	_panel.show_behind_parent = true
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_panel.stretch_mode = TextureRect.STRETCH_SCALE
	_panel.texture = panel_texture if panel_texture != null else _placeholder_texture()
	_panel.material = _material
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	_intensity = IDLE_GLITCH
	_target = IDLE_GLITCH
	_apply_intensity()
	mouse_entered.connect(_on_pointer_in)
	mouse_exited.connect(_on_pointer_out)
	focus_entered.connect(_on_pointer_in)
	focus_exited.connect(_on_pointer_out)
	button_down.connect(_on_pressed_down)
	button_up.connect(_on_pressed_up)
	pressed.connect(_on_pressed_down)
	resized.connect(_center_pivot)
	_center_pivot()


func _process(delta: float) -> void:
	if _burst_timer > 0.0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_restore_target()
	else:
		_pulse_timer -= delta
		if _pulse_timer <= 0.0:
			_pulse_timer = randf_range(pulse_seconds_min, pulse_seconds_max)
			if not _is_strong_state():
				_target = PULSE_GLITCH
				_burst_timer = 0.14
	_intensity = move_toward(_intensity, _target, delta * 3.5)
	_apply_intensity()


## Current glitch strength, 0..1. Used by the tests.
func glitch_intensity() -> float:
	return _intensity


## The panel node, so an owner can swap or tune the texture slot.
func panel() -> TextureRect:
	return _panel


func _apply_intensity() -> void:
	if _material != null:
		_material.set_shader_parameter("intensity", _intensity)


func _is_strong_state() -> bool:
	return _hovered or has_focus() or _strong


func _restore_target() -> void:
	_target = HOVER_GLITCH if _is_strong_state() else IDLE_GLITCH


func _on_pointer_in() -> void:
	_hovered = true
	_target = HOVER_GLITCH
	_scale_to(Vector2(1.02, 1.02))


func _on_pointer_out() -> void:
	_hovered = false
	_restore_target()
	_scale_to(Vector2.ONE)


func _on_pressed_down() -> void:
	_strong = true
	_target = 1.0
	_scale_to(Vector2(0.98, 0.98))


func _on_pressed_up() -> void:
	_strong = false
	_restore_target()
	_scale_to(Vector2(1.01, 1.01) if _hovered else Vector2.ONE)


## Scales from the centre with a short overshoot, so hover and press feel soft.
func _scale_to(target_scale: Vector2) -> void:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", target_scale, 0.16)


func _center_pivot() -> void:
	pivot_offset = size * 0.5


func _placeholder_texture() -> ImageTexture:
	var width := int(PLACEHOLDER_SIZE.x)
	var height := int(PLACEHOLDER_SIZE.y)
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.05, 0.06, 0.09, 0.92))
	var border := Color(0.55, 0.85, 1.0, 0.9)
	for x: int in range(width):
		image.set_pixel(x, 0, border)
		image.set_pixel(x, 1, border)
		image.set_pixel(x, height - 1, border)
		image.set_pixel(x, height - 2, border)
	for y: int in range(height):
		image.set_pixel(0, y, border)
		image.set_pixel(1, y, border)
		image.set_pixel(width - 1, y, border)
		image.set_pixel(width - 2, y, border)
	var streak := Color(0.7, 0.9, 1.0, 0.10)
	for index: int in range(7):
		var row := (index * 13 + 9) % height
		var start := (index * 37) % (width / 2)
		for x: int in range(start, mini(start + width / 4, width)):
			image.set_pixel(x, row, streak)
	return ImageTexture.create_from_image(image)
