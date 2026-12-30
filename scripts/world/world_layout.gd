class_name WorldLayout
extends RefCounted
## The one place where the map layout is written down.
##
## The builders and the zone-map script (`tools/gen_world_zone_map.py`) both
## follow these numbers. Change them here and in that script together.
##
## North is -Z. The map is 1600 m square, 1 px = 1 m in the zone map.

const HALF: float = 800.0
## Side of the square map, in metres.
const MAP_SIZE: float = 1600.0
## Bottom-left corner of the map on the ground plane.
const MAP_MIN: Vector2 = Vector2(-800.0, -800.0)
## Zone bands on the Z axis.
const CITY_Z: Vector2 = Vector2(-720.0, -360.0)
const SUBURB_Z: Vector2 = Vector2(-360.0, -110.0)
const FOREST_Z: Vector2 = Vector2(-110.0, 420.0)
const BEACH_Z: Vector2 = Vector2(420.0, 600.0)
const SEA_Z: float = 600.0
## South edge of the sea, where the water plane ends.
const SEA_END_Z: float = 800.0
## Half width of the main avenue and of the city streets.
const ROAD_HALF: float = 8.0
const SIDEWALK_WIDTH: float = 5.0
## Street centrelines. The first and last X and Z values are the city edge.
const CITY_STREETS_X: Array[float] = [-720.0, -480.0, -240.0, 0.0, 240.0, 480.0, 720.0]
const CITY_STREETS_Z: Array[float] = [-720.0, -600.0, -480.0, -360.0]
const SUBURB_STREET_Z: float = -235.0
const PROMENADE_Z: float = 442.0
const PROMENADE_WIDTH: float = 12.0
const BEACH_START_Z: float = 420.0
const SAND_START_Z: float = 452.0
## Mountains start at this |x| and at this Z.
const MOUNTAIN_X: float = 680.0
const MOUNTAIN_Z: float = -700.0
## The player cannot climb above this much of the ridge.
const MOUNTAIN_CLIMB_HEIGHT: float = 26.0

## Half width of the suburb street and the promenade access road.
const SUBURB_ROAD_HALF: float = 7.0
## How far the city streets run north of the city edge.
const CITY_ROAD_NORTH: float = 80.0
## How far the city streets stop from the map edge.
const CITY_ROAD_EDGE: float = 120.0


## Centreline of the forest trail at [param z]. The trail is a sine wave from
## the suburb to the promenade.
static func trail_x(z: float) -> float:
	return sin(z * 0.012) * 90.0 + sin(z * 0.035) * 6.0


## The free rectangle of the city park, one block left without towers.
static func park_block() -> Rect2:
	var centre := Vector2(-120.0, -540.0)
	return Rect2(centre - Vector2(107.0, 60.0), Vector2(214.0, 120.0))


## True when the ground at [param x], [param z] is a paved road. Follows the
## same numbers as [WorldBuilder]'s roads, so a wheel can tell road from grass.
static func is_road(x: float, z: float) -> bool:
	# Main avenue, from the north edge to the promenade.
	if absf(x) <= ROAD_HALF and z >= -HALF and z <= PROMENADE_Z - 10.0:
		return true
	# City streets along X and along Z.
	if z >= CITY_Z.x - CITY_ROAD_NORTH and z <= CITY_Z.y:
		for street_x: float in CITY_STREETS_X:
			if absf(x - street_x) <= ROAD_HALF:
				return true
	if absf(x) <= HALF - CITY_ROAD_EDGE:
		for street_z: float in CITY_STREETS_Z:
			if absf(z - street_z) <= ROAD_HALF:
				return true
	# Suburb street and promenade access road.
	if absf(x) <= 660.0:
		if absf(z - SUBURB_STREET_Z) <= SUBURB_ROAD_HALF:
			return true
		if absf(z - (PROMENADE_Z - 12.0)) <= SUBURB_ROAD_HALF:
			return true
	return false


## True when [param block] is the park and must stay empty.
static func is_park(block: Rect2) -> bool:
	return block.get_center().distance_to(park_block().get_center()) < 2.0


## The free rectangles between the city streets, without the park block.
static func city_blocks() -> Array[Rect2]:
	var blocks: Array[Rect2] = []
	for ix: int in range(CITY_STREETS_X.size() - 1):
		for iz: int in range(CITY_STREETS_Z.size() - 1):
			var x0 := CITY_STREETS_X[ix] + ROAD_HALF + SIDEWALK_WIDTH
			var x1 := CITY_STREETS_X[ix + 1] - ROAD_HALF - SIDEWALK_WIDTH
			var z0 := CITY_STREETS_Z[iz] + ROAD_HALF + SIDEWALK_WIDTH
			var z1 := CITY_STREETS_Z[iz + 1] - ROAD_HALF - SIDEWALK_WIDTH
			if x1 - x0 < 30.0 or z1 - z0 < 30.0:
				continue
			var block := Rect2(x0, z0, x1 - x0, z1 - z0)
			if is_park(block):
				continue
			blocks.append(block)
	return blocks


## Positions where houses stand in the suburb, one per side of the street.
static func house_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for x: float in range(-540.0, 541.0, 90.0):
		out.append(Vector2(float(x), SUBURB_STREET_Z - 46.0))
		out.append(Vector2(float(x), SUBURB_STREET_Z + 46.0))
	return out


## Points along the promenade for kiosks and benches.
static func promenade_x() -> Array[float]:
	return [-600.0, -450.0, -300.0, -150.0, 0.0, 150.0, 300.0, 450.0, 600.0]
