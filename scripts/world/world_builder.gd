class_name WorldBuilder
extends Node3D
## Builds the whole world map at run time: ground, sea, roads, the three land
## zones, the mountain ring and the street furniture.
##
## The map is 1200 m square and follows [WorldLayout] on the Z axis:
## city (north), detached houses, forest, beach and sea (south). Mountains
## close the map on the west, north and east sides.
##
## The geometry is built once in [method _ready] and batched by [WorldGeo], so
## the scene file stays small and the draw calls stay low. The player can walk
## into every tower, apartment, house, kiosk and toilet.

const TERRAIN_LAYERS: GroundLayers = preload("res://resources/ground_terrain.tres")
const ZONE_MAP: Texture2D = preload("res://assets/textures/zones/world_zones.png")
const WATER_SHADER: Shader = preload("res://assets/shaders/water.gdshader")
const DIRT: StringName = &"dirt"

## Set false to build the map outside the game, for example in a probe scene.
@export var build_on_ready: bool = true
## Fixed so the same seed always gives the same map.
@export var map_seed: int = 20261223

var materials: WorldMaterials
var geo: WorldGeo
var nature: NatureKit
var stats: Dictionary = {}

var _front_body: StaticBody3D


func _ready() -> void:
	if build_on_ready:
		build()


## Builds everything and returns the counts for the debug panel.
func build() -> Dictionary:
	materials = WorldMaterials.new()
	geo = WorldGeo.new(materials)
	nature = NatureKit.new(geo, map_seed)
	stats = {"triangles": 0, "meshes": 0, "city": {}, "suburb": {}, "forest": {}, "beach": {}}
	_sky()
	_terrain()
	_sea()
	_roads()
	var road_tris := geo.triangle_count()
	var city := CityBuilder.new(geo, self)
	stats["city"] = city.build(WorldLayout.city_blocks())
	var city_tris := geo.triangle_count() - road_tris
	var suburb := SuburbBuilder.new(geo, self, nature)
	stats["suburb"] = suburb.build()
	var suburb_tris := geo.triangle_count() - road_tris - city_tris
	var forest := ForestBuilder.new(geo, self, nature)
	stats["forest"] = forest.build()
	var forest_tris := geo.triangle_count() - road_tris - city_tris - suburb_tris
	var beach := BeachBuilder.new(geo, self, nature)
	stats["beach"] = beach.build()
	var beach_tris := geo.triangle_count() - road_tris - city_tris - suburb_tris - forest_tris
	_mountains()
	_street_furniture()
	var rest := (
		geo.triangle_count() - road_tris - city_tris - suburb_tris - forest_tris - beach_tris
	)
	print(
		(
			"World triangles: roads %d, city %d, suburb %d, forest %d, beach %d, rest %d"
			% [road_tris, city_tris, suburb_tris, forest_tris, beach_tris, rest]
		)
	)
	stats["triangles"] = geo.triangle_count()
	stats["meshes"] = geo.commit(self)
	print(
		(
			"World: %d triangles, %d batched meshes, city %s, suburb %s, forest %s, beach %s"
			% [
				stats["triangles"],
				stats["meshes"],
				stats["city"],
				stats["suburb"],
				stats["forest"],
				stats["beach"]
			]
		)
	)
	return stats


## Sunrise light, a procedural sky and light fog that hides the far edge.
func _sky() -> void:
	var light := DirectionalLight3D.new()
	light.name = "Sun"
	light.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	light.light_energy = 1.15
	light.light_color = Color(1.0, 0.95, 0.87)
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 140.0
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(light)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.29, 0.48, 0.72)
	sky_material.sky_horizon_color = Color(0.76, 0.82, 0.86)
	sky_material.ground_bottom_color = Color(0.2, 0.21, 0.18)
	sky_material.ground_horizon_color = Color(0.66, 0.68, 0.62)
	sky_material.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.0
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.76, 0.81, 0.85)
	environment.fog_density = 0.0011
	environment.fog_sky_affect = 0.2
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)


## The ground: one blended patch over the whole map, plus the collision box.
func _terrain() -> void:
	var terrain := GroundPatch.new()
	terrain.name = "Terrain"
	terrain.mesh = _flat_mesh(Rect2(-600.0, -600.0, 1200.0, 1070.0), 0.0)
	terrain.ground_layers = TERRAIN_LAYERS
	terrain.zone_map = ZONE_MAP
	terrain.world_origin = Vector2(-600.0, -600.0)
	terrain.world_extent = 1200.0
	terrain.tile_meters = 6.0
	terrain.edge_warp_meters = 6.0
	terrain.height_sharpness = 0.7
	terrain.macro_strength = 0.16
	add_child(terrain)
	_front_body = StaticBody3D.new()
	_front_body.name = "GroundCollision"
	add_child(_front_body)
	_add_box_shape(_front_body, Vector3(0.0, -0.4, -65.0), Vector3(1200.0, 0.8, 1070.0))
	# Boundary walls: the mountains block the land sides, these block the edges
	# of the sea and the gaps between the ridges.
	_add_box_shape(_front_body, Vector3(0.0, 5.0, -598.0), Vector3(1200.0, 12.0, 2.0))
	_add_box_shape(_front_body, Vector3(-598.0, 5.0, 0.0), Vector3(2.0, 12.0, 1200.0))
	_add_box_shape(_front_body, Vector3(598.0, 5.0, 0.0), Vector3(2.0, 12.0, 1200.0))
	_add_box_shape(_front_body, Vector3(0.0, 5.0, 598.0), Vector3(1200.0, 12.0, 2.0))


## The sea: sloped sand, deep sand floor, water surface and a swim volume.
func _sea() -> void:
	var shore := WorldLayout.SEA_Z
	# Sand slope from the beach into the water.
	geo.add_quad(
		"sand",
		Vector3(-600.0, 0.0, shore - 6.0),
		Vector3(600.0, 0.0, shore - 6.0),
		Vector3(600.0, -1.7, shore + 20.0),
		Vector3(-600.0, -1.7, shore + 20.0),
		5.0
	)
	geo.add_floor("sand", Vector3(0.0, -1.72, 540.0), Vector2(1200.0, 130.0), 0.0, 5.0)
	var sea_body := StaticBody3D.new()
	sea_body.name = "SeaCollision"
	add_child(sea_body)
	_add_box_shape(sea_body, Vector3(0.0, -2.4, 545.0), Vector3(1200.0, 0.8, 140.0))
	var ramp := BuildingKit.new(geo, sea_body)
	ramp.collide_ramp(Vector3(0.0, -0.85, shore + 7.0), Vector3(1200.0, 0.4, 26.4), 0.0, -4.6)
	# Water surface.
	var water := MeshInstance3D.new()
	water.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1200.0, 150.0)
	water.mesh = plane
	water.position = Vector3(0.0, 0.06, 545.0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("shore_z", shore)
	water.material_override = material
	add_child(water)
	# Swim volume: the player floats when inside it.
	var water_area := Area3D.new()
	water_area.name = "SwimZone"
	water_area.add_to_group("water")
	var shape := BoxShape3D.new()
	shape.size = Vector3(1180.0, 4.0, 140.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	water_area.add_child(collision)
	water_area.position = Vector3(0.0, -0.5, 545.0)
	add_child(water_area)


## Every road, sidewalk, crossing and the forest trail.
func _roads() -> void:
	# Main avenue from the north edge to the promenade.
	_road(Vector2(0.0, -600.0), Vector2(0.0, 336.0), WorldLayout.ROAD_HALF, 0.055)
	# City grid.
	for x: float in WorldLayout.CITY_STREETS_X:
		_road(Vector2(x, -600.0), Vector2(x, WorldLayout.CITY_Z.y), WorldLayout.ROAD_HALF, 0.05)
	for z: float in WorldLayout.CITY_STREETS_Z:
		_road(Vector2(-360.0, z), Vector2(360.0, z), WorldLayout.ROAD_HALF, 0.048)
	# Suburb street.
	_road(
		Vector2(-470.0, WorldLayout.SUBURB_STREET_Z),
		Vector2(470.0, WorldLayout.SUBURB_STREET_Z),
		7.0,
		0.05
	)
	# Promenade access and parking.
	_road(Vector2(-470.0, 330.0), Vector2(470.0, 330.0), 7.0, 0.05)
	_sidewalks()
	_markings()
	_trail()
	_parking_lot(Vector2(-430.0, 336.0))


func _road(from: Vector2, to: Vector2, half_width: float, y: float) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 1.0:
		return
	var yaw := atan2(delta.x, delta.y)
	geo.add_floor(
		"asphalt",
		Vector3((from.x + to.x) * 0.5, y, (from.y + to.y) * 0.5),
		Vector2(half_width * 2.0, length),
		yaw,
		4.0
	)
	# Concrete kerbs on both sides, so the road edge reads as a step.
	for side: int in [-1, 1]:
		var offset := Vector2(cos(yaw), -sin(yaw)) * (half_width + 0.2) * float(side)
		geo.add_box(
			"sidewalk",
			Vector3((from.x + to.x) * 0.5 + offset.x, y + 0.06, (from.y + to.y) * 0.5 + offset.y),
			Vector3(0.4, 0.16, length),
			yaw,
			2.0
		)


func _sidewalks() -> void:
	var walk := WorldLayout.SIDEWALK_WIDTH
	var road := WorldLayout.ROAD_HALF
	for x: float in WorldLayout.CITY_STREETS_X:
		geo.add_floor(
			"sidewalk", Vector3(x + road + walk * 0.5, 0.1, -440.0), Vector2(walk, 320.0), 0.0, 2.0
		)
		geo.add_floor(
			"sidewalk", Vector3(x - road - walk * 0.5, 0.1, -440.0), Vector2(walk, 320.0), 0.0, 2.0
		)
	for z: float in WorldLayout.CITY_STREETS_Z:
		geo.add_floor(
			"sidewalk", Vector3(0.0, 0.1, z + road + walk * 0.5), Vector2(720.0, walk), 0.0, 2.0
		)
		geo.add_floor(
			"sidewalk", Vector3(0.0, 0.1, z - road - walk * 0.5), Vector2(720.0, walk), 0.0, 2.0
		)
	# Walking strips along the main avenue south of the city.
	for side: int in [-1, 1]:
		geo.add_floor(
			"sidewalk",
			Vector3((road + walk * 0.5) * float(side), 0.1, -10.0),
			Vector2(walk, 660.0),
			0.0,
			2.0
		)
	# Suburb street verges.
	for side: int in [-1, 1]:
		geo.add_floor(
			"gravel",
			Vector3(0.0, 0.08, WorldLayout.SUBURB_STREET_Z + 10.0 * float(side)),
			Vector2(940.0, 6.0),
			0.0,
			3.0
		)


## Dashed centre line, crossings at the city intersections and stop lines.
func _markings() -> void:
	for z: float in range(-590, 330, 12):
		var skip := false
		for street: float in WorldLayout.CITY_STREETS_Z:
			if absf(z - street) < 12.0:
				skip = true
		if skip:
			continue
		geo.add_floor("road_paint", Vector3(0.0, 0.062, float(z)), Vector2(0.24, 5.0), 0.0, 1.0)
	for x: float in WorldLayout.CITY_STREETS_X:
		for z: float in WorldLayout.CITY_STREETS_Z:
			for stripe: int in range(5):
				var offset := -6.4 + float(stripe) * 3.2
				geo.add_floor(
					"road_paint",
					Vector3(x + offset, 0.064, z + WorldLayout.ROAD_HALF + 2.4),
					Vector2(1.6, 4.0),
					0.0,
					1.0
				)
				geo.add_floor(
					"road_paint",
					Vector3(x + WorldLayout.ROAD_HALF + 2.4, 0.064, z + offset),
					Vector2(4.0, 1.6),
					0.0,
					1.0
				)
	# Stop line at the beach access road.
	geo.add_floor("road_paint", Vector3(0.0, 0.062, 320.0), Vector2(16.0, 0.4), 0.0, 1.0)


## Gravel trail through the forest, plus a few stepping stones.
func _trail() -> void:
	var z := WorldLayout.FOREST_Z.x
	while z < WorldLayout.BEACH_START_Z:
		var next_z := z + 6.0
		var x0 := WorldLayout.trail_x(z)
		var x1 := WorldLayout.trail_x(next_z)
		var centre := Vector3((x0 + x1) * 0.5, 0.05, (z + next_z) * 0.5)
		var delta := Vector2(x1 - x0, 6.0)
		geo.add_floor(
			"gravel", centre, Vector2(5.0, delta.length() + 0.2), atan2(delta.x, delta.y), 3.0
		)
		z = next_z
	# Trail markers at both ends.
	geo.add_box(
		"wood_dark",
		Vector3(WorldLayout.trail_x(WorldLayout.FOREST_Z.x), 1.2, WorldLayout.FOREST_Z.x),
		Vector3(0.14, 2.4, 0.14)
	)
	geo.add_box(
		"wood",
		Vector3(WorldLayout.trail_x(WorldLayout.FOREST_Z.x), 2.3, WorldLayout.FOREST_Z.x),
		Vector3(1.4, 0.4, 0.06)
	)


func _parking_lot(centre: Vector2) -> void:
	geo.add_floor("asphalt", Vector3(centre.x, 0.06, centre.y), Vector2(90.0, 26.0), 0.0, 4.0)
	for index: int in range(12):
		var x := centre.x - 38.0 + float(index) * 7.0
		geo.add_floor("road_paint", Vector3(x, 0.066, centre.y), Vector2(0.18, 5.0), 0.0, 1.0)
		geo.add_box("metal_dark", Vector3(x, 0.5, centre.y + 6.0), Vector3(0.1, 1.0, 0.1))


## Lamps, bins, benches, traffic lights and bus stops along the roads.
func _street_furniture() -> void:
	# Lamps down the main avenue.
	for index: int in range(28):
		var z := -580.0 + float(index) * 34.0
		var x := 11.0 if index % 2 == 0 else -11.0
		_lamp_post(Vector3(x, 0.1, z))
	# Lamps and bins along the city streets.
	for x: float in WorldLayout.CITY_STREETS_X:
		for index: int in range(4):
			var z := -540.0 + float(index) * 80.0
			_lamp_post(Vector3(x + 10.5, 0.1, z))
			if index % 2 == 1:
				_bin(Vector3(x - 10.5, 0.1, z + 6.0))
	# Traffic lights at the four central crossings.
	for corner: Vector2 in [
		Vector2(10.5, -470.5), Vector2(-10.5, -470.5), Vector2(10.5, -289.5), Vector2(-10.5, -289.5)
	]:
		_traffic_light(Vector3(corner.x, 0.1, corner.y))
	# Bus stop on the main avenue.
	_bus_stop(Vector3(13.0, 0.1, -210.0))
	# Benches and bins at the suburb street.
	for index: int in range(6):
		var x := -350.0 + float(index) * 140.0
		_bench(Vector3(x, 0.1, WorldLayout.SUBURB_STREET_Z - 9.0))
		_bin(Vector3(x + 3.0, 0.1, WorldLayout.SUBURB_STREET_Z - 9.0))
	# Fire hydrants along the avenue.
	for index: int in range(8):
		hydrant(Vector3(-12.0, 0.1, -520.0 + float(index) * 60.0))


func _lamp_post(base: Vector3) -> void:
	geo.add_box("metal_dark", base + Vector3(0.0, 0.15, 0.0), Vector3(0.4, 0.3, 0.4))
	geo.add_cylinder("metal_dark", base, 0.1, 5.2, 6, 0.08)
	geo.add_box("metal_dark", base + Vector3(0.0, 5.2, 0.0), Vector3(0.9, 0.12, 0.12))
	geo.add_box("paint", base + Vector3(0.4, 5.05, 0.0), Vector3(0.5, 0.18, 0.34))


func hydrant(base: Vector3) -> void:
	geo.add_cylinder("fabric_red", base, 0.14, 0.75, 8, 0.12)
	geo.add_cylinder("fabric_red", base + Vector3(0.0, 0.75, 0.0), 0.1, 0.12, 8, 0.02)
	for side: int in [-1, 1]:
		geo.add_cylinder("fabric_red", base + Vector3(0.16 * float(side), 0.5, 0.0), 0.06, 0.14, 6)


func _bin(base: Vector3) -> void:
	geo.add_cylinder("metal_dark", base, 0.28, 0.9, 8, 0.3)
	geo.add_cylinder("metal", base + Vector3(0.0, 0.9, 0.0), 0.31, 0.08, 8, 0.26)


func _bench(base: Vector3) -> void:
	geo.add_box("wood", base + Vector3(0.0, 0.45, 0.0), Vector3(2.0, 0.1, 0.55))
	geo.add_box("wood", base + Vector3(0.0, 0.75, -0.25), Vector3(2.0, 0.4, 0.08))
	for side: int in [-1, 1]:
		geo.add_box(
			"metal_dark", base + Vector3(0.8 * float(side), 0.22, 0.0), Vector3(0.08, 0.45, 0.5)
		)


func _traffic_light(base: Vector3) -> void:
	geo.add_cylinder("metal_dark", base, 0.12, 3.6, 6)
	geo.add_box("metal_dark", base + Vector3(0.0, 3.5, 0.0), Vector3(1.4, 0.12, 0.12))
	for side: int in [-1, 1]:
		geo.add_box(
			"metal_dark", base + Vector3(0.62 * float(side), 3.2, 0.0), Vector3(0.34, 0.9, 0.3)
		)
		geo.add_box(
			"fabric_red", base + Vector3(0.62 * float(side), 3.48, 0.17), Vector3(0.16, 0.16, 0.06)
		)
		geo.add_box(
			"foliage_flat",
			base + Vector3(0.62 * float(side), 3.18, 0.17),
			Vector3(0.16, 0.16, 0.06)
		)


func _bus_stop(base: Vector3) -> void:
	geo.add_box("glass", base + Vector3(0.0, 1.3, 0.0), Vector3(4.4, 2.6, 0.1))
	for side: int in [-1, 1]:
		geo.add_cylinder("metal_dark", base + Vector3(2.1 * float(side), 0.0, 0.0), 0.07, 2.6, 6)
	geo.add_box("metal_dark", base + Vector3(0.0, 2.7, 0.0), Vector3(4.8, 0.16, 1.8))
	geo.add_box("wood", base + Vector3(-1.4, 0.5, 0.6), Vector3(1.8, 0.1, 0.5))
	geo.add_box("metal_dark", base + Vector3(-2.0, 0.25, 0.6), Vector3(0.08, 0.5, 0.5))


## The mountain ring. The lower slope is climbable; the upper wall is not,
## because it passes the player's floor angle.
func _mountains() -> void:
	_mountain_band(Rect2(-600.0, -600.0, 1200.0, 80.0), 0)
	_mountain_band(Rect2(-600.0, -600.0, 100.0, 1200.0), 1)
	_mountain_band(Rect2(500.0, -600.0, 100.0, 1200.0), 2)


func _mountain_band(rect: Rect2, side: int) -> void:
	var columns := 18
	var rows := 90
	if side == 0:
		rows = 42
	var points: Array[PackedVector3Array] = []
	for row: int in range(rows + 1):
		var line := PackedVector3Array()
		for column: int in range(columns + 1):
			var fx := float(column) / float(columns)
			var fz := float(row) / float(rows)
			var x := rect.position.x + rect.size.x * fx
			var z := rect.position.y + rect.size.y * fz
			var t := 0.0
			match side:
				0:
					t = fz
				1:
					t = fx
				2:
					t = 1.0 - fx
			line.append(Vector3(x, _mountain_height(t, fx, fz), z))
		points.append(line)
	for row: int in range(rows):
		for column: int in range(columns):
			var a := points[row][column]
			var b := points[row][column + 1]
			var c := points[row + 1][column + 1]
			var d := points[row + 1][column]
			geo.add_quad("rock", a, b, c, d, 5.0)
	# Collision follows the same grid.
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for row: int in range(rows + 1):
		for column: int in range(columns + 1):
			vertices.append(points[row][column])
	var stride := columns + 1
	for row: int in range(rows):
		for column: int in range(columns):
			var index := row * stride + column
			indices.append_array([index, index + 1, index + stride])
			indices.append_array([index + 1, index + stride + 1, index + stride])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var collision_mesh := ArrayMesh.new()
	collision_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	body.name = "Mountain_%d" % side
	var shape := CollisionShape3D.new()
	shape.shape = collision_mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


## Height of the ridge at [param t], where 0 is the flat inner edge and 1 the
## outer wall. The climbable part stops at [constant
## WorldLayout.MOUNTAIN_CLIMB_HEIGHT], then the wall rises past 70 degrees.
func _mountain_height(t: float, fx: float, fz: float) -> float:
	var noise := sin(fx * 21.0 + fz * 7.0) * 0.5 + sin(fx * 9.0 - fz * 15.0) * 0.3
	var height := 0.0
	if t < 0.4:
		height = lerpf(0.0, WorldLayout.MOUNTAIN_CLIMB_HEIGHT, smoothstep(0.0, 1.0, t / 0.4))
	elif t < 0.58:
		height = lerpf(
			WorldLayout.MOUNTAIN_CLIMB_HEIGHT, 120.0, smoothstep(0.0, 1.0, (t - 0.4) / 0.18)
		)
	else:
		height = lerpf(120.0, 180.0, smoothstep(0.0, 1.0, (t - 0.58) / 0.42))
	return height + noise * (3.0 + height * 0.09)


## A flat quad mesh with real size UVs, for the ground patch.
func _flat_mesh(rect: Rect2, y: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array(
		[
			Vector3(rect.position.x, y, rect.position.y),
			Vector3(rect.position.x, y, rect.position.y + rect.size.y),
			Vector3(rect.position.x + rect.size.x, y, rect.position.y + rect.size.y),
			Vector3(rect.position.x + rect.size.x, y, rect.position.y)
		]
	)
	var normals := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var uvs := PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0)]
	)
	var indices := PackedInt32Array([0, 2, 1, 0, 3, 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_box_shape(body: StaticBody3D, centre: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = centre
	body.add_child(collision)
