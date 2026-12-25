extends Node
## Autoload "Diagnostics": screenshots, the session log and the error report.
##
## F12 on a desktop or four fingers on a phone saves the frame to
## `user://screenshots/<stamp>.png` and a `<stamp>.txt` beside it with the same
## data the F3 panel shows: quality, FPS, draw calls, triangles, viewport, safe
## area, loaded chunks and the renderer. A check with no GPU still writes the
## text; the PNG may be a black frame there.
##
## Every engine message and error also goes to `user://logs/session_<stamp>.log`
## through a [Logger]. The settings screen has a button that shows the path and
## the last 50 lines of that file, so a phone user can read and share the log
## without a cable.
##
## The autoload is first in the tree and never pauses, so a screenshot works
## during a loading screen too.

const SHOT_DIR: String = "user://screenshots"
const LOG_DIR: String = "user://logs"
const REPORT_LINES: int = 50
const FINGERS_TO_SHOOT: int = 4

var _touches: Dictionary = {}
var _log_path: String = ""
var _logger: Logger
var _last_shot: String = ""


## One [Logger] that appends every engine message and error to one file. It
## must not print, or the print would call the logger again.
class FileLogger:
	extends Logger
	var path: String
	var busy: bool = false

	func _log_message(message: String, error: bool) -> void:
		_append(("ERROR " if error else "") + message)

	func _log_error(
		_function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		_error_type: int,
		_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		var text := "ERROR %s:%d %s" % [file, line, rationale]
		if code != "":
			text += " [" + code + "]"
		_append(text)

	func _append(text: String) -> void:
		# A logger that writes to the same file from inside an error must not
		# recurse through a second error.
		if busy:
			return
		busy = true
		var file := FileAccess.open(path, FileAccess.READ_WRITE)
		if file == null:
			file = FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.seek_end()
			file.store_line(text)
			file.close()
		busy = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_dir(SHOT_DIR)
	_ensure_dir(LOG_DIR)
	var stamp := _stamp()
	_log_path = "%s/session_%s.log" % [LOG_DIR, stamp]
	_logger = FileLogger.new()
	(_logger as FileLogger).path = _log_path
	OS.add_logger(_logger)
	log_line(
		"boot",
		(
			"engine %s, renderer %s"
			% [Engine.get_version_info()["string"], RenderingServer.get_current_rendering_method()]
		)
	)


## Path of the session log.
func log_path() -> String:
	return _log_path


## Folder of the screenshots.
func screenshot_dir() -> String:
	return SHOT_DIR


## Path of the last screenshot taken, empty before the first one.
func last_screenshot() -> String:
	return _last_shot


## Writes one line into the session log.
func log_line(scope: String, message: String) -> void:
	if _log_path.is_empty():
		return
	var file := FileAccess.open(_log_path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(_log_path, FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_line("%s [%s] %s" % [Time.get_time_string_from_system(), scope, message])
	file.close()


## The last [param count] lines of the session log, oldest first. Used by the
## settings screen and the tests.
func last_lines(count: int = REPORT_LINES) -> String:
	if _log_path.is_empty() or not FileAccess.file_exists(_log_path):
		return ""
	var text := FileAccess.get_file_as_string(_log_path)
	var lines := text.split("\n")
	var start := maxi(0, lines.size() - count)
	var out := PackedStringArray()
	for index: int in range(start, lines.size()):
		out.append(lines[index])
	return "\n".join(out)


## Saves the frame and its report. Returns the PNG path, or an empty string when
## the image could not be read.
func capture_screenshot() -> String:
	var stamp := _stamp()
	var png_path := "%s/%s.png" % [SHOT_DIR, stamp]
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var saved := ""
	if image != null and not image.is_empty():
		if image.save_png(png_path) == OK:
			saved = png_path
	var report := collect_report()
	var text_path := "%s/%s.txt" % [SHOT_DIR, stamp]
	var file := FileAccess.open(text_path, FileAccess.WRITE)
	if file != null:
		file.store_string(report)
		file.close()
	log_line("screenshot", "%s | %s" % [png_path, text_path])
	if not saved.is_empty():
		_last_shot = saved
	return saved


## The F3 data as text, without a screenshot.
func collect_report() -> String:
	var safe := DisplayServer.get_display_safe_area()
	var viewport := get_viewport().get_visible_rect().size
	var world := get_tree().get_first_node_in_group("world")
	var chunks := 0
	for node: Node in get_tree().get_nodes_in_group("world_chunks"):
		var mesh := node as MeshInstance3D
		if mesh != null and mesh.is_visible_in_tree():
			chunks += 1
		elif node is Node3D and (node as Node3D).is_visible_in_tree():
			chunks += 1
	var lines := PackedStringArray()
	lines.append("BEYRP diagnostics")
	lines.append("time: %s" % Time.get_datetime_string_from_system())
	lines.append("engine: %s" % Engine.get_version_info()["string"])
	lines.append("renderer: %s" % RenderingServer.get_current_rendering_method())
	lines.append("fps: %d" % Engine.get_frames_per_second())
	lines.append(
		(
			"draw_calls: %d"
			% int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		)
	)
	lines.append(
		"objects: %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	)
	lines.append(
		"triangles: %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	)
	lines.append("world_quality: %s" % WorldDetail.level_name(Settings.world_quality))
	lines.append("ground_quality: %s" % GroundQuality.level_name(Settings.ground_quality))
	lines.append("chunks_visible: %d" % chunks)
	if world != null and world is WorldBuilder and (world as WorldBuilder).is_baked():
		var baked_world := world as WorldBuilder
		lines.append("baked: true")
		lines.append("chunks_loaded: %d" % baked_world.loaded_chunk_count())
	else:
		lines.append("baked: false")
	lines.append("viewport: %dx%d" % [int(viewport.x), int(viewport.y)])
	lines.append(
		"window: %dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y]
	)
	lines.append(
		"safe_area: %d,%d %dx%d" % [safe.position.x, safe.position.y, safe.size.x, safe.size.y]
	)
	return "\n".join(lines) + "\n"


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_F12:
			capture_screenshot()
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventScreenTouch:
		return
	var touch := event as InputEventScreenTouch
	if touch.pressed:
		_touches[touch.index] = true
	else:
		_touches.erase(touch.index)
	if _touches.size() >= FINGERS_TO_SHOOT:
		_touches.clear()
		capture_screenshot()
		get_viewport().set_input_as_handled()


func _stamp() -> String:
	return Time.get_datetime_string_from_system().replace(":", "-").replace(" ", "_")


func _ensure_dir(path: String) -> void:
	if DirAccess.dir_exists_absolute(path):
		return
	DirAccess.make_dir_recursive_absolute(path)
