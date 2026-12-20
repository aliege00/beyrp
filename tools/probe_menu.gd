extends Node
## Dev tool: runs the main menu for a few frames and prints FPS, physics time,
## draw calls and rendered objects. Headless has no renderer, so draw calls and
## FPS from this run are not phone numbers. Use the F3 panel on the phone.

const FRAMES: int = 180

var _frames: int = 0
var _physics_sum: float = 0.0
var _fps_sum: float = 0.0
var _draw_sum: int = 0
var _objects_sum: int = 0


func _ready() -> void:
	var menu: MainMenu3D = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	for _frame: int in range(FRAMES):
		await get_tree().process_frame
		_frames += 1
		_physics_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_fps_sum += float(Engine.get_frames_per_second())
		_draw_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_objects_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	print(
		(
			"menu frames %d | fps avg %.1f | physics avg %.3f ms | draw avg %.1f | objects avg %.1f"
			% [
				_frames,
				_fps_sum / float(_frames),
				_physics_sum / float(_frames),
				float(_draw_sum) / float(_frames),
				float(_objects_sum) / float(_frames),
			]
		)
	)
	get_tree().quit()
