class_name ForestBuilder
extends RefCounted
## The forest zone: broadleaf trees, pines, undergrowth, tall grass, rocks and
## a camp clearing. The dirt trail runs through it from the suburb to the sea.
##
## Trees are kept off the trail by [method WorldLayout.trail_x]; grass is
## denser at the trail edge, so the path reads without a fence.

const TREE_COUNT: int = 260
const GRASS_COUNT: int = 1500

var geo: WorldGeo
var parent: Node3D
var nature: NatureKit
var rng := RandomNumberGenerator.new()


func _init(batch: WorldGeo, root: Node3D, plants: NatureKit) -> void:
	geo = batch
	parent = root
	nature = plants
	rng.seed = 5150


func build() -> Dictionary:
	var stats := {"trees": 0, "grass": 0, "rocks": 0}
	var body := StaticBody3D.new()
	body.name = "ForestCollision"
	parent.add_child(body)
	var placed: Array[Vector2] = []
	var attempts := 0
	while placed.size() < TREE_COUNT and attempts < TREE_COUNT * 30:
		attempts += 1
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 8.0, WorldLayout.FOREST_Z.y - 14.0)
		var x := rng.randf_range(-470.0, 470.0)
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
		var x := rng.randf_range(-540.0, 540.0)
		if absf(x - WorldLayout.trail_x(z)) < 4.5:
			continue
		nature.bush(
			Vector3(x, 0.0, z),
			Vector3(rng.randf_range(1.0, 2.4), rng.randf_range(0.7, 1.4), rng.randf_range(1.0, 2.4))
		)
	# Tall grass, thicker at the trail edge.
	for index: int in range(GRASS_COUNT):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 2.0, WorldLayout.BEACH_Z.x)
		var x: float
		if index % 3 == 0:
			x = WorldLayout.trail_x(z) + rng.randf_range(-9.0, 9.0)
		else:
			x = rng.randf_range(-560.0, 560.0)
		if absf(x - WorldLayout.trail_x(z)) < 2.6:
			continue
		_grass_tuft(Vector3(x, 0.0, z), rng.randf_range(0.7, 1.5))
		stats["grass"] = int(stats["grass"]) + 1
	# Rocks, logs and mushrooms.
	for _index: int in range(70):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x, WorldLayout.FOREST_Z.y)
		var x := rng.randf_range(-520.0, 520.0)
		if absf(x - WorldLayout.trail_x(z)) < 3.0:
			continue
		nature.rock(Vector3(x, 0.0, z), rng.randf_range(0.5, 1.8))
		stats["rocks"] = int(stats["rocks"]) + 1
	for _index: int in range(18):
		var z := rng.randf_range(WorldLayout.FOREST_Z.x + 20.0, WorldLayout.FOREST_Z.y - 30.0)
		var x := rng.randf_range(-420.0, 420.0)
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
	return stats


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
