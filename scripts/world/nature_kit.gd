class_name NatureKit
extends RefCounted
## Trees, palms, bushes, tall grass and rocks.
##
## Everything is made from textured geometry: a tapered trunk from the bark
## map, branches, and leaf cards cut from a leaf texture with alpha scissor.
## A crown is a cloud of cards, not a green ball, so it reads as leaves from
## the top-down camera and still costs only a few triangles per card.

var geo: WorldGeo
var rng := RandomNumberGenerator.new()


func _init(batch: WorldGeo, seed_value: int = 991) -> void:
	geo = batch
	rng.seed = seed_value


## Broadleaf tree. [param height] is the trunk height, [param spread] the crown
## radius.
func broadleaf(base: Vector3, height: float, spread: float, leaf_id: StringName = "leaves") -> void:
	var trunk_radius := maxf(0.18, height * 0.035)
	geo.add_cylinder("bark", base, trunk_radius, height, 8, trunk_radius * 0.55, 1.4)
	# Four main branches near the top.
	var tops: Array[Vector3] = []
	for index: int in range(4):
		var angle := TAU * float(index) / 4.0 + rng.randf_range(-0.4, 0.4)
		var start := base + Vector3(0.0, height * rng.randf_range(0.55, 0.8), 0.0)
		var end := (
			start + Vector3(cos(angle) * spread * 0.55, height * 0.28, sin(angle) * spread * 0.55)
		)
		_make_limb(start, end, trunk_radius * 0.35)
		tops.append(end)
	tops.append(base + Vector3(0.0, height, 0.0))
	for branch_end: Vector3 in tops:
		_leaf_cloud(branch_end, spread * 0.55, leaf_id)
	# A low crown layer, so the tree is not hollow from below.
	_leaf_cloud(base + Vector3(0.0, height * 0.78, 0.0), spread * 0.6, leaf_id)


## Conifer: a straight trunk and stacked needle skirts.
func pine(base: Vector3, height: float, spread: float) -> void:
	var trunk_radius := maxf(0.16, height * 0.03)
	geo.add_cylinder("bark", base, trunk_radius, height * 0.95, 8, trunk_radius * 0.4, 1.4)
	var layers := 5
	for index: int in range(layers):
		var t := float(index) / float(layers - 1)
		var y := height * (0.28 + t * 0.6)
		var radius := spread * (1.0 - t * 0.72)
		var layer_height := height * 0.24
		_needle_skirt(base + Vector3(0.0, y, 0.0), radius, layer_height)


## Palm: a curved trunk with a crown of fronds.
func palm(base: Vector3, height: float) -> void:
	var lean := Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2))
	var segments := 6
	for index: int in range(segments):
		var t0 := float(index) / float(segments)
		var t1 := float(index + 1) / float(segments)
		var p0 := base + Vector3(0.0, height * t0, 0.0) + lean * t0 * t0
		var p1 := base + Vector3(0.0, height * t1, 0.0) + lean * t1 * t1
		var radius1 := 0.26 * (1.0 - t1 * 0.45)
		geo.add_cylinder("bark", p0, radius1, p1.y - p0.y, 7, radius1, 1.2)
	var crown := base + Vector3(0.0, height, 0.0) + lean
	for index: int in range(9):
		var angle := TAU * float(index) / 9.0 + rng.randf_range(-0.2, 0.2)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-direction.z, 0.0, direction.x) * 0.55
		var tip := (
			crown + direction * rng.randf_range(2.6, 3.6) + Vector3.UP * rng.randf_range(-0.5, 0.4)
		)
		var edge := crown + direction * 0.9
		geo.add_quad("palm_frond", crown, edge - side, tip, edge + side, 1.0)
		geo.add_quad("palm_frond", crown, edge + side, tip, edge - side, 1.0)
	# Coconuts.
	for index: int in range(3):
		var angle := TAU * float(index) / 3.0
		geo.add_cylinder(
			"soil_dark",
			crown + Vector3(cos(angle) * 0.35, -0.5, sin(angle) * 0.35),
			0.16,
			0.3,
			6,
			0.1
		)


## Bush or hedge volume: leaf cards over a small box, so it has depth.
func bush(centre: Vector3, size: Vector3, leaf_id: StringName = "leaves") -> void:
	var cards := maxi(6, int(size.x * size.z * 2.5))
	for _index: int in range(cards):
		var point := (
			centre
			+ Vector3(
				rng.randf_range(-size.x, size.x) * 0.5,
				rng.randf_range(0.0, size.y),
				rng.randf_range(-size.z, size.z) * 0.5
			)
		)
		var angle := rng.randf_range(0.0, TAU)
		var normal := Vector3(cos(angle), 0.0, sin(angle))
		var side := normal.cross(Vector3.UP).normalized()
		var size_card := rng.randf_range(0.5, 0.95)
		geo.add_quad(
			leaf_id,
			point - side * size_card * 0.5,
			point + side * size_card * 0.5,
			point + side * size_card * 0.5 + Vector3.UP * size_card,
			point - side * size_card * 0.5 + Vector3.UP * size_card,
			1.0
		)


## A fern: a dozen arched leaf cards around a short stem.
func fern(base: Vector3, size: float) -> void:
	var fronds := 7
	for index: int in range(fronds):
		var angle := TAU * float(index) / float(fronds) + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var side := out.cross(Vector3.UP) * 0.24 * size
		var root := base + out * 0.12 + Vector3.UP * 0.08
		var tip := base + out * 0.95 * size + Vector3.UP * 0.7 * size
		geo.add_quad("leaves", root - side, root + side, tip + side * 0.25, tip - side * 0.25, 1.0)
		geo.add_quad("leaves", root + side, root - side, tip - side * 0.25, tip + side * 0.25, 1.0)


## A few mushrooms: a pale stalk and a red or cream cap.
func mushrooms(base: Vector3, count: int) -> void:
	for index: int in range(count):
		var point := base + Vector3(rng.randf_range(-0.7, 0.7), 0.0, rng.randf_range(-0.7, 0.7))
		var height := rng.randf_range(0.12, 0.3)
		var radius := height * 0.7
		geo.add_cylinder("ceramic", point, radius * 0.32, height, 6, radius * 0.3)
		var cap := "fabric_red" if index % 2 == 0 else "cream"
		geo.add_cone(cap, point + Vector3.UP * height, radius, radius * 0.75, 7)


## A rock: a low-poly sphere scaled and tipped, with the rock map.
func rock(base: Vector3, size: float) -> void:
	var sides := 7
	var rings := 4
	var points: Array[PackedVector3Array] = []
	for ring: int in range(rings + 1):
		var phi := PI * float(ring) / float(rings)
		var row := PackedVector3Array()
		for side: int in range(sides):
			var theta := TAU * float(side) / float(sides)
			var radius := size * (0.8 + rng.randf_range(-0.18, 0.18))
			row.append(
				(
					base
					+ Vector3(
						sin(phi) * cos(theta) * radius * 1.25,
						cos(phi) * radius * 0.72 + size * 0.35,
						sin(phi) * sin(theta) * radius
					)
				)
			)
		points.append(row)
	var centre := base + Vector3.UP * size * 0.35
	for ring: int in range(rings):
		for side: int in range(sides):
			var next_side := (side + 1) % sides
			var a := points[ring][side]
			var b := points[ring][next_side]
			var c := points[ring + 1][next_side]
			var d := points[ring + 1][side]
			# The four corners are not flat, so two triangles with their own
			# normal. Each is turned to face away from the middle of the rock:
			# a quad takes the normal of its first corner and would be culled
			# on every twisted side.
			_outward_triangle(a, b, c, centre, size)
			_outward_triangle(a, c, d, centre, size)


## One rock triangle, turned so its normal points away from [param centre].
func _outward_triangle(a: Vector3, b: Vector3, c: Vector3, centre: Vector3, size: float) -> void:
	var outward := (a + b + c) / 3.0 - centre
	if (b - a).cross(c - a).dot(outward) >= 0.0:
		geo.add_triangle("rock", a, b, c, size * 0.6)
	else:
		geo.add_triangle("rock", a, c, b, size * 0.6)


## A fallen log with a cut end.
func log(from: Vector3, to: Vector3, radius: float) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.2:
		return
	var base := from + Vector3(0.0, radius, 0.0)
	for index: int in range(5):
		var t := float(index) / 5.0
		var point := base + delta * t
		geo.add_cylinder("bark", point, radius, length / 5.0, 7, radius * 0.95, 1.0)
	geo.add_cylinder(
		"wood", to + Vector3(0.0, radius, 0.0), radius * 0.95, 0.05, 7, radius * 0.9, 1.0
	)


func _make_limb(from: Vector3, to: Vector3, radius: float) -> void:
	var steps := 3
	for index: int in range(steps):
		var t0 := float(index) / float(steps)
		var t1 := float(index + 1) / float(steps)
		var point := from.lerp(to, t0)
		var height := from.lerp(to, t1).y - point.y
		geo.add_cylinder(
			"bark", point, radius * (1.0 - t0 * 0.4), height, 5, radius * (1.0 - t1 * 0.4), 1.2
		)


func _leaf_cloud(centre: Vector3, radius: float, leaf_id: StringName) -> void:
	var cards := 14
	for _index: int in range(cards):
		var point := (
			centre
			+ Vector3(
				rng.randf_range(-radius, radius) * 0.8,
				rng.randf_range(-radius, radius) * 0.55,
				rng.randf_range(-radius, radius) * 0.8
			)
		)
		var angle := rng.randf_range(0.0, TAU)
		var side := Vector3(cos(angle), 0.0, sin(angle))
		var size := rng.randf_range(radius * 0.75, radius * 1.35)
		var up := Vector3.UP * size * rng.randf_range(0.7, 1.0)
		geo.add_quad(
			leaf_id,
			point - side * size * 0.5,
			point + side * size * 0.5,
			point + side * size * 0.5 + up,
			point - side * size * 0.5 + up,
			1.0
		)


func _needle_skirt(base: Vector3, radius: float, height: float) -> void:
	var cards := 16
	for _index: int in range(cards):
		var angle := rng.randf_range(0.0, TAU)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var inner := base + out * radius * 0.12
		var outer := base + out * radius + Vector3.UP * rng.randf_range(-0.35, 0.15)
		var side := out.cross(Vector3.UP) * radius * 0.45
		geo.add_quad(
			"pine",
			inner + side,
			inner - side,
			outer - side * 0.4 + Vector3.UP * height,
			outer + side * 0.4 + Vector3.UP * height,
			1.0
		)
