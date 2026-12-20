extends Node
## Loads the real main scene and walks the delivery mission through its stages.
##   godot --headless --path . tools/probe_mission.tscn

const MAIN := preload("res://scenes/main.tscn")


func _ready() -> void:
	var main := MAIN.instantiate() as Node3D
	add_child(main)
	for _i: int in range(10):
		await get_tree().physics_frame
	var mission := main.get_node("DeliveryMission") as DeliveryMission
	var player := main.get_node("Player") as SandboxPlayer
	var car := main.get_node("Vehicle") as RaycastVehicle
	var wanted := main.get_node("WantedSystem") as WantedSystem
	print("PROBE mission: stage at start=%d text=%s" % [mission.stage, mission.hud_text()])

	player.global_position = mission.pickup_position
	for _i: int in range(5):
		await get_tree().physics_frame
	print("PROBE mission: stage after pickup=%d text=%s" % [mission.stage, mission.hud_text()])

	car.global_position = mission.drop_position
	player.global_position = mission.drop_position
	player.enter_vehicle(car)
	for _i: int in range(5):
		await get_tree().physics_frame
	print("PROBE mission: stage after drop=%d text=%s" % [mission.stage, mission.hud_text()])
	print(
		(
			"PROBE mission: heat=%.1f physics=%.2f ms"
			% [wanted.heat, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]
		)
	)
	get_tree().quit()
