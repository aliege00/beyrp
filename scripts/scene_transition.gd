extends CanvasLayer
## Autoload "SceneTransition": the one place that changes scene.
##
## Every screen calls [method change_scene] with a scene path. The overlay turns
## the old frame into glitching slices with an RGB split, covers the screen,
## loads the new scene, then comes back in the same way. One shader, one pass,
## and it is only visible while a change runs.
## `--dev-start` on the command line skips the menus and opens the game.

signal transition_started(path: String)
signal transition_finished(path: String)

const COVER_SECONDS: float = 0.34
const REVEAL_SECONDS: float = 0.28
const DEV_START_FLAG: String = "--dev-start"
const GAME_SCENE: String = "res://scenes/main.tscn"
const GLITCH_SHADER := preload("res://assets/shaders/transition_glitch.gdshader")

var wants_dev_start: bool = false
var _overlay: ColorRect
var _material: ShaderMaterial
var _progress: float = 0.0
var _busy: bool = false


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = GLITCH_SHADER
	_overlay = ColorRect.new()
	_overlay.name = "Overlay"
	_overlay.color = Color.WHITE
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.material = _material
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)
	set_progress(0.0)
	wants_dev_start = (
		has_arg(OS.get_cmdline_args(), DEV_START_FLAG)
		or has_arg(OS.get_cmdline_user_args(), DEV_START_FLAG)
	)


## True when a scene change is running. A second call is ignored.
func is_busy() -> bool:
	return _busy


## How far the glitch cover has gone, 0 = clear, 1 = black.
func progress() -> float:
	return _progress


## The shader material of the cover. Used by the tests.
func overlay_material() -> ShaderMaterial:
	return _material


## True when [param args] holds [param flag].
static func has_arg(args: PackedStringArray, flag: String) -> bool:
	for arg: String in args:
		if arg == flag:
			return true
	return false


## Sets the cover amount and hides the overlay at zero so it costs nothing.
func set_progress(value: float) -> void:
	_progress = clampf(value, 0.0, 1.0)
	if _material != null:
		_material.set_shader_parameter("progress", _progress)
	if _overlay != null:
		_overlay.visible = _progress > 0.0


## True when [param path] is a scene file that can be opened.
static func can_change(path: String) -> bool:
	return ResourceLoader.exists(path)


## Covers the screen, loads [param path], then uncovers it.
func change_scene(path: String) -> void:
	if _busy:
		return
	if not can_change(path):
		push_error("SceneTransition: no scene at %s" % path)
		return
	_busy = true
	transition_started.emit(path)
	await _tween_progress(1.0, COVER_SECONDS)
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("SceneTransition: could not load %s (error %d)" % [path, error])
		await _tween_progress(0.0, REVEAL_SECONDS)
		_busy = false
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await _tween_progress(0.0, REVEAL_SECONDS, true)
	_busy = false
	transition_finished.emit(path)


## Changes scene with no cover. Used by `--dev-start` only.
func change_scene_now(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("SceneTransition: could not load %s (error %d)" % [path, error])


func _tween_progress(target: float, seconds: float, ease_out: bool = false) -> void:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_OUT if ease_out else Tween.EASE_IN)
	tween.tween_method(set_progress, _progress, target, seconds)
	await tween.finished
