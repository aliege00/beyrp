extends Node
## Measures the baked cold start: from scene add to `world_ready`.
##
## Run headless:
##   godot --headless --path . tools/baked_start.tscn
##
## The target is 3 s on this VM for the LOW load. A phone will be slower, so the
## number is a floor, not a promise. The tool exits 1 when the start is over the
## target or the baked files are missing.

const WORLD_SCENE: PackedScene = preload("res://scenes/world.tscn")
const CORE_PATH: String = "res://baked/core.scn"
const TARGET_SECONDS: float = 3.0
const TIMEOUT_SECONDS: float = 60.0

var _done: bool = false


func _ready() -> void:
	if not FileAccess.file_exists(CORE_PATH):
		printerr("baked_start: no baked world; run tools/bake_world.tscn first")
		get_tree().quit(1)
		return
	var world := WORLD_SCENE.instantiate() as WorldBuilder
	world.quality = WorldDetail.Level.LOW
	add_child(world)
	var started := Time.get_ticks_usec()
	var frames := 0
	while not _done and float(Time.get_ticks_usec() - started) / 1_000_000.0 < TIMEOUT_SECONDS:
		await get_tree().process_frame
		frames += 1
		if world.npcs != null and world.loaded_chunk_count() > 0:
			_done = true
	var seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
	print(
		(
			"baked_start: %.2f s to ready, %d chunks, %d frames (target %.1f s)"
			% [seconds, world.loaded_chunk_count(), frames, TARGET_SECONDS]
		)
	)
	if seconds > TARGET_SECONDS:
		printerr("baked_start: over the cold-start target")
		get_tree().quit(1)
		return
	get_tree().quit(0)
