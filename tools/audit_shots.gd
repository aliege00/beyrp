extends Node
## Pictures of the world and the player for the audit before/after folders.
##
##   tools/audit_shots.sh --out=docs/audit/before --set=all
##
## It opens the real game scene, waits for the baked world, hides the HUD and
## takes one PNG per named camera pose. The world set shows a street tower, the
## apartment block, a detached house from above, the inside of that house, a
## living room close up and the starting car. The character set shows the player
## from the front, back, side, three quarters, the face and one hand.
##
## The poses are fixed, so the before and after folders are comparable.

const MAIN_SCENE: String = "res://scenes/main.tscn"
const HOUSE_ORIGIN := Vector3(0.0, 0.0, -281.0)
const FRAMES_PER_POSE: int = 4

var _out: String = "docs/audit/shots"
var _set_name: String = "all"
var _camera: Camera3D
var _world: WorldBuilder
var _player: Node3D


func _ready() -> void:
	_parse()
	var packed := load(MAIN_SCENE) as PackedScene
	if packed == null:
		printerr("audit_shots: cannot load %s" % MAIN_SCENE)
		get_tree().quit(1)
		return
	add_child(packed.instantiate())
	await _wait_for_world()
	# Let the starting car settle on its suspension and the player finish its
	# drop-in before the first picture.
	await get_tree().create_timer(1.5).timeout
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	_hide_hud()
	_camera = Camera3D.new()
	_camera.name = "AuditCamera"
	_camera.fov = 62.0
	_camera.near = 0.1
	_camera.far = 1500.0
	add_child(_camera)
	_camera.current = true
	# One frame at the player camera so the world streams its first chunks.
	for _index: int in range(6):
		await get_tree().process_frame
	var poses: Array[Dictionary] = []
	if _set_name == "world" or _set_name == "all":
		poses.append_array(_world_poses())
	if _set_name == "character" or _set_name == "all":
		poses.append_array(_character_poses())
	DirAccess.make_dir_recursive_absolute(_out)
	for pose: Dictionary in poses:
		if pose["name"] == "char_0_wide":
			# Let the idle clip settle before the character pictures.
			await get_tree().create_timer(1.2).timeout
		await _take(pose)
	print("audit_shots: wrote %d pictures to %s" % [poses.size(), _out])
	get_tree().quit(0)


func _parse() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--set="):
			_set_name = argument.trim_prefix("--set=")


func _wait_for_world() -> void:
	_world = get_tree().get_first_node_in_group(&"world") as WorldBuilder
	if _world == null:
		printerr("audit_shots: no world")
		get_tree().quit(1)
		return
	var deadline := Time.get_ticks_msec() + 240000
	while Time.get_ticks_msec() < deadline:
		if _world.npcs != null and (_world.baked == null or _world.baked.loaded_chunk_count() > 0):
			return
		await get_tree().create_timer(0.25).timeout
	printerr("audit_shots: world not ready in 240 s")
	get_tree().quit(1)


func _hide_hud() -> void:
	for found: Node in find_children("*", "CanvasLayer", true, false):
		(found as CanvasLayer).visible = false


func _world_poses() -> Array[Dictionary]:
	var poses: Array[Dictionary] = []
	# 1. A tower from the street, looking up from the pavement.
	(
		poses
		. append(
			{
				"name": "world_1_street_tower",
				"at": Vector3(37.0, 2.0, -519.0),
				"look": Vector3(70.8, 11.0, -480.0),
			}
		)
	)
	# 2. The same block from further along the avenue, both towers in view.
	(
		poses
		. append(
			{
				"name": "world_2_apartment_block",
				"at": Vector3(8.0, 3.2, -548.0),
				"look": Vector3(108.0, 13.0, -480.0),
			}
		)
	)
	# 3. A detached house from above, roof and garden.
	(
		poses
		. append(
			{
				"name": "world_3_house_top",
				"at": HOUSE_ORIGIN + Vector3(0.0, 34.0, 20.0),
				"look": HOUSE_ORIGIN + Vector3(0.0, 2.0, 0.0),
			}
		)
	)
	# 4. Inside the house: the living room seen from the hallway side.
	(
		poses
		. append(
			{
				"name": "world_4_house_inside",
				"at": HOUSE_ORIGIN + Vector3(-3.6, 1.75, -1.2),
				"look": HOUSE_ORIGIN + Vector3(2.6, 1.0, 1.6),
			}
		)
	)
	# 5. A living room close up: nearest apartment to the spawn point.
	var living := _nearest_living(Vector3(13.0, 0.0, -540.0))
	(
		poses
		. append(
			{
				"name": "world_5_apartment_living",
				"at": living + Vector3(-2.6, 1.65, 2.3),
				"look": living + Vector3(0.6, 0.7, -0.6),
			}
		)
	)
	# 6. The starting car on the avenue.
	(
		poses
		. append(
			{
				"name": "world_6_car",
				"at": Vector3(4.6, 1.9, -535.4),
				"look": Vector3(0.0, 0.75, -540.0),
			}
		)
	)
	return poses


func _nearest_living(near: Vector3) -> Vector3:
	var best := near + Vector3(0.0, 0.0, 0.0)
	var best_distance := INF
	for flat: Dictionary in _world.apartments:
		var living: Vector3 = flat.get("living", Vector3.ZERO)
		var distance := Vector2(living.x - near.x, living.z - near.z).length()
		if distance < best_distance:
			best_distance = distance
			best = living
	return best


func _character_poses() -> Array[Dictionary]:
	var feet := _player.global_position
	var chest := feet + Vector3(0.0, 1.15, 0.0)
	var head := feet + Vector3(0.0, 1.58, 0.0)
	print("audit_shots: player at %s" % str(feet))
	var poses: Array[Dictionary] = []
	# The player faces -Z (north) on the street; the camera stands in front.
	poses.append({"name": "char_0_wide", "at": feet + Vector3(4.0, 3.0, -5.0), "look": chest})
	poses.append({"name": "char_1_front", "at": chest + Vector3(0.0, 0.35, -3.0), "look": chest})
	poses.append({"name": "char_2_back", "at": chest + Vector3(0.0, 0.35, 3.0), "look": chest})
	poses.append({"name": "char_3_side", "at": chest + Vector3(3.0, 0.35, 0.0), "look": chest})
	poses.append(
		{"name": "char_4_three_quarter", "at": chest + Vector3(-2.1, 0.5, -2.1), "look": chest}
	)
	poses.append({"name": "char_5_face", "at": head + Vector3(0.0, 0.04, -0.72), "look": head})
	poses.append(
		{
			"name": "char_6_hand",
			"at": feet + Vector3(0.95, 0.95, -0.85),
			"look": feet + Vector3(0.3, 0.82, 0.0)
		}
	)
	return poses


func _take(pose: Dictionary) -> void:
	_camera.global_position = pose["at"] as Vector3
	var target: Vector3 = pose["look"] as Vector3
	if not _camera.global_position.is_equal_approx(target):
		_camera.look_at(target, Vector3.UP)
	for _index: int in range(FRAMES_PER_POSE):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.get_width() == 0:
		printerr("audit_shots: %s gave no image" % pose["name"])
		return
	var path := "%s/%s.png" % [_out, pose["name"]]
	var error := image.save_png(path)
	print("audit_shots: %s %s" % [path, "ok" if error == OK else "error %d" % error])
