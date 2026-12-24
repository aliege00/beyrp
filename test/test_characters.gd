extends GutTest
## The character files exist, stay inside their triangle budgets, and the
## humanoid bone map covers the skeleton that the GLBs carry.

const HERO_DIR: String = "res://assets/characters/hero/"
const NPC_NAMES: Array[String] = [
	"npc_man_28",
	"npc_man_34",
	"npc_man_45",
	"npc_man_60",
	"npc_woman_24",
	"npc_woman_32",
	"npc_woman_40",
	"npc_woman_55",
]
const BONE_MAP_PATH: String = "res://assets/characters/humanoid_bone_map.tres"


func _read_report(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed as Dictionary if parsed is Dictionary else {}


func test_the_hero_files_exist() -> void:
	var files: Array[String] = ["hero_high.glb", "hero_game.glb", "hero_lod1.glb", "hero_lod2.glb"]
	files.append("report.json")
	for file: String in files:
		assert_true(FileAccess.file_exists(HERO_DIR + file), file + " exists")


func test_every_npc_has_three_lods() -> void:
	for name: String in NPC_NAMES:
		var folder := "res://assets/characters/%s/" % name
		for suffix: String in ["_game.glb", "_lod1.glb", "_lod2.glb"]:
			assert_true(FileAccess.file_exists(folder + name + suffix), name + suffix + " exists")
		assert_true(FileAccess.file_exists(folder + "report.json"), name + " has a report")


func test_the_hero_is_inside_its_triangle_budgets() -> void:
	var report := _read_report(HERO_DIR + "report.json")
	assert_false(report.is_empty(), "the hero report parses")
	if report.is_empty():
		return
	assert_between(report.get("height_m", 0.0), 1.75, 1.87, "height is inside 1.75-1.85 m")
	assert_between(report.get("heads_tall", 0.0), 7.0, 8.0, "about seven and a half heads tall")
	assert_lte(report.get("triangles", 99999), 30000, "high model fits 30k")
	var lod: Dictionary = report.get("lod", {})
	assert_lte(lod.get("lod0", {}).get("triangles", 99999), 12000, "LOD0 fits 12k")
	assert_lte(lod.get("lod1", {}).get("triangles", 99999), 5000, "LOD1 fits 5k")
	assert_lte(lod.get("lod2", {}).get("triangles", 99999), 1500, "LOD2 fits 1.5k")
	assert_eq(report.get("blink", ""), "Blink", "the hero carries the blink shape key")


func test_every_npc_is_inside_its_lods() -> void:
	for name: String in NPC_NAMES:
		var report := _read_report("res://assets/characters/%s/report.json" % name)
		assert_false(report.is_empty(), name + " report parses")
		if report.is_empty():
			continue
		var lod: Dictionary = report.get("lod", {})
		assert_lte(lod.get("lod0", {}).get("triangles", 99999), 6000, name + " LOD0 fits 6k")
		assert_lte(lod.get("lod1", {}).get("triangles", 99999), 2500, name + " LOD1 fits 2.5k")
		assert_lte(lod.get("lod2", {}).get("triangles", 99999), 800, name + " LOD2 fits 800")


func test_the_bone_map_covers_the_humanoid_profile() -> void:
	assert_true(ResourceLoader.exists(BONE_MAP_PATH), "the bone map exists")
	var map := load(BONE_MAP_PATH) as BoneMap
	assert_not_null(map, "the bone map loads")
	if map == null:
		return
	assert_true(map.profile is SkeletonProfileHumanoid, "it uses the humanoid profile")
	assert_eq(map.get_skeleton_bone_name("Hips"), &"pelvis", "hips map to the MPFB pelvis")
	assert_eq(map.get_skeleton_bone_name("Head"), &"head", "head maps to the MPFB head")
	assert_eq(map.get_skeleton_bone_name("LeftUpperArm"), &"upperarm_l", "left arm is mapped")
	assert_eq(map.get_skeleton_bone_name("LeftToes"), &"ball_l", "left toes are mapped")
