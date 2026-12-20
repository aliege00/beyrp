class_name RaycastWheel
extends RayCast3D
## One suspension ray of a [RaycastVehicle].
##
## The ray points down. When it hits the ground the spring force is
## `stiffness * compression` minus the damper force, applied at the contact
## point. The shape of the math follows the MIT reference
## `DAShoe1/Godot-Easy-Vehicle-Physics`; the code here is our own.

@export_group("Suspension")
@export var spring_rest_length: float = 0.35
@export var wheel_radius: float = 0.34
@export var spring_stiffness: float = 34000.0
@export var spring_damping: float = 3600.0
@export var bump_stop_stiffness: float = 90000.0
@export_group("Wheel")
@export var can_steer: bool = false
@export var driven: bool = true
@export var max_steer_angle_deg: float = 30.0

## Current spring compression in metres, 0 at full droop.
var compression: float = 0.0
## True on the last physics tick if the ray found ground.
var grounded: bool = false


func _ready() -> void:
	enabled = true
	exclude_parent = true
	collide_with_areas = false
	target_position = Vector3(0.0, -(spring_rest_length + wheel_radius), 0.0)


## Turns a steering input in [-1, 1] into a wheel angle. +1 is right.
func apply_steer(steer_input: float) -> void:
	if not can_steer:
		return
	var angle := deg_to_rad(max_steer_angle_deg) * clampf(steer_input, -1.0, 1.0)
	rotation.y = -angle


## Applies this wheel's suspension force to [param body].
## Returns true when the wheel had ground contact.
func apply_suspension(body: RigidBody3D) -> bool:
	force_raycast_update()
	grounded = is_colliding()
	if not grounded:
		compression = 0.0
		return false
	var rest_total := spring_rest_length + wheel_radius
	var contact := get_collision_point()
	var distance := global_position.distance_to(contact)
	compression = clampf(rest_total - distance, 0.0, spring_rest_length)

	var up := global_transform.basis.y
	var wheel_velocity := (
		body.linear_velocity + body.angular_velocity.cross(global_position - body.global_position)
	)
	var spring_force := spring_stiffness * compression
	var bump_start := spring_rest_length * 0.95
	if compression > bump_start:
		spring_force += bump_stop_stiffness * (compression - bump_start)
	var damper_force := -spring_damping * wheel_velocity.dot(up)
	var total := maxf(spring_force + damper_force, 0.0)
	body.apply_force(up * total, contact - body.global_position)
	return true
