class_name SuburbBuilder
extends RefCounted
## Detached houses with gardens, fences, garages and patios.
##
## Each house is walkable and has a real floor plan: a hallway from the front
## door, a living room, a kitchen with a dining table, two bedrooms, a
## bathroom, a storage room, and a hallway with a coat rack and pictures. The
## rooms are split by walls with door openings, so they read as rooms and not
## as one open box. The pitched roof is drawn as two sloped quads plus two
## gables, so it does not read as a box either.

const WALL: float = 0.26
const HOUSE_W: float = 13.0
const HOUSE_D: float = 10.0
const STOREY: float = 3.0
## Inside face of the exterior walls.
const INNER_W: float = HOUSE_W * 0.5 - 0.3
const INNER_D: float = HOUSE_D * 0.5 - 0.3
const FLOOR_Y: float = 0.06

var geo: WorldGeo
var parent: Node3D
var nature: NatureKit
var rng := RandomNumberGenerator.new()
## False in the density report's baseline run: the old flower beds stay thin.
var dense: bool = true


func _init(batch: WorldGeo, root: Node3D, plants: NatureKit, full: bool = true) -> void:
	geo = batch
	parent = root
	nature = plants
	dense = full
	rng.seed = 3311


func build() -> Dictionary:
	var stats := {"houses": 0}
	var positions := WorldLayout.house_positions()
	for index: int in range(positions.size()):
		var point: Vector2 = positions[index]
		var faces_street := 1.0 if point.y < WorldLayout.SUBURB_STREET_Z else -1.0
		var body := StaticBody3D.new()
		body.name = "House_%d" % index
		parent.add_child(body)
		var kit := BuildingKit.new(geo, body)
		_house(Vector3(point.x, 0.0, point.y), faces_street, kit, index % 3, index)
		stats["houses"] = int(stats["houses"]) + 1
	return stats


func _house(origin: Vector3, facing: float, kit: BuildingKit, variant: int, index: int) -> void:
	var wall_id := StringName(["stucco", "brick", "stucco"][variant % 3])
	var half_w := HOUSE_W * 0.5
	var half_d := HOUSE_D * 0.5
	var wall_height := STOREY
	# Foundation and floor.
	kit.floor_slab("tiles", origin, Vector2(HOUSE_W, HOUSE_D), FLOOR_Y)
	kit.solid(
		"concrete", origin + Vector3(0.0, -0.15, 0.0), Vector3(HOUSE_W + 0.6, 0.3, HOUSE_D + 0.6)
	)
	# Exterior walls. The street side has a door bay between two window walls.
	kit.windowed_wall(
		wall_id,
		"glass",
		_at(origin, facing, -half_w, -half_d),
		_at(origin, facing, half_w, -half_d),
		FLOOR_Y,
		wall_height
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		_at(origin, facing, -half_w, -half_d),
		_at(origin, facing, -half_w, half_d),
		FLOOR_Y,
		wall_height
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		_at(origin, facing, half_w, -half_d),
		_at(origin, facing, half_w, half_d),
		FLOOR_Y,
		wall_height
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		_at(origin, facing, -half_w, half_d),
		_at(origin, facing, -1.3, half_d),
		FLOOR_Y,
		wall_height
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		_at(origin, facing, 1.3, half_d),
		_at(origin, facing, half_w, half_d),
		FLOOR_Y,
		wall_height
	)
	kit.wall_with_door(
		wall_id,
		_at(origin, facing, -1.3, half_d),
		_at(origin, facing, 1.3, half_d),
		FLOOR_Y,
		wall_height,
		1.3,
		1.35,
		2.2
	)
	# Front door, step and canopy.
	var door := _at(origin, facing, 0.0, half_d)
	geo.add_box("wood_dark", door + Vector3(0.0, 1.06, 0.0), Vector3(1.25, 2.1, 0.1))
	geo.add_box("ceramic", door + Vector3(0.35, 1.02, -0.03 * facing), Vector3(0.14, 0.14, 0.06))
	geo.add_box("concrete", door + Vector3(0.0, 0.02, 0.7 * facing), Vector3(2.8, 0.12, 1.4))
	geo.add_box("awning", door + Vector3(0.0, 2.6, 0.8 * facing), Vector3(3.0, 0.12, 1.8))
	geo.add_box("metal_dark", door + Vector3(0.0, 2.38, 0.05 * facing), Vector3(3.0, 0.08, 0.08))
	# House number plate and a porch lamp.
	geo.add_box("metal", door + Vector3(0.95, 1.6, 0.04 * facing), Vector3(0.3, 0.22, 0.03))
	geo.add_box("lamp", door + Vector3(-1.1, 2.35, 0.06 * facing), Vector3(0.18, 0.26, 0.14))
	# Inside: floor plan, walls, doors, ceiling and furniture.
	_interior(origin, facing, kit)
	# Ceiling, then the pitched roof. Ridge runs along X.
	geo.add_floor(
		"paint", origin + Vector3(0.0, FLOOR_Y + wall_height - 0.08, 0.0), Vector2(HOUSE_W, HOUSE_D)
	)
	var eave_y := wall_height + 0.12
	var ridge_y := eave_y + 2.0
	for side: int in [-1, 1]:
		var z_eave := half_d * 0.55 * float(side) + 0.55 * float(side)
		geo.add_roof_quad(
			"roof",
			origin + Vector3(-half_w - 0.7, eave_y, z_eave),
			origin + Vector3(-half_w - 0.7, ridge_y, 0.0),
			origin + Vector3(half_w + 0.7, ridge_y, 0.0),
			origin + Vector3(half_w + 0.7, eave_y, z_eave),
			2.4
		)
		# Fascia board under the eave.
		geo.add_box(
			"wood_dark",
			origin + Vector3(0.0, eave_y - 0.12, z_eave),
			Vector3(HOUSE_W + 1.4, 0.24, 0.16)
		)
	# Gable ends.
	for side: int in [-1, 1]:
		var x := half_w * float(side)
		var eave_front := origin + Vector3(x, eave_y, half_d + 0.55)
		var eave_back := origin + Vector3(x, eave_y, -half_d - 0.55)
		var peak := origin + Vector3(x, ridge_y, 0.0)
		# The normal must point away from the house on both ends: the left
		# gable winds back-to-front, the right one front-to-back.
		if side < 0:
			geo.add_triangle(wall_id, eave_back, eave_front, peak, 2.4)
		else:
			geo.add_triangle(wall_id, eave_front, eave_back, peak, 2.4)
		geo.add_box(
			"metal_dark",
			origin + Vector3(x + 0.06 * float(side), eave_y + 0.8, 0.0),
			Vector3(0.06, 1.0, 0.7)
		)
	# Chimney.
	geo.add_box(
		"brick", origin + Vector3(-half_w * 0.55, ridge_y + 0.6, 0.0), Vector3(1.4, 2.0, 1.4)
	)
	geo.add_box(
		"brick", origin + Vector3(-half_w * 0.55, ridge_y + 1.65, 0.0), Vector3(1.7, 0.16, 1.7)
	)
	# Garage, driveway and garden.
	var garage_x := half_w + 3.6
	var garage := origin + Vector3(garage_x, 0.0, half_d * 0.15 * facing)
	kit.solid("concrete", garage + Vector3(0.0, 1.4, 0.0), Vector3(6.0, 2.8, 6.0))
	geo.add_box("metal", garage + Vector3(0.0, 1.3, 3.02 * facing), Vector3(4.6, 2.4, 0.1))
	for side: int in [-1, 1]:
		geo.add_roof_quad(
			"roof",
			garage + Vector3(-3.4, 2.8, 3.3 * float(side)),
			garage + Vector3(-3.4, 3.6, 0.0),
			garage + Vector3(3.4, 3.6, 0.0),
			garage + Vector3(3.4, 2.8, 3.3 * float(side)),
			2.4
		)
	geo.add_floor(
		"concrete", origin + Vector3(garage_x, 0.07, half_d * facing + 3.4), Vector2(6.0, 8.0)
	)
	_garden(origin, facing, kit)
	_fence(origin, facing)
	_street_details(origin, facing, index, variant)


## The floor plan: hallway, living room, kitchen and dining, two bedrooms, a
## bathroom and a storage room.
func _interior(origin: Vector3, facing: float, kit: BuildingKit) -> void:
	var wall_id := StringName("paint")
	var height := STOREY - FLOOR_Y
	# Long walls either side of the 2.2 m hallway.
	_wall_z(kit, wall_id, origin, facing, -1.1, -INNER_D, 0.2, -2.2, height)
	_wall_z(kit, wall_id, origin, facing, -1.1, 0.2, INNER_D, 2.5, height)
	_wall_z(kit, wall_id, origin, facing, 1.1, -INNER_D, -2.7, -3.8, height)
	_wall_z(kit, wall_id, origin, facing, 1.1, -2.7, 0.2, -1.4, height)
	_wall_z(kit, wall_id, origin, facing, 1.1, 0.2, INNER_D, 2.5, height)
	# Cross walls: living room, kitchen, bathroom and storage.
	_wall_x(kit, wall_id, origin, facing, 0.2, -INNER_W, -1.1, height, -99.0)
	_wall_x(kit, wall_id, origin, facing, 0.2, 1.1, INNER_W, height, -99.0)
	_wall_x(kit, wall_id, origin, facing, -2.7, 1.1, INNER_W, height, 2.6)
	_wall_z(kit, wall_id, origin, facing, 4.0, -INNER_D, -2.7, -99.0, height)
	# Skirting boards along the hallway.
	for side: int in [-1, 1]:
		geo.add_box(
			"wood_dark", _at(origin, facing, 1.02 * float(side), 1.0), Vector3(0.06, 0.16, 6.6)
		)
	# Living room, front left.
	var living := _at(origin, facing, -3.7, 2.6)
	var sofa_yaw := PI if facing > 0.0 else 0.0
	kit.sofa(_at(origin, facing, -3.7, 4.2), Vector2(2.5, 1.0), sofa_yaw)
	kit.table(_at(origin, facing, -3.7, 2.7), Vector2(1.5, 0.8))
	kit.room_dressing(_at(origin, facing, -3.8, 2.4), 0.0 if facing > 0.0 else PI)
	kit.detail("wood_dark", _at(origin, facing, -3.7, 0.8), Vector3(2.0, 0.55, 0.4))
	geo.add_box("glass_dark", _at(origin, facing, -3.7, 1.02), Vector3(1.5, 0.85, 0.06))
	geo.add_box("wood_dark", _at(origin, facing, -3.7, 0.85), Vector3(1.8, 0.12, 0.36))
	geo.add_floor("cloth_teal", living + Vector3(0.0, 0.01, 0.0), Vector2(2.6, 1.9), 0.0, 0.8)
	# Kitchen and dining, front right.
	kit.kitchen(_at(origin, facing, 3.4, 4.3), 0.0 if facing < 0.0 else PI, 3.4)
	kit.table(_at(origin, facing, 3.3, 2.1), Vector2(1.7, 0.95))
	for chair: int in range(4):
		var angle := TAU * float(chair) / 4.0
		var seat := (
			_at(origin, facing, 3.3, 2.1) + Vector3(cos(angle) * 1.35, 0.0, sin(angle) * 0.95)
		)
		kit.chair(seat, angle)
	geo.add_floor("tiles", _at(origin, facing, 3.4, 3.9), Vector2(3.0, 1.6), 0.0, 1.6)
	# Wall shelves and a clock over the dining table.
	geo.add_box("wood", _at(origin, facing, 5.9, 2.1), Vector3(0.3, 0.06, 1.4))
	geo.add_box(
		"ceramic", _at(origin, facing, 5.9, 2.1) + Vector3.UP * 0.35, Vector3(0.28, 0.3, 0.28)
	)
	geo.add_box("paint", _at(origin, facing, 1.5, 2.4) + Vector3.UP * 1.9, Vector3(0.05, 0.5, 0.5))
	# Bedroom A, back left.
	var bedroom_a := _at(origin, facing, -3.9, -2.6)
	kit.bed(_at(origin, facing, -5.0, -2.7), PI * 0.5, 1.6, 2.0)
	kit.wardrobe(_at(origin, facing, -3.0, -0.1), 0.0, 1.8)
	kit.detail("wood", _at(origin, facing, -4.9, -1.2), Vector3(0.5, 0.55, 0.5))
	kit.detail(
		"lamp", _at(origin, facing, -4.9, -1.2) + Vector3.UP * 0.72, Vector3(0.26, 0.35, 0.26)
	)
	geo.add_floor("fabric_bed", bedroom_a + Vector3(0.0, 0.01, 0.0), Vector2(2.8, 1.6), 0.0, 1.0)
	geo.add_box("wood", _at(origin, facing, -5.6, -4.5), Vector3(0.6, 0.5, 0.4))
	# Bedroom B, back right.
	var bedroom_b := _at(origin, facing, 3.6, -1.3)
	kit.bed(_at(origin, facing, 5.0, -1.3), -PI * 0.5, 1.4, 2.0)
	kit.wardrobe(_at(origin, facing, 2.5, -0.1), 0.0, 1.6)
	kit.detail("wood", _at(origin, facing, 4.6, -2.3) + Vector3.UP * 0.55, Vector3(0.5, 0.55, 0.5))
	geo.add_floor("fabric_bed", bedroom_b + Vector3(0.0, 0.01, 0.0), Vector2(2.4, 1.4), 0.0, 1.0)
	geo.add_box(
		"fabric_red", _at(origin, facing, 5.9, -1.3) + Vector3.UP * 1.55, Vector3(0.05, 0.6, 0.8)
	)
	# Bathroom, back right corner.
	kit.bathroom(_at(origin, facing, 2.5, -3.8), 0.0, Vector2(2.6, 2.0))
	geo.add_box("metal", _at(origin, facing, 1.5, -3.8) + Vector3.UP * 1.3, Vector3(0.06, 0.7, 0.9))
	# Storage: shelves, boxes and a washing machine.
	for index: int in range(3):
		geo.add_box(
			"wood_dark", _at(origin, facing, 5.6, -4.4 + float(index) * 0.9), Vector3(1.0, 1.8, 0.5)
		)
	kit.detail("ceramic", _at(origin, facing, 4.6, -4.5), Vector3(0.7, 0.9, 0.7))
	for index: int in range(3):
		geo.add_box(
			"wood", _at(origin, facing, 4.7, -3.0 - float(index) * 0.5), Vector3(0.4, 0.35, 0.35)
		)
	# Hallway: runner, coat rack, console table, mirror, pictures and lights.
	geo.add_floor("fabric_red", _at(origin, facing, 0.0, 1.0), Vector2(1.6, 5.4), 0.0, 1.2)
	kit.detail("wood", _at(origin, facing, 0.85, 2.4) + Vector3.UP * 0.85, Vector3(0.6, 0.06, 0.35))
	kit.detail(
		"wood_dark", _at(origin, facing, 0.9, 2.4) + Vector3.UP * 0.45, Vector3(0.08, 0.8, 0.08)
	)
	geo.add_box(
		"wood_dark", _at(origin, facing, 1.0, -0.4) + Vector3.UP * 1.6, Vector3(0.12, 1.8, 0.5)
	)
	for index: int in range(3):
		geo.add_box(
			"fabric_sofa",
			_at(origin, facing, 1.0, -0.4) + Vector3(0.0, 1.3 + float(index) * 0.3, 0.12),
			Vector3(0.2, 0.1, 0.28)
		)
	geo.add_box(
		"glass_dark", _at(origin, facing, -1.05, 1.4) + Vector3.UP * 1.6, Vector3(0.05, 0.9, 0.7)
	)
	geo.add_box(
		"fabric_red", _at(origin, facing, -1.05, 0.0) + Vector3.UP * 1.6, Vector3(0.04, 0.5, 0.7)
	)
	for room: Vector3 in [living, bedroom_a, bedroom_b, _at(origin, facing, 3.4, 2.1)]:
		geo.add_box("paint", room + Vector3.UP * (STOREY - 0.16), Vector3(0.55, 0.1, 0.55))


## A wall along Z at [param x], with one door unless [param door_z] is -99.
func _wall_z(
	kit: BuildingKit,
	wall_id: StringName,
	origin: Vector3,
	facing: float,
	x: float,
	z_a: float,
	z_b: float,
	door_z: float,
	height: float
) -> void:
	kit.wall_with_door(
		wall_id,
		_at(origin, facing, x, z_a),
		_at(origin, facing, x, z_b),
		FLOOR_Y,
		height,
		-99.0 if door_z < -50.0 else door_z - z_a,
		1.0,
		2.1
	)
	if door_z > -50.0:
		_door_leaf(origin, facing, x, door_z, true)


func _wall_x(
	kit: BuildingKit,
	wall_id: StringName,
	origin: Vector3,
	facing: float,
	z: float,
	x_a: float,
	x_b: float,
	height: float,
	door_x: float
) -> void:
	kit.wall_with_door(
		wall_id,
		_at(origin, facing, x_a, z),
		_at(origin, facing, x_b, z),
		FLOOR_Y,
		height,
		-99.0 if door_x < -50.0 else door_x - x_a,
		1.0,
		2.1
	)
	if door_x > -50.0:
		_door_leaf(origin, facing, door_x, z, false)


## An open door leaf standing next to the opening. [param along_z] is true for
## a wall that runs along Z.
func _door_leaf(origin: Vector3, facing: float, x: float, z: float, along_z: bool) -> void:
	var hinge := _at(origin, facing, x, z)
	if along_z:
		hinge += Vector3(0.0, 0.0, 0.55 * facing)
		geo.add_box("wood_dark", hinge + Vector3(0.0, 1.05, 0.0), Vector3(0.06, 2.05, 1.0))
		geo.add_box("metal", hinge + Vector3(0.03, 1.05, 0.35), Vector3(0.05, 0.14, 0.05))
	else:
		hinge += Vector3(0.55, 0.0, 0.0)
		geo.add_box("wood_dark", hinge + Vector3(0.0, 1.05, 0.0), Vector3(1.0, 2.05, 0.06))
		geo.add_box("metal", hinge + Vector3(0.35, 1.05, 0.03), Vector3(0.05, 0.14, 0.05))


func _at(origin: Vector3, facing: float, x: float, z: float) -> Vector3:
	return origin + Vector3(x, FLOOR_Y, z * facing)


func _garden(origin: Vector3, facing: float, kit: BuildingKit) -> void:
	var half_w := HOUSE_W * 0.5
	var half_d := HOUSE_D * 0.5
	# Patio with a table, chairs and a parasol.
	var patio := origin + Vector3(-half_w - 3.0, 0.0, 2.0 * facing)
	geo.add_floor("sidewalk", patio + Vector3(0.0, 0.06, 0.0), Vector2(6.0, 5.0))
	kit.table(patio, Vector2(1.4, 1.4), 0.74, "wood")
	for index: int in range(4):
		var angle := TAU * float(index) / 4.0
		kit.chair(patio + Vector3(cos(angle) * 1.3, 0.0, sin(angle) * 1.3), angle)
	geo.add_cylinder("metal_dark", patio + Vector3(0.0, 0.0, 0.9), 0.06, 2.6, 6)
	geo.add_cone("awning", patio + Vector3(0.0, 2.4, 0.9), 1.8, 0.7, 10)
	# Barbecue and a garden bench under the tree.
	geo.add_box("metal_dark", patio + Vector3(2.2, 0.5, -1.4), Vector3(0.9, 0.9, 0.6))
	geo.add_box("metal", patio + Vector3(2.2, 0.95, -1.4), Vector3(0.95, 0.1, 0.65))
	# Flower beds against the house.
	for index: int in range(3):
		var bed := origin + Vector3(-half_w + 1.6 + float(index) * 3.4, 0.0, 0.0)
		bed += Vector3(0.0, 0.0, (HOUSE_D * 0.5 + 0.9) * facing)
		geo.add_floor("soil_dark", bed + Vector3(0.0, 0.05, 0.0), Vector2(2.6, 1.2))
		for _flower: int in range(14 if dense else 9):
			var point := bed + Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-0.5, 0.5))
			geo.add_cylinder("foliage_flat", point, 0.06, rng.randf_range(0.3, 0.6), 4)
			geo.add_box(
				"fabric_red",
				point + Vector3(0.0, rng.randf_range(0.35, 0.6), 0.0),
				Vector3(0.14, 0.14, 0.14)
			)
	# A small tree and two bushes per garden.
	nature.broadleaf(origin + Vector3(half_w * 0.4 + 6.0, 0.0, -3.0 * facing), 4.5, 2.4)
	nature.bush(origin + Vector3(-half_w - 2.0, 0.0, -2.5 * facing), Vector3(2.0, 1.2, 2.0))
	nature.bush(origin + Vector3(half_w + 1.5, 0.0, 4.5 * facing), Vector3(1.6, 1.0, 1.6))
	# Garden shed and a clothes line.
	var shed := origin + Vector3(half_w + 5.0, 0.0, -half_d + 1.0)
	kit.solid("wood", shed + Vector3(0.0, 1.1, 0.0), Vector3(2.6, 2.2, 2.2))
	for side: int in [-1, 1]:
		geo.add_roof_quad(
			"roof",
			shed + Vector3(-1.5, 2.2, 1.3 * float(side)),
			shed + Vector3(-1.5, 2.8, 0.0),
			shed + Vector3(1.5, 2.8, 0.0),
			shed + Vector3(1.5, 2.2, 1.3 * float(side)),
			2.4
		)
	geo.add_box("wood_dark", shed + Vector3(0.0, 1.0, 1.12), Vector3(0.9, 1.9, 0.08))
	for index: int in range(2):
		geo.add_cylinder(
			"metal_dark", origin + Vector3(-half_w, 0.0, -1.0 - float(index) * 2.0), 0.06, 2.2, 6
		)
	# Dog house by the fence, a bike and a garden lamp.
	var kennel := origin + Vector3(-half_w - 1.0, 0.0, -6.0 * facing)
	geo.add_box("wood", kennel + Vector3(0.0, 0.5, 0.0), Vector3(1.1, 1.0, 1.2))
	geo.add_box("wood_dark", kennel + Vector3(0.0, 1.05, 0.0), Vector3(1.3, 0.12, 1.4))
	geo.add_box("glass_dark", kennel + Vector3(0.0, 0.45, 0.62), Vector3(0.5, 0.6, 0.06))
	geo.add_cylinder("metal_dark", origin + Vector3(3.0, 0.0, 8.0 * facing), 0.06, 2.2, 6)
	geo.add_box("lamp", origin + Vector3(3.0, 2.2, 8.0 * facing), Vector3(0.24, 0.3, 0.24))


## Mailbox, basketball hoop and a tricycle at the street side of each plot.
func _street_details(origin: Vector3, facing: float, index: int, variant: int) -> void:
	var half_w := HOUSE_W * 0.5
	var front := (HOUSE_D * 0.5 + 13.0) * facing
	# Mailbox on a post next to the gate.
	var box := origin + Vector3(2.8, 0.0, front)
	geo.add_cylinder("wood_dark", box, 0.07, 1.1, 6)
	geo.add_box("metal", box + Vector3(0.0, 1.2, 0.0), Vector3(0.36, 0.28, 0.5))
	geo.add_box("paint", box + Vector3(0.0, 1.24, 0.26 * facing), Vector3(0.26, 0.14, 0.03))
	# Basketball hoop over the garage door on every other house.
	if index % 2 == 0:
		var garage_x := half_w + 3.6
		geo.add_cylinder(
			"metal_dark",
			origin + Vector3(garage_x, 0.0, (HOUSE_D * 0.5 + 1.0) * facing),
			0.08,
			3.2,
			6
		)
		geo.add_box(
			"paint",
			origin + Vector3(garage_x, 3.2, (HOUSE_D * 0.5 + 0.5) * facing),
			Vector3(1.2, 0.7, 0.06)
		)
		geo.add_box(
			"metal_dark",
			origin + Vector3(garage_x, 3.15, (HOUSE_D * 0.5 + 0.75) * facing),
			Vector3(0.1, 0.1, 0.5)
		)
		geo.add_cylinder(
			"fabric_red",
			origin + Vector3(garage_x, 3.0, (HOUSE_D * 0.5 + 0.95) * facing),
			0.24,
			0.05,
			10
		)
	# A tricycle on the drive.
	if variant == 1:
		var bike := origin + Vector3(-1.8, 0.0, (HOUSE_D * 0.5 + 4.0) * facing)
		for side: int in [-1, 1]:
			geo.add_cylinder(
				"metal_dark", bike + Vector3(0.0, 0.16, 0.42 * float(side)), 0.18, 0.06, 8
			)
		geo.add_box("fabric_red", bike + Vector3(0.0, 0.42, 0.0), Vector3(0.18, 0.06, 0.7))
		geo.add_box("metal_dark", bike + Vector3(0.0, 0.55, -0.3), Vector3(0.5, 0.05, 0.05))


func _fence(origin: Vector3, facing: float) -> void:
	var half_w := HOUSE_W * 0.5 + 7.0
	var front := origin + Vector3(0.0, 0.0, (HOUSE_D * 0.5 + 14.0) * facing)
	var back := origin + Vector3(0.0, 0.0, -(HOUSE_D * 0.5 + 4.0) * facing)
	var height := 1.1
	_picket_line(
		origin + Vector3(-half_w, 0.0, back.z), origin + Vector3(half_w, 0.0, back.z), height
	)
	_picket_line(
		origin + Vector3(-half_w, 0.0, back.z), origin + Vector3(-half_w, 0.0, front.z), height
	)
	_picket_line(
		origin + Vector3(half_w, 0.0, back.z), origin + Vector3(half_w, 0.0, front.z), height
	)
	_picket_line(
		origin + Vector3(-half_w, 0.0, front.z), origin + Vector3(-2.0, 0.0, front.z), height
	)
	_picket_line(
		origin + Vector3(2.0, 0.0, front.z), origin + Vector3(half_w, 0.0, front.z), height
	)
	# Gate posts.
	for side: int in [-1, 1]:
		geo.add_box(
			"wood_dark", origin + Vector3(2.0 * float(side), 0.8, front.z), Vector3(0.2, 1.6, 0.2)
		)


func _picket_line(from: Vector3, to: Vector3, height: float) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.2:
		return
	var direction := delta / length
	var count := int(length / 0.42)
	for index: int in range(count + 1):
		var point := from + direction * (0.42 * float(index))
		geo.add_box("paint", point + Vector3.UP * height * 0.5, Vector3(0.1, height, 0.1))
	for rail: int in [-1, 1]:
		var centre := (from + to) * 0.5
		geo.add_box(
			"paint",
			Vector3(centre.x, from.y + height * (0.72 if rail > 0 else 0.3), centre.z),
			Vector3(0.06, 0.1, length),
			atan2(delta.x, delta.z)
		)
