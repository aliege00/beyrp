class_name SuburbBuilder
extends RefCounted
## Detached houses with gardens, fences, garages and patios.
##
## Each house is walkable: a hallway, two bedrooms, a bathroom, a kitchen and a
## living room, with a real front door and windows. The pitched roof is drawn
## as two sloped quads plus two gables, so it does not read as a box.

const WALL: float = 0.26
const HOUSE_W: float = 13.0
const HOUSE_D: float = 10.0
const STOREY: float = 3.0

var geo: WorldGeo
var parent: Node3D
var nature: NatureKit
var rng := RandomNumberGenerator.new()


func _init(batch: WorldGeo, root: Node3D, plants: NatureKit) -> void:
	geo = batch
	parent = root
	nature = plants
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
		_house(Vector3(point.x, 0.0, point.y), faces_street, kit, index % 3)
		stats["houses"] = int(stats["houses"]) + 1
	return stats


func _house(origin: Vector3, facing: float, kit: BuildingKit, variant: int) -> void:
	var wall_id := StringName(["stucco", "brick", "stucco"][variant % 3])
	var half_w := HOUSE_W * 0.5
	var half_d := HOUSE_D * 0.5
	var wall_height := STOREY
	# Foundation and floor.
	kit.floor_slab("tiles", origin, Vector2(HOUSE_W, HOUSE_D), 0.06)
	kit.solid(
		"concrete", origin + Vector3(0.0, -0.15, 0.0), Vector3(HOUSE_W + 0.6, 0.3, HOUSE_D + 0.6)
	)
	# Exterior walls.
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, -half_d),
		origin + Vector3(half_w, 0.0, -half_d),
		0.06,
		wall_height
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, half_d),
		origin + Vector3(half_w, 0.0, half_d),
		0.06,
		wall_height
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, -half_d),
		origin + Vector3(-half_w, 0.0, half_d),
		0.06,
		wall_height
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(half_w, 0.0, -half_d),
		origin + Vector3(half_w, 0.0, half_d),
		0.06,
		wall_height
	)
	# Front door on the street side, with a step and a canopy.
	var front_z := half_d * facing
	var door := origin + Vector3(0.0, 0.06, front_z)
	geo.add_box("wood_dark", door + Vector3(0.0, 1.05, 0.0), Vector3(1.15, 2.1, 0.12))
	geo.add_box("ceramic", door + Vector3(0.0, 1.05, -0.06 * facing), Vector3(0.16, 0.16, 0.06))
	geo.add_box("concrete", door + Vector3(0.0, 0.02, 0.7 * facing), Vector3(2.6, 0.12, 1.4))
	geo.add_box("awning", door + Vector3(0.0, 2.55, 0.8 * facing), Vector3(2.8, 0.12, 1.8))
	geo.add_box("metal_dark", door + Vector3(0.0, 2.35, 0.05 * facing), Vector3(2.8, 0.08, 0.08))
	# Interior: hallway across the front, living room and kitchen behind it.
	var interior := origin + Vector3(0.0, 0.06, 0.0)
	kit.wall_with_door(
		StringName("paint"),
		interior + Vector3(-half_w + 0.2, 0.0, front_z * 0.45),
		interior + Vector3(half_w - 0.2, 0.0, front_z * 0.45),
		0.06,
		wall_height,
		HOUSE_W * 0.32,
		1.0,
		2.1
	)
	kit.wall_with_door(
		StringName("paint"),
		interior + Vector3(1.5, 0.0, -half_d + 0.2),
		interior + Vector3(1.5, 0.0, front_z * 0.45),
		0.06,
		wall_height,
		5.5,
		1.0,
		2.1
	)
	# Living room on the sunny side, kitchen on the other.
	var living := origin + Vector3(-2.6, 0.06, 0.4 * facing)
	kit.sofa(living + Vector3(0.0, 0.0, 1.4 * facing), Vector2(2.4, 1.0), PI)
	kit.table(living + Vector3(0.0, 0.0, -0.4 * facing), Vector2(1.4, 0.8))
	kit.room_dressing(living + Vector3(0.0, 0.0, 0.2 * facing), 0.0 if facing > 0.0 else PI)
	kit.detail("wood_dark", living + Vector3(0.0, 0.3, 2.6 * facing), Vector3(1.8, 0.6, 0.4))
	kit.kitchen(origin + Vector3(3.4, 0.06, -2.6 * facing), 0.0 if facing > 0.0 else PI, 3.2)
	kit.table(origin + Vector3(2.8, 0.06, 0.6 * facing), Vector2(1.2, 0.9))
	kit.chair(origin + Vector3(2.8, 0.06, 1.7 * facing), 0.0)
	kit.chair(origin + Vector3(2.8, 0.06, -0.5 * facing), PI)
	# Bedrooms at the back.
	var bedroom_a := origin + Vector3(-3.4, 0.06, -2.6 * facing)
	var bedroom_b := origin + Vector3(3.2, 0.06, -2.6 * facing)
	kit.bed(bedroom_a + Vector3(0.0, 0.0, -0.6 * facing), 0.0, 1.6, 2.0)
	kit.wardrobe(bedroom_a + Vector3(1.9, 0.0, 0.0), PI * 0.5, 1.6)
	kit.bed(bedroom_b + Vector3(0.0, 0.0, -0.6 * facing), 0.0, 1.4, 1.9)
	kit.wardrobe(bedroom_b + Vector3(-1.9, 0.0, 0.0), PI * 0.5, 1.6)
	# Bathroom between the bedrooms.
	var bath := origin + Vector3(0.0, 0.06, -2.0 * facing)
	kit.bathroom(bath, 0.0, Vector2(2.2, 2.2))
	geo.add_box(
		"paint", origin + Vector3(0.0, wall_height - 0.06, 0.0), Vector3(HOUSE_W, 0.12, HOUSE_D)
	)
	# Pitched roof. Ridge runs along X.
	var eave_y := wall_height + 0.12
	var ridge_y := eave_y + 2.0
	for side: int in [-1, 1]:
		var z_eave := half_d * 0.55 * float(side) + 0.55 * float(side)
		geo.add_quad(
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
		geo.add_triangle(
			wall_id,
			origin + Vector3(x, eave_y, -half_d - 0.55),
			origin + Vector3(x, eave_y, half_d + 0.55),
			origin + Vector3(x, ridge_y, 0.0),
			2.4
		)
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
	geo.add_quad(
		"roof",
		garage + Vector3(-3.4, 2.8, -3.3),
		garage + Vector3(-3.4, 3.6, 0.0),
		garage + Vector3(3.4, 3.6, 0.0),
		garage + Vector3(3.4, 2.8, -3.3),
		2.4
	)
	geo.add_quad(
		"roof",
		garage + Vector3(-3.4, 2.8, 3.3),
		garage + Vector3(-3.4, 3.6, 0.0),
		garage + Vector3(3.4, 3.6, 0.0),
		garage + Vector3(3.4, 2.8, 3.3),
		2.4
	)
	geo.add_floor(
		"concrete", origin + Vector3(garage_x, 0.07, half_d * facing + 3.4), Vector2(6.0, 8.0)
	)
	_garden(origin, facing, kit)
	# Garden fence around the plot.
	_fence(origin, facing)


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
	# Barbecue.
	geo.add_box("metal_dark", patio + Vector3(2.2, 0.5, -1.4), Vector3(0.9, 0.9, 0.6))
	geo.add_box("metal", patio + Vector3(2.2, 0.95, -1.4), Vector3(0.95, 0.1, 0.65))
	# Flower beds against the house.
	for index: int in range(3):
		var bed := (
			origin + Vector3(-half_w + 1.6 + float(index) * 3.4, 0.0, (half_w + 1.0) * facing * 0.0)
		)
		bed += Vector3(0.0, 0.0, (HOUSE_D * 0.5 + 0.9) * facing)
		geo.add_floor("soil_dark", bed + Vector3(0.0, 0.05, 0.0), Vector2(2.6, 1.2))
		for _flower: int in range(9):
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
	geo.add_quad(
		"roof",
		shed + Vector3(-1.5, 2.2, -1.3),
		shed + Vector3(-1.5, 2.8, 0.0),
		shed + Vector3(1.5, 2.8, 0.0),
		shed + Vector3(1.5, 2.2, -1.3),
		2.4
	)
	geo.add_quad(
		"roof",
		shed + Vector3(-1.5, 2.2, 1.3),
		shed + Vector3(-1.5, 2.8, 0.0),
		shed + Vector3(1.5, 2.8, 0.0),
		shed + Vector3(1.5, 2.2, 1.3),
		2.4
	)
	geo.add_box("wood_dark", shed + Vector3(0.0, 1.0, 1.12), Vector3(0.9, 1.9, 0.08))
	for index: int in range(2):
		geo.add_cylinder(
			"metal_dark", origin + Vector3(-half_w, 0.0, -1.0 - float(index) * 2.0), 0.06, 2.2, 6
		)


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
