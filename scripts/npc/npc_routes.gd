class_name NpcRoutes
extends RefCounted
## The paths NPCs walk on. Every point sits on a sidewalk, a promenade or a
## trail, where nothing blocks the way, because NPCs have no physics body.
##
## The routes follow [WorldLayout], so they move with the zone bands.


## Walkable routes per zone, each one a list of points.
static func for_zone(zone: StringName) -> Array[PackedVector3Array]:
	match zone:
		&"suburb":
			return suburb()
		&"forest":
			return forest()
		&"beach":
			return beach()
		_:
			return city()


static func city() -> Array[PackedVector3Array]:
	var walk := WorldLayout.ROAD_HALF + WorldLayout.SIDEWALK_WIDTH * 0.5
	var north := WorldLayout.CITY_Z.x + 20.0
	var south := WorldLayout.CITY_Z.y + 60.0
	var routes: Array[PackedVector3Array] = []
	# The two sidewalks of the main avenue.
	routes.append(PackedVector3Array([Vector3(walk, 0.1, north), Vector3(walk, 0.1, south)]))
	routes.append(PackedVector3Array([Vector3(-walk, 0.1, north), Vector3(-walk, 0.1, south)]))
	# Two cross streets next to the park.
	var cross: Array[float] = [
		WorldLayout.CITY_STREETS_Z[2] - walk, WorldLayout.CITY_STREETS_Z[1] + walk
	]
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
