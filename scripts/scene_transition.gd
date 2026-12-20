extends CanvasLayer
## Autoload "SceneTransition": the one place that changes scene.
##
## Every screen calls [method change_scene] with a scene path. The overlay
## covers the old scene, the new scene is loaded, then the overlay goes away.
## The glitch shader of the overlay lives here, so the whole game shares it.
## `--dev-start` on the command line skips the menus and opens the game.

signal transition_started(path: String)
signal transition_finished(path: String)

const FADE_SECONDS: float = 0.22
const DEV_START_FLAG: String = "--dev-start"
const GAME_SCENE: String = "res://scenes/main.tscn"

var wants_dev_start: bool = false
var _overlay: ColorRect
var _busy: bool = false


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay = ColorRect.new()
	_overlay.name = "Overlay"
	_overlay.color = Color(0.02, 0.02, 0.03, 0.0)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	wants_dev_start = (
		has_arg(OS.get_cmdline_args(), DEV_START_FLAG)
		or has_arg(OS.get_cmdline_user_args(), DEV_START_FLAG)
	)


## True when a scene change is running. A second call is ignored.
func is_busy() -> bool:
	return _busy


## True when [param args] holds [param flag].
static func has_arg(args: PackedStringArray, flag: String) -> bool:
	for arg: String in args:
		if arg == flag:
			return true
	return false


## Covers the screen, loads [param path], then uncovers it.
func change_scene(path: String) -> void:
	if _busy:
		return
	if not ResourceLoader.exists(path):
		push_error("SceneTransition: no scene at %s" % path)
		return
	_busy = true
	transition_started.emit(path)
	await _set_cover(1.0)
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("SceneTransition: could not load %s (error %d)" % [path, error])
		await _set_cover(0.0)
		_busy = false
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await _set_cover(0.0)
	_busy = false
	transition_finished.emit(path)


## Changes scene with no cover. Used by `--dev-start` only.
func change_scene_now(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("SceneTransition: could not load %s (error %d)" % [path, error])


func _set_cover(alpha: float) -> void:
	if _overlay == null:
		return
	var tween := create_tween()
	tween.tween_property(_overlay, "color:a", alpha, FADE_SECONDS)
	await tween.finished
