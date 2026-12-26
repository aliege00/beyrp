class_name CharacterTuning
extends Resource
## How the player walks, in one Inspector-editable place.
##
## [SandboxPlayer] reads these numbers only. Accelerations are in m/s²: how
## much the speed grows or falls in one second. Speeds are in m/s. The turn
## speed is in radians per second.
##
## The defaults are a heavy person, not a cursor: about 0.8 s to reach the walk
## speed, about 0.6 s to stop from it, and a slower turn at a run.

@export_group("Speed")
## Normal walking speed, in m/s.
@export var walk_speed: float = 5.0
## Speed while the sprint action is held, in m/s.
@export var sprint_speed: float = 8.0

@export_group("Response")
## How fast the walking speed grows toward the target, in m/s².
@export var walk_acceleration: float = 6.0
## How fast the sprint speed grows toward the target, in m/s².
@export var run_acceleration: float = 4.0
## How fast the speed falls back to zero, in m/s².
@export var deceleration: float = 9.0
## Turn rate at a standstill or a walk, in radians per second.
@export var turn_speed: float = 14.0
## Turn rate at full sprint, in radians per second. The body turns slower the
## faster it goes, between this and [member turn_speed].
@export var sprint_turn_speed: float = 6.0
## Downward pull when the feet are off the ground, in m/s².
@export var gravity: float = 24.0
## Height of a standing jump, in metres. The launch speed comes from the
## gravity, so the two cannot disagree.
@export var jump_height: float = 1.25
## Seconds after leaving a ledge when a jump still counts. The phone delay is
## real: this is the forgiveness for it.
@export var coyote_time: float = 0.1
## Seconds a jump press is remembered before the feet reach the ground.
@export var jump_buffer: float = 0.12
