extends Node3D
## Headless bug hunt on the built world: floor holes, bad meshes, missing
## materials, NaN transforms and the spawn points.
##
## Runs from `tools/check.sh`:
##   godot --headless --path . tools/world_checks.tscn
##
## It writes `docs/world/CHECKS.md` and exits with 1 when a hard check fails.
## A hard check is a null mesh, a bad transform, a missing material, a floor
## sample with no ground under it, or a spawn point with no ground.
##
## This cannot test the stair climb, the door widths, the swimming or the
## controls: those need a real player and a GPU.

const WORLD_SCENE: PackedScene = preload("res://scenes/world.tscn")
const CHECKS_PATH: String = "res://docs/world/CHECKS.md"
const GRID_STEP: float = 20.0
const PROBE_HEIGHT: float = 40.0
const PROBE_DEPTH: float = 80.0
## A mesh bigger than this in any direction is suspicious, unless it is the
## ground, the sea or a mountain band.
const HUGE_MESH: float = 300.0
const SPAWNS: Array[Dictionary] = [
	{"name": "Oyuncu", "at": Vector3(13.0, 1.0, -540.0)},
	{"name": "Araç", "at": Vector3(0.0, 1.0, -540.0)},
	{"name": "Görev al", "at": Vector3(13.0, 1.0, -620.0)},
	{"name": "Görev bırak", "at": Vector3(-90.0, 1.0, -470.0)},
	{"name": "Ev önü", "at": Vector3(-540.0, 1.0, -280.0)},
	{"name": "Orman yolu", "at": Vector3(0.0, 1.0, 150.0)},
	{"name": "Plaj", "at": Vector3(0.0, 1.0, 500.0)},
	{"name": "İskele", "at": Vector3(240.0, 1.0, 650.0)},
]
## Floor samples that should have ground under them.
const GRID_MIN := Vector2(-780.0, -780.0)
const GRID_MAX := Vector2(780.0, 780.0)

var _world: WorldBuilder


func _ready() -> void:
	_world = WORLD_SCENE.instantiate() as WorldBuilder
	_world.build_on_ready = false
	_world.quality = WorldDetail.Level.LOW
	add_child(_world)
	_world.build()
	# The physics server needs a step before a ray hits anything.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var results := _run()
	_write(results)
	var hard := 0
	for row: Dictionary in results:
		if bool(row["hard"]) and not bool(row["pass"]):
			hard += 1
	if hard > 0:
		printerr("world_checks: %d hard check(s) failed" % hard)
		get_tree().quit(1)
		return
	print("world_checks: all hard checks passed")
	get_tree().quit(0)


func _run() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	results.append(_mesh_check())
	results.append(_material_check())
	results.append(_chunk_check())
	results.append(_floor_check())
	results.append(_spawn_check())
	return results


## Every mesh must exist, have a sane transform and a sane size.
func _mesh_check() -> Dictionary:
	var mesh_count := 0
	var problems: Array[String] = []
	for node: Node in _world.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		mesh_count += 1
		if instance.mesh == null:
			problems.append("%s: mesh yok" % instance.name)
			continue
		var basis := instance.global_transform.basis
		if basis.determinant() == 0.0:
			problems.append("%s: sıfır ölçek" % instance.name)
		if not _finite(instance.global_transform):
			problems.append("%s: NaN konum" % instance.name)
		var size := instance.mesh.get_aabb().size * basis.get_scale()
		var triangles := _triangles(instance.mesh)
		if (
			maxf(size.x, maxf(size.y, size.z)) > HUGE_MESH
			and triangles > 2000
			and not _big_by_design(instance)
		):
			problems.append(
				"%s: çok büyük mesh (%.0f m)" % [instance.name, maxf(size.x, maxf(size.y, size.z))]
			)
	return _row("Mesh sağlığı", mesh_count, problems, true)


func _material_check() -> Dictionary:
	var surfaces := 0
	var problems: Array[String] = []
	for node: Node in _world.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null:
			continue
		for surface: int in range(instance.mesh.get_surface_count()):
			surfaces += 1
			var material := instance.material_override
			if material == null:
				material = instance.mesh.surface_get_material(surface)
			if material == null:
				problems.append("%s yüzey %d: materyal yok" % [instance.name, surface])
	return _row("Materyal ataması", surfaces, problems, true)


## The chunk culling must be on, or the phone draws the whole 1600 m map.
func _chunk_check() -> Dictionary:
	var chunks := _world.get_tree().get_nodes_in_group("world_chunks")
	var limited := 0
	for node: Node in chunks:
		var instance := node as GeometryInstance3D
		if instance != null and instance.visibility_range_end > 0.0:
			limited += 1
	var problems: Array[String] = []
	if chunks.is_empty():
		problems.append("chunk grubu boş")
	elif limited == 0:
		problems.append("hiçbir chunk'ta görüş mesafesi yok (tüm harita çizilir)")
	return _row("Chunk görüş mesafesi", chunks.size(), problems, false)


## Grid raycast down on the whole map: every land cell must have ground.
func _floor_check() -> Dictionary:
	var space := _world.get_world_3d().direct_space_state
	var checked := 0
	var misses: Array[String] = []
	var z := GRID_MIN.y
	while z <= GRID_MAX.y:
		var x := GRID_MIN.x
		while x <= GRID_MAX.x:
			checked += 1
			var query := PhysicsRayQueryParameters3D.create(
				Vector3(x, PROBE_HEIGHT, z), Vector3(x, PROBE_HEIGHT - PROBE_DEPTH, z), 1
			)
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				misses.append("(%.0f, %.0f)" % [x, z])
			x += GRID_STEP
		z += GRID_STEP
	var problems: Array[String] = []
	if not misses.is_empty():
		problems.append(
			"%d noktada zemin yok: %s" % [misses.size(), ", ".join(misses.slice(0, 12))]
		)
	return _row("Zemin ızgarası", checked, problems, true)


## The player, the car and the mission points must start above ground.
func _spawn_check() -> Dictionary:
	var space := _world.get_world_3d().direct_space_state
	var problems: Array[String] = []
	for spawn: Dictionary in SPAWNS:
		var at: Vector3 = spawn["at"]
		var query := PhysicsRayQueryParameters3D.create(
			at + Vector3.UP * 20.0, at - Vector3.UP * 30.0, 1
		)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			problems.append("%s: altında zemin yok" % spawn["name"])
		elif absf((hit["position"] as Vector3).y - at.y) > 2.0:
			problems.append(
				(
					"%s: zemin %.2f m altında"
					% [spawn["name"], absf((hit["position"] as Vector3).y - at.y)]
				)
			)
	return _row("Başlangıç noktaları", SPAWNS.size(), problems, true)


## A big flat quad is cheap; a big mesh with many triangles defeats culling.
func _triangles(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		var array_mesh := mesh as ArrayMesh
		var total := 0
		for surface: int in range(array_mesh.get_surface_count()):
			var indices := array_mesh.surface_get_array_index_len(surface)
			total += (indices if indices > 0 else array_mesh.surface_get_array_len(surface)) / 3
		return total
	return mesh.get_faces().size() / 3


func _big_by_design(instance: MeshInstance3D) -> bool:
	var name := String(instance.name)
	return name.begins_with("Terrain") or name.begins_with("Sea") or name.begins_with("Ground")


func _finite(transform: Transform3D) -> bool:
	for value: float in [
		transform.origin.x,
		transform.origin.y,
		transform.origin.z,
		transform.basis.x.x,
		transform.basis.y.y,
		transform.basis.z.z,
	]:
		if is_nan(value) or is_inf(value):
			return false
	return true


func _row(name: String, count: int, problems: Array[String], hard: bool) -> Dictionary:
	var passed := problems.is_empty()
	print("world_checks: %s — %d checked, %d problem(s)" % [name, count, problems.size()])
	return {"name": name, "count": count, "problems": problems, "pass": passed, "hard": hard}


func _write(results: Array[Dictionary]) -> void:
	var text := "# World checks\n\n"
	text += "Generated by `tools/world_checks.gd` (headless, no GPU). Do not edit by hand.\n\n"
	text += "| Check | Items | Problems | Result |\n|---|---:|---:|---|\n"
	for row: Dictionary in results:
		text += (
			"| %s | %d | %d | %s |\n"
			% [
				row["name"],
				row["count"],
				(row["problems"] as Array).size(),
				"pass" if bool(row["pass"]) else "FAIL",
			]
		)
	text += "\n"
	for row: Dictionary in results:
		var problems: Array = row["problems"]
		if problems.is_empty():
			continue
		text += "## %s\n\n" % row["name"]
		for problem: String in problems:
			text += "- %s\n" % problem
		text += "\n"
	text += "## What these checks do not cover\n\n"
	text += "- The stair climb, the door openings and the swimming: they need a\n"
	text += "  player body and a run, not a build.\n"
	text += "- Draw calls, frame time and memory on a phone: this VM has no GPU.\n"
	text += "- The look: colours, seams, lighting, NPC clothes and the water shader.\n"
	var file := FileAccess.open(CHECKS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("world_checks: cannot write %s" % CHECKS_PATH)
		return
	file.store_string(text)
	print("world_checks: wrote %s" % CHECKS_PATH)
