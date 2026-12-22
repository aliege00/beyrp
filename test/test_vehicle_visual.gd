extends GutTest
## The visual layer of the car: model binding, wheel spin, body tilt, lights.

const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle.tscn")
const TUNING: VehicleVisualTuning = preload("res://resources/vehicle_visual_tuning.tres")


func _spawn() -> RaycastVehicle:
	var car := VEHICLE_SCENE.instantiate() as RaycastVehicle
	add_child_autofree(car)
	return car


func _visual(car: RaycastVehicle) -> VehicleVisual:
	return car.get_node("Visual") as VehicleVisual


func _wheel_node(car: RaycastVehicle, wheel: String) -> Node3D:
	var visual := _visual(car)
	return visual.model_root().find_child(wheel, true, false) as Node3D


func test_the_tuning_file_matches_the_script_defaults() -> void:
	var defaults := VehicleVisualTuning.new()
	assert_almost_eq(TUNING.pitch_per_accel, defaults.pitch_per_accel, 0.0001)
	assert_almost_eq(TUNING.roll_per_accel, defaults.roll_per_accel, 0.0001)
	assert_almost_eq(TUNING.max_pitch_deg, defaults.max_pitch_deg, 0.0001)
	assert_almost_eq(TUNING.max_roll_deg, defaults.max_roll_deg, 0.0001)
	assert_almost_eq(TUNING.suspension_visual_scale, defaults.suspension_visual_scale, 0.0001)


func test_the_model_replaces_the_placeholder_boxes() -> void:
	var car := _spawn()
	await wait_frames(2)
	var visual := _visual(car)
	assert_not_null(visual.model_root(), "the GLB is instanced")
	var body := car.get_node("BodyMesh") as MeshInstance3D
	assert_false(body.visible, "the placeholder body is hidden")
	var placeholder := car.get_node("WheelFL/Spin/Visual") as MeshInstance3D
	assert_false(placeholder.visible, "the placeholder wheel is hidden")
	var parts := visual.bound_parts()
	assert_has(parts, "body", "the body node is bound")
	assert_has(parts, "wheels", "the four wheel nodes are bound")


func test_every_wheel_has_a_node_at_its_own_centre() -> void:
	var car := _spawn()
	await wait_frames(2)
	for name: String in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		var node := _wheel_node(car, name)
		assert_not_null(node, "%s exists in the model" % name)


func test_wheels_spin_forward_with_speed() -> void:
	var car := _spawn()
	await wait_frames(2)
	var wheel := _wheel_node(car, "WheelFL")
	var before := wheel.rotation.x
	car.linear_velocity = Vector3(0.0, 0.0, -6.0)
	await wait_physics_frames(3)
	await wait_frames(2)
	assert_ne(wheel.rotation.x, before, "the wheel turned")


func test_front_wheels_follow_the_steering() -> void:
	var car := _spawn()
	await wait_frames(2)
	car.steer_target = 1.0
	await wait_physics_frames(30)
	await wait_frames(2)
	var front := _wheel_node(car, "WheelFL")
	var rear := _wheel_node(car, "WheelRL")
	assert_almost_eq(car.steer, 1.0, 0.01, "the car reached full lock")
	assert_almost_eq(front.rotation.y, -deg_to_rad(car.tuning.steer_angle_deg), 0.001)
	assert_almost_eq(rear.rotation.y, 0.0, 0.001, "the rear wheels do not steer")


func test_the_body_pitches_when_the_speed_changes() -> void:
	var car := _spawn()
	await wait_frames(2)
	var visual := _visual(car)
	var body := visual.model_root().find_child("Body", true, false) as Node3D
	car.linear_velocity = Vector3(0.0, 0.0, -8.0)
	await wait_physics_frames(3)
	await wait_frames(3)
	assert_gt(absf(body.rotation.x), 0.0005, "the nose moved")


func test_a_model_without_glass_or_lights_does_not_fail() -> void:
	# The Kenney fallback has no glass, lights, interior or doors.
	var car := _spawn()
	await wait_frames(2)
	var parts := _visual(car).bound_parts()
	assert_false(parts.has("lights_rear"))
	assert_false(parts.has("steering_wheel"))


func test_the_glass_material_is_alpha_blended() -> void:
	var visual := VehicleVisual.new()
	add_child_autofree(visual)
	await wait_frames(1)
	var material := visual._make_glass_material()
	assert_eq(material.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
	assert_almost_eq(material.albedo_color.a, TUNING.glass_color.a, 0.001)
