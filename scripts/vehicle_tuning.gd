class_name VehicleTuning
extends Resource
## Every number that shapes how the car feels, in one Inspector-editable place.
##
## The car physics ([RaycastVehicle], [RaycastWheel]) reads these values only.
## Change a number here, save the .tres, and every car that uses it changes.
## Units and the effect of each value are written next to it.

@export_group("Motor")
## Push of the driven wheels at full throttle, in newtons. Higher = faster launch.
@export var forward_force: float = 9000.0
## Push of the driven wheels in reverse, in newtons.
@export var reverse_force: float = 5000.0
## Force that slows the car when the brake action is held, in newtons.
@export var brake_force: float = 16000.0
## Cuts the motor above this forward speed. In m/s; 30 m/s is about 108 km/h.
@export var max_forward_speed: float = 30.0
## Cuts the reverse motor above this reverse speed, in m/s.
@export var max_reverse_speed: float = 8.0

@export_group("Steering")
## How fast the wheel angle moves toward the stick, in steer units per second.
@export var steering_rate: float = 3.0
## Front wheel angle at full lock, in degrees. 28 deg looks arcade-tight.
@export var steer_angle_deg: float = 28.0
## Part of the lock kept at [member steer_reference_speed]. 0.15 = 15 percent.
## Kept low: a full stick at 100 km/h must not roll the car over.
@export var high_speed_steer_limit: float = 0.15
## Speed where [member high_speed_steer_limit] is reached, in m/s.
@export var steer_reference_speed: float = 22.0

@export_group("Grip")
## Sideways grip of one contact point, in newton per (m/s) of side slip. Higher = less slide.
@export var lateral_grip: float = 7.0
## Rear grip multiplier while the handbrake is held. 0.15 = almost no rear grip, so the car drifts.
@export var handbrake_grip_scale: float = 0.15
## Small rear-wheel drag while the handbrake is held, in newtons. Slows the drift a little.
@export var handbrake_brake_force: float = 2500.0
## Extra push toward the ground with speed, in newtons. Keeps the car flat at speed.
@export var downforce: float = 4000.0

@export_group("Surface")
## Grip multiplier for a wheel that is off the road. 0.55 = 55 percent of the road grip.
## This is the off-road tolerance: higher = the car holds its line better on grass.
@export var offroad_grip_scale: float = 0.55
## Drive force multiplier for a wheel that is off the road. 1.0 = same push as on the road.
@export var offroad_drive_scale: float = 0.6
## Extra rolling drag off the road at [member max_forward_speed], in newtons.
## Higher = the car loses speed faster on grass, sand and the forest floor.
@export var offroad_drag: float = 1600.0

@export_group("Suspension")
## Length of the free spring travel, in metres.
@export var spring_rest_length: float = 0.35
## Wheel radius, in metres. Also sets the rolling speed of the wheel mesh.
@export var wheel_radius: float = 0.34
## Spring strength, in newton per metre of compression. Higher = harder ride.
@export var spring_stiffness: float = 34000.0
## Damper strength, in newton per (m/s) of vertical wheel speed. Higher = less bounce.
@export var spring_damping: float = 3600.0
## Extra spring near full compression, in newton per metre. Stops the body touching the ground.
@export var bump_stop_stiffness: float = 90000.0

@export_group("Body")
## Centre of mass in body space, in metres. Negative y keeps the car from rolling over.
@export var center_of_mass: Vector3 = Vector3(0.0, -0.25, 0.0)
