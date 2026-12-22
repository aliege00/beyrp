class_name CityBlock
extends Node3D
## Builds one drivable city block from a [GridMap].
##
## Phase 1 uses three placeholder tiles (road, sidewalk, building) so the block
## runs before the Kenney City Kit is downloaded. When the kit is in
## `assets/kenney/city_roads/`, replace [_build_library] with a saved
## [MeshLibrary] and assign it in the scene; nothing else has to change.
##
## The road and sidewalk tiles have no mesh now: their collision stays, but the
## visible surface comes from the blended ground shader (Terrain and RoadSurface
## in `city_block.tscn`), so asphalt and paving follow the zone map instead of
## a 4 m grid. Only the buildings are still boxes.

const ROAD: int = 0
const SIDEWALK: int = 1
const BUILDING: int = 2

@export var cell_size_m: float = 4.0
@export var half_cells: int = 6

@onready var _grid: GridMap = $RoadGrid


func _ready() -> void:
	_grid.cell_size = Vector3(cell_size_m, cell_size_m, cell_size_m)
	_grid.mesh_library = _build_library()
	_fill_cells()


func _build_library() -> MeshLibrary:
	var library := MeshLibrary.new()
	var tile := Vector2(cell_size_m, cell_size_m)

	# Road and sidewalk are collision only: the shader draws their surface.
	library.create_item(ROAD)
	library.set_item_name(ROAD, "road")
	var road_offset := Transform3D(Basis(), Vector3(0.0, -0.1, 0.0))
	library.set_item_shapes(ROAD, [[_box_shape(tile, 0.2), road_offset]])

	library.create_item(SIDEWALK)
	library.set_item_name(SIDEWALK, "sidewalk")
	library.set_item_shapes(SIDEWALK, [[_box_shape(tile, 0.3), Transform3D()]])

	library.create_item(BUILDING)
	library.set_item_name(BUILDING, "building")
	var building_offset := Transform3D(Basis(), Vector3(0.0, 6.0, 0.0))
	library.set_item_mesh(BUILDING, _box_mesh(tile, 12.0, Color(0.62, 0.58, 0.5)))
	library.set_item_mesh_transform(BUILDING, building_offset)
	library.set_item_shapes(BUILDING, [[_box_shape(tile, 12.0), building_offset]])
	return library


func _fill_cells() -> void:
	for x: int in range(-half_cells, half_cells + 1):
		for z: int in range(-half_cells, half_cells + 1):
			_grid.set_cell_item(Vector3i(x, 0, z), _item_for_cell(x, z))


## Layout: a two-cell-wide road ring, one sidewalk ring, buildings in the middle.
func _item_for_cell(x: int, z: int) -> int:
	var edge: int = maxi(absi(x), absi(z))
	if edge >= half_cells - 1:
		return ROAD
	if edge == half_cells - 2:
		return SIDEWALK
	return BUILDING


func _box_mesh(tile: Vector2, height: float, color: Color) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(tile.x, height, tile.y)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mesh.material = material
	return mesh


func _box_shape(tile: Vector2, height: float) -> BoxShape3D:
	var shape := BoxShape3D.new()
	shape.size = Vector3(tile.x, height, tile.y)
	return shape
