class_name VehicleAccess
extends RefCounted
## Getting in and out of a car: distance and speed rules only.
## Pure data and math so GUT can test it without a scene tree.

## Nearest enterable car must be this close, in metres.
const ENTER_RADIUS_M: float = 4.6
## No exit at or above this speed, in m/s (about 21.6 km/h).
const MAX_EXIT_SPEED_MS: float = 6.0


## Returns the nearest candidate within [constant ENTER_RADIUS_M], or null.
static func find_nearest(from: Vector3, candidates: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var best_distance := ENTER_RADIUS_M
	for candidate: Node3D in candidates:
		if candidate == null or not is_instance_valid(candidate):
			continue
		var distance := from.distance_to(candidate.global_position)
		if distance <= best_distance:
			best = candidate
			best_distance = distance
	return best


static func is_in_enter_range(from: Vector3, vehicle: Node3D) -> bool:
	if vehicle == null or not is_instance_valid(vehicle):
		return false
	return from.distance_to(vehicle.global_position) <= ENTER_RADIUS_M


## True when the player may leave the car at [param speed_ms].
static func can_exit(speed_ms: float) -> bool:
	return absf(speed_ms) < MAX_EXIT_SPEED_MS
