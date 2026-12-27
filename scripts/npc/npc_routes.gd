class_name NpcRoutes
extends RefCounted
## The paths NPCs walk on. Every point sits on a sidewalk, a promenade or a
## trail, where nothing blocks the way, because NPCs have no physics body.
##
## The routes follow [WorldLayout], so they move with the zone bands.


## Walkable routes per zone, each one a list of points.
##
## [param legacy] gives the city routes of the builds before the busy avenue:
## only the density report asks for it, to measure one map against the other.
static func for_zone(zone: StringName, legacy: bool = false) -> Array[PackedVector3Array]:
	match zone:
		&"suburb":
			return suburb()
		&"forest":
			return forest()
		&"beach":
			return beach()
		_:
			return city(legacy)


## The avenue walks the 200 m of the city centre, where the shops are. A
## shorter route with the same walker count is a busier pavement: the density
## that matters is people per 100 m of street.
##
## The sidewalk is a chain of points every 20 m, not one long line, because a
## walker starts at `points[size * slot / count]`: on a two-point line half the
## crowd would stand on the two ends and the middle of the street would be
## empty.
static func city(legacy: bool = false) -> Array[PackedVector3Array]:
	var walk := WorldLayout.ROAD_HALF + WorldLayout.SIDEWALK_WIDTH * 0.5
	var routes: Array[PackedVector3Array] = []
	if legacy:
		# The old avenue: one long line from the north edge to the suburb.
		var old_north := WorldLayout.CITY_Z.x + 20.0
		var old_south := WorldLayout.CITY_Z.y + 60.0
		for side: int in [-1, 1]:
			(
				routes
				. append(
					PackedVector3Array(
						[
							Vector3(walk * float(side), 0.1, old_north),
							Vector3(walk * float(side), 0.1, old_south),
						]
					)
				)
			)
	else:
		var north := -660.0
		var south := -460.0
		for side: int in [-1, 1]:
			var points := PackedVector3Array()
			var z := north
			while z <= south + 0.1:
				points.append(Vector3(walk * float(side), 0.1, z))
				z += 20.0
			routes.append(points)
	# Two cross streets next to the park.
	var cross: Array[float] = [
		WorldLayout.CITY_STREETS_Z[2] - walk, WorldLayout.CITY_STREETS_Z[1] + walk
	]
	# Cross streets next to the park keep their own route.
	for z: float in cross:
		(
			routes
			. append(
				PackedVector3Array(
					[
						Vector3(-WorldLayout.CITY_STREETS_X[2], 0.1, z),
						Vector3(-WorldLayout.CITY_STREETS_X[2] + 18.0, 0.1, z),
						Vector3(WorldLayout.CITY_STREETS_X[2] - 18.0, 0.1, z),
						Vector3(WorldLayout.CITY_STREETS_X[2], 0.1, z),
					]
				)
			)
		)
	return routes


static func suburb() -> Array[PackedVector3Array]:
	var offset := 10.5
	var street := WorldLayout.SUBURB_STREET_Z
	var half := WorldLayout.HALF - 150.0
	var routes: Array[PackedVector3Array] = []
	for side: int in [-1, 1]:
		var z := street + offset * float(side)
		routes.append(PackedVector3Array([Vector3(-half, 0.08, z), Vector3(half, 0.08, z)]))
	return routes


static func forest() -> Array[PackedVector3Array]:
	var points := PackedVector3Array()
	var z := WorldLayout.FOREST_Z.x + 8.0
	while z <= WorldLayout.BEACH_START_Z - 10.0:
		points.append(Vector3(WorldLayout.trail_x(z), 0.06, z))
		z += 18.0
	var routes: Array[PackedVector3Array] = []
	routes.append(points)
	return routes


static func beach() -> Array[PackedVector3Array]:
	var promenade := WorldLayout.PROMENADE_Z
	var half := WorldLayout.HALF - 120.0
	var routes: Array[PackedVector3Array] = []
	for side: int in [-1, 1]:
		var z := promenade + 4.2 * float(side)
		routes.append(PackedVector3Array([Vector3(-half, 0.1, z), Vector3(half, 0.1, z)]))
	# Wet sand along the shore, where the swimmers stand.
	(
		routes
		. append(
			PackedVector3Array(
				[
					Vector3(-half, 0.0, WorldLayout.SEA_Z - 55.0),
					Vector3(half, 0.0, WorldLayout.SEA_Z - 55.0),
				]
			)
		)
	)
	(
		routes
		. append(
			PackedVector3Array(
				[
					Vector3(-half * 0.7, 0.0, WorldLayout.SEA_Z - 25.0),
					Vector3(half * 0.7, 0.0, WorldLayout.SEA_Z - 25.0),
				]
			)
		)
	)
	return routes
