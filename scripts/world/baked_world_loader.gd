class_name BakedWorldLoader
extends Node3D
## Loads the baked world behind the loading screen and streams its chunks.
##
## `tools/bake_world.gd` writes `res://baked/core.scn`, one
## `chunks/chunk_X_Z.scn` per 120 m cell and `manifest.json`. This node:
##
##   1. builds the sky, sun and reflection (a [ViewportTexture] cannot be
##      baked) and shows [WorldLoadScreen],
##   2. loads the core scene with [method ResourceLoader.load_threaded_request],
##      so the main thread only polls,
##   3. loads the chunks around the spawn, then spawns the crowd from the
##      apartment list in the manifest,
##   4. keeps streaming chunks in and out by distance while the player walks.
##
## Interiors are part of their chunk: when the chunk is near, the flats are
## loaded; when it is far, the walls, furniture and collision shapes are freed
## with it. The crowd is never baked; it must animate.
##
## The world stays playable if the baked files are missing: [WorldBuilder]
## then calls its normal build path.

const BAKED_DIR: String = "res://baked/"
const BAKED_CORE: String = "res://baked/core.scn"
const BAKED_MANIFEST: String = "res://baked/manifest.json"
## How far beyond the view distance a chunk still loads, in metres.
const STREAM_MARGIN: float = 120.0
## Seconds between two stream checks while walking.
const STREAM_INTERVAL: float = 1.5
## The loading screen waits only for the chunks inside this radius; the rest of
## the view distance streams in during the first seconds of play. On a phone a
## 600 m ring of 120 m chunks is 85 scene loads, and the player sees the near
## 300 m first.
const INITIAL_RADIUS: float = 320.0
const LOAD_TIMEOUT_MS: int = 30_000
## After the loading screen, a chunk that took longer than this to instantiate
## is followed by a few quiet frames, so the stream never turns into one long
## stall when the camera zooms out over many chunks at once.
const CHUNK_FRAME_BUDGET_MS: float = 4.0
## Most quiet frames after one heavy chunk.
const MAX_QUIET_FRAMES: int = 8

var world: WorldBuilder
var loading_screen: WorldLoadScreen
var _coords: Dictionary = {}
var _paths: Dictionary = {}
var _nodes: Dictionary = {}
var _pending: Dictionary = {}
var _queue: Array[String] = []
var _chunks_root: Node3D
var _stream_timer: float = 0.0
var _load_seconds: float = 0.0
var _started: bool = false
## Quiet frames left after a heavy chunk instantiate.
var _quiet_frames: int = 0
## True once the loading screen is gone and the frame budget matters.
var _budget_enabled: bool = false


## Starts the threaded load. [param target] is the world that owns the result.
func start(target: WorldBuilder) -> void:
	world = target
	_run()


## Baked chunks on screen right now.
func loaded_chunk_count() -> int:
	return _nodes.size()


## Chunks the current player position wants.
func wanted_chunk_count() -> int:
	return _coords.size()


## Seconds the baked load took.
func load_seconds() -> float:
	return _load_seconds


func _process(delta: float) -> void:
	if not _started:
		return
	_stream_timer -= delta
	if _quiet_frames > 0:
		_quiet_frames -= 1
	else:
		_poll_requests()
	if not _queue.is_empty():
		if _pending.is_empty():
			var key: String = _queue.pop_front()
			_request(key)
	elif _stream_timer <= 0.0:
		_stream_timer = STREAM_INTERVAL
		_queue_needed()


func _run() -> void:
	var started := Time.get_ticks_msec()
	loading_screen = WorldLoadScreen.new()
	loading_screen.name = "LoadingScreen"
	world.add_child(loading_screen)
	loading_screen.set_status("Gökyüzü hazırlanıyor")
	world.environment_rig = WorldEnvironmentRig.new()
	world.environment_rig.name = "SkyRig"
	world.add_child(world.environment_rig)
	world.environment_rig.build(world.resolved_quality())
	loading_screen.set_status("Materyaller ısınıyor")
	loading_screen.set_progress(0.03)
	await MaterialWarmup.warm(world)
	loading_screen.set_progress(0.05)
	var core_packed: PackedScene = await _load_scene(BAKED_CORE, 0.05, 0.45, "Şehir çekirdeği")
	if core_packed == null:
		_fallback()
		return
	var core := core_packed.instantiate() as Node3D
	if core == null:
		_fallback()
		return
	core.name = "BakedCore"
	world.add_child(core)
	_bind_water(core)
	_read_manifest()
	_chunks_root = Node3D.new()
	_chunks_root.name = "BakedChunks"
	world.add_child(_chunks_root)
	_started = true
	loading_screen.set_status("Sokaklar yükleniyor")
	await _load_initial_chunks()
	_budget_enabled = true
	loading_screen.set_status("İnsanlar geliyor")
	world.npcs = NpcPopulation.new()
	world.npcs.name = "NpcPopulation"
	world.add_child(world.npcs)
	world.stats["npcs"] = world.npcs.build(
		world.apartments,
		WorldDetail.npc_density(world.resolved_quality()),
		false,
		WorldDetail.npc_cast_shadow(world.resolved_quality())
	)
	world.environment_rig.apply_quality(world.resolved_quality())
	_load_seconds = float(Time.get_ticks_msec() - started) / 1000.0
	loading_screen.set_progress(1.0)
	loading_screen.finish()
	world.world_ready.emit()


func _fallback() -> void:
	push_warning("BakedWorldLoader: baked files missing or broken, building on the main thread")
	if loading_screen != null:
		loading_screen.finish()
	_started = false
	if world.environment_rig != null:
		world.environment_rig.queue_free()
		world.environment_rig = null
	world.baked = null
	world.build()


## Loads one PackedScene threaded and drives the bar between two values.
func _load_scene(path: String, from: float, to: float, status: String) -> PackedScene:
	loading_screen.set_status(status)
	var error := ResourceLoader.load_threaded_request(path, "PackedScene", true)
	if error != OK:
		push_error("BakedWorldLoader: cannot start %s (error %d)" % [path, error])
		return null
	while true:
		var progress: Array = []
		var state := ResourceLoader.load_threaded_get_status(path, progress)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var amount := float(progress[0]) if progress.size() > 0 else 0.0
			loading_screen.set_progress(lerpf(from, to, amount))
			await get_tree().process_frame
			continue
		if state == ResourceLoader.THREAD_LOAD_LOADED:
			loading_screen.set_progress(to)
			return ResourceLoader.load_threaded_get(path) as PackedScene
		push_error("BakedWorldLoader: could not load %s" % path)
		return null
	return null


func _read_manifest() -> void:
	var text := FileAccess.get_file_as_string(BAKED_MANIFEST)
	if text.is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return
	var manifest: Dictionary = parsed
	world.apartments.clear()
	for row: Variant in manifest.get("apartments", []):
		if not row is Dictionary:
			continue
		var flat: Dictionary = row
		var living: Array = flat.get("living", [0.0, 0.0, 0.0])
		(
			world
			. apartments
			. append(
				{
					"living": Vector3(float(living[0]), float(living[1]), float(living[2])),
					"yaw": float(flat.get("yaw", 0.0)),
				}
			)
		)
	for row: Variant in manifest.get("chunks", []):
		if not row is Array or (row as Array).size() < 2:
			continue
		var x := int(row[0])
		var z := int(row[1])
		var key := _key(x, z)
		_coords[key] = Vector2i(x, z)
		_paths[key] = "%schunks/chunk_%d_%d.scn" % [BAKED_DIR, x, z]
	var baked: Dictionary = manifest.get("stats", {})
	world.stats["triangles"] = int(baked.get("triangles", 0))
	world.stats["meshes"] = int(baked.get("meshes", 0))
	world.stats["bodies"] = int(baked.get("bodies", 0))


func _bind_water(core: Node) -> void:
	var sea := core.get_node_or_null("Sea") as MeshInstance3D
	if sea == null:
		return
	var material := sea.material_override as ShaderMaterial
	if material != null and world.environment_rig != null:
		world.environment_rig.bind_water(material)


func _key(x: int, z: int) -> String:
	return "%d_%d" % [x, z]


func _player_position() -> Vector3:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	return player.global_position if player != null else Vector3(13.0, 0.0, -540.0)


func _radius() -> float:
	var distance := WorldDetail.view_distance(world.resolved_quality())
	return (distance if distance > 0.0 else 900.0) + STREAM_MARGIN


func _chunk_distance(key: String) -> float:
	var cell: Vector2i = _coords[key]
	var centre := Vector3(
		float(cell.x) * WorldGeo.CHUNK_METERS + WorldGeo.CHUNK_METERS * 0.5,
		0.0,
		float(cell.y) * WorldGeo.CHUNK_METERS + WorldGeo.CHUNK_METERS * 0.5
	)
	var player := _player_position()
	return Vector2(centre.x - player.x, centre.z - player.z).length()


func _queue_needed() -> void:
	var radius := _radius()
	var wanted: Array[String] = []
	for key: String in _coords.keys():
		if _chunk_distance(key) > radius:
			continue
		if _nodes.has(key) or _pending.has(key) or _queue.has(key):
			continue
		wanted.append(key)
	# Nearest first: the chunks the camera sees arrive before the far ring.
	wanted.sort_custom(_nearer_chunk)
	_queue.append_array(wanted)
	_unload_far(radius + 240.0)


func _nearer_chunk(a: String, b: String) -> bool:
	return _chunk_distance(a) < _chunk_distance(b)


func _unload_far(limit: float) -> void:
	for key: String in _nodes.keys():
		if _chunk_distance(key) <= limit:
			continue
		(_nodes[key] as Node).queue_free()
		_nodes.erase(key)


func _request(key: String) -> void:
	var path: String = _paths.get(key, "")
	if path.is_empty():
		return
	if ResourceLoader.load_threaded_request(path, "PackedScene", true) == OK:
		_pending[key] = path


func _poll_requests() -> void:
	for key: String in _pending.keys():
		var path: String = _pending[key]
		var state := ResourceLoader.load_threaded_get_status(path)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_pending.erase(key)
		if state != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var packed := ResourceLoader.load_threaded_get(path) as PackedScene
		if packed == null:
			continue
		if _chunk_distance(key) > _radius() + 240.0:
			continue
		var started := Time.get_ticks_usec()
		var node := packed.instantiate() as Node3D
		if node == null:
			continue
		node.name = "Chunk_" + key
		_chunks_root.add_child(node)
		_nodes[key] = node
		node.add_to_group("world_chunks")
		var distance := WorldDetail.view_distance(world.resolved_quality())
		if distance > 0.0:
			for child: Node in node.get_children():
				var instance := child as GeometryInstance3D
				if instance == null:
					continue
				instance.visibility_range_end = distance
				instance.visibility_range_end_margin = 40.0
		if _budget_enabled:
			var spent_ms := float(Time.get_ticks_usec() - started) / 1000.0
			var quiet := int(spent_ms / CHUNK_FRAME_BUDGET_MS) - 1
			_quiet_frames = clampi(quiet, 0, MAX_QUIET_FRAMES)


func _load_initial_chunks() -> void:
	var started := Time.get_ticks_msec()
	var radius := minf(_radius(), INITIAL_RADIUS)
	var wanted := 0
	for key: String in _coords.keys():
		if _chunk_distance(key) <= radius:
			wanted += 1
	if wanted <= 0:
		return
	_queue_needed()
	while _nodes.size() < wanted and Time.get_ticks_msec() - started < LOAD_TIMEOUT_MS:
		var amount := float(_nodes.size()) / float(maxi(wanted, 1))
		loading_screen.set_progress(lerpf(0.45, 0.9, amount))
		await get_tree().process_frame
