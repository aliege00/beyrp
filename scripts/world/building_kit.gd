class_name BuildingKit
extends RefCounted
## Walls, floors, stairs, doors and furniture shared by the city and the
## detached houses.
##
## One kit owns one [WorldGeo] batch and one [StaticBody3D]. Every structural
## piece also gets a box shape, so the player can walk inside, climb the stairs
## and stand on a balcony. The stairs are drawn as steps but collide as one
## ramp: a capsule walks up a ramp, it does not climb 0.18 m steps.

const WALL_THICKNESS: float = 0.24
const SILL_HEIGHT: float = 0.95
const WINDOW_TOP: float = 2.65

var geo: WorldGeo
var body: StaticBody3D


func _init(batch: WorldGeo, collision_body: StaticBody3D) -> void:
	geo = batch
	body = collision_body


## Solid box: drawn and collidable.
func solid(
	id: StringName, center: Vector3, size: Vector3, yaw: float = 0.0, uv_meters: float = 0.0
) -> void:
	geo.add_box(id, center, size, yaw, uv_meters)
	collide_box(center, size, yaw)


## Drawn box without collision: details the player cannot touch, like a step or
## a lamp shade.
func detail(
	id: StringName, center: Vector3, size: Vector3, yaw: float = 0.0, uv_meters: float = 0.0
) -> void:
	geo.add_box(id, center, size, yaw, uv_meters)


func collide_box(center: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	body.add_child(collision)


## A collidable slope, used for stair ramps. [param slope_degrees] is the angle
## up from horizontal, around the local X axis.
func collide_ramp(center: Vector3, size: Vector3, yaw: float, slope_degrees: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(slope_degrees))
	collision.transform = Transform3D(basis, center)
	body.add_child(collision)


## Floor slab with a top surface at [param top_y]. The slab hangs below it.
func floor_slab(
	id: StringName, center: Vector3, size: Vector2, top_y: float, yaw: float = 0.0
) -> void:
	var thickness := 0.3
	solid(
		id,
		Vector3(center.x, top_y - thickness * 0.5, center.z),
		Vector3(size.x, thickness, size.y),
		yaw
	)


## A wall between two ground points, [param height] tall, with window openings
## on every floor band.
func windowed_wall(
	wall_id: StringName,
	glass_id: StringName,
	from: Vector3,
	to: Vector3,
	base_y: float,
	height: float,
	glass_a: bool = true
) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.5:
		return
	var yaw := atan2(delta.x, delta.z)
	var direction := delta / length
	var centre := (from + to) * 0.5
	var margin := 0.9
	var usable := maxf(0.6, length - margin * 2.0)
	var count := maxi(1, int(usable / 4.6))
	var window_width := minf(2.2, usable / float(count) - 1.1)
	var spacing := usable / float(count)
	var sill := minf(SILL_HEIGHT, height * 0.5)
	var head := minf(WINDOW_TOP, base_y + height - 0.3)
	# Solid bands below and above every window.
	_detail_band(wall_id, centre, direction, yaw, length, base_y, sill, WALL_THICKNESS, 0.0)
	_detail_band(
		wall_id, centre, direction, yaw, length, head, base_y + height - head, WALL_THICKNESS, 0.0
	)
	# Solid strips: the two ends plus one pier between each pair of windows.
	var start := -length * 0.5
	for index: int in range(count + 1):
		var pier_start: float
		var pier_end: float
		if index == 0:
			pier_start = start
			pier_end = start + margin
		elif index == count:
			pier_start = start + margin + usable
			pier_end = length * 0.5
		else:
			pier_start = start + margin + spacing * float(index) - 0.45
			pier_end = pier_start + 0.9
		var pier_length := pier_end - pier_start
		if pier_length <= 0.02:
			continue
		var offset := (pier_start + pier_end) * 0.5
		var point := centre + direction * offset
		geo.add_box(
			wall_id,
			Vector3(point.x, base_y + height * 0.5, point.z),
			Vector3(WALL_THICKNESS, height, pier_length),
			yaw
		)
	if not glass_a:
		return
	# Glass, frame, sill and head trim for each window.
	var glass_height := maxf(0.2, head - sill)
	for index: int in range(count):
		var offset := start + margin + spacing * (float(index) + 0.5)
		var point := centre + direction * offset
		var base_point := Vector3(point.x, base_y, point.z)
		geo.add_box(
			glass_id,
			base_point + Vector3.UP * (sill + glass_height * 0.5),
			Vector3(0.08, glass_height, window_width),
			yaw
		)
		geo.add_box(
			"metal_dark",
			base_point + Vector3.UP * (sill - 0.05),
			Vector3(0.36, 0.1, window_width + 0.16),
			yaw
		)


## A plain wall between two points, with a door opening of [param door_width]
## at [param door_offset] metres from [param from].
func wall_with_door(
	wall_id: StringName,
	from: Vector3,
	to: Vector3,
	base_y: float,
	height: float,
	door_offset: float,
	door_width: float = 1.1,
	door_height: float = 2.2
) -> void:
	var delta := to - from
	var length := delta.length()
	if length < door_width + 0.4:
		return
	var yaw := atan2(delta.x, delta.z)
	var direction := delta / length
	var left_length := clampf(door_offset - door_width * 0.5, 0.0, length)
	var right_start := clampf(door_offset + door_width * 0.5, 0.0, length)
	var left_centre := from + direction * (left_length * 0.5)
	if left_length > 0.05:
		solid(
			wall_id,
			Vector3(left_centre.x, base_y + height * 0.5, left_centre.z),
			Vector3(WALL_THICKNESS, height, left_length),
			yaw
		)
	var right_length := length - right_start
	if right_length > 0.05:
		var right_centre := from + direction * (right_start + right_length * 0.5)
		solid(
			wall_id,
			Vector3(right_centre.x, base_y + height * 0.5, right_centre.z),
			Vector3(WALL_THICKNESS, height, right_length),
			yaw
		)
	# Lintel over the opening.
	var opening_centre := from + direction * door_offset
	var lintel_height := maxf(0.1, height - door_height)
	solid(
		wall_id,
		Vector3(opening_centre.x, base_y + door_height + lintel_height * 0.5, opening_centre.z),
		Vector3(WALL_THICKNESS, lintel_height, door_width),
		yaw
	)


## A straight stair run from [param bottom] up [param total_rise] over
## [param total_run] towards [param yaw]. Drawn as steps, collided as a ramp.
func stairs(
	centre_bottom: Vector3,
	yaw: float,
	width: float,
	total_rise: float,
	total_run: float,
	step_id: StringName = "concrete"
) -> void:
	var steps := maxi(4, int(total_rise / 0.26))
	var step_rise := total_rise / float(steps)
	var step_run := total_run / float(steps)
	var direction := Vector3(sin(yaw), 0.0, cos(yaw))
	for index: int in range(steps):
		var offset := step_run * (float(index) + 0.5)
		var point := centre_bottom + direction * offset
		var height := step_rise * float(index + 1)
		detail(
			step_id,
			Vector3(point.x, centre_bottom.y + height * 0.5, point.z),
			Vector3(width, height, step_run + 0.02),
			yaw,
			1.0
		)
	var middle := centre_bottom + direction * (total_run * 0.5)
	var slope := rad_to_deg(atan2(total_rise, total_run))
	collide_ramp(
		Vector3(middle.x, centre_bottom.y + total_rise * 0.5 + 0.05, middle.z),
		Vector3(width, 0.3, sqrt(total_run * total_run + total_rise * total_rise)),
		yaw,
		-slope
	)


## Thin rail built from posts and two bars.
func railing(from: Vector3, to: Vector3, height: float = 1.05) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.2:
		return
	var yaw := atan2(delta.x, delta.z)
	var direction := delta / length
	var posts := maxi(2, int(length / 1.6) + 1)
	for index: int in range(posts):
		var point := from + direction * (length * float(index) / float(posts - 1))
		geo.add_box("metal_dark", point + Vector3.UP * (height * 0.5), Vector3(0.06, height, 0.06))
	var centre := (from + to) * 0.5
	geo.add_box(
		"metal_dark", Vector3(centre.x, from.y + height, centre.z), Vector3(0.08, 0.06, length), yaw
	)
	geo.add_box(
		"metal_dark",
		Vector3(centre.x, from.y + height * 0.55, centre.z),
		Vector3(0.05, 0.04, length),
		yaw
	)


## A simple table with four legs and a top, at floor level [param base].
func table(
	centre: Vector3, size: Vector2, height: float = 0.74, top_id: StringName = "wood"
) -> void:
	detail(top_id, centre + Vector3.UP * height, Vector3(size.x, 0.06, size.y))
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var corner := centre + Vector3(size.x * 0.5 * float(sx), 0.0, size.y * 0.5 * float(sz))
			corner -= Vector3(0.06 * float(sx), 0.0, 0.06 * float(sz))
			detail(
				"wood_dark",
				Vector3(corner.x, corner.y + (height - 0.06) * 0.5, corner.z),
				Vector3(0.06, height - 0.06, 0.06)
			)


func chair(centre: Vector3, yaw: float = 0.0, cloth_id: StringName = "fabric_red") -> void:
	geo.add_box("wood_dark", centre + Vector3.UP * 0.45, Vector3(0.44, 0.05, 0.44), yaw)
	geo.add_box("wood_dark", centre + Vector3.UP * 0.7, Vector3(0.44, 0.5, 0.06), yaw)
	geo.add_box("wood_dark", centre + Vector3.UP * 0.22, Vector3(0.3, 0.44, 0.3), yaw)
	geo.add_box(cloth_id, centre + Vector3.UP * 0.51, Vector3(0.4, 0.06, 0.4), yaw)
	geo.add_box("wood_dark", centre + Vector3.UP * 0.7, Vector3(0.44, 0.5, 0.06), yaw)


func sofa(centre: Vector3, size: Vector2, yaw: float = 0.0) -> void:
	var cloth := "fabric_sofa"
	geo.add_box(cloth, centre + Vector3.UP * 0.32, Vector3(size.x, 0.32, size.y), yaw)
	geo.add_box(cloth, centre + Vector3.UP * 0.68, Vector3(size.x, 0.42, 0.22), yaw)
	var arm := Vector3(0.2, 0.5, size.y)
	var basis := Basis(Vector3.UP, yaw)
	geo.add_box(
		cloth, centre + Vector3.UP * 0.5 + basis * Vector3(size.x * 0.5, 0.0, 0.0), arm, yaw
	)
	geo.add_box(
		cloth, centre + Vector3.UP * 0.5 + basis * Vector3(-size.x * 0.5, 0.0, 0.0), arm, yaw
	)


func bed(centre: Vector3, yaw: float = 0.0, width: float = 1.5, length: float = 2.0) -> void:
	geo.add_box("wood_dark", centre + Vector3.UP * 0.28, Vector3(width, 0.28, length), yaw)
	geo.add_box(
		"fabric_bed", centre + Vector3.UP * 0.48, Vector3(width - 0.08, 0.18, length - 0.1), yaw
	)
	geo.add_box("paint", centre + Vector3.UP * 0.56, Vector3(width - 0.3, 0.12, 0.4), yaw)
	geo.add_box("wood_dark", centre + Vector3.UP * 0.6, Vector3(width + 0.1, 1.0, 0.1), yaw)


## Kitchen run against a wall: counter, sink, stove and fridge.
func kitchen(centre: Vector3, yaw: float, length: float = 3.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	geo.add_box("wood_dark", centre + Vector3.UP * 0.44, Vector3(length, 0.88, 0.62), yaw)
	geo.add_box(
		"tiles",
		centre + Vector3.UP * 0.9 + basis * Vector3(0.0, 0.0, -0.15),
		Vector3(length, 0.06, 0.66),
		yaw
	)
	# Splash-back tiles.
	geo.add_box(
		"tiles",
		centre + Vector3.UP * 1.35 + basis * Vector3(0.0, 0.0, -0.33),
		Vector3(length, 0.9, 0.05),
		yaw
	)
	geo.add_box(
		"metal",
		centre + Vector3.UP * 0.92 + basis * Vector3(length * 0.22, 0.0, 0.0),
		Vector3(0.5, 0.04, 0.4),
		yaw
	)
	geo.add_box(
		"metal_dark",
		centre + Vector3.UP * 0.96 + basis * Vector3(-length * 0.18, 0.0, 0.0),
		Vector3(0.6, 0.04, 0.45),
		yaw
	)
	# Fridge next to the run.
	geo.add_box(
		"ceramic",
		centre + Vector3.UP * 0.95 + basis * Vector3(length * 0.5 + 0.45, 0.0, 0.0),
		Vector3(0.75, 1.9, 0.7),
		yaw
	)


func bathroom(centre: Vector3, yaw: float, size: Vector2 = Vector2(2.2, 2.4)) -> void:
	var basis := Basis(Vector3.UP, yaw)
	# Toilet.
	var toilet := centre + basis * Vector3(size.x * 0.28, 0.0, size.y * 0.4)
	geo.add_box("ceramic", toilet + Vector3.UP * 0.2, Vector3(0.38, 0.4, 0.55), yaw)
	geo.add_box("ceramic", toilet + Vector3.UP * 0.48, Vector3(0.4, 0.06, 0.5), yaw)
	geo.add_box(
		"ceramic",
		toilet + Vector3.UP * 0.52 + basis * Vector3(0.0, 0.0, -0.28),
		Vector3(0.42, 0.6, 0.2),
		yaw
	)
	# Sink and mirror.
	var sink := centre + basis * Vector3(-size.x * 0.3, 0.0, size.y * 0.35)
	geo.add_box("ceramic", sink + Vector3.UP * 0.85, Vector3(0.6, 0.12, 0.42), yaw)
	geo.add_box("ceramic", sink + Vector3.UP * 0.45, Vector3(0.16, 0.8, 0.16), yaw)
	geo.add_quad(
		"glass_dark",
		sink + Vector3.UP * 1.6 + basis * Vector3(-0.32, 0.0, 0.3),
		sink + Vector3.UP * 1.6 + basis * Vector3(-0.32, 0.0, -0.3),
		sink + Vector3.UP * 2.05 + basis * Vector3(-0.32, 0.0, -0.3),
		sink + Vector3.UP * 2.05 + basis * Vector3(-0.32, 0.0, 0.3)
	)
	# Shower tray and glass.
	var shower := centre + basis * Vector3(-size.x * 0.25, 0.0, -size.y * 0.3)
	geo.add_box("tiles", shower + Vector3.UP * 0.06, Vector3(1.0, 0.12, 1.0), yaw)
	geo.add_box("glass_dark", shower + Vector3.UP * 1.1, Vector3(0.04, 2.0, 1.0), yaw)


## Wardrobe with two doors.
func wardrobe(centre: Vector3, yaw: float, width: float = 1.8) -> void:
	geo.add_box("wood", centre + Vector3.UP * 1.0, Vector3(width, 2.0, 0.6), yaw)
	geo.add_box(
		"metal_dark",
		centre + Vector3.UP * 1.0 + Basis(Vector3.UP, yaw) * Vector3(0.06, 0.0, 0.31),
		Vector3(0.08, 0.5, 0.03),
		yaw
	)
	geo.add_box(
		"metal_dark",
		centre + Vector3.UP * 1.0 + Basis(Vector3.UP, yaw) * Vector3(-0.06, 0.0, 0.31),
		Vector3(0.08, 0.5, 0.03),
		yaw
	)


## A rug, a wall picture and a floor lamp: the small things that stop a room
## reading as an empty box.
func room_dressing(centre: Vector3, yaw: float) -> void:
	geo.add_floor("cloth_teal", centre + Vector3.UP * 0.012, Vector2(2.2, 1.6), yaw, 0.8)
	var basis := Basis(Vector3.UP, yaw)
	geo.add_box(
		"wood_dark",
		centre + Vector3.UP * 0.1 + basis * Vector3(0.9, 0.0, -0.7),
		Vector3(0.5, 0.2, 0.5)
	)
	geo.add_box(
		"paint",
		centre + Vector3.UP * 0.75 + basis * Vector3(0.9, 0.0, -0.7),
		Vector3(0.34, 0.34, 0.34)
	)
	geo.add_box(
		"paint",
		centre + Vector3.UP * 0.12 + basis * Vector3(0.9, 0.0, -0.7),
		Vector3(0.04, 0.35, 0.04)
	)
	# Wall art on the nearest wall.
	geo.add_box(
		"fabric_red",
		centre + Vector3.UP * 1.6 + basis * Vector3(0.0, 0.0, -1.8),
		Vector3(0.9, 0.6, 0.04),
		yaw
	)
	geo.add_box(
		"wood_dark",
		centre + Vector3.UP * 1.6 + basis * Vector3(0.0, 0.0, -1.83),
		Vector3(1.0, 0.7, 0.03),
		yaw
	)


func _detail_band(
	wall_id: StringName,
	centre: Vector3,
	direction: Vector3,
	yaw: float,
	length: float,
	base_y: float,
	height: float,
	thickness: float,
	offset: float
) -> void:
	if height <= 0.02:
		return
	var point := centre + direction * offset
	geo.add_box(
		wall_id,
		Vector3(point.x, base_y + height * 0.5, point.z),
		Vector3(thickness, height, length),
		yaw
	)
