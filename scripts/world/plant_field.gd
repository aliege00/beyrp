class_name PlantField
extends RefCounted
## Many small ground plants, drawn with [MultiMesh].
##
## One plant is two crossed cards, four triangles, whatever the texture. The
## plants are grouped into 160 m cells and each cell becomes one
## [MultiMeshInstance3D], so the forest floor costs a handful of draw calls
## instead of tens of thousands of nodes.
##
## The cells are named `Batch_plants_X_Z` on purpose: `tools/bake_world.gd`
## sends every `Batch_*` node into the chunk scene of its own 120 m cell, so the
## baked world culls the plants with the same distance test as the rest of the
## map, and [WorldBuilder] gives them the same visibility range.

const CELL_METERS: float = 160.0
## Two crossed quads: four triangles per plant.
const TRIANGLES_PER_PLANT: int = 4

var _material: StandardMaterial3D
var _cells: Dictionary = {}


func _init(material: StandardMaterial3D) -> void:
	_material = material


## Adds one plant. [param height] and [param width] are in metres.
func add(base: Vector3, height: float, width: float, yaw: float) -> void:
	var key := Vector2i(floori(base.x / CELL_METERS), floori(base.z / CELL_METERS))
	if not _cells.has(key):
		_cells[key] = [] as Array
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3(width, height, width))
	(_cells[key] as Array).append(Transform3D(basis, base))


func count() -> int:
	var total := 0
	for list: Array in _cells.values():
		total += list.size()
	return total


func triangles() -> int:
	return count() * TRIANGLES_PER_PLANT


## Makes one [MultiMeshInstance3D] per cell under [param parent] and returns how
## many nodes it made.
func commit(parent: Node3D) -> int:
	if _cells.is_empty():
		return 0
	var mesh := _crossed_card()
	var keys := _cells.keys()
	keys.sort()
	var made := 0
	for key: Vector2i in keys:
		var list: Array = _cells[key]
		if list.is_empty():
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = list.size()
		for index: int in range(list.size()):
			multi.set_instance_transform(index, list[index])
		var node := MultiMeshInstance3D.new()
		node.name = "Batch_plants_%d_%d" % [key.x, key.y]
		node.multimesh = multi
		node.material_override = _material
		# A plant casts no shadow: the shadow map would cost more than the plant.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
		made += 1
	_cells.clear()
	return made


## Two quads that cross at a right angle, one metre tall and one metre wide at
## the base. The normal points up on both, so a plant catches the sky light and
## does not turn black when the sun is behind it.
func _crossed_card() -> ArrayMesh:
	var vertices := PackedVector3Array(
		[
			Vector3(-0.5, 0.0, 0.0),
			Vector3(0.5, 0.0, 0.0),
			Vector3(0.5, 1.0, 0.0),
			Vector3(-0.5, 1.0, 0.0),
			Vector3(0.0, 0.0, -0.5),
			Vector3(0.0, 0.0, 0.5),
			Vector3(0.0, 1.0, 0.5),
			Vector3(0.0, 1.0, -0.5),
		]
	)
	var normals := PackedVector3Array()
	for _index: int in range(vertices.size()):
		normals.append(Vector3.UP)
	var uvs := PackedVector2Array(
		[
			Vector2(0.0, 1.0),
			Vector2(1.0, 1.0),
			Vector2(1.0, 0.0),
			Vector2(0.0, 0.0),
			Vector2(0.0, 1.0),
			Vector2(1.0, 1.0),
			Vector2(1.0, 0.0),
			Vector2(0.0, 0.0),
		]
	)
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
