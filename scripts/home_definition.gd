class_name HomeDefinition
extends Resource
## One home the world creation screen can start the player at.
##
## `kind` says how the spawn point is found:
## - `house`: [member spawn] is the point in front of the door, on the ground.
## - `apartment`: [member spawn] is a reference point in the city; the game asks
##   the world for the nearest flat and puts the player in its living room, so
##   the floor of that flat is used and no wall can trap the player.
##
## [member vehicle_spawn] is a free patch of ground in front of the house where
## the starting car stands.

## Id written into the save. It must match an entry of `WorldOptions.home_ids`.
@export var id: String = ""
## Turkish name shown in reports and the pause menu.
@export var label: String = ""
## `house` or `apartment`.
@export var kind: String = "house"
## Spawn point in world metres. Y is the ground height plus 0.3 m.
@export var spawn: Vector3 = Vector3.ZERO
## Where the starting car stands.
@export var vehicle_spawn: Vector3 = Vector3.ZERO
## Heading of the player and the car, in degrees around +Y. 0 looks along -Z.
@export var yaw_degrees: float = 0.0


## True when the spawn point comes from the world's flat list.
func is_apartment() -> bool:
	return kind == "apartment"


## Heading in radians.
func yaw() -> float:
	return deg_to_rad(yaw_degrees)
