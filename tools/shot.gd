extends Node
## Takes one picture of a scene on a machine without a GPU.
##
## Run it through `tools/shot.sh`, which starts the virtual display and points
## Godot at the CPU Vulkan driver. The arguments come after `--`:
##
##   tools/shot.sh --scene=res://scenes/main.tscn --out=docs/screens/auto/main.png
##   tools/shot.sh --scene=res://scenes/main.tscn --out=a.png --camera=0,8,20 \
##       --look=0,2,0 --frames=20 --hud --wait=2.0 --keys=W
##
## Options:
##   --scene=<res path>   scene to open (default: the main scene)
##   --out=<path>         PNG to write, from the project root (required)
##   --camera=x,y,z       add a camera here instead of using the scene's
##   --look=x,y,z         point that camera at (default 0,0,0)
##   --frames=<n>         frames to wait before the shot (default 12)
##   --wait=<seconds>     real seconds to wait as well (default 0)
##   --hud                keep the touch HUD (it is hidden otherwise)
##   --vehicle            put the player in the nearest car before the shot
##   --jump               press jump once, then wait
##   --night              set the sun to night
##   --quality=low|medium|high   world quality for this shot
##   --fog=old            put the old, thick fog back (for a before picture)
##   --look=<n>           force a colour grade: 0 natural .. 4 beach
##
## The image is read after `frame_post_draw`: reading a viewport texture
## earlier gives the previous frame, or nothing at all.

var _scene_path: String = "res://scenes/main.tscn"
var _out: String = ""
var _camera_at: Variant = null
var _look_at: Vector3 = Vector3.ZERO
var _frames: int = 12
var _wait: float = 0.0
var _keep_hud: bool = false
var _in_vehicle: bool = false
var _do_jump: bool = false
var _night: bool = false
var _old_fog: bool = false
var _look: int = -1


func _ready() -> void:
	_parse()
	if _out.is_empty():
		printerr("shot: --out is required")
		get_tree().quit(1)
		return
	var packed: PackedScene = load(_scene_path)
	if packed == null:
		printerr("shot: cannot load %s" % _scene_path)
		get_tree().quit(1)
		return
	var scene := packed.instantiate()
	add_child(scene)
	_hide_hud(scene)
	await get_tree().process_frame
	await _wait_for_world()
	if _old_fog:
		_restore_old_fog()
	if _look >= 0:
		var rig := get_tree().get_first_node_in_group(&"world") as WorldBuilder
		if rig != null and rig.environment_rig != null:
			rig.environment_rig.apply_look(_look)
	if _camera_at != null:
		_add_camera()
	if _in_vehicle:
		_enter_vehicle(scene)
	if _do_jump and InputMap.has_action(&"jump"):
		Input.action_press(&"jump")
		await get_tree().physics_frame
		Input.action_release(&"jump")
	if _night:
		_set_night(scene)
	if _wait > 0.0:
		await get_tree().create_timer(_wait).timeout
	for index: int in range(_frames):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.get_width() == 0:
		printerr("shot: the viewport gave no image")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var error := image.save_png(_out)
	if error != OK:
		printerr("shot: cannot write %s (%d)" % [_out, error])
		get_tree().quit(1)
		return
	print("shot: wrote %s (%dx%d)" % [_out, image.get_width(), image.get_height()])
	get_tree().quit(0)


## A baked world loads on a thread behind the loading screen. A shot taken
## before it is done is a picture of the loading screen. The signal is connected
## first, because it can fire before the first await.
func _wait_for_world() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as WorldBuilder
	if world == null:
		return
	var done := [false]
	world.world_ready.connect(func() -> void: done[0] = true, CONNECT_ONE_SHOT)
	var deadline := Time.get_ticks_msec() + 180000
	while not done[0] and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.5).timeout


func _parse() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if not argument.begins_with("--"):
			continue
		var body := argument.substr(2)
		var split := body.split("=", true, 1)
		var key := split[0]
		var value := split[1] if split.size() > 1 else ""
		match key:
			"scene":
				_scene_path = value
			"out":
				_out = value
			"camera":
				_camera_at = _vector(value)
			"look":
				_look_at = _vector(value)
			"frames":
				_frames = maxi(1, int(value))
			"wait":
				_wait = maxf(0.0, float(value))
			"hud":
				_keep_hud = true
			"vehicle":
				_in_vehicle = true
			"jump":
				_do_jump = true
			"night":
				_night = true
			"fog":
				_old_fog = value == "old"
			"look":
				_look = int(value)
			"quality":
				Settings.set_world_quality(WorldDetail.NAMES.find(value.to_upper()))


func _vector(text: String) -> Vector3:
	var parts := text.split(",")
	if parts.size() != 3:
		return Vector3.ZERO
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


## The HUD is meant for a phone; a desktop shot of the world is cleaner without
## it unless the HUD is the subject.
func _hide_hud(scene: Node) -> void:
	if _keep_hud:
		return
	for node: Node in scene.find_children("*", "TouchControls", true, false):
		(node as CanvasLayer).visible = false


func _add_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "ShotCamera"
	add_child(camera)
	camera.global_position = _camera_at as Vector3
	camera.fov = 60.0
	camera.current = true
	if not camera.global_position.is_equal_approx(_look_at):
		camera.look_at(_look_at)


func _enter_vehicle(scene: Node) -> void:
	var player := scene.get_tree().get_first_node_in_group(&"player") as SandboxPlayer
	if player == null:
		return
	for node: Node in scene.get_tree().get_nodes_in_group(&"vehicle"):
		var car := node as RaycastVehicle
		if car != null:
			player.global_position = car.global_position
			player.enter_vehicle(car)
			return


func _set_night(scene: Node) -> void:
	var sun := scene.find_child("Sun", true, false) as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-20.0, -40.0, 0.0)
		sun.light_energy = 0.25


## The fog the owner said was too close, put back for a before picture.
func _restore_old_fog() -> void:
	var world := get_tree().get_first_node_in_group(&"world") as WorldBuilder
	if world == null or world.environment_rig == null:
		return
	var env := world.environment_rig.environment
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.2
	env.fog_aerial_perspective = 0.35
	env.fog_height = 12.0
	env.fog_height_density = 0.06
	env.set("fog_depth_begin", 10.0)
