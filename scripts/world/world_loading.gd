class_name WorldLoadScreen
extends CanvasLayer
## The loading screen between the menu and the street.
##
## It covers the screen with the menu's black and cyan palette, a glitched
## title and a progress bar, so the threaded world load happens behind
## something that moves. The bar is driven by [method set_progress]; the last
## step uses the same glitch shader as the scene change.
##
## The screen is a plain [CanvasLayer], not a scene, so a broken load screen
## cannot stop the world from loading. It frees itself after [method finish].

const GLITCH_TITLE: Shader = preload("res://assets/shaders/splash_title.gdshader")
const FADE_SECONDS: float = 0.35

var _root: Control
var _bar: ProgressBar
var _status: Label
var _title: Label
var _finished: bool = false


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


## Sets the bar, 0..1.
func set_progress(value: float) -> void:
	if _bar != null:
		_bar.value = clampf(value, 0.0, 1.0) * 100.0


## Sets the small line under the title.
func set_status(text: String) -> void:
	if _status != null:
		_status.text = text


## Current bar value, 0..1. Used by the tests.
func progress() -> float:
	return _bar.value / 100.0 if _bar != null else 0.0


## Fades the screen away and frees it. Safe to call twice.
func finish() -> void:
	if _finished:
		return
	_finished = true
	set_progress(1.0)
	if _status != null:
		_status.text = "HAZIR"
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE_SECONDS)
	await tween.finished
	queue_free()


func is_finished() -> bool:
	return _finished


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var background := ColorRect.new()
	background.color = Color(0.012, 0.014, 0.02)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(background)
	var central := CenterContainer.new()
	central.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(central)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 22)
	column.custom_minimum_size = Vector2(560.0, 220.0)
	central.add_child(column)
	_title = Label.new()
	_title.text = "DÜNYA YÜKLENİYOR"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", MenuFonts.display())
	_title.add_theme_font_size_override("font_size", 54)
	_title.add_theme_color_override("font_color", Color(0.9, 0.97, 1.0))
	var title_material := ShaderMaterial.new()
	title_material.shader = GLITCH_TITLE
	title_material.set_shader_parameter("glitch_amount", 0.45)
	_title.material = title_material
	column.add_child(_title)
	_bar = ProgressBar.new()
	_bar.name = "Progress"
	_bar.custom_minimum_size = Vector2(520.0, 22.0)
	_bar.max_value = 100.0
	_bar.value = 0.0
	_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.82, 1.0)
	fill.corner_radius_top_left = 3
	fill.corner_radius_top_right = 3
	fill.corner_radius_bottom_left = 3
	fill.corner_radius_bottom_right = 3
	_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.08, 0.1, 0.13)
	back.corner_radius_top_left = 3
	back.corner_radius_top_right = 3
	back.corner_radius_bottom_left = 3
	back.corner_radius_bottom_right = 3
	_bar.add_theme_stylebox_override("background", back)
	column.add_child(center(_bar))
	_status = Label.new()
	_status.name = "Status"
	_status.text = "Hazırlanıyor"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 20)
	_status.add_theme_color_override("font_color", Color(0.62, 0.74, 0.8))
	column.add_child(_status)


func center(control: Control) -> Control:
	var row := CenterContainer.new()
	row.add_child(control)
	return row
