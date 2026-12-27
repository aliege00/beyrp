class_name WorldBuilder
extends Node3D
## Builds the whole world map at run time: ground, sea, roads, the three land
## zones, the mountain ring, the park and the street furniture.
##
## The map is 1600 m square and follows [WorldLayout] on the Z axis:
## city (north), detached houses, forest, beach and sea (south). Mountains
## close the map on the west, north and east sides.
##
## The geometry is built once in [method _ready] and batched by [WorldGeo], so
## the scene file stays small and the draw calls stay low. The player can walk
## into every tower, apartment, house, kiosk and toilet.

## Fired when the baked world is on screen and the loading overlay is gone.
signal world_ready

const TERRAIN_LAYERS: GroundLayers = preload("res://resources/ground_terrain.tres")
const ZONE_MAP: Texture2D = preload("res://assets/textures/zones/world_zones.png")
const WATER_SHADER: Shader = preload("res://assets/shaders/water.gdshader")
const BAKED_CORE: String = "res://baked/core.scn"

## Set false to build the map outside the game, for example in a probe scene.
@export var build_on_ready: bool = true
## Fixed so the same seed always gives the same map.
@export var map_seed: int = 20261223
## World quality: -1 follows [GameSettings.world_quality] and the platform
## default (see [WorldDetail]). It sets the chunk draw distance, the shadow
## distance and the NPC density.
@export var quality: int = -1
## True (the default) uses the baked scenes under `res://baked/` when they
## exist: the static world loads threaded behind a loading screen and the
## geometry chunks stream in and out by distance. Without baked files the
## world is built on the main thread as before.
@export var use_baked: bool = true
## Turned on by tools/density_report.gd: logs every placed box to the geo.
@export var record_density: bool = false
## Set by the density report's baseline run: the forest meadow and the extra
## beach rows are left out, so one run reports the map before and after a
## density change. The game never sets it.
@export var density_baseline: bool = false
## Set by the density report's baseline run to measure the map before the
## parked cars were added.
var skip_parked_cars: bool = false
var materials: WorldMaterials
var geo: WorldGeo
var nature: NatureKit
var npcs: NpcPopulation
var stats: Dictionary = {}
var environment_rig: WorldEnvironmentRig
## Apartments the crowd uses; filled by the city builder and by the bake file.
var apartments: Array[Dictionary] = []
## The threaded baked loader; null when the world is built on the main thread.
var baked: BakedWorldLoader
## Where the parked cars stand, for the density report.
var parked_cars: Array[Vector2] = []

var _front_body: StaticBody3D
var _city: CityBuilder
var _water_material: ShaderMaterial


func _ready() -> void:
	add_to_group("world")
	if not build_on_ready:
		return
	if use_baked and FileAccess.file_exists(BAKED_CORE):
		baked = BakedWorldLoader.new()
		baked.name = "BakedWorld"
		add_child(baked)
		baked.start(self)
	else:
		build()


## Builds everything and returns the counts for the debug panel.
func build() -> Dictionary:
	var timings: Dictionary = {}
	var mark := Time.get_ticks_usec()
	materials = WorldMaterials.new()
	geo = WorldGeo.new(materials)
	geo.record_boxes = record_density
	nature = NatureKit.new(geo, map_seed)
	stats = {"triangles": 0, "meshes": 0, "city": {}, "suburb": {}, "forest": {}, "beach": {}}
	_sky()
	timings["gökyüzü"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
	_terrain()
	_sea()
	_roads()
	timings["zemin ve yol"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
	var road_tris := geo.triangle_count()
	_city = CityBuilder.new(geo, self)
	stats["city"] = _city.build(WorldLayout.city_blocks())
	apartments = _city.apartments
	var city_tris := geo.triangle_count() - road_tris
	timings["şehir"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
	var suburb := SuburbBuilder.new(geo, self, nature, not density_baseline)
	stats["suburb"] = suburb.build()
	var suburb_tris := geo.triangle_count() - road_tris - city_tris
	timings["müstakil evler"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
	var forest := ForestBuilder.new(geo, self, nature, not density_baseline)
	stats["forest"] = forest.build()
	var forest_tris := geo.triangle_count() - road_tris - city_tris - suburb_tris
	timings["orman"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
	var beach := BeachBuilder.new(geo, self, nature, not density_baseline)
	stats["beach"] = beach.build()
	var beach_tris := geo.triangle_count() - road_tris - city_tris - suburb_tris - forest_tris
	timings["plaj"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
	_park()
	_mountains()
	_street_furniture()
	_city_details()
	timings["park, dağ ve sokak"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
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
	timings["mesh birleştirme"] = _elapsed(mark)
	mark = Time.get_ticks_usec()
	npcs = NpcPopulation.new()
	npcs.name = "NpcPopulation"
	add_child(npcs)
	stats["npcs"] = npcs.build(
		_city.apartments,
		WorldDetail.npc_density(resolved_quality()),
		density_baseline,
		WorldDetail.npc_cast_shadow(resolved_quality())
	)
	timings["NPC"] = _elapsed(mark)
	stats["timings"] = timings
	_apply_quality()
	print(
		(
			"World: %d triangles, %d batched meshes, city %s, suburb %s, forest %s, beach %s, npcs %s"
			% [
				stats["triangles"],
				stats["meshes"],
				stats["city"],
				stats["suburb"],
				stats["forest"],
				stats["beach"],
				stats["npcs"],
			]
		)
	)
	return stats


## The level the game runs at: the node value, then the saved setting, then the
## platform default.
func resolved_quality() -> int:
	if quality >= 0:
		return WorldDetail.clamp_level(quality)
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		var stored: Variant = settings.get("world_quality")
		if stored != null:
			return WorldDetail.clamp_level(int(stored))
	return WorldDetail.default_level()


## Hides a far chunk and pulls the shadow range in, so the phone draws less.
func _apply_quality() -> void:
	var level := resolved_quality()
	var distance := WorldDetail.view_distance(level)
	for node: Node in _mesh_children(self):
		var instance := node as GeometryInstance3D
		instance.add_to_group("world_chunks")
		if distance <= 0.0:
			instance.visibility_range_end = 0.0
			continue
		instance.visibility_range_end = distance
		instance.visibility_range_end_margin = 40.0
		instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if environment_rig != null:
		environment_rig.apply_quality(level)
		environment_rig.look_index = Settings.look_profile
		environment_rig.apply_look(Settings.look_profile)
	print(
		(
			"World quality: %s, chunk draw distance %d m"
			% [WorldDetail.level_name(level), int(distance)]
		)
	)


func _mesh_children(node: Node) -> Array[Node]:
	return node.find_children("Batch_*", "GeometryInstance3D", true, false)


func _elapsed(started: int) -> float:
	return float(Time.get_ticks_usec() - started) / 1_000_000.0


## Sunrise light, a procedural cloud sky, height fog and the surface effects.
## The light, the sky and the reflection live in [WorldEnvironmentRig].
func _sky() -> void:
	environment_rig = WorldEnvironmentRig.new()
	environment_rig.name = "SkyRig"
	add_child(environment_rig)
	environment_rig.build(resolved_quality())


## The ground: one blended patch over the whole map, plus the collision box.
func _terrain() -> void:
	var terrain := GroundPatch.new()
	terrain.name = "Terrain"
	var size := WorldLayout.MAP_SIZE
	terrain.mesh = _flat_mesh(Rect2(-800.0, -800.0, size, size), 0.0)
	terrain.ground_layers = TERRAIN_LAYERS
	terrain.zone_map = ZONE_MAP
	terrain.world_origin = WorldLayout.MAP_MIN
	terrain.world_extent = size
	terrain.tile_meters = 6.0
	terrain.edge_warp_meters = 6.0
	terrain.height_sharpness = 0.7
	terrain.macro_strength = 0.16
	add_child(terrain)
	_front_body = StaticBody3D.new()
	_front_body.name = "GroundCollision"
	add_child(_front_body)
	# The land, not the sea: the sea floor has its own body.
	var land_depth := WorldLayout.SEA_Z + 800.0
	_add_box_shape(
		_front_body,
		Vector3(0.0, -0.4, (WorldLayout.SEA_Z - 800.0) * 0.5),
		Vector3(size, 0.8, land_depth)
	)
	# Boundary walls: the mountains block the land sides, these block the edges
	# of the sea and the gaps between the ridges.
	_add_box_shape(_front_body, Vector3(0.0, 5.0, -798.0), Vector3(size, 12.0, 2.0))
	_add_box_shape(_front_body, Vector3(-798.0, 5.0, 0.0), Vector3(2.0, 12.0, size))
	_add_box_shape(_front_body, Vector3(798.0, 5.0, 0.0), Vector3(2.0, 12.0, size))
	_add_box_shape(_front_body, Vector3(0.0, 5.0, 798.0), Vector3(size, 12.0, 2.0))


## The sea: sloped sand, deep sand floor, water surface and a swim volume.
func _sea() -> void:
	var shore := WorldLayout.SEA_Z
	var half := WorldLayout.HALF
	var sea_centre := (shore + WorldLayout.SEA_END_Z) * 0.5
	var sea_depth := WorldLayout.SEA_END_Z - shore
	# Sand slope from the beach into the water.
	geo.add_quad(
		"sand",
		Vector3(-half, 0.0, shore - 6.0),
		Vector3(half, 0.0, shore - 6.0),
		Vector3(half, -1.7, shore + 20.0),
		Vector3(-half, -1.7, shore + 20.0),
		5.0
	)
	geo.add_floor("sand", Vector3(0.0, -1.72, sea_centre), Vector2(half * 2.0, sea_depth), 0.0, 5.0)
	var sea_body := StaticBody3D.new()
	sea_body.name = "SeaCollision"
	add_child(sea_body)
	_add_box_shape(sea_body, Vector3(0.0, -2.4, sea_centre), Vector3(half * 2.0, 0.8, sea_depth))
	var ramp := BuildingKit.new(geo, sea_body)
	ramp.collide_ramp(Vector3(0.0, -0.85, shore + 7.0), Vector3(half * 2.0, 0.4, 26.4), 0.0, -4.6)
	# Water surface.
	var water := MeshInstance3D.new()
	water.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(half * 2.0, sea_depth)
	water.mesh = plane
	water.position = Vector3(0.0, 0.06, sea_centre)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("shore_z", shore)
	water.material_override = material
	_water_material = material
	add_child(water)
	if environment_rig != null:
		environment_rig.bind_water(material)
	# Swim volume: the player floats when inside it.
	var water_area := Area3D.new()
	water_area.name = "SwimZone"
	water_area.add_to_group("water")
	var shape := BoxShape3D.new()
	shape.size = Vector3(half * 2.0 - 20.0, 4.0, sea_depth - 10.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	water_area.add_child(collision)
	water_area.position = Vector3(0.0, -0.5, sea_centre)
	add_child(water_area)


## Every road, sidewalk, crossing and the forest trail.
func _roads() -> void:
	# Main avenue from the north edge to the promenade.
	_road(
		Vector2(0.0, -800.0),
		Vector2(0.0, WorldLayout.PROMENADE_Z - 10.0),
		WorldLayout.ROAD_HALF,
		0.055
	)
	# City grid.
	for x: float in WorldLayout.CITY_STREETS_X:
		_road(
			Vector2(x, WorldLayout.CITY_Z.x - 80.0),
			Vector2(x, WorldLayout.CITY_Z.y),
			WorldLayout.ROAD_HALF,
			0.05
		)
	for z: float in WorldLayout.CITY_STREETS_Z:
		_road(
			Vector2(-WorldLayout.HALF + 120.0, z),
			Vector2(WorldLayout.HALF - 120.0, z),
			WorldLayout.ROAD_HALF,
			0.048
		)
	# Suburb street.
	_road(
		Vector2(-660.0, WorldLayout.SUBURB_STREET_Z),
		Vector2(660.0, WorldLayout.SUBURB_STREET_Z),
		7.0,
		0.05
	)
	# Promenade access and parking.
	_road(
		Vector2(-660.0, WorldLayout.PROMENADE_Z - 12.0),
		Vector2(660.0, WorldLayout.PROMENADE_Z - 12.0),
		7.0,
		0.05
	)
	_sidewalks()
	_markings()
	_trail()
	_parking_lot(Vector2(-610.0, WorldLayout.PROMENADE_Z - 24.0))
	if not skip_parked_cars:
		_parked_cars()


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
	var city_mid := (WorldLayout.CITY_Z.x + WorldLayout.CITY_Z.y) * 0.5
	var city_len := WorldLayout.CITY_Z.y - WorldLayout.CITY_Z.x + 60.0
	for x: float in WorldLayout.CITY_STREETS_X:
		for side: int in [-1, 1]:
			geo.add_floor(
				"sidewalk",
				Vector3(x + (road + walk * 0.5) * float(side), 0.1, city_mid),
				Vector2(walk, city_len),
				0.0,
				2.0
			)
	var span := (
		WorldLayout.CITY_STREETS_X[WorldLayout.CITY_STREETS_X.size() - 1]
		- WorldLayout.CITY_STREETS_X[0]
		+ (road + walk) * 2.0
	)
	for z: float in WorldLayout.CITY_STREETS_Z:
		for side: int in [-1, 1]:
			geo.add_floor(
				"sidewalk",
				Vector3(0.0, 0.1, z + (road + walk * 0.5) * float(side)),
				Vector2(span, walk),
				0.0,
				2.0
			)
	# Walking strips along the main avenue south of the city.
	var south_start := WorldLayout.CITY_Z.y
	var south_end := WorldLayout.PROMENADE_Z
	var south_mid := (south_start + south_end) * 0.5
	for side: int in [-1, 1]:
		geo.add_floor(
			"sidewalk",
			Vector3((road + walk * 0.5) * float(side), 0.1, south_mid),
			Vector2(walk, south_end - south_start),
			0.0,
			2.0
		)
	# Suburb street verges.
	for side: int in [-1, 1]:
		geo.add_floor(
			"gravel",
			Vector3(0.0, 0.08, WorldLayout.SUBURB_STREET_Z + 10.0 * float(side)),
			Vector2(1500.0, 6.0),
			0.0,
			3.0
		)


## Dashed centre line, crossings at the city intersections and stop lines.
func _markings() -> void:
	for z: float in range(-790, 430, 12):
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
	geo.add_floor(
		"road_paint",
		Vector3(0.0, 0.062, WorldLayout.PROMENADE_Z - 22.0),
		Vector2(16.0, 0.4),
		0.0,
		1.0
	)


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


## Parked cars along the curbs: parallel to the road, one lane over from the
## driving lanes, clear of the crossings. The body is a few boxes in the car
## paint colours, so a car costs about a hundred triangles.
func _parked_cars() -> void:
	var paints: Array[String] = ["cream", "fabric_red", "cloth_teal", "metal", "fabric_sofa"]
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	var curb := WorldLayout.ROAD_HALF + 1.6
	# A car every 20 m with a 95 % chance is the busy kerb the owner asked for:
	# 6 to 8 cars in 100 m of street, both sides. The baseline build keeps the
	# old 23 m and 72 %.
	var step := 23.0 if density_baseline else 20.0
	var chance := 0.72 if density_baseline else 0.95
	for x: float in WorldLayout.CITY_STREETS_X:
		var z := -706.0
		while z <= -374.0:
			if not _near(z, WorldLayout.CITY_STREETS_Z, 20.0):
				for side: int in [-1, 1]:
					if rng.randf() < chance:
						_parked_car(
							Vector3(x + curb * float(side), 0.05, z),
							0.0,
							paints[rng.randi() % paints.size()]
						)
			z += step
	for z: float in WorldLayout.CITY_STREETS_Z:
		var x := -706.0
		while x <= 706.0:
			if not _near(x, WorldLayout.CITY_STREETS_X, 20.0):
				for side: int in [-1, 1]:
					if rng.randf() < chance:
						_parked_car(
							Vector3(x, 0.05, z + curb * float(side)),
							PI * 0.5,
							paints[rng.randi() % paints.size()]
						)
			x += step
	# The suburb street and the promenade road are quieter: one car every 40 m.
	for z: float in [WorldLayout.SUBURB_STREET_Z, WorldLayout.PROMENADE_Z - 12.0]:
		var x := -640.0
		while x <= 640.0:
			if not _near(x, WorldLayout.CITY_STREETS_X, 18.0):
				var side := 1 if rng.randf() < 0.5 else -1
				if rng.randf() < 0.8:
					_parked_car(
						Vector3(x, 0.05, z + 8.6 * float(side)),
						PI * 0.5,
						paints[rng.randi() % paints.size()]
					)
			x += 28.0


func _near(value: float, lines: Array[float], radius: float) -> bool:
	for line: float in lines:
		if absf(value - line) < radius:
			return true
	return false


func _parked_car(base: Vector3, yaw: float, paint: String) -> void:
	var basis := Basis(Vector3.UP, yaw)
	parked_cars.append(Vector2(base.x, base.z))
	geo.add_box(paint, base + Vector3.UP * 0.62, Vector3(1.8, 0.66, 4.2), yaw)
	geo.add_box(
		"glass_dark", base + basis * Vector3(0.0, 1.18, -0.15), Vector3(1.62, 0.5, 2.1), yaw
	)
	geo.add_box("metal_dark", base + basis * Vector3(0.0, 0.36, 2.08), Vector3(1.76, 0.2, 0.1), yaw)
	geo.add_box("lamp", base + basis * Vector3(0.6, 0.66, 2.11), Vector3(0.34, 0.18, 0.05), yaw)
	geo.add_box("lamp", base + basis * Vector3(-0.6, 0.66, 2.11), Vector3(0.34, 0.18, 0.05), yaw)
	geo.add_box(
		"fabric_red", base + basis * Vector3(0.62, 0.68, -2.11), Vector3(0.3, 0.16, 0.05), yaw
	)
	geo.add_box(
		"fabric_red", base + basis * Vector3(-0.62, 0.68, -2.11), Vector3(0.3, 0.16, 0.05), yaw
	)
	for corner: Vector3 in [
		Vector3(0.86, 0.32, 1.3),
		Vector3(-0.86, 0.32, 1.3),
		Vector3(0.86, 0.32, -1.3),
		Vector3(-0.86, 0.32, -1.3),
	]:
		geo.add_box("metal_dark", base + basis * corner, Vector3(0.24, 0.6, 0.6), yaw)


func _parking_lot(centre: Vector2) -> void:
	geo.add_floor("asphalt", Vector3(centre.x, 0.06, centre.y), Vector2(120.0, 26.0), 0.0, 4.0)
	for index: int in range(16):
		var x := centre.x - 52.0 + float(index) * 7.0
		geo.add_floor("road_paint", Vector3(x, 0.066, centre.y), Vector2(0.18, 5.0), 0.0, 1.0)
		geo.add_box("metal_dark", Vector3(x, 0.5, centre.y + 6.0), Vector3(0.1, 1.0, 0.1))


## The city park: a fountain, paths, lawns, a playground and a pavilion.
##
## One city block stays empty of towers for this, so the city has a place to
## breathe between the buildings.
func _park() -> void:
	var block := WorldLayout.park_block()
	var centre := block.get_center()
	geo.add_floor("grass", Vector3(centre.x, 0.03, centre.y), block.size, 0.0, 3.0)
	# Two gravel paths crossing in the middle.
	geo.add_floor("gravel", Vector3(centre.x, 0.06, centre.y), Vector2(6.0, block.size.y), 0.0, 3.0)
	geo.add_floor("gravel", Vector3(centre.x, 0.06, centre.y), Vector2(block.size.x, 6.0), 0.0, 3.0)
	# Fountain: a stone basin, a water disc and three jets.
	var fountain := Vector3(centre.x, 0.0, centre.y)
	geo.add_cylinder("sidewalk", fountain, 6.4, 0.55, 20)
	geo.add_cylinder("sidewalk", fountain + Vector3.UP * 0.5, 6.8, 0.12, 20)
	geo.add_cylinder("glass_dark", fountain + Vector3.UP * 0.42, 5.9, 0.06, 20)
	geo.add_cylinder("sidewalk", fountain + Vector3.UP * 0.55, 1.2, 1.5, 12)
	geo.add_cylinder("sidewalk", fountain + Vector3.UP * 2.05, 1.7, 0.14, 12)
	for index: int in range(3):
		var angle := TAU * float(index) / 3.0
		geo.add_cylinder(
			"glass_dark", fountain + Vector3(cos(angle) * 1.4, 2.2, sin(angle) * 1.4), 0.09, 0.9, 6
		)
	# Benches and lamps on the path ring.
	for index: int in range(8):
		var angle := TAU * float(index) / 8.0
		var point := fountain + Vector3(cos(angle) * 10.0, 0.0, sin(angle) * 10.0)
		_bench(point)
		if index % 2 == 0:
			_lamp_post(point + Vector3(cos(angle) * 2.0, 0.0, sin(angle) * 2.0))
	# Trees and flower beds in the four corners.
	for corner: Vector2 in [
		Vector2(-0.33, -0.3), Vector2(0.33, -0.3), Vector2(-0.33, 0.3), Vector2(0.33, 0.3)
	]:
		var base := Vector3(
			centre.x + block.size.x * corner.x, 0.0, centre.y + block.size.y * corner.y
		)
		nature.broadleaf(base, 7.5, 3.6)
		nature.bush(base + Vector3(3.5, 0.0, 1.5), Vector3(2.2, 1.2, 2.2))
		geo.add_floor("soil_dark", base + Vector3(-2.6, 0.04, 2.4), Vector2(3.6, 1.4), 0.0, 1.0)
		for flower: int in range(8):
			var point := base + Vector3(-2.6, 0.0, 2.4)
			point += Vector3(rng_range(-1.5, 1.5), 0.0, rng_range(-0.5, 0.5))
			geo.add_cylinder("foliage_flat", point, 0.07, rng_range(0.25, 0.45), 4)
			geo.add_box("fabric_red", point + Vector3.UP * 0.4, Vector3(0.13, 0.13, 0.13))
	_playground(fountain + Vector3(block.size.x * 0.3, 0.0, block.size.y * 0.34))
	_pavilion(fountain + Vector3(-block.size.x * 0.32, 0.0, block.size.y * 0.36))


## Swings, a slide, a sand pit and a see-saw, for the middle of the park.
func _playground(base: Vector3) -> void:
	geo.add_floor("sand", base + Vector3(0.0, 0.04, 0.0), Vector2(16.0, 12.0), 0.0, 5.0)
	# Swing frame with two seats.
	var frame := base + Vector3(-4.0, 0.0, -2.5)
	for side: int in [-1, 1]:
		for lean: int in [-1, 1]:
			geo.add_box(
				"metal",
				frame + Vector3(2.2 * float(side), 1.3, 0.6 * float(lean)),
				Vector3(0.1, 2.6, 0.1)
			)
	geo.add_box("metal", frame + Vector3(0.0, 2.55, 0.0), Vector3(4.6, 0.12, 0.12))
	for index: int in range(2):
		var x := -1.1 + float(index) * 2.2
		for rope: int in [-1, 1]:
			geo.add_box(
				"metal_dark",
				frame + Vector3(x + 0.28 * float(rope), 1.75, 0.0),
				Vector3(0.03, 1.6, 0.03)
			)
		geo.add_box("wood", frame + Vector3(x, 0.95, 0.0), Vector3(0.62, 0.06, 0.26))
	# Slide with a ladder and a curved-looking chute made of three boards.
	var slide := base + Vector3(2.8, 0.0, -1.2)
	geo.add_box("metal", slide + Vector3(0.0, 1.2, 0.0), Vector3(0.1, 2.4, 0.1))
	geo.add_box("metal", slide + Vector3(0.0, 2.4, 1.1), Vector3(0.9, 0.1, 2.4))
	for step: int in range(5):
		geo.add_box(
			"metal_dark",
			slide + Vector3(0.0, 0.35 + float(step) * 0.45, 0.75 - float(step) * 0.28),
			Vector3(0.7, 0.05, 0.28)
		)
	geo.add_box("paint", slide + Vector3(-1.3, 1.15, 1.4), Vector3(0.05, 0.35, 2.6), 0.0)
	geo.add_box("fabric_red", slide + Vector3(-1.3, 1.6, 1.4), Vector3(0.05, 0.6, 2.6))
	# See-saw.
	var seesaw := base + Vector3(-0.5, 0.0, 3.4)
	geo.add_box("metal_dark", seesaw + Vector3(0.0, 0.2, 0.0), Vector3(0.4, 0.4, 0.4))
	geo.add_box("wood", seesaw + Vector3(0.0, 0.45, 0.0), Vector3(3.6, 0.1, 0.4), 0.0, 1.0)
	for side: int in [-1, 1]:
		geo.add_box(
			"metal_dark", seesaw + Vector3(1.5 * float(side), 0.65, 0.0), Vector3(0.06, 0.4, 0.06)
		)
	# A small fence around the sand pit.
	for side: int in [-1, 1]:
		for index: int in range(9):
			geo.add_box(
				"wood",
				base + Vector3(-8.0 + float(index) * 2.0, 0.3, 6.0 * float(side)),
				Vector3(0.08, 0.6, 0.08)
			)


## A timber pavilion with a hipped roof, for shade in the park.
func _pavilion(base: Vector3) -> void:
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			geo.add_cylinder(
				"wood", base + Vector3(2.0 * float(sx), 0.0, 2.0 * float(sz)), 0.14, 3.0, 8
			)
	geo.add_box("wood_dark", base + Vector3(0.0, 3.05, 0.0), Vector3(5.0, 0.16, 5.0))
	geo.add_cone("roof", base + Vector3(0.0, 3.1, 0.0), 4.0, 1.6, 4)
	geo.add_cone("wood_dark", base + Vector3(0.0, 4.7, 0.0), 0.14, 0.5, 6)
	for index: int in range(4):
		var angle := TAU * float(index) / 4.0
		_bench(base + Vector3(cos(angle) * 1.4, 0.0, sin(angle) * 1.4))


## Sidewalk café, billboards, planters and bollards: the small city details.
func _city_details() -> void:
	# A café terrace on the east sidewalk of the main avenue.
	var terrace := Vector3(11.0, 0.1, -430.0)
	for index: int in range(4):
		var point := terrace + Vector3(0.0, 0.0, float(index) * 6.0)
		geo.add_box("wood_dark", point + Vector3(0.0, 0.37, 0.0), Vector3(0.9, 0.06, 0.9))
		geo.add_cylinder("metal_dark", point, 0.06, 0.36, 6)
		for chair_side: int in [-1, 1]:
			geo.add_box(
				"wood_dark",
				point + Vector3(0.75 * float(chair_side), 0.45, 0.0),
				Vector3(0.4, 0.06, 0.4)
			)
			geo.add_box(
				"metal_dark",
				point + Vector3(0.75 * float(chair_side), 0.22, 0.0),
				Vector3(0.06, 0.45, 0.06)
			)
		# Parasol and a planter between the tables.
		geo.add_cylinder("metal_dark", point + Vector3(1.6, 0.0, -1.6), 0.05, 2.4, 6)
		geo.add_cone("awning", point + Vector3(1.6, 2.2, -1.6), 1.5, 0.55, 10)
		geo.add_box("concrete", point + Vector3(-1.5, 0.3, -1.8), Vector3(0.8, 0.6, 0.8))
		geo.add_box("foliage_flat", point + Vector3(-1.5, 0.95, -1.8), Vector3(0.9, 0.7, 0.9))
	# Billboards on poles at two corners of the park block.
	for point: Vector2 in [Vector2(-250.0, -470.0), Vector2(20.0, -470.0)]:
		var base := Vector3(point.x, 0.1, point.y)
		for side: int in [-1, 1]:
			geo.add_cylinder(
				"metal_dark", base + Vector3(2.0 * float(side), 0.0, 0.0), 0.12, 6.0, 6
			)
		geo.add_box("metal_dark", base + Vector3(0.0, 5.4, 0.0), Vector3(5.6, 2.8, 0.2))
		geo.add_box("cloth_teal", base + Vector3(0.0, 5.4, 0.12), Vector3(5.4, 2.6, 0.05))
		geo.add_box("paint", base + Vector3(0.0, 5.4, 0.16), Vector3(4.2, 0.5, 0.02))
		geo.add_box("paint", base + Vector3(-1.0, 4.7, 0.16), Vector3(2.2, 0.3, 0.02))
	# Manholes and bollards along the avenue.
	for index: int in range(14):
		var z := -760.0 + float(index) * 84.0
		geo.add_cylinder("metal_dark", Vector3(0.0, 0.052, z), 0.42, 0.02, 10, -1.0, 1.0)
		geo.add_box("metal_dark", Vector3(-9.0, 0.45, z + 2.0), Vector3(0.16, 0.9, 0.16))
		if index % 2 == 0:
			geo.add_box("concrete", Vector3(9.5, 0.3, z + 6.0), Vector3(1.0, 0.6, 1.0))
			geo.add_box("foliage_flat", Vector3(9.5, 1.0, z + 6.0), Vector3(1.1, 0.8, 1.1))


## Lamps, bins, benches, traffic lights and bus stops along the roads.
func _street_furniture() -> void:
	# Lamps down the main avenue.
	for index: int in range(36):
		var z := -780.0 + float(index) * 36.0
		var x := 11.0 if index % 2 == 0 else -11.0
		_lamp_post(Vector3(x, 0.1, z))
	# Lamps and bins along the city streets.
	for x: float in WorldLayout.CITY_STREETS_X:
		for index: int in range(5):
			var z := -690.0 + float(index) * 76.0
			_lamp_post(Vector3(x + 10.5, 0.1, z))
			if index % 2 == 1:
				_bin(Vector3(x - 10.5, 0.1, z + 6.0))
	# Traffic lights at the four central crossings.
	var last := WorldLayout.CITY_STREETS_Z[WorldLayout.CITY_STREETS_Z.size() - 1]
	var before := WorldLayout.CITY_STREETS_Z[WorldLayout.CITY_STREETS_Z.size() - 2]
	for corner: Vector2 in [
		Vector2(10.5, before - 0.5),
		Vector2(-10.5, before - 0.5),
		Vector2(10.5, last - 0.5),
		Vector2(-10.5, last - 0.5),
	]:
		_traffic_light(Vector3(corner.x, 0.1, corner.y))
	# Bus stop on the main avenue.
	_bus_stop(Vector3(13.0, 0.1, -300.0))
	# Benches and bins at the suburb street.
	for index: int in range(8):
		var x := -560.0 + float(index) * 160.0
		_bench(Vector3(x, 0.1, WorldLayout.SUBURB_STREET_Z - 9.0))
		_bin(Vector3(x + 3.0, 0.1, WorldLayout.SUBURB_STREET_Z - 9.0))
	# Fire hydrants along the avenue.
	for index: int in range(12):
		hydrant(Vector3(-12.0, 0.1, -740.0 + float(index) * 96.0))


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
	_mountain_band(Rect2(-WorldLayout.HALF, -800.0, WorldLayout.MAP_SIZE, 140.0), 0)
	_mountain_band(Rect2(-800.0, -800.0, 140.0, WorldLayout.MAP_SIZE), 1)
	_mountain_band(Rect2(660.0, -800.0, 140.0, WorldLayout.MAP_SIZE), 2)


func _mountain_band(rect: Rect2, side: int) -> void:
	var columns := 6
	var rows := 70
	if side == 0:
		columns = 40
		rows = 8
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


## Small deterministic noise for the park flowers: no RNG state to keep.
func rng_range(from: float, to: float) -> float:
	var value := sin(from * 12.9898 + to * 78.233) * 43758.5453
	return from + (to - from) * absf(value - floorf(value))


## True when the running world came from the baked files.
func is_baked() -> bool:
	return baked != null


## Baked chunks on screen right now.
func loaded_chunk_count() -> int:
	return baked.loaded_chunk_count() if baked != null else 0


## Chunks the current player position wants.
func wanted_chunk_count() -> int:
	return baked.wanted_chunk_count() if baked != null else 0


## Seconds the baked load took; 0 for a runtime build.
func baked_load_seconds() -> float:
	return baked.load_seconds() if baked != null else 0.0
