class_name CameraTuning
extends Resource
## Every number that shapes the top-down camera, in one Inspector-editable place.
##
## The camera ([TopDownCamera]) reads these values only, plus the sensitivity
## scale from [Settings]. Units are written next to each value. The angle stays
## fixed unless the player turns it: the view is still a top-down view.

@export_group("View")
## Distance from the camera to the point it looks at, in metres.
@export var distance: float = 18.0
## Lowest camera angle above the ground, in degrees. Small = almost level view.
@export var pitch_min_deg: float = 35.0
## Highest camera angle above the ground, in degrees. 90 = straight down.
@export var pitch_max_deg: float = 80.0
## Angle the camera starts with, in degrees.
@export var pitch_default_deg: float = 62.0
## Turn the camera starts with, in degrees. 0 looks north.
@export var yaw_default_deg: float = 0.0
## How fast the rig follows the target. Higher = tighter, lower = smoother.
@export var follow_smoothing: float = 10.0

@export_group("Input")
## Degrees of turn per pixel of drag. Touch and mouse use the same value.
@export var drag_sensitivity_deg_per_px: float = 0.22
## Degrees per second while Q or E is held.
@export var keyboard_turn_deg_per_second: float = 90.0
## Closest zoom, in metres.
@export var zoom_min: float = 8.0
## Farthest zoom, in metres.
@export var zoom_max: float = 30.0
## Mouse wheel zoom step: distance is divided by this per notch. 1.12 = 12 percent.
@export var wheel_zoom_step: float = 1.12
