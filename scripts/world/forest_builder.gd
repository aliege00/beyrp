class_name ForestBuilder
extends RefCounted
## The forest zone: broadleaf trees, pines, undergrowth, tall grass, ferns,
## mushrooms, rocks, a pond with a jetty, a lookout deck and a camp clearing.
## The dirt trail runs through it from the suburb to the sea.
##
## Trees are kept off the trail by [method WorldLayout.trail_x]; grass is
## denser at the trail edge, so the path reads without a fence.

const TREE_COUNT: int = 330
const GRASS_COUNT: int = 2200
const POND_CENTRE: Vector2 = Vector2(300.0, 180.0)
const POND_RADIUS: float = 22.0
## Ground plants per hectare on the forest floor. The owner asked for a full
## forest, so the meadow is counted, not guessed.
const PLANTS_PER_HECTARE: float = 400.0
## The forest floor the meadow fills: x -640..640, z -108..420.
const MEADOW_AREA: Rect2 = Rect2(-640.0, -108.0, 1280.0, 528.0)

var geo: WorldGeo
var parent: Node3D
var nature: NatureKit
var rng := RandomNumberGenerator.new()
## False in the density report's baseline run: the old 2200 tufts instead of
## the MultiMesh meadow.
var dense: bool = true


func _init(batch: WorldGeo, root: Node3D, plants: NatureKit, full: bool = true) -> void:
	geo = batch
	parent = root
	nature = plants
	dense = full
	rng.seed = 5150


func build() -> Dictionary:
	var stats := {
		"trees": 0,
		"grass": 0,
		"meadow": 0,
		"bushes": 0,
		"ferns": 0,
		"rocks": 0,
		"plants": 0,
		"hectares": MEADOW_AREA.size.x * MEADOW_AREA.size.y / 10_000.0,
	}
	var body := StaticBody3D.new()
	body.name = "ForestCollision"
	parent.add_child(body)
	var placed: Array[Vector2] = []
	var attempts := 0
	while placed.size() < TREE_COUNT and attempts < TREE_COUNT * 30:
		attempts += 1
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 8.0, WorldLayout.FOREST_Z.y - 14.0)
		var x := rng.randf_range(-620.0, 620.0)
		var trail_gap := absf(x - WorldLayout.trail_x(z))
		if trail_gap < 6.0:
			continue
		if Vector2(x, z).distance_to(Vector2(WorldLayout.trail_x(z), z)) < 10.0:
			continue
		var too_close := false
		for other: Vector2 in placed:
			if absf(other.x - x) < 5.5 and absf(other.y - z) < 5.5:
				too_close = true
				break
		if too_close:
			continue
		placed.append(Vector2(x, z))
		var base := Vector3(x, 0.0, z)
		var scale := rng.randf_range(0.8, 1.35)
		if rng.randf() < 0.62:
			nature.broadleaf(
				base, rng.randf_range(6.5, 10.0) * scale, rng.randf_range(3.0, 4.6) * scale
			)
		else:
			nature.pine(base, rng.randf_range(9.0, 14.0) * scale, rng.randf_range(2.6, 3.8) * scale)
		_add_trunk_collision(body, base + Vector3(0.0, 1.6, 0.0))
		stats["trees"] = int(stats["trees"]) + 1
	# Undergrowth.
	for _index: int in range(260):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 4.0, WorldLayout.FOREST_Z.y - 6.0)
		var x := rng.randf_range(-620.0, 620.0)
		if absf(x - WorldLayout.trail_x(z)) < 4.5:
			continue
		nature.bush(
			Vector3(x, 0.0, z),
			Vector3(rng.randf_range(1.0, 2.4), rng.randf_range(0.7, 1.4), rng.randf_range(1.0, 2.4))
		)
		stats["bushes"] = int(stats["bushes"]) + 1
	# The grass floor. A full forest needs 400 plants per hectare; as single
	# boxes that would be 27 000 nodes, so the meadow is one MultiMesh per 160 m
	# cell and the old tuft loop only runs in the baseline build.
	if dense:
		stats["meadow"] = _meadow()
	else:
		stats["grass"] = _legacy_grass()
	# A denser strip next to the trail, where a walker looks at the ground.
	for _index: int in range(420):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 2.0, WorldLayout.BEACH_Z.x)
		var x := WorldLayout.trail_x(z) + rng.randf_range(-9.0, 9.0)
		if absf(x - WorldLayout.trail_x(z)) < 2.6:
			continue
		_grass_tuft(Vector3(x, 0.0, z), rng.randf_range(0.7, 1.5))
		stats["grass"] = int(stats["grass"]) + 1
	# Ferns and mushrooms under the trees.
	for _index: int in range(120):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 2.0, WorldLayout.FOREST_Z.y - 4.0)
		var x := rng.randf_range(-640.0, 640.0)
		if absf(x - WorldLayout.trail_x(z)) < 3.2:
			continue
		if Vector2(x, z).distance_to(POND_CENTRE) < POND_RADIUS + 2.0:
			continue
		nature.fern(Vector3(x, 0.0, z), rng.randf_range(0.6, 1.3))
		stats["ferns"] = int(stats["ferns"]) + 1
	for _index: int in range(60):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 6.0, WorldLayout.FOREST_Z.y - 10.0)
		var x := rng.randf_range(-600.0, 600.0)
		if absf(x - WorldLayout.trail_x(z)) < 4.0:
			continue
		nature.mushrooms(Vector3(x, 0.0, z), rng.randi_range(2, 5))
	_pond()
	_lookout()
	# Rocks, logs.
	for _index: int in range(90):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x, WorldLayout.FOREST_Z.y)
		var x := rng.randf_range(-520.0, 520.0)
		if absf(x - WorldLayout.trail_x(z)) < 3.0:
			continue
		nature.rock(Vector3(x, 0.0, z), rng.randf_range(0.5, 1.8))
		stats["rocks"] = int(stats["rocks"]) + 1
	for _index: int in range(24):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 20.0, WorldLayout.FOREST_Z.y - 30.0)
		var x := rng.randf_range(-520.0, 520.0)
		if absf(x - WorldLayout.trail_x(z)) < 8.0:
			continue
		var angle := rng.randf_range(0.0, TAU)
		var start := Vector3(x, 0.0, z)
		nature.log(
			start,
			start + Vector3(cos(angle) * 4.0, 0.0, sin(angle) * 4.0),
			rng.randf_range(0.22, 0.4)
		)
	_camp()
	stats["plants"] = (
		int(stats["trees"])
		+ int(stats["grass"])
		+ int(stats["meadow"])
		+ int(stats["bushes"])
		+ int(stats["ferns"])
	)
	return stats


## The uniform grass floor, drawn with [PlantField]. Returns the plant count.
func _meadow() -> int:
	var hectares: float = float(MEADOW_AREA.size.x * MEADOW_AREA.size.y) / 10_000.0
	var target := roundi(hectares * PLANTS_PER_HECTARE)
	var field := PlantField.new(geo.materials.get_material(&"grass_tuft"))
	var placed := 0
	var attempts := 0
	while placed < target and attempts < target * 4:
		attempts += 1
		var x := rng.randf_range(MEADOW_AREA.position.x, MEADOW_AREA.end.x)
		var z := rng.randf_range(MEADOW_AREA.position.y, MEADOW_AREA.end.y)
		if absf(x - WorldLayout.trail_x(z)) < 2.2:
			continue
		if Vector2(x, z).distance_to(POND_CENTRE) < POND_RADIUS + 1.5:
			continue
		field.add(
			Vector3(x, 0.0, z),
			rng.randf_range(0.6, 1.15),
			rng.randf_range(0.9, 1.7),
			rng.randf_range(0.0, TAU)
		)
		placed += 1
	field.commit(parent)
	return placed


## The grass of the builds before the meadow: 2200 single tufts in the batch.
func _legacy_grass() -> int:
	var made := 0
	for index: int in range(GRASS_COUNT):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 2.0, WorldLayout.BEACH_Z.x)
		var x: float
		if index % 3 == 0:
			x = WorldLayout.trail_x(z) + rng.randf_range(-9.0, 9.0)
		else:
			x = rng.randf_range(-640.0, 640.0)
		if absf(x - WorldLayout.trail_x(z)) < 2.6:
			continue
		_grass_tuft(Vector3(x, 0.0, z), rng.randf_range(0.7, 1.5))
		made += 1
	return made


## A small clearing with log seats and a stone fire ring, a landmark the player
## can find while walking the trail.
func _camp() -> void:
	var centre := Vector3(WorldLayout.trail_x(120.0) + 16.0, 0.0, 120.0)
	for index: int in range(14):
		var angle := TAU * float(index) / 14.0
		nature.rock(centre + Vector3(cos(angle) * 1.5, 0.0, sin(angle) * 1.5), 0.28)
	for index: int in range(3):
		var angle := TAU * float(index) / 3.0
		var seat := centre + Vector3(cos(angle) * 2.6, 0.0, sin(angle) * 2.6)
		geo.add_cylinder("bark", seat, 0.3, 0.55, 7, 0.28, 1.0)
	geo.add_floor("dirt", centre + Vector3(0.0, 0.04, 0.0), Vector2(3.0, 3.0))
	# A simple tripod and kettle over the fire.
	for index: int in range(3):
		var angle := TAU * float(index) / 3.0
		geo.add_cylinder("metal_dark", centre + Vector3(0.0, 0.0, 0.0), 0.04, 1.6, 5)
	geo.add_box("metal_dark", centre + Vector3(0.0, 1.5, 0.0), Vector3(0.5, 0.06, 0.5))
	geo.add_cylinder("metal", centre + Vector3(0.0, 1.05, 0.0), 0.22, 0.3, 8)


## A pond in the west of the forest: a sunken bank of stones, a water surface
## from the sea shader, reeds, lily pads and a small jetty with a rowing boat.
func _pond() -> void:
	var centre := Vector3(POND_CENTRE.x, 0.0, POND_CENTRE.y)
	# The bank: a ring of stones, two deep, and a muddy rim.
	for index: int in range(34):
		var angle := TAU * float(index) / 34.0
		nature.rock(
			centre + Vector3(cos(angle) * POND_RADIUS, -0.25, sin(angle) * POND_RADIUS),
			rng.randf_range(1.1, 2.2)
		)
	for index: int in range(22):
		var angle := TAU * (float(index) + 0.5) / 22.0
		nature.rock(
			(
				centre
				+ Vector3(cos(angle) * (POND_RADIUS + 3.2), 0.0, sin(angle) * (POND_RADIUS + 3.2))
			),
			rng.randf_range(0.8, 1.6)
		)
	geo.add_cylinder("dirt", centre + Vector3(0.0, -1.2, 0.0), POND_RADIUS + 4.0, 1.2, 24)
	var water := MeshInstance3D.new()
	water.name = "Pond"
	var plane := PlaneMesh.new()
	plane.size = Vector2(POND_RADIUS * 2.0, POND_RADIUS * 2.0)
	water.mesh = plane
	water.position = centre + Vector3(0.0, 0.03, 0.0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/water.gdshader")
	material.set_shader_parameter("shore_z", POND_CENTRE.y + POND_RADIUS)
	material.set_shader_parameter("shallow_width", POND_RADIUS * 2.0)
	material.set_shader_parameter("deep_colour", Color(0.06, 0.16, 0.12))
	material.set_shader_parameter("shallow_colour", Color(0.18, 0.34, 0.22))
	material.set_shader_parameter("wave_height", 0.03)
	material.set_shader_parameter("foam_width", 0.4)
	water.material_override = material
	parent.add_child(water)
	# Reeds around the rim.
	for _index: int in range(70):
		var angle := rng.randf_range(0.0, TAU)
		var radius := POND_RADIUS + rng.randf_range(0.2, 1.8)
		var point := centre + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		for blade: int in range(3):
			var lean := Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25))
			geo.add_quad(
				"grass_tuft",
				point + Vector3(-0.06, 0.0, 0.0),
				point + Vector3(0.06, 0.0, 0.0),
				point + lean + Vector3(0.06, 1.1, 0.0),
				point + lean + Vector3(-0.06, 1.1, 0.0),
				1.0
			)
	# Lily pads.
	for _index: int in range(24):
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(4.0, POND_RADIUS - 2.0)
		var point := centre + Vector3(cos(angle) * radius, 0.06, sin(angle) * radius)
		geo.add_floor("foliage_flat", point, Vector2(0.7, 0.7), angle, 1.0)
	# Jetty and a rowing boat.
	var jetty := centre + Vector3(0.0, 0.0, POND_RADIUS + 2.0)
	for side: int in [-1, 1]:
		for index: int in range(3):
			geo.add_cylinder(
				"wood_dark",
				jetty + Vector3(1.4 * float(side), -1.0, -6.0 + float(index) * 3.0),
				0.12,
				1.4,
				6
			)
	geo.add_floor("wood", jetty + Vector3(0.0, 0.32, -2.0), Vector2(3.2, 8.0), 0.0, 1.6)
	for index: int in range(5):
		geo.add_box(
			"wood_dark",
			jetty + Vector3(0.0, 0.24, 1.8 - float(index) * 1.0),
			Vector3(3.4, 0.16, 0.16)
		)
	var boat := centre + Vector3(POND_RADIUS * 0.45, 0.0, POND_RADIUS * 0.5)
	for side: int in [-1, 1]:
		geo.add_quad(
			"wood",
			boat + Vector3(-1.5, 0.28, 0.55 * float(side)),
			boat + Vector3(1.4, 0.28, 0.55 * float(side)),
			boat + Vector3(1.9, 0.42, 0.55 * float(side)),
			boat + Vector3(-1.9, 0.42, 0.55 * float(side)),
			1.4
		)
	geo.add_floor("wood_dark", boat + Vector3(0.0, 0.34, 0.0), Vector2(3.6, 0.7), 0.0, 1.4)
	for side: int in [-1, 1]:
		geo.add_box(
			"wood_dark", boat + Vector3(0.0, 0.5, 0.72 * float(side)), Vector3(3.6, 0.1, 0.14)
		)


## A timber lookout deck above the trail, with a ladder and a bench.
func _lookout() -> void:
	var base := Vector3(WorldLayout.trail_x(310.0) - 26.0, 0.0, 310.0)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			geo.add_cylinder(
				"bark", base + Vector3(2.0 * float(sx), 0.0, 2.0 * float(sz)), 0.18, 4.2, 8
			)
	geo.add_floor("wood", base + Vector3(0.0, 4.2, 0.0), Vector2(5.4, 5.4), 0.0, 1.6)
	geo.add_box("wood_dark", base + Vector3(0.0, 4.05, 0.0), Vector3(5.4, 0.2, 5.4))
	for side: int in [-1, 1]:
		RailKit.railing(
			geo,
			base + Vector3(-2.6, 4.3, 2.6 * float(side)),
			base + Vector3(2.6, 4.3, 2.6 * float(side)),
			1.0
		)
		RailKit.railing(
			geo,
			base + Vector3(2.6 * float(side), 4.3, -2.6),
			base + Vector3(2.6 * float(side), 4.3, 2.6),
			1.0
		)
	for index: int in range(9):
		geo.add_box(
			"wood_dark",
			base + Vector3(0.0, 0.4 + float(index) * 0.45, 3.2),
			Vector3(0.9, 0.07, 0.08)
		)
	for side: int in [-1, 1]:
		geo.add_box(
			"wood_dark", base + Vector3(0.5 * float(side), 2.0, 3.2), Vector3(0.08, 4.0, 0.08)
		)
	geo.add_box("wood", base + Vector3(0.0, 4.7, -1.8), Vector3(2.4, 0.1, 0.5))
	geo.add_box("wood", base + Vector3(0.0, 5.0, -2.05), Vector3(2.4, 0.4, 0.08))
	# A sign at the foot of the ladder.
	geo.add_box("wood_dark", base + Vector3(1.6, 0.85, 3.6), Vector3(0.1, 1.7, 0.1))
	geo.add_box("wood", base + Vector3(1.6, 1.6, 3.6), Vector3(0.9, 0.4, 0.06))


func _grass_tuft(base: Vector3, height: float) -> void:
	var size := rng.randf_range(0.7, 1.2)
	for index: int in range(2):
		var angle := rng.randf_range(0.0, TAU) + float(index) * PI * 0.5
		var side := Vector3(cos(angle), 0.0, sin(angle)) * size
		geo.add_quad(
			"grass_tuft",
			base - side,
			base + side,
			base + side + Vector3.UP * height,
			base - side + Vector3.UP * height,
			1.0
		)


func _add_trunk_collision(body: StaticBody3D, centre: Vector3) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 0.55
	shape.height = 3.2
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = Transform3D(Basis(), centre)
	body.add_child(collision)
