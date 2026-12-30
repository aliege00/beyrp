extends Node
## Reproduces the freeze while zooming the camera or resizing the window.
##
## Run it through a real (also virtual) display so the viewport and the window
## work as in the game:
##
##   godot --path . --resolution 1280x720 tools/repro_freeze.tscn -- --mode=zoom
##   godot --path . tools/repro_freeze.tscn -- --mode=resize --seconds=60
##   godot --path . tools/repro_freeze.tscn -- --mode=soak --seconds=300
##
## Every mode opens the real game scene and waits for the baked world. Then:
##   zoom   - pinch and mouse wheel zoom in and out, turning a little between
##   resize - window size changes between modes and sizes, with the window
##            maximized, fullscreen and restored
##   soak   - both in one long loop; fails on a frame over 500 ms, or on memory
##            growing by more than the threshold
##
## Every frame it logs the frame time, static memory, draw calls, the loaded and
## wanted chunk counts and the chunk thread queue. A freeze is a frame over
## [constant FREEZE_MS]. The last line is a JSON summary; exit code 1 means the
## run froze or the soak thresholds failed.

const MAIN_SCENE: String = "res://scenes/main.tscn"
const FREEZE_MS: float = 500.0
## A slow frame worth a line in the log even when it is not a freeze.
const SLOW_MS: float = 80.0
const DEFAULT_SECONDS: float = 60.0
## Sizes the resize mode walks through, in order.
const SIZES: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1600, 900), Vector2i(1280, 720)
]
## How long one zoom gesture or one window state lasts, in seconds.
const STEP_SECONDS: float = 3.0

var _mode: String = "zoom"
var _seconds: float = DEFAULT_SECONDS
var _out: String = ""
var _quality: String = ""
## Seconds before the memory baseline is taken. Chunk streaming fills the
## world in the first minute; a leak shows after that.
var _warmup: float = 0.0
var _warm: bool = false
## Allowed memory growth after the warm-up, in MB.
var _mem_limit_mb: float = 32.0
var _world: WorldBuilder
var _rig: TopDownCamera
var _player: Node3D
var _started_usec: int = 0
var _frames: int = 0
var _last_usec: int = 0
var _max_ms: float = 0.0
var _sum_ms: float = 0.0
var _freezes: int = 0
var _slow: int = 0
var _max_draw: int = 0
var _max_chunks: int = 0
var _max_queue: int = 0
var _max_pending: int = 0
var _mem_start: int = 0
var _mem_max: int = 0
var _slow_lines: Array[String] = []
var _step: int = -1
var _tick: int = -1
var _window_step: int = -1
var _step_time: float = 0.0
var _log_file: FileAccess
var _done: bool = false
var _touches_down: Dictionary = {}


func _ready() -> void:
	_parse()
	if not _quality.is_empty():
		var level := WorldDetail.NAMES.find(_quality.to_upper())
		if level >= 0:
			Settings.set_world_quality(level)
	var packed := load(MAIN_SCENE) as PackedScene
	if packed == null:
		printerr("repro_freeze: cannot load %s" % MAIN_SCENE)
		get_tree().quit(1)
		return
	add_child(packed.instantiate())
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
		_log_file = FileAccess.open(_out, FileAccess.WRITE)
	await _wait_for_world()
	_rig = get_tree().get_first_node_in_group(&"camera_rig") as TopDownCamera
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	_emit("repro_freeze: mode=%s seconds=%.0f world=%s" % [_mode, _seconds, _world_status()])
	# Let the first frames settle before the clock starts.
	for _index: int in range(30):
		await get_tree().process_frame
	_started_usec = Time.get_ticks_msec() * 1000
	_last_usec = _started_usec
	_mem_max = OS.get_static_memory_usage()
	_mem_start = _mem_max
	_warm = _warmup <= 0.0
	set_process(true)


func _parse() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--mode="):
			_mode = argument.trim_prefix("--mode=")
		elif argument.begins_with("--seconds="):
			_seconds = maxf(1.0, float(argument.trim_prefix("--seconds=")))
		elif argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--quality="):
			_quality = argument.trim_prefix("--quality=")
		elif argument.begins_with("--warmup="):
			_warmup = maxf(0.0, float(argument.trim_prefix("--warmup=")))
		elif argument.begins_with("--mem-limit-mb="):
			_mem_limit_mb = maxf(1.0, float(argument.trim_prefix("--mem-limit-mb=")))


func _emit(line: String) -> void:
	print(line)
	if _log_file != null:
		_log_file.store_line(line)
		_log_file.flush()


func _wait_for_world() -> void:
	_world = get_tree().get_first_node_in_group(&"world") as WorldBuilder
	if _world == null:
		printerr("repro_freeze: no world in the scene")
		get_tree().quit(1)
		return
	var deadline := Time.get_ticks_msec() + 240000
	while Time.get_ticks_msec() < deadline:
		if _world.npcs != null and (_world.baked == null or _world.baked.loaded_chunk_count() > 0):
			return
		await get_tree().create_timer(0.25).timeout
	printerr("repro_freeze: the world did not get ready in 240 s")
	get_tree().quit(1)


func _world_status() -> String:
	if _world == null or _world.baked == null:
		return "runtime"
	return "baked"


func _process(delta: float) -> void:
	if _done or _started_usec == 0:
		return
	var now := Time.get_ticks_usec()
	var ms := float(now - _last_usec) / 1000.0
	_last_usec = now
	var elapsed := float(now - _started_usec) / 1_000_000.0
	if not _warm and elapsed >= _warmup:
		# The baseline is taken once the first fill has settled.
		_warm = true
		_mem_start = OS.get_static_memory_usage()
		_mem_max = _mem_start
		_emit(
			(
				"warm-up done at t=%.1f, memory baseline %.1f MB"
				% [elapsed, float(_mem_start) / 1_048_576.0]
			)
		)
	_frames += 1
	_sum_ms += ms
	_max_ms = maxf(_max_ms, ms)
	var draw := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_max_draw = maxi(_max_draw, draw)
	var chunks := _world.loaded_chunk_count() if _world != null else 0
	var wanted := _world.wanted_chunk_count() if _world != null else 0
	var queue := 0
	var pending := 0
	if _world != null and _world.baked != null:
		queue = (_world.baked.get("_queue") as Array).size()
		pending = (_world.baked.get("_pending") as Dictionary).size()
	_max_chunks = maxi(_max_chunks, chunks)
	_max_queue = maxi(_max_queue, queue)
	_max_pending = maxi(_max_pending, pending)
	var memory := OS.get_static_memory_usage()
	_mem_max = maxi(_mem_max, memory)
	if ms > FREEZE_MS:
		_freezes += 1
		_emit(_line(elapsed, ms, draw, chunks, wanted, queue, pending, memory, "FREEZE"))
	elif ms > SLOW_MS:
		_slow += 1
		var line := _line(elapsed, ms, draw, chunks, wanted, queue, pending, memory, "slow")
		if _slow_lines.size() < 60:
			_slow_lines.append(line)
		_emit(line)
	_advance(elapsed, delta)
	if elapsed >= _seconds:
		_finish()


func _line(
	elapsed: float,
	ms: float,
	draw: int,
	chunks: int,
	wanted: int,
	queue: int,
	pending: int,
	memory: int,
	tag: String
) -> String:
	return (
		"t=%.2f %s frame=%.1fms draw=%d chunks=%d/%d queue=%d pending=%d mem=%.1fMB"
		% [elapsed, tag, ms, draw, chunks, wanted, queue, pending, float(memory) / 1_048_576.0]
	)


## Drives the input for the current mode. Each step lasts [constant
## STEP_SECONDS].
func _advance(elapsed: float, delta: float) -> void:
	if _rig == null:
		return
	if _mode == "zoom":
		_zoom_phase(elapsed, delta)
	elif _mode == "resize":
		_resize_phase(elapsed)
	elif _mode == "soak":
		_zoom_phase(elapsed, delta)
		_resize_phase(elapsed)
	# Keep the player on foot and still: the freeze is not about walking.
	if _player is SandboxPlayer:
		var sandbox := _player as SandboxPlayer
		if sandbox.current_vehicle == null:
			sandbox.velocity.x = 0.0
			sandbox.velocity.z = 0.0


func _next_step(elapsed: float) -> int:
	var index := int(elapsed / STEP_SECONDS)
	if index != _step:
		_step = index
	return index


## Mouse wheel and two-finger pinch, alternating in and out, with a slow turn.
func _zoom_phase(elapsed: float, delta: float) -> void:
	var index := _next_step(elapsed)
	var local := elapsed - float(index) * STEP_SECONDS
	var inward := index % 2 == 0
	# A tiny turn, so the view sweeps over new chunks as in the report.
	_rig.turn_by(delta * 12.0 * (1.0 if index % 4 < 2 else -1.0))
	if index % 3 == 0:
		# Mouse wheel: one notch every 0.25 s through Input.parse_input_event.
		var tick := int(local / 0.25)
		if tick != _step_time:
			_step_time = float(tick)
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP if inward else MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed = true
			wheel.position = Vector2(640.0, 360.0)
			Input.parse_input_event(wheel)
	else:
		# Two-finger pinch through Input.parse_input_event: the fingers move
		# apart to zoom in, together to zoom out.
		_pinch(delta, inward)


func _pinch(_delta: float, inward: bool) -> void:
	if _touches_down.is_empty():
		_touch(0, Vector2(560.0, 360.0), true)
		_touch(1, Vector2(720.0, 360.0), true)
		return
	var first: Vector2 = _touches_down[0]
	var second: Vector2 = _touches_down[1]
	var centre := (first + second) * 0.5
	var half := second.x - first.x
	half = clampf(half + (14.0 if inward else -14.0), 40.0, 560.0)
	_drag(0, Vector2(centre.x - half, centre.y))
	_drag(1, Vector2(centre.x + half, centre.y))


func _touch(index: int, point: Vector2, pressed: bool) -> void:
	if pressed:
		_touches_down[index] = point
	else:
		_touches_down.erase(index)
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	Input.parse_input_event(event)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = point - (_touches_down[index] as Vector2)
	_touches_down[index] = point
	Input.parse_input_event(event)


## Window sizes and window modes through DisplayServer, one state per step.
func _resize_phase(elapsed: float) -> void:
	var index := _next_step(elapsed)
	if index != _window_step:
		_window_step = index
		_apply_window_state(index)


func _apply_window_state(index: int) -> void:
	match index % 4:
		0:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(SIZES[index % SIZES.size()])
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		3:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(SIZES[2])
	_emit(
		(
			"window: step %d size=%s screen=%s"
			% [
				index % 4,
				str(DisplayServer.window_get_size()),
				str(DisplayServer.screen_get_size())
			]
		)
	)


func _finish() -> void:
	_done = true
	set_process(false)
	for index: int in _touches_down.keys():
		_touch(index, _touches_down[index], false)
	var average := _sum_ms / float(maxi(_frames, 1))
	var mem_growth := float(_mem_max - _mem_start) / 1_048_576.0
	var usable_frames := maxi(_frames, 1)
	var summary := {
		"mode": _mode,
		"seconds": _seconds,
		"warmup": _warmup,
		"frames": usable_frames,
		"avg_ms": average,
		"max_ms": _max_ms,
		"freezes": _freezes,
		"slow": _slow,
		"max_draw": _max_draw,
		"max_chunks": _max_chunks,
		"max_queue": _max_queue,
		"max_pending": _max_pending,
		"mem_start_mb": float(_mem_start) / 1_048_576.0,
		"mem_max_mb": float(_mem_max) / 1_048_576.0,
		"mem_growth_mb": mem_growth,
		"mem_limit_mb": _mem_limit_mb,
		"window": str(DisplayServer.window_get_size()),
	}
	var line := "REPRO_FREEZE " + JSON.stringify(summary)
	_emit(line)
	if _log_file != null:
		_log_file.close()
		_log_file = null
	var failed := _freezes > 0
	if _mode == "soak" and mem_growth > _mem_limit_mb:
		failed = true
	get_tree().quit(1 if failed else 0)
