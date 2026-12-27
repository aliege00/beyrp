extends Node3D
## Headless world report: what each zone costs in meshes, triangles, materials
## and estimated draw calls, how long the build takes, and what a top-down
## camera would see from three places on the map.
##
## Run it with:
##   godot --headless --path . tools/world_stats.tscn -- --check
##
## Without `--check` it only writes `docs/world/STATS.md`. With `--check` it
## also fails (exit code 1) when the LOW level breaks the phone budget.
##
## This is a CPU-side estimate. It does not render, so it cannot measure the
## real frame time, the shadow pass or the fill rate.

const WORLD_SCENE: PackedScene = preload("res://scenes/world.tscn")
const STATS_PATH: String = "res://docs/world/STATS.md"
const ASPECT: float = 16.0 / 9.0
const FOV: float = 56.0
const CAMERA_DISTANCE: float = 18.0
const CAMERA_PITCH_DEG: float = 62.0
const CAMERA_FAR: float = 900.0

## Budget for the worst visible frame on a mid-range Android phone, at LOW.
const BUDGET_TRIANGLES: int = 250_000
const BUDGET_DRAW_CALLS: int = 400
const BUDGET_BUILD_SECONDS: float = 5.0
## The build gate allows 20 % over the goal and compares the average of three
## LOW builds, because one cold run on a shared VM swings by half a second.
const BUILD_TOLERANCE: float = 1.2
const LOW_BUILD_RUNS: int = 3
## Starting budget for the loaded world at LOW, textures and meshes together.
## An upper bound: uncompressed 4 bytes per pixel, with mipmaps.
const BUDGET_MEMORY_MB: int = 1024

## The three places the estimate puts the camera.
const VIEWS: Array[Dictionary] = [
	{"name": "Şehir merkezi", "at": Vector3(0.0, 0.0, -540.0)},
	{"name": "Orman", "at": Vector3(0.0, 0.0, 150.0)},
	{"name": "Plaj", "at": Vector3(0.0, 0.0, 500.0)},
]

const ZONE_ORDER: Array[String] = ["Şehir", "Müstakil", "Orman", "Plaj", "Deniz", "Dağ", "Diğer"]

var _camera: Camera3D


func _ready() -> void:
	var check := "--check" in OS.get_cmdline_user_args()
	var reports: Array[Dictionary] = []
	for level: int in range(WorldDetail.NAMES.size()):
		var runs := LOW_BUILD_RUNS if level == WorldDetail.Level.LOW else 1
		reports.append(await _measure(level, runs))
	_write(reports)
	var failed := _check(reports) if check else false
	get_tree().quit(1 if failed else 0)


func _measure(level: int, runs: int = 1) -> Dictionary:
	var times: Array[float] = []
	var report: Dictionary = {}
	for run: int in range(maxi(runs, 1)):
		var world := WORLD_SCENE.instantiate() as WorldBuilder
		world.build_on_ready = false
		world.use_baked = false
		world.quality = level
		add_child(world)
		var started := Time.get_ticks_usec()
		world.build()
		var build_seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
		times.append(build_seconds)
		if _camera == null:
			_camera = Camera3D.new()
			_camera.fov = FOV
			_camera.far = CAMERA_FAR
			add_child(_camera)
		var zones := {}
		var all_materials := {}
		var totals := {"meshes": 0, "triangles": 0, "surfaces": 0, "materials": 0, "bytes": 0}
		var npc := {"meshes": 0, "triangles": 0, "surfaces": 0}
		var instances: Array[Dictionary] = []
		_collect(world, zones, all_materials, totals, npc, instances)
		totals["texture_bytes"] = _texture_bytes(all_materials)
		var views: Array[Dictionary] = []
		var shadows: Array[Dictionary] = []
		for view: Dictionary in VIEWS:
			views.append(_visible(instances, view))
			shadows.append(_shadow(instances, view, level))
		report = {
			"level": level,
			"name": WorldDetail.level_name(level),
			"build_seconds": build_seconds,
			"build_runs": times.duplicate(),
			"zones": zones,
			"totals": totals,
			"materials": all_materials.size(),
			"texture_bytes": totals["texture_bytes"],
			"npc": npc,
			"npc_count": world.stats.get("npcs", {}),
			"views": views,
			"shadows": shadows,
			"nodes": _count_nodes(world),
			"bodies": _count_bodies(world),
			"timings": world.stats.get("timings", {}),
		}
		world.free()
		await get_tree().process_frame
	var total := 0.0
	for value: float in times:
		total += value
	report["build_seconds"] = total / float(times.size())
	return report


## Walks the built tree and adds up every mesh, box by box.
func _collect(
	world: Node,
	zones: Dictionary,
	materials: Dictionary,
	totals: Dictionary,
	npc: Dictionary,
	instances: Array[Dictionary]
) -> void:
	for node: Node in world.get_children():
		if node is MultiMeshInstance3D:
			_collect_multimesh(node as MultiMeshInstance3D, zones, materials, totals, instances)
		elif node is MeshInstance3D:
			var instance := node as MeshInstance3D
			var mesh := instance.mesh
			if mesh == null:
				continue
			var surfaces := mesh.get_surface_count()
			var triangles := _triangles(mesh)
			var bytes := _bytes(mesh)
			var aabb := instance.global_transform * mesh.get_aabb()
			var zone := _zone_of(aabb)
			if not zones.has(zone):
				zones[zone] = {
					"meshes": 0, "triangles": 0, "surfaces": 0, "materials": {}, "bytes": 0
				}
			var row: Dictionary = zones[zone]
			row["meshes"] = int(row["meshes"]) + 1
			row["triangles"] = int(row["triangles"]) + triangles
			row["surfaces"] = int(row["surfaces"]) + surfaces
			row["bytes"] = int(row["bytes"]) + bytes
			for surface: int in range(surfaces):
				var material := instance.material_override
				if material == null:
					material = mesh.surface_get_material(surface)
				if material != null:
					materials[material.get_instance_id()] = material
					var zone_materials: Dictionary = row["materials"]
					zone_materials[material.get_instance_id()] = true
			var is_npc := _is_npc(instance)
			if is_npc:
				npc["meshes"] = int(npc["meshes"]) + 1
				npc["triangles"] = int(npc["triangles"]) + triangles
				npc["surfaces"] = int(npc["surfaces"]) + surfaces
			totals["meshes"] = int(totals["meshes"]) + 1
			totals["triangles"] = int(totals["triangles"]) + triangles
			totals["surfaces"] = int(totals["surfaces"]) + surfaces
			totals["bytes"] = int(totals["bytes"]) + bytes
			(
				instances
				. append(
					{
						"aabb": aabb,
						"triangles": triangles,
						"surfaces": surfaces,
						"zone": zone,
						"shadow":
						instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
					}
				)
			)
		else:
			_collect(node, zones, materials, totals, npc, instances)


## A MultiMesh draws one call per surface and copies its triangles per
## instance, so a meadow of 27 000 plants is one draw call and 108 000
## triangles. Both have to be in the count; a gate that cannot see the meadow
## is not a gate.
func _collect_multimesh(
	node: MultiMeshInstance3D,
	zones: Dictionary,
	materials: Dictionary,
	totals: Dictionary,
	instances: Array[Dictionary]
) -> void:
	var multi := node.multimesh
	if multi == null or multi.mesh == null or multi.instance_count == 0:
		return
	var per_instance := _triangles(multi.mesh)
	var triangles := per_instance * multi.instance_count
	var surfaces := multi.mesh.get_surface_count()
	var boxes := _aabb_of(multi)
	var zone := _zone_of(boxes)
	if not zones.has(zone):
		zones[zone] = {"meshes": 0, "triangles": 0, "surfaces": 0, "materials": {}, "bytes": 0}
	var row: Dictionary = zones[zone]
	row["meshes"] = int(row["meshes"]) + 1
	row["triangles"] = int(row["triangles"]) + triangles
	row["surfaces"] = int(row["surfaces"]) + surfaces
	var material := node.material_override
	if material == null:
		material = multi.mesh.surface_get_material(0)
	if material != null:
		materials[material.get_instance_id()] = material
		(row["materials"] as Dictionary)[material.get_instance_id()] = true
	totals["meshes"] = int(totals["meshes"]) + 1
	totals["triangles"] = int(totals["triangles"]) + triangles
	totals["surfaces"] = int(totals["surfaces"]) + surfaces
	(
		instances
		. append(
			{
				"aabb": boxes,
				"triangles": triangles,
				"surfaces": surfaces,
				"zone": zone,
				"shadow": false,
			}
		)
	)


## World AABB of every instance of a MultiMesh.
func _aabb_of(multi: MultiMesh) -> AABB:
	var box := AABB()
	var first := true
	for index: int in range(multi.instance_count):
		var part: AABB = multi.get_instance_transform(index) * multi.mesh.get_aabb()
		if first:
			box = part
			first = false
		else:
			box = box.merge(part)
	return box


func _visible(instances: Array[Dictionary], view: Dictionary) -> Dictionary:
	var target: Vector3 = view["at"]
	var pitch := deg_to_rad(CAMERA_PITCH_DEG)
	var offset := Vector3(0.0, sin(pitch), cos(pitch)) * CAMERA_DISTANCE
	_camera.look_at_from_position(target + offset, target, Vector3.UP)
	var planes := _camera.get_frustum()
	var triangles := 0
	var surfaces := 0
	var meshes := 0
	if planes.is_empty():
		# No frustum (no renderer): fall back to a distance test.
		for item: Dictionary in instances:
			var box: AABB = item["aabb"]
			if box.get_center().distance_to(target) > 200.0:
				continue
			meshes += 1
			triangles += int(item["triangles"])
			surfaces += int(item["surfaces"])
		return {
			"name": view["name"],
			"triangles": triangles,
			"surfaces": surfaces,
			"meshes": meshes,
			"fallback": true,
		}
	for item: Dictionary in instances:
		if not _box_in_frustum(item["aabb"], planes):
			continue
		meshes += 1
		triangles += int(item["triangles"])
		surfaces += int(item["surfaces"])
	return {
		"name": view["name"],
		"triangles": triangles,
		"surfaces": surfaces,
		"meshes": meshes,
		"fallback": false,
	}


## The sun draws the same meshes again into the shadow map. The map covers a
## square around the camera, here taken as a circle of the shadow distance.
func _shadow(instances: Array[Dictionary], view: Dictionary, level: int) -> Dictionary:
	var centre: Vector3 = view["at"]
	var distance := WorldDetail.shadow_distance(level)
	var triangles := 0
	var surfaces := 0
	var meshes := 0
	for item: Dictionary in instances:
		if not bool(item["shadow"]):
			continue
		var box: AABB = item["aabb"]
		var closest := Vector3(
			clampf(centre.x, box.position.x, box.end.x),
			clampf(centre.y, box.position.y, box.end.y),
			clampf(centre.z, box.position.z, box.end.z)
		)
		if closest.distance_to(centre) > distance:
			continue
		meshes += 1
		triangles += int(item["triangles"])
		surfaces += int(item["surfaces"])
	return {"name": view["name"], "triangles": triangles, "surfaces": surfaces, "meshes": meshes}


func _box_in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for plane: Plane in planes:
		var outside := true
		for index: int in range(8):
			var point := box.get_endpoint(index)
			if plane.distance_to(point) < 0.0:
				outside = false
				break
		if outside:
			return false
	return true


func _triangles(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		var array_mesh := mesh as ArrayMesh
		var total := 0
		for surface: int in range(array_mesh.get_surface_count()):
			var indices := array_mesh.surface_get_array_index_len(surface)
			if indices > 0:
				total += indices / 3
			else:
				total += array_mesh.surface_get_array_len(surface) / 3
		return total
	return mesh.get_faces().size() / 3


## Rough GPU memory of the vertex and index buffers: 36 bytes per vertex and
## 4 bytes per index. Textures are not included.
func _bytes(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		var array_mesh := mesh as ArrayMesh
		var total := 0
		for surface: int in range(array_mesh.get_surface_count()):
			var vertices := array_mesh.surface_get_array_len(surface)
			var indices := array_mesh.surface_get_array_index_len(surface)
			total += vertices * 36 + maxi(indices, vertices / 3) * 4
		return total
	return 0


## Upper bound of the texture memory of the unique materials: 4 bytes per
## pixel and a third more for mipmaps. An ETC2/ASTC texture on the phone is
## smaller, so this number is on the safe side. It is an estimate, not a GPU
## reading.
func _texture_bytes(materials: Dictionary) -> int:
	var seen := {}
	var total := 0
	for material: Material in materials.values():
		for texture: Texture2D in _material_textures(material):
			if texture == null:
				continue
			var rid := texture.get_rid()
			if seen.has(rid):
				continue
			seen[rid] = true
			total += int(float(texture.get_width() * texture.get_height()) * 4.0 * 1.33)
	return total


func _material_textures(material: Material) -> Array[Texture2D]:
	var textures: Array[Texture2D] = []
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		for texture: Texture2D in [
			base.albedo_texture,
			base.normal_texture,
			base.metallic_texture,
			base.roughness_texture,
			base.ao_texture,
			base.emission_texture,
			base.heightmap_texture,
		]:
			if texture != null:
				textures.append(texture)
	elif material is ShaderMaterial:
		var shader_material := material as ShaderMaterial
		if shader_material.shader == null:
			return textures
		for uniform: Dictionary in shader_material.shader.get_shader_uniform_list():
			if int(uniform.get("type", 0)) != TYPE_OBJECT:
				continue
			var value: Variant = shader_material.get_shader_parameter(uniform["name"])
			if value is Texture2D:
				textures.append(value as Texture2D)
	return textures


func _zone_of(box: AABB) -> String:
	var centre := box.get_center()
	var zone := "Diğer"
	if absf(centre.x) > WorldLayout.MOUNTAIN_X or centre.z < WorldLayout.MOUNTAIN_Z:
		zone = "Dağ"
	elif centre.z >= WorldLayout.SEA_Z:
		zone = "Deniz"
	elif centre.z >= WorldLayout.BEACH_Z.x:
		zone = "Plaj"
	elif centre.z >= WorldLayout.FOREST_Z.x:
		zone = "Orman"
	elif centre.z >= WorldLayout.SUBURB_Z.x:
		zone = "Müstakil"
	elif centre.z >= WorldLayout.CITY_Z.x - 100.0:
		zone = "Şehir"
	return zone


func _is_npc(node: Node) -> bool:
	var current: Node = node
	while current != null:
		if current is NpcCharacter or current.name == "NpcPopulation":
			return true
		current = current.get_parent()
	return false


func _count_nodes(node: Node) -> int:
	var total := 1
	for child: Node in node.get_children():
		total += _count_nodes(child)
	return total


func _count_bodies(node: Node) -> int:
	var total := 1 if node is CollisionObject3D else 0
	for child: Node in node.get_children():
		total += _count_bodies(child)
	return total


func _write(reports: Array[Dictionary]) -> void:
	var text := "# World statistics\n\n"
	text += "Generated by `tools/world_stats.gd` (headless, Godot 4.7.2, no GPU).\n"
	text += "Do not edit by hand. Run:\n\n"
	text += "```bash\ngodot --headless --path . tools/world_stats.tscn\n```\n\n"
	text += "The numbers are counted on the built scene tree. Triangles are real\n"
	text += "triangles, draw calls are the surface count of the visible meshes (one\n"
	text += "surface is one draw call). The main view and the shadow pass are listed\n"
	text += "apart. Fill rate, overdraw, texture memory and the real frame time are\n"
	text += "not measurable without a GPU.\n\n"
	for report: Dictionary in reports:
		text += "## Quality %s\n\n" % report["name"]
		var build_seconds: float = report["build_seconds"]
		var runs: Array = report.get("build_runs", [build_seconds])
		var run_text := ""
		if runs.size() > 1:
			var parts: Array[String] = []
			for value: Variant in runs:
				parts.append("%.2f" % float(value))
			run_text = ", runs %s" % ", ".join(parts)
		text += (
			"Build: **%.2f s**%s, %d nodes, %d physics bodies.\n\n"
			% [build_seconds, run_text, report["nodes"], report["bodies"]]
		)
		text += "| Zone | Meshes | Triangles | Surfaces | Materials | Mesh MB |\n"
		text += "|---|---:|---:|---:|---:|---:|\n"
		var zones: Dictionary = report["zones"]
		for zone: String in ZONE_ORDER:
			if not zones.has(zone):
				continue
			var row: Dictionary = zones[zone]
			text += (
				"| %s | %d | %d | %d | %d | %.1f |\n"
				% [
					zone,
					row["meshes"],
					row["triangles"],
					row["surfaces"],
					(row["materials"] as Dictionary).size(),
					float(row["bytes"]) / 1_048_576.0,
				]
			)
		var totals: Dictionary = report["totals"]
		text += (
			"| **Total** | **%d** | **%d** | **%d** | **%d** | **%.1f** |\n\n"
			% [
				totals["meshes"],
				totals["triangles"],
				totals["surfaces"],
				report["materials"],
				float(totals["bytes"]) / 1_048_576.0,
			]
		)
		var npc: Dictionary = report["npc"]
		var counts: Dictionary = report.get("npc_count", {})
		var people := int(counts.get("walkers", 0)) + int(counts.get("tenants", 0))
		text += (
			"NPC crowd: %d people, %d meshes, %d triangles, %d surfaces.\n\n"
			% [people, npc["meshes"], npc["triangles"], npc["surfaces"]]
		)
		if people > 0:
			text += (
				"Per person: %.0f meshes, %.0f triangles, %.1f draw calls.\n\n"
				% [
					float(npc["meshes"]) / float(people),
					float(npc["triangles"]) / float(people),
					float(npc["surfaces"]) / float(people),
				]
			)
		text += "| Camera place | Meshes in view | Triangles in view | Draw calls |\n"
		text += "|---|---:|---:|---:|\n"
		for view: Dictionary in report["views"]:
			var note := " (distance fallback)" if bool(view["fallback"]) else ""
			text += (
				"| %s%s | %d | %d | %d |\n"
				% [view["name"], note, view["meshes"], view["triangles"], view["surfaces"]]
			)
		text += "\nShadow pass, same places (the sun draws these again):\n\n"
		text += "| Camera place | Shadow casters | Triangles | Draw calls |\n"
		text += "|---|---:|---:|---:|\n"
		for row: Dictionary in report["shadows"]:
			text += (
				"| %s | %d | %d | %d |\n"
				% [row["name"], row["meshes"], row["triangles"], row["surfaces"]]
			)
		text += "\n"
		var timings: Dictionary = report["timings"]
		if not timings.is_empty():
			text += "Setup time by phase (seconds): "
			var parts: Array[String] = []
			for key: String in timings.keys():
				parts.append("%s %.2f" % [key, float(timings[key])])
			text += ", ".join(parts) + ".\n\n"
	text += "## Phone budget (LOW)\n\n"
	text += "| Item | Budget |\n|---|---:|\n"
	text += "| Triangles in the visible frame | %d |\n" % BUDGET_TRIANGLES
	text += "| Draw calls in the visible frame | %d |\n" % BUDGET_DRAW_CALLS
	text += (
		"| World build (average of 3, +20 %%) | %.1f s |\n\n"
		% (BUDGET_BUILD_SECONDS * BUILD_TOLERANCE)
	)
	text += _budget_table(reports)
	text += "## Memory estimate per quality\n\n"
	text += "Upper bound: mesh buffers counted from the surfaces, textures as\n"
	text += "4 bytes per pixel plus a third for mipmaps. A phone texture is ETC2/ASTC\n"
	text += "compressed and smaller, so treat the total as a ceiling, not a reading.\n\n"
	text += "| Level | Mesh MB | Texture MB | Total MB | LOW target 1 GB |\n"
	text += "|---|---:|---:|---:|---|\n"
	for report: Dictionary in reports:
		var mesh_mb := float(report["totals"]["bytes"]) / 1_048_576.0
		var texture_mb := float(report["texture_bytes"]) / 1_048_576.0
		var total_mb := mesh_mb + texture_mb
		var fits := "within" if total_mb <= float(BUDGET_MEMORY_MB) else "over"
		text += (
			"| %s | %.1f | %.1f | %.1f | %s |\n"
			% [report["name"], mesh_mb, texture_mb, total_mb, fits]
		)
	text += "\n"
	var file := FileAccess.open(STATS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("world_stats: cannot write %s" % STATS_PATH)
		return
	file.store_string(text)
	print("world_stats: wrote %s" % STATS_PATH)


func _budget_table(reports: Array[Dictionary]) -> String:
	var text := "| Level | Worst triangles | Worst draw calls | Build s | Result |\n"
	text += "|---|---:|---:|---:|---|\n"
	for report: Dictionary in reports:
		var worst := _worst_frame(report)
		var worst_triangles: int = worst[0]
		var worst_draws: int = worst[1]
		var level: int = report["level"]
		var passes := (
			level != WorldDetail.Level.LOW
			or (
				worst_triangles <= BUDGET_TRIANGLES
				and worst_draws <= BUDGET_DRAW_CALLS
				and float(report["build_seconds"]) <= BUDGET_BUILD_SECONDS * BUILD_TOLERANCE
			)
		)
		text += (
			"| %s | %d | %d | %.2f | %s |\n"
			% [
				report["name"],
				worst_triangles,
				worst_draws,
				report["build_seconds"],
				"within budget" if passes else "over budget",
			]
		)
	return text + "\n"


func _check(reports: Array[Dictionary]) -> bool:
	var failed := false
	for report: Dictionary in reports:
		if int(report["level"]) != WorldDetail.Level.LOW:
			continue
		var worst := _worst_frame(report)
		var worst_triangles: int = worst[0]
		var worst_draws: int = worst[1]
		failed = _gate("triangles", worst_triangles, BUDGET_TRIANGLES) or failed
		failed = _gate("draw calls", worst_draws, BUDGET_DRAW_CALLS) or failed
		failed = _gate_seconds(report) or failed
		var memory_mb := (
			(float(report["totals"]["bytes"]) + float(report["texture_bytes"])) / 1_048_576.0
		)
		print("world_stats: memory estimate %.1f MB (target %d MB)" % [memory_mb, BUDGET_MEMORY_MB])
	return failed


## The build time gate: the average of the LOW runs against the 20 % window.
func _gate_seconds(report: Dictionary) -> bool:
	var limit := BUDGET_BUILD_SECONDS * BUILD_TOLERANCE
	var average := float(report["build_seconds"])
	if average <= limit:
		print("world_stats: build average %.2f s within %.2f s" % [average, limit])
		return false
	printerr("world_stats: build average %.2f s over budget %.2f s" % [average, limit])
	return true


## Triangles and draw calls of the main view and the shadow pass together, for
## the most expensive of the three camera places. Returns [triangles, draws].
func _worst_frame(report: Dictionary) -> Array[int]:
	var worst_triangles := 0
	var worst_draws := 0
	var views: Array = report["views"]
	var shadows: Array = report["shadows"]
	for index: int in range(views.size()):
		var view: Dictionary = views[index]
		var shadow: Dictionary = shadows[index]
		worst_triangles = maxi(worst_triangles, int(view["triangles"]) + int(shadow["triangles"]))
		worst_draws = maxi(worst_draws, int(view["surfaces"]) + int(shadow["surfaces"]))
	return [worst_triangles, worst_draws]


func _gate(name: String, value: int, budget: int) -> bool:
	if value <= budget:
		print("world_stats: %s %d within %d" % [name, value, budget])
		return false
	printerr("world_stats: %s %d over budget %d" % [name, value, budget])
	return true
