class_name WorldLayout
extends RefCounted
## The one place where the map layout is written down.
##
## The builders and the zone-map script (`tools/gen_world_zone_map.py`) both
## follow these numbers. Change them here and in that script together.
##
## North is -Z. The map is 1200 m square, 1 px = 1 m in the zone map.

const HALF: float = 600.0
## Zone bands on the Z axis.
const CITY_Z: Vector2 = Vector2(-600.0, -280.0)
const SUBURB_Z: Vector2 = Vector2(-280.0, -80.0)
const FOREST_Z: Vector2 = Vector2(-80.0, 320.0)
const BEACH_Z: Vector2 = Vector2(320.0, 470.0)
const SEA_Z: float = 470.0
## Half width of the main avenue and of the city streets.
const ROAD_HALF: float = 8.0
const SIDEWALK_WIDTH: float = 5.0
## Street centrelines. The last X and Z values are the city edge.
const CITY_STREETS_X: Array[float] = [-360.0, -240.0, -120.0, 0.0, 120.0, 240.0, 360.0]
const CITY_STREETS_Z: Array[float] = [-600.0, -480.0, -360.0, -280.0]
const SUBURB_STREET_Z: float = -180.0
const PROMENADE_Z: float = 342.0
const PROMENADE_WIDTH: float = 12.0
const BEACH_START_Z: float = 320.0
const SAND_START_Z: float = 352.0
## Mountains start at this |x| and at this Z.
const MOUNTAIN_X: float = 500.0
const MOUNTAIN_Z: float = -520.0
## The player cannot climb above this much of the ridge.
const MOUNTAIN_CLIMB_HEIGHT: float = 26.0


## Centreline of the forest trail at [param z]. The trail is a sine wave from
## the suburb to the promenade.
static func trail_x(z: float) -> float:
	return sin(z * 0.012) * 90.0 + sin(z * 0.035) * 6.0


## The free rectangles between the city streets.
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
			blocks.append(Rect2(x0, z0, x1 - x0, z1 - z0))
	return blocks


## Positions where houses stand in the suburb, one per side of the street.
static func house_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for x: float in range(-300.0, 301.0, 100.0):
		out.append(Vector2(float(x), SUBURB_STREET_Z - 46.0))
		out.append(Vector2(float(x), SUBURB_STREET_Z + 46.0))
	return out


## Points along the promenade for kiosks and benches.
static func promenade_x() -> Array[float]:
	return [-420.0, -300.0, -180.0, -60.0, 60.0, 180.0, 300.0, 420.0]
