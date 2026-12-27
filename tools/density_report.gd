extends Node3D
## Headless density report: cuts the map into 100 m cells, counts what stands in
## each one, and counts the density of the places the owner named: parked cars
## and walkers on a street, plants in the forest, sun beds on the beach.
##
## Run it with:
##
##   godot --headless --path . tools/density_report.tscn
##
## It builds the world twice in one process: once with
## [member WorldBuilder.density_baseline] set, which is the map before the
## meadow and the busier beach, and once as the game builds it now. That gives a
## real before and after with the same seed, not a number typed into a table.
##
## Output: `docs/world/DENSITY.md` and `docs/world/density_heatmap.png`. Nothing
## is rendered: this is a CPU pass.

const CELL: float = 100.0
const MAP_MIN: float = -800.0
const MAP_SIZE: float = 1600.0
const REPORT_PATH: String = "res://docs/world/DENSITY.md"
const HEATMAP_PATH: String = "res://docs/world/density_heatmap.png"
## The spawn area the owner asked to be full: the city plus the detached houses.
const CORE: Rect2 = Rect2(-300.0, -720.0, 600.0, 610.0)
## Three 100 m windows of the main avenue in the city centre, both sidewalks
## included. The report averages them, so one lucky or unlucky window does not
## decide the number.
const STREET_WINDOWS: Array[Rect2] = [
	Rect2(-13.0, -660.0, 26.0, 100.0),
	Rect2(-13.0, -580.0, 26.0, 100.0),
	Rect2(-13.0, -500.0, 26.0, 100.0),
]
## Street length of one window, for a per-100-m number.
const STREET_METERS: float = 100.0
## Sand the beach furniture stands on, west to east.
const SHORE_LENGTH: float = 1200.0
const TREE_IDS: Array[StringName] = [&"leaves", &"pine", &"bark", &"palm_frond", &"foliage_flat"]

var _cells: Dictionary = {}
var _parked: Array[Vector2] = []
var _people: Array[Vector2] = []


func _ready() -> void:
	var before := _measure(true)
	var after := _measure(false)
	_write(before, after)
	get_tree().quit(0)


func _measure(baseline: bool) -> Dictionary:
	_cells.clear()
	_parked.clear()
	_people.clear()
	var world := WorldBuilder.new()
	world.name = "World"
	world.build_on_ready = false
	world.use_baked = false
	world.quality = WorldDetail.Level.LOW
	world.record_density = true
	world.density_baseline = baseline
	add_child(world)
	var started := Time.get_ticks_msec()
	world.build()
	var build_seconds := float(Time.get_ticks_msec() - started) / 1000.0
	_collect(world)
	var counts := {
		"triangles": int(world.stats.get("triangles", 0)),
		"meshes": int(world.stats.get("meshes", 0)),
		"forest": (world.stats.get("forest", {}) as Dictionary).duplicate(),
		"beach": (world.stats.get("beach", {}) as Dictionary).duplicate(),
	}
	var result := {
		"cells": _cells.duplicate(true),
		"parked": _parked.duplicate(),
		"people": _people.duplicate(),
		"seconds": build_seconds,
	}
	result.merge(counts)
	remove_child(world)
	world.free()
	return result


func _collect(world: WorldBuilder) -> void:
	for box: Dictionary in world.geo.boxes:
		var pos: Vector3 = box["pos"]
		if pos.y < -0.5:
			continue
		var id: StringName = box["id"]
		if TREE_IDS.has(id):
			_add(pos, "tree")
		elif _is_structure(box):
			_add(pos, "building")
		else:
			_add(pos, "prop")
	for point: Vector2 in world.parked_cars:
		_add(Vector3(point.x, 0.0, point.y), "car")
		_parked.append(point)
	if world.npcs != null:
		for child: Node in world.npcs.get_children():
			if child is NpcCharacter:
				var npc := child as NpcCharacter
				_add(npc.global_position, "npc")
				_people.append(Vector2(npc.global_position.x, npc.global_position.z))


func _is_structure(box: Dictionary) -> bool:
	var size: Vector3 = box["size"]
	return size.y >= 2.4 and minf(size.x, size.z) >= 2.0


func _add(point: Vector3, kind: String) -> void:
	var key := _key(point)
	if not _cells.has(key):
		_cells[key] = {"building": 0, "prop": 0, "tree": 0, "car": 0, "npc": 0}
	_cells[key][kind] += 1


func _key(point: Vector3) -> Vector2i:
	return Vector2i(floori((point.x - MAP_MIN) / CELL), floori((point.z - MAP_MIN) / CELL))


func _cell_count() -> int:
	return int(MAP_SIZE / CELL)


func _cell_rect(index: Vector2i) -> Rect2:
	var origin := Vector2(MAP_MIN, MAP_MIN) + Vector2(index) * CELL
	return Rect2(origin, Vector2(CELL, CELL))


func _empty_stats(measure: Dictionary, limit: Rect2) -> Dictionary:
	var cells: Dictionary = measure["cells"]
	var total := 0
	var empty := 0
	var empties: Array[Dictionary] = []
	for gx: int in range(_cell_count()):
		for gz: int in range(_cell_count()):
			var key := Vector2i(gx, gz)
			var rect := _cell_rect(key)
			if not limit.intersects(rect):
				continue
			total += 1
			var content := 0
			if cells.has(key):
				var cell: Dictionary = cells[key]
				content = (
					int(cell["building"])
					+ int(cell["prop"])
					+ int(cell["tree"])
					+ int(cell["car"])
					+ int(cell["npc"])
				)
			# A cell is empty when it holds fewer than three things.
			if content < 3:
				empty += 1
			empties.append({"key": key, "rect": rect, "count": content})
	empties.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["count"]) == int(b["count"]):
				return (a["rect"] as Rect2).position.y < (b["rect"] as Rect2).position.y
			return int(a["count"]) < int(b["count"])
	)
	return {"total": total, "empty": empty, "empties": empties}


func _empty_percent(measure: Dictionary, limit: Rect2) -> float:
	var stats := _empty_stats(measure, limit)
	return 100.0 * float(stats["empty"]) / maxf(1.0, float(stats["total"]))


## Average number of things in a 100 m window of the avenue, both sidewalks.
func _sample_count(points: Array[Vector2]) -> float:
	var total := 0
	for window: Rect2 in STREET_WINDOWS:
		for point: Vector2 in points:
			if window.has_point(point):
				total += 1
	return float(total) / float(STREET_WINDOWS.size())


func _totals(measure: Dictionary) -> Dictionary:
	var totals := {"building": 0, "prop": 0, "tree": 0, "car": 0, "npc": 0}
	for cell: Dictionary in (measure["cells"] as Dictionary).values():
		for kind: String in totals.keys():
			totals[kind] = int(totals[kind]) + int(cell[kind])
	return totals


func _forest_plants(measure: Dictionary) -> Dictionary:
	var forest: Dictionary = measure["forest"]
	var plants := int(forest.get("plants", 0))
	var hectares := maxf(0.01, float(forest.get("hectares", 1.0)))
	return {
		"plants": plants,
		"hectares": hectares,
		"per_hectare": float(plants) / hectares,
		"trees": int(forest.get("trees", 0)),
		"meadow": int(forest.get("meadow", 0)),
		"grass": int(forest.get("grass", 0)),
		"bushes": int(forest.get("bushes", 0)),
		"ferns": int(forest.get("ferns", 0)),
	}


func _beach_rows(measure: Dictionary) -> Dictionary:
	var beach: Dictionary = measure["beach"]
	var umbrellas := int(beach.get("umbrellas", 0))
	return {
		"umbrellas": umbrellas,
		"beds": int(beach.get("beds", 0)),
		"umbrellas_per_100m": 100.0 * float(umbrellas) / SHORE_LENGTH,
		"beds_per_100m": 100.0 * float(beach.get("beds", 0)) / SHORE_LENGTH,
	}


func _write(before: Dictionary, after: Dictionary) -> void:
	var core_before := _empty_percent(before, CORE)
	var core_after := _empty_percent(after, CORE)
	var map_before := _empty_percent(before, Rect2(MAP_MIN, MAP_MIN, MAP_SIZE, MAP_SIZE))
	var map_after := _empty_percent(after, Rect2(MAP_MIN, MAP_MIN, MAP_SIZE, MAP_SIZE))
	var forest_before := _forest_plants(before)
	var forest_after := _forest_plants(after)
	var beach_before := _beach_rows(before)
	var beach_after := _beach_rows(after)
	var totals := _totals(after)
	var lines: PackedStringArray = []
	lines.append("# Map density")
	lines.append("")
	lines.append(
		(
			"Generated by `tools/density_report.gd` (headless, Godot 4.7.2, LOW quality, "
			+ "two builds in one run). Do not edit by hand. Run:"
		)
	)
	lines.append("")
	lines.append("```bash")
	lines.append("godot --headless --path . tools/density_report.tscn")
	lines.append("```")
	lines.append("")
	lines.append(
		(
			"The 1600 m map is cut into 100 m cells. Each cell counts buildings, "
			+ "props (anything under 2.4 m tall), trees, parked cars and people. A "
			+ "cell is *empty* when it holds fewer than three of them."
		)
	)
	lines.append("")
	lines.append(
		(
			"*Before* is the same build with `WorldBuilder.density_baseline` set: the "
			+ "forest keeps its old 2200 single grass tufts and the beach keeps two "
			+ "rows of sun beds every 100 m. Same seed, same process."
		)
	)
	lines.append("")
	lines.append("## Empty cells")
	lines.append("")
	lines.append("| Area | Cells | Empty before | Empty after | Goal |")
	lines.append("|---|---:|---:|---:|---:|")
	lines.append(
		(
			"| Core (city and detached houses, 600 x 610 m) | %d | %.1f %% | %.1f %% | <= 5 %% |"
			% [_empty_stats(after, CORE)["total"], core_before, core_after]
		)
	)
	lines.append(
		(
			"| Whole map | %d | %.1f %% | %.1f %% | - |"
			% [
				_empty_stats(after, Rect2(MAP_MIN, MAP_MIN, MAP_SIZE, MAP_SIZE))["total"],
				map_before,
				map_after
			]
		)
	)
	lines.append("")
	lines.append("## Streets: 100 m of the main avenue in the city centre")
	lines.append("")
	lines.append("| Thing | Before | After | Goal per 100 m |")
	lines.append("|---|---:|---:|---:|")
	lines.append(
		(
			"| Parked cars | %.1f | %.1f | 6 - 8 |"
			% [_sample_count(before["parked"]), _sample_count(after["parked"])]
		)
	)
	lines.append(
		(
			"| People | %.1f | %.1f | 5 - 8 |"
			% [_sample_count(before["people"]), _sample_count(after["people"])]
		)
	)
	lines.append("")
	lines.append(
		(
			"The sample is three 100 m x 26 m strips of the avenue between z = -660 "
			+ "and z = -400, both sidewalks, averaged. The number is a snapshot of "
			+ "the built scene: walkers move after the first frame, so a window can "
			+ "gain or lose one person."
		)
	)
	lines.append("")
	lines.append("## Forest: plants per hectare")
	lines.append("")
	lines.append("| Measure | Before | After | Goal |")
	lines.append("|---|---:|---:|---:|")
	lines.append(
		(
			"| Plants on the forest floor | %d | %d | - |"
			% [forest_before["plants"], forest_after["plants"]]
		)
	)
	lines.append(
		(
			"| Plants per hectare | %.0f | %.0f | >= 400 |"
			% [forest_before["per_hectare"], forest_after["per_hectare"]]
		)
	)
	lines.append("")
	lines.append("Plants counted on %.1f ha of forest floor:" % forest_after["hectares"])
	lines.append("")
	lines.append("| Kind | Before | After |")
	lines.append("|---|---:|---:|")
	lines.append("| Trees | %d | %d |" % [forest_before["trees"], forest_after["trees"]])
	lines.append(
		"| Grass tufts (0.6 - 1.5 m) | %d | %d |" % [forest_before["grass"], forest_after["grass"]]
	)
	lines.append(
		(
			"| Meadow plants (MultiMesh) | %d | %d |"
			% [forest_before["meadow"], forest_after["meadow"]]
		)
	)
	lines.append("| Bushes | %d | %d |" % [forest_before["bushes"], forest_after["bushes"]])
	lines.append("| Ferns | %d | %d |" % [forest_before["ferns"], forest_after["ferns"]])
	lines.append("")
	lines.append("## Beach furniture")
	lines.append("")
	lines.append("| Thing | Before | After | Per 100 m after |")
	lines.append("|---|---:|---:|---:|")
	lines.append(
		(
			"| Parasols | %d | %d | %.1f |"
			% [
				beach_before["umbrellas"],
				beach_after["umbrellas"],
				beach_after["umbrellas_per_100m"]
			]
		)
	)
	lines.append(
		(
			"| Sun beds | %d | %d | %.1f |"
			% [beach_before["beds"], beach_after["beds"], beach_after["beds_per_100m"]]
		)
	)
	lines.append("")
	lines.append("## Totals after the build")
	lines.append("")
	lines.append(
		(
			(
				"**%d** buildings, **%d** props, **%d** trees, **%d** parked cars and "
				+ "**%d** people."
			)
			% [totals["building"], totals["prop"], totals["tree"], totals["car"], totals["npc"]]
		)
	)
	lines.append("")
	lines.append("## The twenty emptiest cells in the core (after)")
	lines.append("")
	lines.append("| Cell (x, z) | Contents |")
	lines.append("|---|---:|")
	var core := _empty_stats(after, CORE)
	for entry: Dictionary in (core["empties"] as Array[Dictionary]).slice(0, 20):
		var rect: Rect2 = entry["rect"]
		lines.append(
			"| (%.0f, %.0f) | %d |" % [rect.position.x, rect.position.y, int(entry["count"])]
		)
	lines.append("")
	lines.append("## Streets")
	lines.append("")
	lines.append(
		(
			(
				"The city streets are %.0f m apart in both directions; the suburb street "
				+ "crosses the map east to west."
			)
			% (WorldLayout.CITY_STREETS_X[1] - WorldLayout.CITY_STREETS_X[0])
		)
	)
	lines.append("")
	lines.append("![Density heat map](density_heatmap.png)")
	lines.append("")
	lines.append(
		(
			"The heat map is a 16 x 16 grid, one square per 100 m cell, north at the "
			+ "top. Darker means more content; the light squares are near empty."
		)
	)
	lines.append("")
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file == null:
		push_error("density_report: cannot write %s" % REPORT_PATH)
		return
	file.store_string("\n".join(lines))
	file.close()
	_write_heatmap(after)
	print(
		(
			(
				"density_report: core %.1f %% -> %.1f %%, map %.1f %% -> %.1f %%, "
				+ "forest %.0f -> %.0f plants/ha, beach %d -> %d parasols, street cars %.1f -> %.1f, "
				+ "people %.1f -> %.1f, build %.2f / %.2f s"
			)
			% [
				core_before,
				core_after,
				map_before,
				map_after,
				forest_before["per_hectare"],
				forest_after["per_hectare"],
				beach_before["umbrellas"],
				beach_after["umbrellas"],
				_sample_count(before["parked"]),
				_sample_count(after["parked"]),
				_sample_count(before["people"]),
				_sample_count(after["people"]),
				float(before["seconds"]),
				float(after["seconds"]),
			]
		)
	)


func _write_heatmap(measure: Dictionary) -> void:
	var cells: Dictionary = measure["cells"]
	var count := _cell_count()
	var scale_px := 24
	var image := Image.create(count * scale_px, count * scale_px, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.96, 0.95, 0.92))
	for gx: int in range(count):
		for gz: int in range(count):
			var content := 0
			if cells.has(Vector2i(gx, gz)):
				var cell: Dictionary = cells[Vector2i(gx, gz)]
				for kind: String in cell.keys():
					content += int(cell[kind])
			var value := float(mini(content, 80)) / 80.0
			var colour := Color(0.16, 0.1, 0.06).lerp(Color(0.15, 0.55, 0.35), value)
			for px: int in range(scale_px):
				for pz: int in range(scale_px):
					if px == 0 or pz == 0:
						image.set_pixel(gx * scale_px + px, gz * scale_px + pz, Color(1, 1, 1))
					else:
						image.set_pixel(gx * scale_px + px, gz * scale_px + pz, colour)
	image.save_png(ProjectSettings.globalize_path(HEATMAP_PATH))
