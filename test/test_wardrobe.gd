extends GutTest
## The wardrobe catalog, the profile and the modular body.
##
## These tests read the real files: the catalog, the fabric textures and the
## GLBs built by `tools/blender/build_wardrobe.py`. A missing garment or a
## profile that names a bad id must not crash and must not leave the character
## without clothes.

const CATALOG_PATH: String = "res://resources/wardrobe_catalog.tres"
const REPORT_PATH: String = "res://assets/characters/wardrobe/report.json"
const BODY_DIR: String = "res://assets/characters/wardrobe/"


func _catalog() -> WardrobeCatalog:
	return load(CATALOG_PATH) as WardrobeCatalog


func _report() -> Dictionary:
	var text := FileAccess.get_file_as_string(REPORT_PATH)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return parsed as Dictionary if parsed is Dictionary else {}


func test_the_catalog_exists_and_has_every_slot() -> void:
	assert_true(ResourceLoader.exists(CATALOG_PATH), "the catalog is imported")
	var catalog := _catalog()
	assert_not_null(catalog, "the catalog loads")
	if catalog == null:
		return
	for slot: String in ["underwear", "top", "bottom", "outfit", "feet"]:
		assert_true(not catalog.for_slot(slot, false).is_empty(), "a man has a " + slot)
		assert_true(not catalog.for_slot(slot, true).is_empty(), "a woman has a " + slot)


func test_the_asked_variant_counts_are_there() -> void:
	var catalog := _catalog()
	if catalog == null:
		pending("the catalog is not built yet")
		return
	var tee := catalog.find("tee")
	assert_not_null(tee, "the t-shirt is in the catalog")
	if tee != null:
		assert_eq(tee.colours.size(), 12, "the t-shirt has 12 colours")
		assert_eq(tee.patterns.size(), 4, "the t-shirt has 4 patterns")
	for id: String in ["shorts", "pants", "suit_tie", "shoes_sport"]:
		var item := catalog.find(id)
		assert_not_null(item, id + " is in the catalog")
		if item == null:
			continue
		var expected := 6
		if id.begins_with("suit"):
			expected = 6
		elif id.begins_with("shoes"):
			expected = 5
		assert_eq(item.colours.size(), expected, id + " has its colour count")


func test_every_garment_file_exists_for_its_gender() -> void:
	var catalog := _catalog()
	if catalog == null:
		pending("the catalog is not built yet")
		return
	for item: WardrobeItem in catalog.items:
		assert_true(FileAccess.file_exists(item.mesh_path), item.id + " mesh exists")
		if not item.mesh_path_female.is_empty() and item.mesh_path_female != item.mesh_path:
			assert_true(
				FileAccess.file_exists(item.mesh_path_female), item.id + " female mesh exists"
			)


func test_the_garments_stay_inside_the_triangle_budgets() -> void:
	var report := _report()
	assert_false(report.is_empty(), "the wardrobe report parses")
	var garments: Dictionary = report.get("garments", {})
	assert_gte(garments.size(), 18, "at least 18 garments are built")
	for id: String in garments.keys():
		var row: Dictionary = garments[id]
		var used := int(row.get("triangles", 99999))
		assert_lte(used, int(row.get("budget", 0)), id + " fits its LOD0 budget")
		assert_lte(
			int(row.get("lod1_triangles", 99999)),
			int(row.get("budget", 0)),
			id + " LOD1 fits the same budget"
		)


func test_a_body_has_one_skeleton_and_clothes_on_it() -> void:
	var character := ModularCharacter.new()
	add_child_autofree(character)
	var profile := ProfileStore.defaults()
	assert_true(character.build(profile, false, false), "the default body builds")
	assert_not_null(character.skeleton, "there is one skeleton")
	assert_gte(character.garment_nodes().size(), 3, "the underwear and the outfit are on")
	assert_true(character.shares_one_skeleton(), "every piece points at that skeleton")
	assert_ne(character.covered_mask & (1 << 1), 0, "the shirt hides the torso skin")


func test_a_bad_id_does_not_crash_and_still_dresses_the_body() -> void:
	var broken := {
		"gender": "female",
		"body": "nope",
		"skin_tone": 99,
		"hair_style": "missing",
		"hair_colour": -4,
		"head": 7,
		"outfit":
		{
			"underwear": {"id": "not_a_thing", "colour": 99, "pattern": -1},
			"top": {"id": "nope", "colour": 3, "pattern": 0},
			"bottom": {"id": "", "colour": 0, "pattern": 0},
			"outfit": {"id": "also_nope", "colour": 0, "pattern": 0},
			"feet": {"id": "nada", "colour": 0, "pattern": 0},
		},
	}
	var fixed := ProfileStore.validated(broken)
	assert_true(ProfileStore.GENDERS.has(fixed["gender"]), "the gender is repaired")
	assert_true(ProfileStore.BODIES.has(fixed["body"]), "the body is repaired")
	assert_eq(fixed["outfit"]["underwear"]["id"], "panties", "a female inner base is put on")
	assert_false(fixed["outfit"]["top"]["id"].is_empty(), "a top is put on")
	assert_false(fixed["outfit"]["bottom"]["id"].is_empty(), "a bottom is put on")
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(character.build(broken, false, true), "the broken profile still builds")
	assert_gte(character.garment_nodes().size(), 2, "the repaired clothes are on the body")


func test_a_crowd_person_wears_one_cloth_surface() -> void:
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(
		character.build(ProfileStore.defaults(), false, true, true), "the crowd body builds"
	)
	var merged := character.get_node_or_null("CrowdClothes") as MeshInstance3D
	assert_not_null(merged, "the clothes are merged into one node")
	if merged == null:
		return
	assert_eq(merged.mesh.get_surface_count(), 1, "one surface is one draw call")
	assert_not_null(merged.skin, "the merged mesh keeps its skin")
	assert_eq(merged.skeleton, merged.get_path_to(character.skeleton), "it follows the body")
	var listed := character.garment_nodes().filter(
		func(node: MeshInstance3D) -> bool: return node == merged
	)
	assert_eq(listed.size(), 1, "the merged node is listed as a garment")


func test_the_profile_saves_and_loads() -> void:
	var wanted := ProfileStore.defaults()
	wanted["gender"] = "female"
	wanted["outfit"]["top"] = {"id": "blouse", "colour": 2, "pattern": 1}
	ProfileStore.apply(wanted)
	var again := ProfileStore.load_profile()
	assert_eq(again["gender"], "female", "the gender survives the file")
	assert_eq(again["outfit"]["top"]["id"], "blouse", "the top survives the file")
	assert_eq(again["outfit"]["top"]["colour"], 2, "the colour survives the file")
	var record := ProfileStore.for_save()
	assert_true(record.has("character"), "a save record carries the character")
	assert_eq(ProfileStore.from_save(record)["gender"], "female", "the save gives it back")


func test_every_zone_picks_a_valid_outfit() -> void:
	var catalog := _catalog()
	if catalog == null:
		pending("the catalog is not built yet")
		return
	for zone: StringName in [&"city", &"suburb", &"forest", &"beach"]:
		for seed_value: int in [11, 22, 33]:
			for female: bool in [false, true]:
				var profile := NpcOutfit.pick(zone, seed_value, female)
				var fixed := ProfileStore.validated(profile)
				for slot: String in ProfileStore.SLOTS:
					var id := str(fixed["outfit"][slot]["id"])
					if id.is_empty():
						continue
					var item := catalog.find(id)
					assert_not_null(item, "%s %s has a real id" % [zone, slot])
					if item != null:
						assert_true(item.fits(female), "%s fits the body" % id)
