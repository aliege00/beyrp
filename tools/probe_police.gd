extends Node
## Loads the real main scene, sets two stars and checks that a police unit
## really drives toward the player.
##   godot --headless --path . tools/probe_police.tscn

const MAIN := preload("res://scenes/main.tscn")


func _ready() -> void:
	var main := MAIN.instantiate() as Node3D
	add_child(main)
	for _i: int in range(10):
		await get_tree().physics_frame
	var wanted := main.get_node("WantedSystem") as WantedSystem
	var dispatch := main.get_node("PoliceDispatch") as PoliceDispatch
	var player := main.get_node("Player") as SandboxPlayer
	print("PROBE police: physics with 0 units=%.2f ms" % _physics_ms())
	wanted.set_stars(2)
	for _i: int in range(30):
		await get_tree().physics_frame
	print("PROBE police: units=%d" % dispatch.active_count())
	var unit := dispatch.get_child(0) as PoliceCar
	var start := unit.global_position.distance_to(player.global_position)
	print("PROBE police: distance at spawn=%.1f m" % start)
	for _i: int in range(240):
		await get_tree().physics_frame
	var end := unit.global_position.distance_to(player.global_position)
	print("PROBE police: distance after 4 s=%.1f m" % end)
	print("PROBE police: unit speed=%.1f m/s" % unit.speed)
	print("PROBE police: units after 4 s=%d" % dispatch.active_count())
	print(
		(
			"PROBE police: physics with 1 unit=%.2f ms fps=%d"
			% [_physics_ms(), Engine.get_frames_per_second()]
		)
	)
	get_tree().quit()


func _physics_ms() -> float:
	return Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
