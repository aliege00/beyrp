extends GutTest
## The baked world: scenes written by `tools/bake_world.gd` load threaded behind
## the loading screen, and the counts match the runtime build.
##
## The test needs `res://baked/core.scn`; without the baked files it is pending,
## because the bake output is optional in a fresh checkout.

const WORLD_SCENE: PackedScene = preload("res://scenes/world.tscn")
const CORE_PATH: String = "res://baked/core.scn"
const MANIFEST_PATH: String = "res://baked/manifest.json"


func test_the_baked_world_loads_threaded_with_the_same_counts() -> void:
	if not FileAccess.file_exists(CORE_PATH):
		pending("baked world is not built; run tools/bake_world.tscn")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	var manifest: Dictionary = parsed if parsed is Dictionary else {}
	var baked_stats: Dictionary = manifest.get("stats", {})
	var world := WORLD_SCENE.instantiate() as WorldBuilder
	world.quality = WorldDetail.Level.LOW
	add_child_autofree(world)
	var frames := 0
	while frames < 1800:
		await get_tree().process_frame
		frames += 1
		if world.baked != null and world.npcs != null and world.loaded_chunk_count() > 0:
			break
	assert_true(world.is_baked(), "the baked path ran")
	assert_not_null(world.npcs, "the crowd was spawned after the load")
	assert_gt(world.loaded_chunk_count(), 0, "chunks around the spawn are on screen")
	assert_eq(
		int(world.stats.get("triangles", -1)),
		int(baked_stats.get("triangles", -2)),
		"triangle count matches the runtime world"
	)
	assert_eq(
		int(world.stats.get("meshes", -1)),
		int(baked_stats.get("meshes", -2)),
		"mesh count matches the runtime world"
	)
	assert_eq(
		int(world.stats.get("bodies", -1)),
		int(baked_stats.get("bodies", -2)),
		"collision object count matches the runtime world"
	)
	assert_true(
		world.loaded_chunk_count() <= world.wanted_chunk_count() + 1,
		"only the chunks near the player are loaded"
	)


func test_the_loading_screen_tracks_progress_and_finishes() -> void:
	var screen := WorldLoadScreen.new()
	add_child_autofree(screen)
	screen.set_progress(0.5)
	assert_almost_eq(screen.progress(), 0.5, 0.01, "the bar follows the progress")
	screen.finish()
	assert_true(screen.is_finished(), "the screen reports it is done")
