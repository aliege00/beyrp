class_name RaycastWheel
extends RayCast3D
## One suspension ray of a [RaycastVehicle].
##
## The ray points down. When it hits the ground the spring force is
## `stiffness * compression` minus the damper force, applied at the contact
## point. The shape of the math follows the MIT reference
## `DAShoe1/Godot-Easy-Vehicle-Physics`; the code here is our own.
##
## Spring and wheel numbers come from [member tuning], which the car sets.

@export_group("Wheel")
## True on a front wheel: it follows the steering.
@export var can_steer: bool = false
## True if the motor pushes this wheel.
@export var driven: bool = true
## True on a rear wheel: the handbrake drops its sideways grip.
@export var rear: bool = false

## Feel settings, set by the car in [method RaycastVehicle._collect_wheels].
var tuning: VehicleTuning
## Current spring compression in metres, 0 at full droop.
var compression: float = 0.0
## True on the last physics tick if the ray found ground.
var grounded: bool = false
## True when the last contact point is on a paved road. Set by [method apply_suspension].
var on_road: bool = true

@onready var _spin: Node3D = get_node_or_null("Spin") as Node3D


func _ready() -> void:
	enabled = true
	exclude_parent = true
	collide_with_areas = false
	if tuning == null:
		tuning = VehicleTuning.new()
	refresh_geometry()


## Sets the ray length from the spring and wheel size. Call again after a
## change to [member tuning].
func refresh_geometry() -> void:
	if tuning == null:
		return
	target_position = Vector3(0.0, -(tuning.spring_rest_length + tuning.wheel_radius), 0.0)


## Turns a steering input in [-1, 1] into a wheel angle. +1 is right.
func apply_steer(steer_input: float) -> void:
	if not can_steer:
		return
	var angle := deg_to_rad(tuning.steer_angle_deg) * clampf(steer_input, -1.0, 1.0)
	rotation.y = -angle


## Applies this wheel's suspension force to [param body].
## Returns true when the wheel had ground contact.
func apply_suspension(body: RigidBody3D) -> bool:
	force_raycast_update()
	grounded = is_colliding()
	if not grounded:
		compression = 0.0
		on_road = true
		_place_visual()
		return false
	var rest_total := tuning.spring_rest_length + tuning.wheel_radius
	var contact := get_collision_point()
	on_road = WorldLayout.is_road(contact.x, contact.z)
	var distance := global_position.distance_to(contact)
	compression = clampf(rest_total - distance, 0.0, tuning.spring_rest_length)
	_place_visual()

	var up := global_transform.basis.y
	var wheel_velocity := (
		body.linear_velocity + body.angular_velocity.cross(global_position - body.global_position)
	)
	var spring_force := tuning.spring_stiffness * compression
	var bump_start := tuning.spring_rest_length * 0.95
	if compression > bump_start:
		spring_force += tuning.bump_stop_stiffness * (compression - bump_start)
	var damper_force := -tuning.spring_damping * wheel_velocity.dot(up)
	var total := maxf(spring_force + damper_force, 0.0)
	body.apply_force(up * total, contact - body.global_position)
	return true


## Puts the wheel mesh at the end of the spring. The ray holds the hub at
## `rest_length - compression` above the ground, so the wheel hangs below the
## hub by the rest of the spring and its own radius. Without this the wheel
## mesh stayed at the hub and the whole car floated a quarter metre in the air.
func _place_visual() -> void:
	if _spin == null or tuning == null:
		return
	_spin.position.y = -(tuning.spring_rest_length - compression)


## Rolls the wheel mesh so it looks like it turns with the car.
## [param body_speed] is the car's forward speed in m/s.
func spin_visual(delta: float, body_speed: float) -> void:
	if _spin == null:
		return
	var radius := maxf(tuning.wheel_radius, 0.01)
	_spin.rotation.x = wrapf(_spin.rotation.x - body_speed * delta / radius, -PI, PI)
