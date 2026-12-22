class_name CharacterTuning
extends Resource
## How the player walks, in one Inspector-editable place.
##
## [SandboxPlayer] reads these numbers only. The defaults are the values the
## controller had before this resource existed, so nothing about the feel
## changes until somebody edits `resources/character_tuning.tres`.

@export_group("Speed")
## Normal walking speed, in m/s.
@export var walk_speed: float = 5.0
## Speed while the sprint action is held, in m/s.
@export var sprint_speed: float = 8.0

@export_group("Response")
## How fast the speed grows toward the target, in m/s².
@export var acceleration: float = 24.0
## How fast the speed falls back to zero, in m/s². Same as acceleration by
## default; make it smaller for an ice-rink feel, bigger to stop on a coin.
@export var deceleration: float = 24.0
## How fast the body turns toward the move direction. Higher = snappier.
@export var turn_speed: float = 14.0
## Downward pull when the feet are off the ground, in m/s².
@export var gravity: float = 24.0
