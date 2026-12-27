class_name BeachBuilder
extends RefCounted
## The beach zone: a wooden promenade, drink kiosks, public toilets, beach
## showers, sun beds and parasols, lifeguard towers, palms and a volleyball
## net. The sand and the sea themselves are built by `world_builder.gd`.
##
## Every kiosk and toilet is enterable, and the toilets have stalls, sinks and
## a sign, because this is a place the player will walk into.

## Sun-bed columns along the sand. The owner asked for a busy beach, so the
## full build puts a column every 50 m with three rows and the baseline build
## keeps the old 100 m and two rows.
const BED_STEP_DENSE: float = 50.0
const BED_STEP_LEGACY: float = 100.0
const BED_ROWS_DENSE: int = 3
const BED_ROWS_LEGACY: int = 2
## Sand the beds stand on, west to east, in metres.
const SHORE_LENGTH: float = 1200.0

var geo: WorldGeo
var parent: Node3D
var nature: NatureKit
var rng := RandomNumberGenerator.new()
## False in the density report's baseline run.
var dense: bool = true


func _init(batch: WorldGeo, root: Node3D, plants: NatureKit, full: bool = true) -> void:
	geo = batch
	parent = root
	nature = plants
	dense = full
	rng.seed = 20477


func build() -> Dictionary:
	var stats := {"kiosks": 0, "toilets": 0, "umbrellas": 0, "beds": 0, "palms": 0}
	_promenade()
	var spots := WorldLayout.promenade_x()
	# Drink stands on the promenade, one every other bay.
	for index: int in range(0, spots.size(), 2):
		_kiosk(Vector3(spots[index], 0.0, WorldLayout.PROMENADE_Z + 5.5))
		stats["kiosks"] = int(stats["kiosks"]) + 1
	# Toilets behind the promenade at three places.
	for x: float in [-420.0, 0.0, 420.0]:
		_toilets(Vector3(x, 0.0, WorldLayout.BEACH_START_Z + 6.0))
		stats["toilets"] = int(stats["toilets"]) + 1
	# Showers and changing cabins.
	for x: float in [-560.0, -200.0, 200.0, 560.0]:
		_shower(Vector3(x, 0.0, WorldLayout.PROMENADE_Z - 9.0))
	for index: int in range(3):
		_cabin(Vector3(-330.0 + float(index) * 330.0, 0.0, WorldLayout.SAND_START_Z + 8.0))
	# Tiki bar and the fishing pier.
	_tiki_bar(Vector3(300.0, 0.0, WorldLayout.SAND_START_Z + 14.0))
	_pier(240.0)
	# Sun beds and parasols on the sand, one column every 50 m (100 m in the
	# baseline) and three rows deep (two in the baseline).
	var step := BED_STEP_DENSE if dense else BED_STEP_LEGACY
	var rows := BED_ROWS_DENSE if dense else BED_ROWS_LEGACY
	var column := -SHORE_LENGTH * 0.5
	while column <= SHORE_LENGTH * 0.5:
		for row: int in range(rows):
			var point := Vector3(
				column + rng.randf_range(-5.0, 5.0),
				0.0,
				WorldLayout.SAND_START_Z + 20.0 + float(row) * 30.0
			)
			_parasol(point)
			_sun_bed(point + Vector3(1.6, 0.0, 0.4), 0.0)
			_sun_bed(point + Vector3(-1.4, 0.0, 1.9), 0.2)
			_towel(point + Vector3(0.4, 0.0, 2.6))
			stats["umbrellas"] = int(stats["umbrellas"]) + 1
			stats["beds"] = int(stats["beds"]) + 2
		column += step
	# Lifeguard towers.
	for x: float in [-380.0, 420.0]:
		_lifeguard_tower(Vector3(x, 0.0, WorldLayout.SEA_Z - 52.0))
	# Flags along the promenade.
	for index: int in range(14):
		_flag(Vector3(-650.0 + float(index) * 100.0, 0.0, WorldLayout.PROMENADE_Z + 8.0), index)
	# Palms along the promenade and behind the sand.
	for x: float in range(-660, 661, 55):
		var z := WorldLayout.SAND_START_Z - 6.0 + rng.randf_range(-3.0, 4.0)
		nature.palm(
			Vector3(float(x) + rng.randf_range(-4.0, 4.0), 0.0, z), rng.randf_range(6.0, 8.5)
		)
		stats["palms"] = int(stats["palms"]) + 1
	# Volleyball courts.
	_volleyball(Vector3(-180.0, 0.0, WorldLayout.SEA_Z - 90.0))
	_volleyball(Vector3(500.0, 0.0, WorldLayout.SEA_Z - 90.0))
	# Rocks at the two ends of the beach.
	for index: int in range(30):
		var side := -1.0 if index % 2 == 0 else 1.0
		nature.rock(
			Vector3(side * rng.randf_range(680.0, 770.0), 0.0, rng.randf_range(470.0, 600.0)),
			rng.randf_range(1.2, 3.4)
		)
	# Buoy line marks the swimming area: a rope with floats.
	_buoys()
	return stats


func _promenade() -> void:
	var half := WorldLayout.HALF - 100.0
	geo.add_floor(
		"wood",
		Vector3(0.0, 0.09, WorldLayout.PROMENADE_Z),
		Vector2(half * 2.0, WorldLayout.PROMENADE_WIDTH),
		0.0,
		1.6
	)
	# Sea-side railing with a gap every 90 m for the beach steps.
	var z := WorldLayout.PROMENADE_Z + WorldLayout.PROMENADE_WIDTH * 0.5
	for index: int in range(int(half / 45.0)):
		var x := -half + float(index) * 90.0
		if int(x / 90.0) % 2 == 0:
			continue
		RailKit.railing(geo, Vector3(x, 0.1, z), Vector3(x + 60.0, 0.1, z), 1.0)
	# Lamps and benches along the promenade.
	for index: int in range(int(half / 30.0) + 1):
		var x := -half + float(index) * 30.0
		geo.add_cylinder("metal_dark", Vector3(x, 0.1, WorldLayout.PROMENADE_Z - 4.5), 0.08, 4.0, 6)
		geo.add_box("paint", Vector3(x, 4.1, WorldLayout.PROMENADE_Z - 4.5), Vector3(0.5, 0.3, 0.5))
		if index % 2 == 0:
			_bench(Vector3(x + 8.0, 0.1, WorldLayout.PROMENADE_Z - 4.0))
	# Beach stairs down to the sand.
	for x: float in [-600.0, -400.0, -200.0, 0.0, 200.0, 400.0, 600.0]:
		geo.add_box("wood", Vector3(x, 0.0, WorldLayout.PROMENADE_Z + 8.0), Vector3(8.0, 0.18, 4.0))
		geo.add_box(
			"wood", Vector3(x, -0.2, WorldLayout.PROMENADE_Z + 10.0), Vector3(8.0, 0.18, 2.0)
		)


func _bench(centre: Vector3) -> void:
	geo.add_box("wood", centre + Vector3(0.0, 0.45, 0.0), Vector3(2.0, 0.1, 0.55))
	geo.add_box("wood", centre + Vector3(0.0, 0.75, -0.25), Vector3(2.0, 0.4, 0.08))
	for side: int in [-1, 1]:
		geo.add_box(
			"metal_dark", centre + Vector3(0.8 * float(side), 0.22, 0.0), Vector3(0.08, 0.45, 0.5)
		)


## Wooden drink kiosk: counter, awning, fridge, crates, stools and a menu board.
func _kiosk(centre: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Kiosk_%d" % int(centre.x)
	parent.add_child(body)
	var kit := BuildingKit.new(geo, body)
	var yaw := 0.0
	# Shell: three walls and a counter, open to the promenade.
	kit.solid(
		"wood", centre + Vector3(0.0, 0.0, -1.6) + Vector3.UP * 1.4, Vector3(5.0, 2.8, 0.2), yaw
	)
	kit.solid(
		"wood", centre + Vector3(-2.4, 0.0, 0.0) + Vector3.UP * 1.4, Vector3(0.2, 2.8, 3.2), yaw
	)
	kit.solid(
		"wood", centre + Vector3(2.4, 0.0, 0.0) + Vector3.UP * 1.4, Vector3(0.2, 2.8, 3.2), yaw
	)
	kit.solid(
		"wood", centre + Vector3(0.0, 0.0, 1.55) + Vector3.UP * 0.55, Vector3(5.0, 1.1, 0.2), yaw
	)
	geo.add_box("wood", centre + Vector3(0.0, 1.15, 1.6), Vector3(5.4, 0.1, 0.5))
	geo.add_box("wood_dark", centre + Vector3(0.0, 1.52, 1.6), Vector3(5.2, 0.04, 0.44))
	# Sloped awning over the counter.
	geo.add_quad(
		"awning",
		centre + Vector3(-2.8, 3.1, 1.6),
		centre + Vector3(-2.8, 2.3, 3.6),
		centre + Vector3(2.8, 2.3, 3.6),
		centre + Vector3(2.8, 3.1, 1.6),
		2.0
	)
	for side: int in [-1, 1]:
		geo.add_cylinder("metal_dark", centre + Vector3(2.6 * float(side), 0.0, 3.4), 0.05, 2.4, 6)
	# Open sky above the counter: a narrow roof over the back only.
	geo.add_box("wood_dark", centre + Vector3(0.0, 2.9, -0.9), Vector3(5.4, 0.14, 1.8))
	# Fridge, coffee machine and cup shelf inside.
	geo.add_box("ceramic", centre + Vector3(-1.8, 1.2, -1.1), Vector3(0.8, 1.9, 0.7))
	geo.add_box("metal", centre + Vector3(0.6, 1.35, -1.2), Vector3(0.7, 0.4, 0.4))
	geo.add_box("wood", centre + Vector3(1.6, 1.7, -1.4), Vector3(1.0, 0.1, 0.3))
	for index: int in range(4):
		geo.add_box(
			"ceramic",
			centre + Vector3(1.35 + float(index) * 0.18, 1.82, -1.4),
			Vector3(0.1, 0.12, 0.1)
		)
	# Crates of drinks and a menu board.
	for index: int in range(3):
		geo.add_box(
			"wood_dark",
			centre + Vector3(-2.0, 0.25 + float(index) * 0.3, 2.4),
			Vector3(0.7, 0.3, 0.5)
		)
		for can: int in range(3):
			geo.add_box(
				"metal",
				centre + Vector3(-2.2 + float(can) * 0.18, 0.46 + float(index) * 0.3, 2.4),
				Vector3(0.12, 0.16, 0.12)
			)
	geo.add_box("wood_dark", centre + Vector3(3.2, 1.2, 2.6), Vector3(1.0, 1.6, 0.08))
	geo.add_box("paint", centre + Vector3(3.2, 1.2, 2.55), Vector3(0.86, 1.45, 0.02))
	# Stools at the counter.
	for index: int in range(3):
		var stool := centre + Vector3(-1.4 + float(index) * 1.4, 0.0, 2.2)
		geo.add_cylinder("wood_dark", stool, 0.06, 0.7, 6)
		geo.add_cylinder("wood", stool + Vector3.UP * 0.7, 0.22, 0.08, 8)
	# Bin and a sign on the roof.
	geo.add_cylinder("metal_dark", centre + Vector3(3.6, 0.0, 3.4), 0.3, 0.9, 8)
	geo.add_box("cloth_teal", centre + Vector3(0.0, 3.4, 0.4), Vector3(2.6, 0.5, 0.1))
	kit.detail("paint", centre + Vector3(-2.4, 3.4, 0.4), Vector3(2.2, 0.34, 0.06))


## Public toilet: two stalls, a sink outside and open doors.
func _toilets(centre: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Toilets_%d" % int(centre.x)
	parent.add_child(body)
	var kit := BuildingKit.new(geo, body)
	var width := 4.4
	var depth := 3.2
	kit.floor_slab("tiles", centre, Vector2(width, depth), 0.1)
	# Back and side walls; the front has two doors.
	kit.solid(
		"stucco",
		centre + Vector3(0.0, 1.5, -depth * 0.5) + Vector3.UP * 0.1,
		Vector3(width, 3.0, 0.24)
	)
	kit.solid(
		"stucco",
		centre + Vector3(-width * 0.5, 1.5, 0.0) + Vector3.UP * 0.1,
		Vector3(0.24, 3.0, depth)
	)
	kit.solid(
		"stucco",
		centre + Vector3(width * 0.5, 1.5, 0.0) + Vector3.UP * 0.1,
		Vector3(0.24, 3.0, depth)
	)
	kit.detail("stucco", centre + Vector3(0.0, 3.05, 0.0), Vector3(width + 0.3, 0.2, depth + 0.3))
	# Front wall with two door openings.
	kit.wall_with_door(
		"stucco",
		centre + Vector3(-width * 0.5, 0.1, depth * 0.5),
		centre + Vector3(0.0, 0.1, depth * 0.5),
		0.1,
		3.0,
		0.4,
		0.8,
		2.1
	)
	kit.wall_with_door(
		"stucco",
		centre + Vector3(0.0, 0.1, depth * 0.5),
		centre + Vector3(width * 0.5, 0.1, depth * 0.5),
		0.1,
		3.0,
		width * 0.5 - 0.4,
		0.8,
		2.1
	)
	# Divider between the stalls, with two WCs, and a door per side.
	kit.solid(
		"paint", centre + Vector3(0.0, 1.5, 0.0) + Vector3.UP * 0.1, Vector3(0.16, 3.0, depth)
	)
	for side: int in [-1, 1]:
		var stall := centre + Vector3(width * 0.25 * float(side), 0.0, -0.1)
		kit.bathroom(stall, 0.0, Vector2(1.9, 2.6))
		var door := centre + Vector3(width * 0.25 * float(side), 0.1, depth * 0.5)
		geo.add_box("wood_dark", door + Vector3(0.0, 1.1, 0.0), Vector3(0.85, 2.1, 0.06))
		geo.add_box("metal", door + Vector3(0.32, 1.05, -0.05), Vector3(0.08, 0.2, 0.05))
		# Sign over the door.
		geo.add_box(
			"cloth_teal",
			centre + Vector3(width * 0.25 * float(side), 2.55, depth * 0.5 + 0.18),
			Vector3(0.9, 0.4, 0.06)
		)
	# Outdoor sinks and a mirror strip on the side wall.
	for index: int in range(2):
		var sink := centre + Vector3(width * 0.5 + 0.9, 0.0, -0.9 + float(index) * 1.4)
		geo.add_box("ceramic", sink + Vector3(0.0, 0.85, 0.0), Vector3(0.22, 0.7, 0.6))
		geo.add_box("ceramic", sink + Vector3(0.0, 1.2, 0.0), Vector3(0.4, 0.12, 0.7))
		geo.add_box("glass_dark", sink + Vector3(0.22, 1.7, 0.0), Vector3(0.04, 0.7, 0.5))
	geo.add_box("paint", centre + Vector3(0.0, 2.62, depth * 0.5 + 0.16), Vector3(width, 0.5, 0.05))


## A wooden pier with a deck over the sea, a ramp from the sand, rails, lamps
## and benches. The deck is solid, so the player can walk out over the water.
func _pier(x: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Pier_%d" % int(x)
	parent.add_child(body)
	var kit := BuildingKit.new(geo, body)
	var deck_y := 1.0
	var start_z := WorldLayout.SEA_Z - 20.0
	var end_z := WorldLayout.SEA_Z + 80.0
	var length := end_z - start_z
	# Ramp from the sand up to the deck.
	kit.collide_ramp(Vector3(x, deck_y * 0.5, start_z - 3.4), Vector3(6.0, 0.3, 7.4), 0.0, -7.5)
	geo.add_quad(
		"wood",
		Vector3(x - 3.0, 0.02, start_z - 7.0),
		Vector3(x - 3.0, deck_y, start_z),
		Vector3(x + 3.0, deck_y, start_z),
		Vector3(x + 3.0, 0.02, start_z - 7.0),
		1.6
	)
	# Deck slab with collision, plus the plank lines.
	kit.solid(
		"wood", Vector3(x, deck_y - 0.18, (start_z + end_z) * 0.5), Vector3(6.0, 0.36, length)
	)
	for index: int in range(int(length / 1.4)):
		geo.add_box(
			"wood_dark",
			Vector3(x, deck_y + 0.01, start_z + 0.7 + float(index) * 1.4),
			Vector3(6.0, 0.02, 0.07)
		)
	# Posts into the sea, and cross bracing on the outer half.
	for index: int in range(int(length / 8.0) + 1):
		var z := start_z + float(index) * 8.0
		for side: int in [-1, 1]:
			geo.add_cylinder("wood_dark", Vector3(x + 2.7 * float(side), -2.4, z), 0.19, 3.6, 6)
	# Rails down both sides, open at the ramp and at the end.
	for side: int in [-1, 1]:
		RailKit.railing(
			geo,
			Vector3(x + 2.9 * float(side), deck_y, start_z + 1.0),
			Vector3(x + 2.9 * float(side), deck_y, end_z - 1.0),
			1.05
		)
	# Lamps, benches and fish boxes.
	for index: int in range(4):
		var z := start_z + 12.0 + float(index) * 18.0
		var side := 1.0 if index % 2 == 0 else -1.0
		geo.add_cylinder("metal_dark", Vector3(x + 2.3 * side, deck_y, z), 0.07, 3.4, 6)
		geo.add_box("lamp", Vector3(x + 2.3 * side, deck_y + 3.4, z), Vector3(0.28, 0.3, 0.28))
		if index % 2 == 0:
			_bench(Vector3(x - 1.6, deck_y, z + 4.0))
	for index: int in range(4):
		geo.add_box(
			"wood_dark",
			Vector3(x + 1.4, deck_y + 0.22, end_z - 3.0 - float(index) * 0.8),
			Vector3(0.7, 0.42, 0.55)
		)
	# A small hut at the end of the pier.
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			geo.add_cylinder(
				"wood",
				Vector3(x + 2.2 * float(sx), deck_y, end_z - 6.0 + 1.6 * float(sz)),
				0.1,
				2.4,
				6
			)
	geo.add_box("wood_dark", Vector3(x, deck_y + 2.45, end_z - 6.0), Vector3(5.0, 0.12, 3.8))
	geo.add_box("awning", Vector3(x, deck_y + 2.6, end_z - 6.0), Vector3(5.2, 0.1, 4.0))
	geo.add_box("wood_dark", Vector3(x, deck_y + 1.05, end_z - 4.6), Vector3(3.2, 0.1, 0.7))
	for side: int in [-1, 1]:
		geo.add_cylinder(
			"wood_dark", Vector3(x + 1.5 * float(side), deck_y, end_z - 4.6), 0.06, 1.0, 6
		)


## Thatched tiki bar on the sand: a counter, stools, lanterns and crates.
func _tiki_bar(centre: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "TikiBar"
	parent.add_child(body)
	var kit := BuildingKit.new(geo, body)
	# Counter and back bar.
	kit.solid("wood", centre + Vector3(0.0, 0.55, 1.6), Vector3(6.4, 1.1, 0.5))
	geo.add_box("wood_dark", centre + Vector3(0.0, 1.13, 1.6), Vector3(6.6, 0.08, 0.62))
	kit.solid("wood", centre + Vector3(0.0, 1.1, -1.4), Vector3(6.4, 2.2, 0.4))
	for index: int in range(3):
		geo.add_box(
			"wood_dark",
			centre + Vector3(-2.0 + float(index) * 2.0, 1.7, -1.15),
			Vector3(1.6, 0.08, 0.3)
		)
		for bottle: int in range(4):
			geo.add_cylinder(
				"glass_dark",
				centre + Vector3(-2.6 + float(index) * 2.0 + float(bottle) * 0.3, 1.74, -1.15),
				0.07,
				0.28,
				6
			)
	# Posts and a thatched roof.
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			geo.add_cylinder(
				"bark", centre + Vector3(3.0 * float(sx), 0.0, 1.9 * float(sz)), 0.12, 3.0, 6
			)
	geo.add_cone("awning", centre + Vector3(0.0, 2.9, 0.2), 4.6, 1.7, 12)
	geo.add_cylinder("wood_dark", centre + Vector3(0.0, 4.5, 0.2), 0.1, 0.6, 6)
	# Stools, crates, lanterns and a menu board.
	for index: int in range(4):
		var stool := centre + Vector3(-2.4 + float(index) * 1.6, 0.0, 2.4)
		geo.add_cylinder("wood_dark", stool, 0.07, 0.72, 6)
		geo.add_cylinder("wood", stool + Vector3.UP * 0.72, 0.24, 0.09, 8)
	for index: int in range(3):
		geo.add_box(
			"wood_dark",
			centre + Vector3(3.8, 0.28 + float(index) * 0.5, 1.0),
			Vector3(0.8, 0.5, 0.6)
		)
	for index: int in range(2):
		geo.add_cylinder(
			"metal_dark", centre + Vector3(-3.6, 0.0, -0.8 + float(index) * 3.0), 0.06, 2.4, 6
		)
		geo.add_box(
			"lamp",
			centre + Vector3(-3.6, 2.4, -0.8 + float(index) * 3.0),
			Vector3(0.26, 0.34, 0.26)
		)
	geo.add_box("wood_dark", centre + Vector3(3.6, 1.0, 2.8), Vector3(1.1, 1.8, 0.1))
	geo.add_box("cloth_teal", centre + Vector3(3.6, 1.1, 2.74), Vector3(0.9, 1.5, 0.02))


## A changing cabin: three walls, a curtain over the doorway, a bench and hooks.
func _cabin(centre: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Cabin_%d" % int(centre.x)
	parent.add_child(body)
	var kit := BuildingKit.new(geo, body)
	var width := 2.4
	var depth := 2.2
	kit.floor_slab("wood", centre, Vector2(width, depth), 0.14)
	kit.solid("wood", centre + Vector3(0.0, 1.25, -depth * 0.5), Vector3(width, 2.2, 0.14))
	kit.solid("wood", centre + Vector3(-width * 0.5, 1.25, 0.0), Vector3(0.14, 2.2, depth))
	kit.solid("wood", centre + Vector3(width * 0.5, 1.25, 0.0), Vector3(0.14, 2.2, depth))
	geo.add_box(
		"wood_dark", centre + Vector3(0.0, 2.4, 0.0), Vector3(width + 0.2, 0.12, depth + 0.2)
	)
	geo.add_roof_quad(
		"roof",
		centre + Vector3(-width * 0.6, 2.4, depth * 0.6),
		centre + Vector3(-width * 0.6, 2.9, 0.0),
		centre + Vector3(width * 0.6, 2.9, 0.0),
		centre + Vector3(width * 0.6, 2.4, depth * 0.6),
		2.0
	)
	# Curtain over the doorway.
	geo.add_box(
		"cloth_teal", centre + Vector3(0.0, 1.2, depth * 0.5), Vector3(width - 0.4, 1.9, 0.05)
	)
	geo.add_box("wood", centre + Vector3(0.0, 0.55, -0.7), Vector3(1.6, 0.08, 0.4))
	for side: int in [-1, 1]:
		geo.add_box(
			"metal", centre + Vector3(0.9 * float(side), 1.7, -0.9), Vector3(0.12, 0.08, 0.08)
		)
	geo.add_box("paint", centre + Vector3(0.0, 2.5, depth * 0.5 + 0.1), Vector3(1.0, 0.36, 0.05))


## A tall flag pole with a cloth flag, for the promenade.
func _flag(base: Vector3, index: int) -> void:
	geo.add_cylinder("metal_dark", base, 0.08, 6.0, 6)
	var cloth: StringName = ["fabric_red", "cloth_teal", "paint"][index % 3]
	geo.add_quad(
		cloth,
		base + Vector3(0.06, 5.9, 0.0),
		base + Vector3(0.06, 4.9, 0.0),
		base + Vector3(0.06, 4.9, -1.6),
		base + Vector3(0.06, 5.9, -1.6),
		1.0
	)


func _shower(centre: Vector3) -> void:
	geo.add_floor("sidewalk", centre + Vector3(0.0, 0.06, 0.0), Vector2(2.8, 2.8))
	var post := centre + Vector3(0.0, 0.0, -0.9)
	geo.add_box("metal_dark", post + Vector3(0.0, 1.3, 0.0), Vector3(0.14, 2.6, 0.14))
	geo.add_box("metal", post + Vector3(0.0, 2.55, 0.35), Vector3(0.12, 0.12, 0.7))
	geo.add_cylinder("metal", post + Vector3(0.0, 2.45, 0.68), 0.22, 0.14, 8)
	geo.add_box("metal", post + Vector3(0.1, 1.4, 0.02), Vector3(0.08, 0.08, 0.3))


func _parasol(centre: Vector3) -> void:
	geo.add_cylinder("metal_dark", centre, 0.05, 2.3, 6)
	geo.add_cone("awning", centre + Vector3(0.0, 2.15, 0.0), 1.7, 0.62, 12)


func _sun_bed(centre: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	geo.add_box("wood", centre + Vector3(0.0, 0.32, 0.0), Vector3(0.62, 0.12, 1.9), yaw)
	geo.add_box("cloth_teal", centre + Vector3(0.0, 0.4, 0.0), Vector3(0.56, 0.06, 1.8), yaw)
	geo.add_box("wood", centre + basis * Vector3(0.0, 0.62, -0.72), Vector3(0.62, 0.6, 0.1), yaw)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			geo.add_box(
				"wood_dark",
				centre + basis * Vector3(0.24 * float(sx), 0.15, 0.8 * float(sz)),
				Vector3(0.08, 0.3, 0.08),
				yaw
			)


func _towel(centre: Vector3) -> void:
	geo.add_floor(
		"fabric_red", centre + Vector3(0.0, 0.05, 0.0), Vector2(0.9, 1.8), rng.randf_range(0.0, 1.0)
	)


func _lifeguard_tower(centre: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Lifeguard_%d" % int(centre.x)
	parent.add_child(body)
	var kit := BuildingKit.new(geo, body)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var post := centre + Vector3(1.3 * float(sx), 0.0, 1.3 * float(sz))
			geo.add_cylinder("bark", post, 0.11, 2.4, 6, 0.1, 1.0)
			kit.collide_box(post + Vector3.UP * 1.2, Vector3(0.22, 2.4, 0.22))
	geo.add_floor("wood", centre + Vector3(0.0, 2.4, 0.0), Vector2(3.4, 3.4))
	geo.add_box("wood", centre + Vector3(0.0, 2.3, 0.0), Vector3(3.4, 0.2, 3.4))
	RailKit.railing(geo, centre + Vector3(-1.6, 2.45, -1.6), centre + Vector3(1.6, 2.45, -1.6), 1.0)
	RailKit.railing(geo, centre + Vector3(-1.6, 2.45, 1.6), centre + Vector3(1.6, 2.45, 1.6), 1.0)
	RailKit.railing(geo, centre + Vector3(-1.6, 2.45, -1.6), centre + Vector3(-1.6, 2.45, 1.6), 1.0)
	RailKit.railing(geo, centre + Vector3(1.6, 2.45, -1.6), centre + Vector3(1.6, 2.45, 1.6), 1.0)
	# Roof and a ladder made of rungs.
	geo.add_cone("awning", centre + Vector3(0.0, 3.4, 0.0), 2.2, 0.8, 4)
	geo.add_box("wood", centre + Vector3(0.0, 3.4, 0.0), Vector3(3.6, 0.12, 3.6))
	for index: int in range(8):
		geo.add_box(
			"wood_dark",
			centre + Vector3(0.0, 0.4 + float(index) * 0.28, 1.95),
			Vector3(0.7, 0.06, 0.06)
		)
	# Flag and a rescue board.
	geo.add_cylinder("metal_dark", centre + Vector3(1.4, 3.0, 1.4), 0.04, 2.4, 5)
	geo.add_box("fabric_red", centre + Vector3(1.4, 5.0, 1.4), Vector3(0.7, 0.4, 0.03))
	geo.add_box("paint", centre + Vector3(0.0, 2.6, 0.9), Vector3(1.8, 0.1, 0.45))


func _volleyball(centre: Vector3) -> void:
	geo.add_floor("sand", centre + Vector3(0.0, 0.03, 0.0), Vector2(16.0, 9.0), 0.0, 5.0)
	for side: int in [-1, 1]:
		var post := centre + Vector3(8.0 * float(side), 0.0, 0.0)
		geo.add_cylinder("metal_dark", post, 0.08, 2.6, 6)
	geo.add_box("paint", centre + Vector3(0.0, 2.45, 0.0), Vector3(16.0, 0.75, 0.03))
	geo.add_box("metal_dark", centre + Vector3(0.0, 2.86, 0.0), Vector3(16.0, 0.06, 0.06))
	# Court lines.
	for side: int in [-1, 1]:
		geo.add_floor(
			"paint", centre + Vector3(0.0, 0.04, 4.5 * float(side)), Vector2(16.0, 0.12), 0.0, 1.0
		)
	geo.add_floor("paint", centre + Vector3(0.0, 0.04, 0.0), Vector2(0.12, 9.0), 0.0, 1.0)


func _buoys() -> void:
	var z := WorldLayout.SEA_Z + 26.0
	for index: int in range(46):
		var x := -690.0 + float(index) * 30.0
		geo.add_cylinder("fabric_red", Vector3(x, 0.12, z), 0.22, 0.28, 7)
		geo.add_cylinder("fabric_red", Vector3(x, 0.12, z + 1.2), 0.22, 0.28, 7)
