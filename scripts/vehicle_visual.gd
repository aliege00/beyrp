class_name VehicleVisual
extends Node3D
## Purely visual layer on top of [RaycastVehicle].
##
## It never writes a physics property. It reads the car every frame and moves
## the model nodes that the Blender vehicle pipeline
## (`tools/blender/build_vehicle.py`) exports:
##
## | Node | What this script does with it |
## |---|---|
## | `WheelFL`, `WheelFR`, `WheelRL`, `WheelRR` | height from compression, spin, steering |
## | `Body`, `Doors` | pitch and roll from a spring-damper on the car's acceleration |
## | `LightsRear` | emission on while braking or reversing |
## | `SteeringWheel` | turns with the steering angle |
## | `Glass` | see-through material with one cheap specular highlight |
##
## A part that the model does not have is skipped without an error; the Kenney
## fallback has no glass, lights, interior or doors. Wheel nodes sit at the
## centre of each wheel, so rotating the node is enough to spin it.
##
## All feel numbers are in [member tuning] ([VehicleVisualTuning]).

## Model to show. The LOD0 GLB from the vehicle pipeline.
@export var model: PackedScene
## Visual feel numbers.
@export var tuning: VehicleVisualTuning = preload("res://resources/vehicle_visual_tuning.tres")
## Height of a plain body in metres above the wheel base, used only when the
## model has no `Body` node.
@export var body_node_name: StringName = &"Body"

var _vehicle: RaycastVehicle
var _model: Node3D
var _body: Node3D
var _wheels: Dictionary = {}
var _rear_lights: Array[MeshInstance3D] = []
var _steering_wheel: Node3D = null
var _pitch: float = 0.0
var _pitch_velocity: float = 0.0
var _roll: float = 0.0
var _roll_velocity: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _rest_compression: float = 0.0
var _spin_angle: float = 0.0
var _idle_light: StandardMaterial3D
var _brake_light: StandardMaterial3D


func _ready() -> void:
	_vehicle = get_parent() as RaycastVehicle
	if _vehicle == null:
		push_warning("VehicleVisual needs a RaycastVehicle parent.")
		return
	if tuning == null:
		tuning = VehicleVisualTuning.new()
	_hide_placeholder_visuals()
	if model != null:
		_model = model.instantiate() as Node3D
		add_child(_model)
	_bind_model()
	_build_light_materials()


func _process(delta: float) -> void:
	if _vehicle == null:
		return
	_update_tilt(delta)
	_update_wheels(delta)
	_update_steering_wheel()
	_update_brake_lights()


## The instanced model root, or null before [method _ready].
func model_root() -> Node3D:
	return _model


## Names of the model nodes that were bound to a role. Used by the tests.
func bound_parts() -> Array[String]:
	var names: Array[String] = []
	if _body != null:
		names.append("body")
	if not _wheels.is_empty():
		names.append("wheels")
	if _steering_wheel != null:
		names.append("steering_wheel")
	if not _rear_lights.is_empty():
		names.append("lights_rear")
	return names


## Paints every mesh under the `Body` node of the model with [param colour].
## There is one car model, so a car option is told apart by its paint. A mesh
## whose material is not a [StandardMaterial3D] (glass, lights) is left alone.
func set_body_colour(colour: Color) -> void:
	if _model == null:
		return
	var root: Node = _model.find_child("Body", true, false)
	if root == null:
		root = _model
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface: int in range(mesh.mesh.get_surface_count() if mesh.mesh != null else 0):
			var current: Material = mesh.get_active_material(surface)
			var source := current as StandardMaterial3D
			if source == null:
				continue
			var painted := source.duplicate() as StandardMaterial3D
			painted.albedo_color = colour
			mesh.set_surface_override_material(surface, painted)


func _hide_placeholder_visuals() -> void:
	# The scene ships with boxes so it runs without a model. Once the model is
	# there, the boxes are hidden, not deleted, so the fallback still works.
	for child: Node in _vehicle.get_children():
		if child.name == &"BodyMesh" and child is MeshInstance3D:
			(child as MeshInstance3D).visible = false
		if child is RaycastWheel:
			_hide_wheel_placeholder(child as RaycastWheel)


func _hide_wheel_placeholder(wheel: RaycastWheel) -> void:
	var spin := wheel.get_node_or_null("Spin") as Node3D
	if spin == null:
		return
	for child: Node in spin.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).visible = false


func _bind_model() -> void:
	if _model == null:
		return
	_body = _model.find_child(String(body_node_name), true, false) as Node3D
	if _body == null:
		for child: Node in _model.get_children():
			if child.name == &"Doors":
				_body = child as Node3D
				break
	var steering := _model.find_child("SteeringWheel", true, false)
	if steering != null:
		_steering_wheel = steering as Node3D
	var lights := _model.find_child("LightsRear", true, false)
	if lights is MeshInstance3D:
		_rear_lights.append(lights as MeshInstance3D)
	elif lights != null:
		for child: Node in lights.get_children():
			if child is MeshInstance3D:
				_rear_lights.append(child as MeshInstance3D)
	# The spring already carries the car at rest; the model is authored at that
	# height, so only the part away from the resting compression is shown.
	var stiffness := maxf(_vehicle.tuning.spring_stiffness, 1.0)
	_rest_compression = _vehicle.mass * 9.8 / (4.0 * stiffness)
	for child: Node in _vehicle.get_children():
		if child is RaycastWheel and _model.has_node(String(child.name)):
			var node := _model.get_node(String(child.name)) as Node3D
			node.rotation_order = EULER_ORDER_YXZ
			_wheels[child] = {"node": node, "base": node.position}
	_seat_model_on_wheels()


## The spring holds the chassis hub at `rest_length + radius - compression`
## above the road, but the model was authored with its wheel bottoms at its
## own origin. Without this the whole car hung about 0.8 m in the air.
func _seat_model_on_wheels() -> void:
	if _wheels.is_empty() or _model == null:
		return
	var wheel: RaycastWheel = _wheels.keys()[0]
	var entry: Dictionary = _wheels[wheel]
	var node := entry["node"] as Node3D
	var base := entry["base"] as Vector3
	var radius := _model_wheel_radius(node)
	var tuning := _vehicle.tuning
	var rest_root_y: float = (
		tuning.spring_rest_length + tuning.wheel_radius - _rest_compression - wheel.position.y
	)
	_model.position.y = radius - base.y - rest_root_y


## Half the height of the wheel mesh as authored in the model.
func _model_wheel_radius(wheel_node: Node3D) -> float:
	var radius := _vehicle.tuning.wheel_radius
	for child: Node in wheel_node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var size := (child as MeshInstance3D).mesh.get_aabb().size
			radius = maxf(maxf(size.x, size.y), size.z) * 0.5
			break
	return radius


func _build_light_materials() -> void:
	_idle_light = StandardMaterial3D.new()
	_idle_light.albedo_color = Color(0.45, 0.05, 0.05)
	_idle_light.emission_enabled = true
	_idle_light.emission = Color(1.0, 0.08, 0.05)
	_idle_light.emission_energy_multiplier = tuning.idle_light_energy
	_brake_light = StandardMaterial3D.new()
	_brake_light.albedo_color = Color(0.6, 0.06, 0.05)
	_brake_light.emission_enabled = true
	_brake_light.emission = Color(1.0, 0.12, 0.06)
	_brake_light.emission_energy_multiplier = tuning.brake_light_energy
	for light: MeshInstance3D in _rear_lights:
		light.material_override = _idle_light
	var glass := _model.find_child("Glass", true, false) if _model != null else null
	if glass is MeshInstance3D:
		(glass as MeshInstance3D).material_override = _make_glass_material()


func _make_glass_material() -> StandardMaterial3D:
	# Alpha blend with a single specular highlight. No refraction, no screen
	# space reflection, so it stays inside the Mobile renderer.
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = tuning.glass_color
	material.roughness = tuning.glass_roughness
	material.metallic = 0.0
	material.metallic_specular = 0.6
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _update_tilt(delta: float) -> void:
	if _body == null:
		return
	# A long hitch (a slow phone frame, a loading pause) must not blow the
	# tilt spring up: the explicit step is only stable for small steps.
	delta = minf(delta, 0.05)
	var forward := -_vehicle.global_transform.basis.z
	var right := _vehicle.global_transform.basis.x
	var velocity := _vehicle.linear_velocity
	var sample: float = (
		maxf(delta, tuning.accel_smoothing) if tuning.accel_smoothing > 0.0 else delta
	)
	sample = maxf(sample, 0.001)
	var forward_accel := (velocity.dot(forward) - _prev_velocity.dot(forward)) / sample
	_prev_velocity = velocity
	var lateral_accel := velocity.dot(right) * _vehicle.angular_velocity.y
	var max_pitch := deg_to_rad(tuning.max_pitch_deg)
	var max_roll := deg_to_rad(tuning.max_roll_deg)
	# Nose lifts on a launch (negative pitch) and dips under braking.
	var target_pitch := clampf(-forward_accel * tuning.pitch_per_accel, -max_pitch, max_pitch)
	var target_roll := clampf(lateral_accel * tuning.roll_per_accel, -max_roll, max_roll)
	_pitch_velocity += (
		(-tuning.tilt_stiffness * (_pitch - target_pitch) - tuning.tilt_damping * _pitch_velocity)
		* delta
	)
	_pitch += _pitch_velocity * delta
	_roll_velocity += (
		(-tuning.tilt_stiffness * (_roll - target_roll) - tuning.tilt_damping * _roll_velocity)
		* delta
	)
	_roll += _roll_velocity * delta
	_body.rotation = Vector3(_pitch, 0.0, _roll)


func _update_wheels(delta: float) -> void:
	if _wheels.is_empty():
		return
	var radius := maxf(_vehicle.tuning.wheel_radius, 0.01)
	_spin_angle = wrapf(
		_spin_angle - _vehicle.speed * delta / radius * tuning.spin_visual_scale, -PI, PI
	)
	var steer_angle := deg_to_rad(_vehicle.tuning.steer_angle_deg) * _vehicle.steer
	for wheel: RaycastWheel in _wheels:
		var entry: Dictionary = _wheels[wheel]
		var node := entry["node"] as Node3D
		var base := entry["base"] as Vector3
		var lift := (wheel.compression - _rest_compression) * tuning.suspension_visual_scale
		node.position = Vector3(base.x, base.y + lift, base.z)
		var steer := -steer_angle * tuning.steer_visual_scale if wheel.can_steer else 0.0
		node.rotation = Vector3(_spin_angle, steer, 0.0)


func _update_steering_wheel() -> void:
	if _steering_wheel == null:
		return
	var max_turn := deg_to_rad(tuning.steering_wheel_deg)
	_steering_wheel.rotation.x = -_vehicle.steer * max_turn


func _update_brake_lights() -> void:
	if _rear_lights.is_empty():
		return
	var lit := _vehicle.is_braking() or _vehicle.handbrake or _vehicle.throttle < 0.0
	var material := _brake_light if lit else _idle_light
	for light: MeshInstance3D in _rear_lights:
		if light.material_override != material:
			light.material_override = material
