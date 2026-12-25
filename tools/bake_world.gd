extends Node
## Bakes the static world into packed scenes.
##
## The tool builds the world once with `WorldBuilder.build()`, then splits the
## result into:
##
##   * `core.scn` — everything that is not a 120 m batch mesh: ground, sea,
##     mountains, every collision shape, the park furniture,
##   * `chunks/chunk_X_Z.scn` — one scene per 120 m cell with its batch meshes,
##   * `manifest.json` — seed, counts, chunk list and apartment data.
##
## The game loads the core and the near chunks with ResourceLoader's threaded
## API behind the loading screen; see `WorldBuilder._start_baked()`. Sky, sun,
## water reflection and the crowd are not baked.
##
## Run:
##   godot --headless --path . -s tools/bake_world.gd
##   godot --headless --path . -s tools/bake_world.gd --verify --out=user://bake_check
##
## `--verify` reloads the baked files, counts meshes, triangles and collision
## objects, and compares them with the runtime world. Exit code 1 on a mismatch.

const WORLD_SCENE: PackedScene = preload("res://scenes/world.tscn")
const DEFAULT_OUT: String = "res://baked"

var _out: String = DEFAULT_OUT
var _verify: bool = false
var _runtime := {"meshes": 0, "triangles": 0, "bodies": 0}


func _init() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--verify":
			_verify = true


func _ready() -> void:
	var world := WORLD_SCENE.instantiate() as WorldBuilder
	world.build_on_ready = false
	world.quality = WorldDetail.Level.LOW
	add_child(world)
	await get_tree().process_frame
	var started := Time.get_ticks_usec()
	world.build()
	var build_seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
	await get_tree().process_frame
	_runtime = _count_runtime(world)
	print(
		(
			"bake: runtime %d meshes, %d triangles, %d bodies, %.2f s"
			% [_runtime["meshes"], _runtime["triangles"], _runtime["bodies"], build_seconds]
		)
	)
	var apartments: Array[Dictionary] = world.apartments
	var map_seed := world.map_seed
	world.queue_free()
	await get_tree().process_frame
	var result: Dictionary = await _bake(_runtime, apartments, map_seed, build_seconds)
	if result.is_empty():
		get_tree().quit(1)
		return
	print(
		(
			"bake: wrote %d chunks, %.1f MB total, build %.2f s"
			% [result["chunks"], float(result["bytes"]) / 1_048_576.0, build_seconds]
		)
	)
	if _verify and not _verify_counts():
		get_tree().quit(1)
		return
	get_tree().quit(0)


func _bake(
	runtime: Dictionary, apartments: Array[Dictionary], map_seed: int, build_seconds: float
) -> Dictionary:
	var world := WORLD_SCENE.instantiate() as WorldBuilder
	world.build_on_ready = false
	world.quality = WorldDetail.Level.LOW
	add_child(world)
	await get_tree().process_frame
	world.build()
	await get_tree().process_frame
	_remove_dir(_out)
	DirAccess.make_dir_recursive_absolute(_out)
	DirAccess.make_dir_recursive_absolute(_out + "/chunks")
	var core := Node3D.new()
	core.name = "BakedCore"
	var cells: Dictionary = {}
	for child: Node in world.get_children():
		if child is NpcPopulation or child.name == "NpcPopulation" or child.name == "SkyRig":
			continue
		var mesh := child as MeshInstance3D
		if mesh != null and mesh.name.begins_with("Batch_"):
			var parts := mesh.name.split("_")
			if parts.size() >= 2:
				var key := "%s_%s" % [parts[parts.size() - 2], parts[parts.size() - 1]]
				if not cells.has(key):
					cells[key] = []
				(cells[key] as Array).append(mesh)
				continue
		_move(child, core)
	var bytes := _save_scene(core, _out + "/core.scn")
	var chunk_list: Array = []
	for key: String in cells.keys():
		var chunk := Node3D.new()
		chunk.name = "BakedChunk_" + key
		for mesh: Node in cells[key]:
			_move(mesh, chunk)
		var path := "%s/chunks/chunk_%s.scn" % [_out, key]
		bytes += _save_scene(chunk, path)
		var coords := key.split("_")
		chunk_list.append([int(coords[0]), int(coords[1])])
	var manifest := {
		"version": 1,
		"seed": map_seed,
		"chunk_meters": WorldGeo.CHUNK_METERS,
		"built_at": int(Time.get_unix_time_from_system()),
		"build_seconds": build_seconds,
		"stats": runtime,
		"chunks": chunk_list,
		"apartments": _apartments_json(apartments),
		"bytes": bytes,
	}
	var file := FileAccess.open(_out + "/manifest.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(manifest, "\t"))
		file.close()
	print("bake: manifest has %d apartments" % apartments.size())
	world.queue_free()
	await get_tree().process_frame
	return {"chunks": chunk_list.size(), "bytes": bytes}


## Copies the scene into the output. Returns the file size in bytes.
func _save_scene(root_node: Node3D, path: String) -> int:
	_own(root_node, root_node)
	var packed := PackedScene.new()
	var error := packed.pack(root_node)
	if error != OK:
		push_error("bake: could not pack %s (error %d)" % [path, error])
		return 0
	error = ResourceSaver.save(packed, path)
	if error != OK:
		push_error("bake: could not save %s (error %d)" % [path, error])
		return 0
	root_node.free()
	var bytes := FileAccess.get_file_as_bytes(path)
	return bytes.size()


func _move(node: Node, target: Node3D) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	target.add_child(node)


## PackedScene only saves nodes owned by the root. A reparented node keeps its
## old owner (the world), so set the owner down the whole branch.
func _own(node: Node, root_node: Node) -> void:
	if node != root_node:
		node.owner = root_node
	for child: Node in node.get_children():
		_own(child, root_node)


func _apartments_json(apartments: Array[Dictionary]) -> Array:
	var out: Array = []
	for flat: Dictionary in apartments:
		var living: Vector3 = flat.get("living", Vector3.ZERO)
		out.append({"living": [living.x, living.y, living.z], "yaw": float(flat.get("yaw", 0.0))})
	return out


func _count_runtime(world: Node) -> Dictionary:
	var counts := {"meshes": int(world.stats.get("meshes", 0)), "triangles": 0, "bodies": 0}
	counts["triangles"] = int(world.stats.get("triangles", 0))
	counts["bodies"] = _count_bodies(world)
	return counts


func _count_baked() -> Dictionary:
	var counts := {"meshes": 0, "triangles": 0, "bodies": 0}
	var core := _load_scene(_out + "/core.scn")
	if core != null:
		counts["bodies"] = _count_bodies(core)
		core.free()
	var dir := DirAccess.open(_out + "/chunks")
	if dir == null:
		return counts
	for file: String in dir.get_files():
		if not file.ends_with(".scn"):
			continue
		var chunk := _load_scene(_out + "/chunks/" + file)
		if chunk == null:
			continue
		counts["meshes"] += _count_meshes(chunk)
		counts["triangles"] += _count_triangles(chunk)
		chunk.free()
	return counts


func _verify_counts() -> bool:
	var baked := _count_baked()
	var ok: bool = (
		baked["meshes"] == _runtime["meshes"]
		and baked["triangles"] == _runtime["triangles"]
		and baked["bodies"] == _runtime["bodies"]
	)
	print(
		(
			"verify: baked %d meshes, %d triangles, %d bodies · runtime %d, %d, %d"
			% [
				baked["meshes"],
				baked["triangles"],
				baked["bodies"],
				_runtime["meshes"],
				_runtime["triangles"],
				_runtime["bodies"],
			]
		)
	)
	if not ok:
		printerr("verify: FAIL — the baked world does not match the runtime world")
	return ok


func _count_meshes(node: Node) -> int:
	var total := 1 if node is MeshInstance3D and (node as MeshInstance3D).mesh != null else 0
	for child: Node in node.get_children():
		total += _count_meshes(child)
	return total


func _count_bodies(node: Node, bag: Dictionary = {}) -> int:
	if node is CollisionObject3D:
		bag["n"] = int(bag.get("n", 0)) + 1
	for child: Node in node.get_children():
		_count_bodies(child, bag)
	return int(bag.get("n", 0))


func _count_triangles(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := (node as MeshInstance3D).mesh
		for surface: int in range(mesh.get_surface_count()):
			var indices: int = mesh.surface_get_array_index_len(surface)
			if indices > 0:
				total += indices / 3
			else:
				total += mesh.surface_get_array_len(surface) / 3
	for child: Node in node.get_children():
		total += _count_triangles(child)
	return total


func _load_scene(path: String) -> Node:
	if not FileAccess.file_exists(path):
		return null
	var packed := load(path) as PackedScene
	return packed.instantiate() if packed != null else null


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file: String in dir.get_files():
		dir.remove(file)
	for folder: String in dir.get_directories():
		_remove_dir(path + "/" + folder)
		DirAccess.remove_absolute(path + "/" + folder)
