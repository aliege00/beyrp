class_name CityBuilder
extends RefCounted
## Builds the city zone: enterable towers and apartment blocks.
##
## Every tower has a lobby on the ground floor, a corridor per floor, one
## apartment on each side of the corridor, a walkable stair core and a roof the
## player can reach. Rooms have floors, ceilings, doors, windows, kitchens,
## bathrooms and furniture, because the player can walk into every one of them.
##
## Every apartment records its living room and bedroom centre in [member
## apartments]. [NpcPopulation] reads that list and moves the households in:
## a single man, a single woman, a married couple or a group of friends.

const FLOOR_HEIGHT: float = 3.25
const CORRIDOR_HALF: float = 1.3
const CORE_WIDTH: float = 4.6
const WALL: float = 0.26

var geo: WorldGeo
var parent: Node3D
var rng := RandomNumberGenerator.new()
## Living room and bedroom centre of every apartment, for the NPC pass.
var apartments: Array[Dictionary] = []


func _init(batch: WorldGeo, root: Node3D) -> void:
	geo = batch
	parent = root
	rng.seed = 8123


## One building per [param blocks] entry, or one tall tower in a wide block.
func build(blocks: Array[Rect2]) -> Dictionary:
	var stats := {"towers": 0, "floors": 0, "units": 0}
	for block: Rect2 in blocks:
		var towers := 1 if block.size.x < 116.0 or block.size.y < 116.0 else 2
		if towers == 1:
			stats = _merge(stats, _tower(block.get_center(), block, false))
		else:
			var half_size := Vector2(block.size.x * 0.44, block.size.y * 0.8)
			var left := Rect2(
				(
					Vector2(block.position.x + block.size.x * 0.27, block.get_center().y)
					- half_size * 0.5
				),
				half_size
			)
			var right := Rect2(
				(
					Vector2(block.position.x + block.size.x * 0.73, block.get_center().y)
					- half_size * 0.5
				),
				half_size
			)
			stats = _merge(stats, _tower(left.get_center(), left, true))
			stats = _merge(stats, _tower(right.get_center(), right, true))
	return stats


func _merge(total: Dictionary, part: Dictionary) -> Dictionary:
	for key: String in part.keys():
		total[key] = int(total.get(key, 0)) + int(part[key])
	return total


## One tower: [param block] is the free rectangle, [param centre] its middle.
func _tower(centre: Vector2, block: Rect2, slim: bool) -> Dictionary:
	var width := minf(block.size.x - 8.0, 34.0 if slim else 40.0)
	var depth := minf(block.size.y - 8.0, 22.0 if slim else 26.0)
	if width < 12.0 or depth < 12.0:
		return {"towers": 0, "floors": 0, "units": 0}
	var distance_from_centre := absf(centre.x) + absf(centre.y + 540.0)
	var floors := 5
	if distance_from_centre < 300.0:
		floors = rng.randi_range(9, 13)
	elif distance_from_centre < 560.0:
		floors = rng.randi_range(5, 8)
	else:
		floors = rng.randi_range(3, 5)
	var body := StaticBody3D.new()
	body.name = "Tower_%d_%d" % [int(centre.x), int(centre.y)]
	parent.add_child(body)
	var kit := BuildingKit.new(geo, body)
	var style := _style_for(centre)
	var door_side := 0 if centre.y > -540.0 else 1
	var origin := Vector3(centre.x, 0.0, centre.y)
	_reception(origin, width, depth, kit, style, door_side)
	_street_entrance(origin, width, depth, floors, door_side)
	for floor: int in range(1, floors):
		_floor_plan(origin, width, depth, floor, kit, style)
	_roof(origin, width, depth, floors, kit)
	_balconies(origin, width, depth, floors, kit)
	return {"towers": 1, "floors": floors, "units": (floors - 1) * 2}


func _style_for(centre: Vector2) -> String:
	# A glass core with concrete and brick blocks around it: one material set
	# per tower, so draw calls stay low and the skyline still reads as a city.
	if absf(centre.x) < 150.0 and centre.y > -640.0:
		return "glass"
	if absf(centre.x) < 400.0:
		return "concrete"
	return "brick"


## Ground floor: lobby, reception desk, mailboxes, stairs and a glass shop front.
func _reception(
	origin: Vector3, width: float, depth: float, kit: BuildingKit, style: String, door_side: int
) -> void:
	var wall_id := StringName(style)
	var half_w := width * 0.5
	var half_d := depth * 0.5
	var floor_id := "tiles"
	kit.floor_slab(floor_id, origin, Vector2(width, depth), 0.02)
	# Exterior walls: south and north windows, a shop front on the street side.
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, -half_d),
		origin + Vector3(half_w, 0.0, -half_d),
		0.0,
		FLOOR_HEIGHT
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, half_d),
		origin + Vector3(half_w, 0.0, half_d),
		0.0,
		FLOOR_HEIGHT
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, -half_d),
		origin + Vector3(-half_w, 0.0, half_d),
		0.0,
		FLOOR_HEIGHT
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(half_w, 0.0, -half_d),
		origin + Vector3(half_w, 0.0, half_d),
		0.0,
		FLOOR_HEIGHT
	)
	# Glass shop front panels: one big pane per 4 m, with mullions.
	var shop_y := 1.55
	for side: int in [-1, 1]:
		var z := half_d * float(side)
		geo.add_box("glass", origin + Vector3(0.0, shop_y, z), Vector3(width - 3.0, 2.7, 0.09))
		var panes := int((width - 3.0) / 3.0)
		for pane: int in range(panes + 1):
			var x := -width * 0.5 + 1.5 + float(pane) * (width - 3.0) / float(panes)
			geo.add_box("metal_dark", origin + Vector3(x, shop_y, z), Vector3(0.12, 3.1, 0.16))
		# Awning over the shop front.
		geo.add_box(
			StringName("awning"),
			origin + Vector3(0.0, 3.05, z + 0.9 * float(side)),
			Vector3(width - 2.0, 0.16, 1.8)
		)
		geo.add_box(
			"metal_dark",
			origin + Vector3(0.0, 2.82, z + 0.05 * float(side)),
			Vector3(width - 2.0, 0.1, 0.1)
		)
	# Stair core with the first flight up.
	_stair_core(origin, half_w, 0.02, 0, kit)
	# Reception desk, planters, mailboxes.
	kit.detail(
		"wood_dark", origin + Vector3(-half_w + 4.1, 0.52, -half_d + 2.2), Vector3(4.2, 1.04, 0.8)
	)
	kit.detail(
		"metal", origin + Vector3(-half_w + 4.1, 0.02, -half_d + 1.7), Vector3(4.4, 0.06, 0.6)
	)
	for index: int in range(6):
		geo.add_box(
			"metal",
			origin + Vector3(-half_w + 1.2 + float(index) * 1.4, 1.6, -half_d + 0.45),
			Vector3(1.1, 0.5, 0.16)
		)
	for index: int in range(2):
		var planter := origin + Vector3(half_w - 1.6, 0.0, half_d - 1.6 - float(index) * 2.2)
		geo.add_box("concrete", planter + Vector3.UP * 0.3, Vector3(0.9, 0.6, 0.9))
		geo.add_box("foliage_flat", planter + Vector3.UP * 1.05, Vector3(1.0, 0.9, 1.0))
	# Ceiling with recessed lights.
	geo.add_floor("paint", origin + Vector3(0.0, FLOOR_HEIGHT - 0.04, 0.0), Vector2(width, depth))
	for index: int in range(4):
		geo.add_box(
			"paint",
			origin + Vector3(-width * 0.3 + float(index) * width * 0.2, FLOOR_HEIGHT - 0.1, 0.0),
			Vector3(0.9, 0.06, 0.9)
		)
	# Make sure the entrance side reads as the front: door frame and step.
	var front := (
		origin + Vector3(0.0, 0.0, half_d)
		if door_side == 0
		else origin + Vector3(0.0, 0.0, -half_d)
	)
	kit.solid("concrete", front + Vector3(0.0, 0.08, 0.0), Vector3(3.4, 0.16, 1.0))
	geo.add_box("metal_dark", front + Vector3(0.0, 1.35, 0.0), Vector3(3.0, 2.7, 0.12))


## Street side of one tower: drainpipes, bollards, bins, a sign box and lights.
##
## These are small boxes and cylinders on the existing materials, so the street
## reads as a street from the pavement and not only from a window. Every tower
## gets the same kit in its own place; the batcher still merges them into the
## zone chunks, so the draw calls do not change.
func _street_entrance(
	origin: Vector3, width: float, depth: float, floors: int, door_side: int
) -> void:
	var half_w := width * 0.5
	var half_d := depth * 0.5
	var front_sign := 1.0 if door_side == 0 else -1.0
	var front := origin + Vector3(0.0, 0.0, half_d * front_sign)
	var height := FLOOR_HEIGHT * float(floors)
	# One drainpipe on each corner, with a shoe at the bottom.
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var corner := (
				origin + Vector3(half_w * 0.94 * float(sx), 0.0, half_d * 0.94 * float(sz))
			)
			geo.add_cylinder("metal_dark", corner + Vector3.UP * (height * 0.5), 0.09, height, 6)
			geo.add_box("metal_dark", corner + Vector3.UP * 0.12, Vector3(0.24, 0.24, 0.24))
	# Bollards in front of the door, so the pavement has a stopping line.
	for index: int in range(3):
		var x := -1.7 + float(index) * 1.7
		geo.add_cylinder("metal_dark", front + Vector3(x, 0.0, 1.7 * front_sign), 0.1, 0.9, 8)
	# Name box over the entrance, with two downlights under it.
	geo.add_box(
		"metal_dark", front + Vector3(0.0, 3.15, 0.18 * front_sign), Vector3(3.8, 0.55, 0.14)
	)
	geo.add_box("lamp", front + Vector3(0.0, 2.82, 0.18 * front_sign), Vector3(3.4, 0.06, 0.1))
	# Two bins against the wall, one on each side of the door.
	for side: int in [-1, 1]:
		var bin_pos := front + Vector3(float(side) * (half_w - 1.4), 0.0, 0.45 * front_sign)
		geo.add_box("metal_dark", bin_pos + Vector3.UP * 0.45, Vector3(0.6, 0.9, 0.5))
		geo.add_box("metal", bin_pos + Vector3.UP * 0.92, Vector3(0.66, 0.06, 0.56))


## One upper floor: corridor, two apartments, stair core with a floor opening.
func _floor_plan(
	origin: Vector3, width: float, depth: float, floor: int, kit: BuildingKit, style: String
) -> void:
	var wall_id := StringName(style)
	var half_w := width * 0.5
	var half_d := depth * 0.5
	var base_y := FLOOR_HEIGHT * float(floor)
	var core_start := half_w - CORE_WIDTH
	var corridor_end := core_start - WALL
	# Floor slabs: four pieces leave the stair well open.
	var piece_width := (width - CORE_WIDTH) * 0.5
	kit.floor_slab(
		"wood",
		origin + Vector3(-half_w + piece_width * 0.5, 0.0, 0.0) + Vector3.UP * base_y,
		Vector2(piece_width, depth),
		base_y
	)
	kit.floor_slab(
		"wood",
		origin + Vector3(-half_w + piece_width * 1.5, 0.0, 0.0) + Vector3.UP * base_y,
		Vector2(piece_width, depth),
		base_y
	)
	# Corridor strip on top of the two slabs.
	geo.add_floor(
		"wood",
		origin + Vector3(0.0, base_y + 0.02, 0.0),
		Vector2(width - CORE_WIDTH, CORRIDOR_HALF * 2.0),
		0.0,
		1.4
	)
	# Ceiling.
	geo.add_floor(
		"paint",
		origin + Vector3(corridor_end * 0.5, base_y + FLOOR_HEIGHT - 0.04, 0.0),
		Vector2(width - CORE_WIDTH, depth)
	)
	# Exterior walls with windows.
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, -half_d),
		origin + Vector3(half_w, 0.0, -half_d),
		base_y,
		FLOOR_HEIGHT
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, half_d),
		origin + Vector3(half_w, 0.0, half_d),
		base_y,
		FLOOR_HEIGHT
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(-half_w, 0.0, -half_d),
		origin + Vector3(-half_w, 0.0, half_d),
		base_y,
		FLOOR_HEIGHT
	)
	kit.windowed_wall(
		wall_id,
		"glass",
		origin + Vector3(half_w, 0.0, -half_d),
		origin + Vector3(half_w, 0.0, half_d),
		base_y,
		FLOOR_HEIGHT
	)
	# Corridor walls with apartment doors, one unit north and one south.
	var unit_length := width - CORE_WIDTH - 0.4
	for side: int in [-1, 1]:
		var wall_z := CORRIDOR_HALF * float(side)
		kit.wall_with_door(
			"paint",
			origin + Vector3(-half_w, 0.0, wall_z),
			origin + Vector3(corridor_end, 0.0, wall_z),
			base_y,
			FLOOR_HEIGHT,
			unit_length * 0.5,
			1.15,
			2.15
		)
		_apartment(origin, width, depth, base_y, side, kit)
	_stair_core(origin, half_w, base_y, floor, kit)
	# Landing handrail and a smoke detector per floor.
	kit.railing(
		origin + Vector3(corridor_end - 0.2, base_y, -CORRIDOR_HALF),
		origin + Vector3(corridor_end - 0.2, base_y, CORRIDOR_HALF)
	)
	geo.add_box(
		"ceramic",
		origin + Vector3(-1.2, base_y + FLOOR_HEIGHT - 0.25, CORRIDOR_HALF - 0.2),
		Vector3(0.18, 0.1, 0.18)
	)


## Walkable stair core at the east end of a floor.
##
## A 1.1 m walkway runs along the corridor wall, both ends of the shaft have a
## landing, and one straight flight climbs between them. The flight changes
## direction on every floor, so a climb is one straight run per level and the
## landing at the top is always the end the player arrives at.
func _stair_core(
	origin: Vector3, half_w: float, base_y: float, floor: int, kit: BuildingKit
) -> void:
	var core_start := half_w - CORE_WIDTH
	var core_centre_x := core_start + CORE_WIDTH * 0.5
	var core_half_z := minf(3.0, half_w - 0.4)
	kit.solid(
		"paint",
		origin + Vector3(core_centre_x, base_y + FLOOR_HEIGHT * 0.5, -core_half_z),
		Vector3(CORE_WIDTH, FLOOR_HEIGHT, WALL)
	)
	kit.solid(
		"paint",
		origin + Vector3(core_centre_x, base_y + FLOOR_HEIGHT * 0.5, core_half_z),
		Vector3(CORE_WIDTH, FLOOR_HEIGHT, WALL)
	)
	# Corridor side wall with a door into the stair core.
	kit.wall_with_door(
		"paint",
		origin + Vector3(core_start, 0.0, -core_half_z),
		origin + Vector3(core_start, 0.0, core_half_z),
		base_y,
		FLOOR_HEIGHT,
		core_half_z,
		1.3,
		2.2
	)
	# Walkway and the two landings.
	kit.floor_slab(
		"tiles",
		origin + Vector3(core_start + 0.55, base_y, 0.0),
		Vector2(1.1, core_half_z * 2.0),
		base_y
	)
	for side: int in [-1, 1]:
		kit.floor_slab(
			"tiles",
			origin + Vector3(core_start + 2.55, base_y, (core_half_z - 0.45) * float(side)),
			Vector2(3.4, 0.9),
			base_y
		)
	# One straight flight, alternating north and south per floor.
	var climbs_north := floor % 2 == 0
	var start_z := (core_half_z - 1.0) if climbs_north else -(core_half_z - 1.0)
	kit.stairs(
		origin + Vector3(core_start + 2.55, base_y + 0.02, start_z),
		PI if climbs_north else 0.0,
		2.2,
		FLOOR_HEIGHT,
		(core_half_z - 1.0) * 2.0
	)
	# Railing on the open side of the walkway, and a ceiling light.
	for side: int in [-1, 1]:
		kit.railing(
			origin + Vector3(core_start + 1.1, base_y, 0.5 * float(side)),
			origin + Vector3(core_start + 1.1, base_y, (core_half_z - 0.9) * float(side)),
			1.0
		)
	geo.add_box(
		"lamp",
		origin + Vector3(core_centre_x, base_y + FLOOR_HEIGHT - 0.12, 0.0),
		Vector3(0.6, 0.08, 0.6)
	)


## One apartment. [param side] -1 is the north unit, 1 the south unit.
func _apartment(
	origin: Vector3, width: float, depth: float, base_y: float, side: int, kit: BuildingKit
) -> void:
	var half_w := width * 0.5
	var half_d := depth * 0.5
	var living_width := width - CORE_WIDTH - 0.6
	var centre_x := -half_w + living_width * 0.5
	var outer_z := (half_d - 0.35) * float(side)
	var inner_z := (CORRIDOR_HALF + 0.2) * float(side)
	var unit_centre_z := (outer_z + inner_z) * 0.5
	var centre := origin + Vector3(centre_x, base_y, unit_centre_z)
	var yaw := 0.0 if side > 0 else PI
	# Bedroom wall across the unit, with a door.
	var divider_z := (
		(inner_z + (outer_z - inner_z) * 0.45)
		if side > 0
		else (inner_z + (outer_z - inner_z) * 0.45)
	)
	var divider := origin + Vector3(0.0, base_y, divider_z)
	kit.wall_with_door(
		"paint",
		Vector3(origin.x - half_w + 0.2, divider.y, divider.z),
		Vector3(origin.x + living_width - 0.2, divider.y, divider.z),
		base_y,
		FLOOR_HEIGHT,
		4.0,
		1.0,
		2.1
	)
	# Bathroom in the quiet corner, two walls and a door.
	var bath_size := Vector2(2.4, 2.0)
	var bath_sign := float(side)
	var bath_centre := Vector3(
		origin.x + living_width - bath_size.x * 0.5 - 0.2,
		base_y,
		outer_z - bath_size.y * 0.5 * bath_sign
	)
	kit.wall_with_door(
		"paint",
		Vector3(bath_centre.x - bath_size.x * 0.5, base_y, bath_centre.z),
		Vector3(bath_centre.x + bath_size.x * 0.5, base_y, bath_centre.z),
		base_y,
		FLOOR_HEIGHT,
		bath_size.x * 0.5,
		0.9,
		2.1
	)
	kit.solid(
		"paint",
		bath_centre + Vector3.UP * (FLOOR_HEIGHT * 0.5) + Vector3(-bath_size.x * 0.5, 0.0, 0.0),
		Vector3(WALL, FLOOR_HEIGHT, bath_size.y)
	)
	kit.bathroom(bath_centre - Vector3(0.0, 0.0, 0.1), yaw, bath_size)
	# Living room: sofa, TV, coffee table, rug, dining table, kitchen.
	var living := Vector3(centre.x, base_y, origin.z + (outer_z + divider_z) * 0.5)
	var facing := Basis(Vector3.UP, yaw)
	kit.sofa(
		living + Vector3(0.0, 0.0, -0.9 * bath_sign) + facing * Vector3(-1.6, 0.0, 0.0),
		Vector2(2.2, 0.95),
		yaw
	)
	kit.detail(
		"wood_dark",
		living + Vector3(0.0, 0.42, 0.2 * bath_sign) + facing * Vector3(-1.6, 0.0, 0.0),
		Vector3(1.1, 0.06, 0.6)
	)
	kit.detail(
		"wood_dark",
		living + Vector3(0.0, 0.22, 0.2 * bath_sign) + facing * Vector3(-1.6, 0.0, 0.0),
		Vector3(1.0, 0.44, 0.5)
	)
	geo.add_box(
		"wood_dark",
		living + Vector3(0.0, 0.3, 1.9 * bath_sign) + facing * Vector3(-1.6, 0.0, 0.0),
		Vector3(1.8, 0.6, 0.4),
		yaw
	)
	geo.add_box(
		"glass_dark",
		living + Vector3(0.0, 0.85, 1.88 * bath_sign) + facing * Vector3(-1.6, 0.0, 0.0),
		Vector3(1.5, 0.85, 0.06),
		yaw
	)
	kit.room_dressing(living + facing * Vector3(0.4, 0.0, 0.0), yaw)
	kit.table(living + facing * Vector3(2.4, 0.0, 1.0 * bath_sign), Vector2(1.4, 0.9))
	kit.chair(living + facing * Vector3(2.4, 0.0, -0.1 * bath_sign), yaw)
	kit.chair(living + facing * Vector3(2.4, 0.0, 2.1 * bath_sign), yaw + PI)
	kit.kitchen(
		(
			origin
			+ Vector3(living.x - origin.x, base_y, outer_z - 0.5 * bath_sign)
			+ facing * Vector3(2.0, 0.0, 0.0)
		),
		yaw,
		3.0
	)
	# Bedroom: bed, wardrobe, nightstand, lamp.
	var bedroom := Vector3(centre.x, base_y, origin.z + (divider_z + inner_z) * 0.5)
	var bed_centre := (
		bedroom + facing * Vector3(-1.4, 0.0, 0.0) + Vector3(0.0, 0.0, -0.4 * bath_sign)
	)
	kit.bed(bed_centre, yaw, 1.6, 2.0)
	kit.wardrobe(bedroom + facing * Vector3(2.2, 0.0, 0.9 * bath_sign), yaw + PI * 0.5, 1.8)
	kit.detail(
		"wood", bed_centre + facing * Vector3(1.3, 0.0, 0.9 * bath_sign), Vector3(0.5, 0.55, 0.5)
	)
	kit.detail(
		"paint", bed_centre + facing * Vector3(1.3, 0.78, 0.9 * bath_sign), Vector3(0.26, 0.4, 0.26)
	)
	geo.add_floor("fabric_bed", bedroom + Vector3(0.0, 0.03, 0.0), Vector2(2.6, 1.0), yaw, 1.0)
	# Ceiling light.
	geo.add_box(
		"paint", Vector3(centre.x, base_y + FLOOR_HEIGHT - 0.12, centre.z), Vector3(0.5, 0.1, 0.5)
	)
	apartments.append({"living": living, "bedroom": bedroom, "yaw": yaw})


## Roof: parapet, AC units, water tank and an antenna.
func _roof(origin: Vector3, width: float, depth: float, floors: int, kit: BuildingKit) -> void:
	var base_y := FLOOR_HEIGHT * float(floors)
	var half_w := width * 0.5
	var half_d := depth * 0.5
	kit.floor_slab("concrete", origin, Vector2(width, depth), base_y)
	kit.solid(
		"concrete", origin + Vector3(0.0, base_y + 0.5, -half_d + 0.15), Vector3(width, 1.0, 0.3)
	)
	kit.solid(
		"concrete", origin + Vector3(0.0, base_y + 0.5, half_d - 0.15), Vector3(width, 1.0, 0.3)
	)
	kit.solid(
		"concrete", origin + Vector3(-half_w + 0.15, base_y + 0.5, 0.0), Vector3(0.3, 1.0, depth)
	)
	kit.solid(
		"concrete", origin + Vector3(half_w - 0.15, base_y + 0.5, 0.0), Vector3(0.3, 1.0, depth)
	)
	for index: int in range(3):
		var unit_pos := (
			origin
			+ Vector3(
				-width * 0.28 + float(index) * width * 0.28,
				base_y,
				-depth * 0.2 + rng.randf_range(-2.0, 2.0)
			)
		)
		geo.add_box("metal", unit_pos + Vector3.UP * 0.75, Vector3(2.4, 1.5, 1.6))
		geo.add_box("metal_dark", unit_pos + Vector3.UP * 0.75, Vector3(2.5, 0.1, 1.7))
		geo.add_cylinder("metal_dark", unit_pos + Vector3.UP * 1.5, 0.55, 0.25, 10)
	# Water tank on a steel frame.
	var tank := origin + Vector3(width * 0.32, base_y, depth * 0.3)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			geo.add_box(
				"metal_dark",
				tank + Vector3(1.0 * float(sx), 0.7, 1.0 * float(sz)),
				Vector3(0.12, 1.4, 0.12)
			)
	geo.add_cylinder("metal", tank + Vector3.UP * 1.4, 1.3, 2.0, 12)
	geo.add_cylinder("metal_dark", tank + Vector3.UP * 3.4, 1.35, 0.12, 12)
	# Antenna and the stair head house.
	geo.add_cylinder(
		"metal_dark", origin + Vector3(-width * 0.1, base_y, depth * 0.1), 0.06, 5.0, 6
	)
	geo.add_box(
		"concrete",
		origin + Vector3(half_w - CORE_WIDTH * 0.5, base_y + 1.2, 0.0),
		Vector3(CORE_WIDTH, 2.4, 6.2)
	)
	kit.railing(
		origin + Vector3(-half_w + 0.4, base_y + 1.0, -half_d + 0.4),
		origin + Vector3(half_w - 0.4, base_y + 1.0, -half_d + 0.4),
		0.5
	)


## A balcony for every other floor on the sunny side.
func _balconies(origin: Vector3, width: float, depth: float, floors: int, kit: BuildingKit) -> void:
	if rng.randf() > 0.65:
		return
	var half_d := depth * 0.5
	for floor: int in range(1, floors):
		if floor % 3 == 0:
			continue
		var base_y := FLOOR_HEIGHT * float(floor)
		for side: int in [-1, 1]:
			var centre := (
				origin + Vector3(-width * 0.18, base_y, half_d * float(side) + 0.7 * float(side))
			)
			kit.detail("concrete", centre, Vector3(5.0, 0.22, 1.6))
			kit.detail("concrete", centre + Vector3(0.0, 0.11, 0.0), Vector3(5.2, 0.1, 1.7))
			kit.railing(
				centre + Vector3(-2.5, 0.11, 0.75 * float(side)),
				centre + Vector3(2.5, 0.11, 0.75 * float(side)),
				1.0
			)
			kit.railing(
				centre + Vector3(-2.5, 0.11, -0.75 * float(side)),
				centre + Vector3(-2.5, 0.11, 0.75 * float(side)),
				1.0
			)
			kit.railing(
				centre + Vector3(2.5, 0.11, -0.75 * float(side)),
				centre + Vector3(2.5, 0.11, 0.75 * float(side)),
				1.0
			)
