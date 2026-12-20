class_name PoliceCar
extends RaycastVehicle
## One police unit. It drives straight at its target and tries to hit it.
##
## This is deliberately not an AI: no behaviour tree, no pathfinding, no
## LimboAI. A straight chase is enough for one unit in Phase 1.

## Steering angle that uses the full lock, in degrees.
const FULL_LOCK_ANGLE_DEG: float = 30.0
## The unit stops pushing above this speed, in m/s (about 65 km/h).
const RAM_SPEED_MS: float = 18.0
## Below this speed the unit counts as stuck, in m/s.
const STUCK_SPEED_MS: float = 0.8
## Seconds of being stuck before the unit reverses out, in seconds.
const STUCK_SECONDS: float = 2.0
## Seconds spent reversing after it got stuck.
const REVERSE_SECONDS: float = 1.5
## The target turns around and reverses when it is this far behind, in metres.
const REVERSE_DISTANCE_M: float = 8.0

## What the unit chases: the player on foot, or the car the player drives.
var target: Node3D

var _stuck_time: float = 0.0
var _reverse_time: float = 0.0


func _physics_process(delta: float) -> void:
	super(delta)
	if target == null:
		throttle = 0.0
		steer_target = 0.0
		return
	_drive_at(delta)


## Steering input for a target at [param local_offset] in body space.
## +1 is right lock, -1 is left lock.
static func steer_for(local_offset: Vector3) -> float:
	if local_offset.length_squared() < 0.01:
		return 0.0
	var angle := atan2(local_offset.x, -local_offset.z)
	return clampf(angle / deg_to_rad(FULL_LOCK_ANGLE_DEG), -1.0, 1.0)


## True when the target is more than 120 degrees off the nose and close.
static func should_reverse(local_offset: Vector3) -> bool:
	if local_offset.length() > REVERSE_DISTANCE_M:
		return false
	var angle := atan2(local_offset.x, -local_offset.z)
	return absf(angle) > deg_to_rad(120.0)


func _drive_at(delta: float) -> void:
	var local := to_local(target.global_position)
	local.y = 0.0
	_update_stuck(delta)
	if _reverse_time > 0.0:
		_reverse_time -= delta
		throttle = -1.0
		steer_target = -steer_for(local)
		return
	if should_reverse(local):
		throttle = -1.0
		steer_target = -steer_for(local)
		return
	steer_target = steer_for(local)
	throttle = 1.0 if speed < RAM_SPEED_MS else 0.0


## Reverses for [constant REVERSE_SECONDS] after [constant STUCK_SECONDS] of
## pushing without moving, so a unit against a wall is not lost forever.
func _update_stuck(delta: float) -> void:
	if absf(speed) >= STUCK_SPEED_MS or throttle < 0.5:
		_stuck_time = 0.0
		return
	_stuck_time += delta
	if _stuck_time < STUCK_SECONDS:
		return
	_stuck_time = 0.0
	_reverse_time = REVERSE_SECONDS
