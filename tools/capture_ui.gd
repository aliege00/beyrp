extends Node
## Dev tool: saves a PNG of each menu screen into docs/screens/.
## Run with a display (for example Xvfb + software GL):
##   DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 godot --path . tools/capture_ui.tscn

const OUT_DIR: String = "res://docs/screens"
const FRAMES_BEFORE_SHOT: int = 20
const SCENES: Array[String] = [
	"res://scenes/splash.tscn",
	"res://scenes/menu/main_menu.tscn",
	"res://scenes/menu/save_slots.tscn",
	"res://scenes/menu/world_creation.tscn",
	"res://scenes/menu/settings.tscn",
	"res://scenes/menu/customize.tscn",
]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for path: String in SCENES:
		await _capture(path)
	get_tree().quit()


func _capture(path: String) -> void:
	var node: Node = load(path).instantiate()
	if node is SplashScreen:
		(node as SplashScreen)._done = true
	add_child(node)
	for _frame: int in range(FRAMES_BEFORE_SHOT):
		await get_tree().process_frame
	var image := get_viewport().get_texture().get_image()
	var file_name := path.get_file().get_basename()
	var target := "%s/%s.png" % [OUT_DIR, file_name]
	var error := image.save_png(target)
	print("capture %s -> %s (error %d)" % [path, target, error])
	node.queue_free()
	await get_tree().process_frame
