class_name VehicleVisualTuning
extends Resource
## Every number that shapes how the car *looks*, in one Inspector-editable place.
##
## Nothing here changes the physics. [RaycastVehicle] and [RaycastWheel] never
## read this resource. Only [VehicleVisual] does. The defaults give a small,
## readable set of movements for a top-down camera; set a value to 0 to turn
## that movement off.

@export_group("Body tilt")
## Pitch in radians per m/s² of forward acceleration. 0.012 = 1.2 cm of nose
## travel per metre of wheelbase for a hard launch.
@export var pitch_per_accel: float = 0.012
## Roll in radians per m/s² of sideways acceleration.
@export var roll_per_accel: float = 0.018
## Hard limit for nose up/down, in degrees.
@export var max_pitch_deg: float = 6.0
## Hard limit for side lean, in degrees.
@export var max_roll_deg: float = 8.0
## Spring toward the target angle. Higher = snappier, less bounce.
@export var tilt_stiffness: float = 90.0
## Damper on the tilt. Higher = less overshoot.
@export var tilt_damping: float = 14.0
## Shortest gap between two acceleration samples, in seconds, so a hitch in
## frame time cannot kick the body. 0 = no smoothing.
@export var accel_smoothing: float = 0.06

@export_group("Wheels")
## 1.0 = the wheel mesh moves by the real spring compression. 0 = fixed height.
@export var suspension_visual_scale: float = 1.0
## 1.0 = the wheel mesh turns by the physics steering angle.
@export var steer_visual_scale: float = 1.0
## 1.0 = wheel spin matches the road speed. Higher looks faster, lower calmer.
@export var spin_visual_scale: float = 1.0

@export_group("Lights and steering wheel")
## Emission energy of the rear lights while braking.
@export var brake_light_energy: float = 2.5
## Emission energy of the rear lights while driving.
@export var idle_light_energy: float = 0.6
## How far the steering wheel turns at full lock, in degrees.
@export var steering_wheel_deg: float = 300.0

@export_group("Glass")
## Albedo of the glass override, with alpha as the see-through amount.
@export var glass_color: Color = Color(0.45, 0.55, 0.6, 0.32)
## Roughness of the glass override. Low = tight little highlight.
@export var glass_roughness: float = 0.08
