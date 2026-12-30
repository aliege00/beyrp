extends Node3D
## Mesh audit: is every triangle of the built world visible from the side its
## normal points to, and is the normal perpendicular to the face?
##
## Run it with:
##   godot --headless --path . tools/mesh_audit.tscn
##
## Godot keeps a triangle only when its winding is clockwise seen from the
## viewer. For an outward face that means the cross product of the triangle
## (b - a) x (c - a) points INTO the solid and the vertex normal points OUT. A
## face whose cross points the same way as its normal is culled from the side it
## should be seen from: the owner sees the inside of the box instead of a wall,
## or no wall at all. A normal that is not parallel to the face shades it wrong.
##
## The check builds the world at run time (the same builder the bake uses),
## reads every non-double-sided triangle and writes `docs/audit/MESH.md`. Exit
## code 1 when a single-sided face is inside-out or a closed surface is
## double-sided on purpose.
##
## It does not check a baked chunk: `tools/bake_world.gd --verify` proves the
## baked chunks have the same meshes as the runtime build.

const REPORT_PATH: String = "res://docs/audit/MESH.md"
## Surfaces that really are two-sided: leaf cards and the water plane.
const ALLOWED_TWO_SIDED: Array[String] = [
	"leaves", "pine", "grass_tuft", "palm_frond", "sea", "pond", "godrays"
]
## A face is correct when the winding cross and the normal point in almost
## opposite directions; the mean vertex normal of a slightly bent quad still
## lands well past this.
const GOOD_DOT: float = -0.5
## Above this the triangle clearly faces the wrong way round.
const INVERTED_DOT: float = 0.2

var _lines: PackedStringArray = []
var _failures: int = 0
var _samples: Dictionary = {}


func _ready() -> void:
	var world := WorldBuilder.new()
	world.build_on_ready = false
	world.use_baked = false
	world.quality = WorldDetail.Level.LOW
	add_child(world)
	world.build()
	var stats: Dictionary = {}
	for node: Node in world.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance == null or instance.mesh == null or _under_npcs(instance):
			continue
		_audit(instance, stats)
	_report(stats)
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()
	print("mesh_audit: %d failure(s), report in %s" % [_failures, REPORT_PATH])
	get_tree().quit(1 if _failures > 0 else 0)


func _under_npcs(node: Node) -> bool:
	var parent := node.get_parent()
	while parent != null:
		if parent.name == "NpcPopulation":
			return true
		parent = parent.get_parent()
	return false


func _audit(instance: MeshInstance3D, stats: Dictionary) -> void:
	var mesh := instance.mesh
	for surface: int in range(mesh.get_surface_count()):
		var key := _surface_key(instance, surface)
		var entry: Dictionary = stats.get(key, _empty_entry(key))
		var material := _material_of(instance, surface)
		var two_sided := _is_two_sided(material)
		if two_sided:
			entry["two_sided_surfaces"] = int(entry["two_sided_surfaces"]) + 1
		var arrays := mesh.surface_get_arrays(surface)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
			continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var raw_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		var normals := PackedVector3Array()
		if raw_normals != null:
			normals = raw_normals
		var indices := PackedInt32Array()
		var raw_indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if raw_indices != null:
			indices = raw_indices
		var count := indices.size() if indices.size() > 0 else vertices.size()
		var step := 3
		for offset: int in range(0, count - 2, step):
			var ia := indices[offset] if indices.size() > 0 else offset
			var ib := indices[offset + 1] if indices.size() > 0 else offset + 1
			var ic := indices[offset + 2] if indices.size() > 0 else offset + 2
			var a := vertices[ia]
			var b := vertices[ib]
			var c := vertices[ic]
			var cross := (b - a).cross(c - a)
			if cross.length_squared() < 0.0000000001:
				continue
			var normal := Vector3.ZERO
			if normals.size() == vertices.size():
				normal = (normals[ia] + normals[ib] + normals[ic]) / 3.0
			entry["triangles"] = int(entry["triangles"]) + 1
			if normal.length_squared() < 0.0000001:
				_bad(entry, "bad_normal", instance, (a + b + c) / 3.0, two_sided)
				continue
			var dot := cross.normalized().dot(normal.normalized())
			if dot >= INVERTED_DOT:
				_bad(entry, "inverted", instance, (a + b + c) / 3.0, two_sided)
			elif dot > GOOD_DOT:
				_bad(entry, "bad_normal", instance, (a + b + c) / 3.0, two_sided)
		stats[key] = entry


func _bad(
	entry: Dictionary, kind: String, instance: MeshInstance3D, centre: Vector3, two_sided: bool
) -> void:
	if two_sided:
		entry["two_sided_bad"] = int(entry["two_sided_bad"]) + 1
		return
	entry[kind] = int(entry[kind]) + 1
	var samples: Array = _samples.get(entry["key"], [])
	if samples.size() < 6:
		samples.append(
			"%s %s at (%.1f, %.1f, %.1f)" % [instance.name, kind, centre.x, centre.y, centre.z]
		)
		_samples[entry["key"]] = samples


func _empty_entry(key: String) -> Dictionary:
	return {
		"key": key,
		"triangles": 0,
		"inverted": 0,
		"bad_normal": 0,
		"two_sided_surfaces": 0,
		"two_sided_bad": 0,
	}


## Batch meshes share one row per material id and chunk; everything else is one
## row per mesh name.
func _surface_key(instance: MeshInstance3D, surface: int) -> String:
	var node_name := String(instance.name)
	if node_name.begins_with("Batch_"):
		# Batch_<material id>_<chunk x>_<chunk z>; the id itself can hold `_`.
		var parts := node_name.split("_")
		if parts.size() >= 4:
			return "_".join(parts.slice(1, parts.size() - 2))
	return "%s[%d]" % [node_name, surface]


func _material_of(instance: MeshInstance3D, surface: int) -> Material:
	if instance.material_override != null:
		return instance.material_override
	return instance.mesh.surface_get_material(surface)


func _is_two_sided(material: Material) -> bool:
	if material == null:
		return false
	if material is BaseMaterial3D:
		return (material as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		return shader != null and shader.code.findn("cull_disabled") >= 0
	return false


func _allowed_two_sided(key: String) -> bool:
	var lower := key.to_lower()
	for allowed: String in ALLOWED_TWO_SIDED:
		if lower.findn(allowed) >= 0:
			return true
	return false


func _report(stats: Dictionary) -> void:
	_lines.append("# Mesh audit: winding, normals and two-sided surfaces")
	_lines.append("")
	_lines.append(
		(
			"Generated by `tools/mesh_audit.gd` (headless, Godot 4.7.2, LOW, runtime build). "
			+ "Do not edit by hand."
		)
	)
	_lines.append("")
	_lines.append(
		(
			"Godot keeps a triangle when its winding is clockwise from the viewer, so an "
			+ "outward face has its cross product pointing inward and its normal pointing "
			+ "outward. **Inverted** faces are culled from the side they should be seen from. "
			+ "**Bad normal** faces shade wrong. **Two-sided** faces are drawn from both sides "
			+ "on purpose; only leaf cards and the water may do that."
		)
	)
	_lines.append("")
	_lines.append("| Surface | Triangles | Inverted | Bad normal | Two-sided surfaces | Verdict |")
	_lines.append("|---|---:|---:|---:|---:|---|")
	var keys := stats.keys()
	keys.sort()
	var totals := {"triangles": 0, "inverted": 0, "bad_normal": 0, "two_sided_surfaces": 0}
	for key: String in keys:
		var entry: Dictionary = stats[key]
		var verdict := "ok"
		var inverted := int(entry["inverted"])
		var bad := int(entry["bad_normal"])
		var two_sided := int(entry["two_sided_surfaces"])
		if inverted > 0 or bad > 0:
			verdict = "FAIL"
			_failures += 1
		if two_sided > 0 and not _allowed_two_sided(key):
			verdict = "FAIL (two-sided)"
			_failures += 1
		for field: String in totals.keys():
			totals[field] = int(totals[field]) + int(entry[field])
		_lines.append(
			(
				"| %s | %d | %d | %d | %d | %s |"
				% [key, entry["triangles"], inverted, bad, two_sided, verdict]
			)
		)
	(
		_lines
		. append(
			(
				"| **total** | %d | %d | %d | %d | %s |"
				% [
					totals["triangles"],
					totals["inverted"],
					totals["bad_normal"],
					totals["two_sided_surfaces"],
					"FAIL" if _failures > 0 else "ok",
				]
			)
		)
	)
	_lines.append("")
	if _failures > 0:
		_lines.append("## Faces to fix")
		_lines.append("")
		for key: String in keys:
			if not _samples.has(key):
				continue
			_lines.append("### %s" % key)
			_lines.append("")
			for sample: String in _samples[key]:
				_lines.append("- %s" % sample)
			_lines.append("")
	else:
		_lines.append("Every single-sided face faces the way its normal points.")
		_lines.append("")
	_lines.append("## What this does not cover")
	_lines.append("")
	_lines.append(
		(
			"- A face that is missing altogether, a hole in a wall or a roof. "
			+ "The roof check covers the roof count."
		)
	)
	_lines.append("- Skinned character and vehicle meshes: they are not part of the world batch.")
	_lines.append("- What the picture looks like; a shot is the proof for that.")
