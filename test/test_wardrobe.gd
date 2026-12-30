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


func _masks_overwrites(character: ModularCharacter) -> Dictionary:
	# The visible mask the body shader gets for the outfit that is worn.
	return {
		"visible": int(character.body_mesh.get_instance_shader_parameter("visible_mask")),
		"covered": character.covered_mask,
	}


func test_a_sweater_does_not_hide_the_hands() -> void:
	var profile := ProfileStore.defaults()
	profile["outfit"]["top"] = {"id": "sweater", "colour": 1, "pattern": 0}
	profile = ProfileStore.validated(profile)
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(character.build(profile, false, false), "the body with a sweater builds")
	var masks := _masks_overwrites(character)
	var visible: int = masks["visible"]
	assert_ne(visible & (1 << ModularCharacter.REGION_HAND), 0, "the hands stay visible")
	assert_ne(visible & (1 << ModularCharacter.REGION_FOOT), 0, "the feet stay visible")
	assert_eq(
		visible & (1 << ModularCharacter.REGION_UPPER_ARM), 0, "the sleeve hides the upper arm"
	)
	assert_eq(visible & (1 << ModularCharacter.REGION_LOWER_ARM), 0, "the sleeve hides the forearm")


func test_no_garment_can_hide_a_hand_or_a_foot() -> void:
	var catalog := _catalog()
	if catalog == null:
		pending("the catalog is not built yet")
		return
	var forbidden := (1 << ModularCharacter.REGION_HAND) | (1 << ModularCharacter.REGION_FOOT)
	for item: WardrobeItem in catalog.items:
		var bits := 0
		for cover: String in item.covers:
			bits |= int(ModularCharacter.REGION_BITS.get(cover, 0))
		assert_eq(bits & forbidden, 0, item.id + " does not cover a hand or a foot")


func test_the_hands_and_feet_have_their_own_regions_on_the_body() -> void:
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(character.build(ProfileStore.defaults(), false, false), "the default body builds")
	var mesh := character.body_mesh.mesh as ArrayMesh
	assert_not_null(mesh, "the body mesh is an ArrayMesh")
	if mesh == null:
		return
	var arrays := mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var seen := {}
	for color: Color in colors:
		seen[roundi(color.r * 255.0)] = true
	for region: int in [
		ModularCharacter.REGION_HAND,
		ModularCharacter.REGION_FOOT,
		ModularCharacter.REGION_UPPER_ARM,
		ModularCharacter.REGION_LOWER_ARM,
		ModularCharacter.REGION_UPPER_LEG,
		ModularCharacter.REGION_LOWER_LEG,
		ModularCharacter.REGION_NECK,
		ModularCharacter.REGION_HIPS,
	]:
		assert_true(seen.has(region), "the body mesh has region %d" % region)
	assert_false(
		seen.has(ModularCharacter.REGION_ARMS), "no vertex is left in the coarse arm region"
	)


func test_the_default_look_wears_a_top_and_a_bottom_not_a_suit() -> void:
	var profile := ProfileStore.validated(ProfileStore.defaults())
	assert_true(str(profile["outfit"]["outfit"]["id"]).is_empty(), "no outfit is picked by default")
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(character.build(profile, false, false), "the default body builds")
	var slots: Array[String] = []
	for piece: Dictionary in character.pieces:
		slots.append(str(piece.get("slot", "")))
	assert_false(slots.has("outfit"), "no suit is put on over the shirt")
	assert_true(slots.has("top"), "the top is on")
	assert_true(slots.has("bottom"), "the bottom is on")
	assert_true(slots.has("feet"), "the shoes are on")


func test_a_full_outfit_is_worn_without_the_top_and_bottom() -> void:
	var profile := ProfileStore.defaults()
	profile["outfit"]["outfit"] = {"id": "suit_tie", "colour": 1, "pattern": 0}
	profile = ProfileStore.validated(profile)
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(character.build(profile, false, false), "the suited body builds")
	var slots: Array[String] = []
	for piece: Dictionary in character.pieces:
		slots.append(str(piece.get("slot", "")))
	assert_true(slots.has("outfit"), "the suit is on")
	assert_false(slots.has("top"), "no shirt pokes through the suit")
	assert_false(slots.has("bottom"), "no trousers poke through the suit")
	assert_false(slots.has("underwear"), "no underwear pokes through the suit")
	assert_true(slots.has("feet"), "the shoes are still on")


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


func test_the_second_head_brings_its_own_skin_texture() -> void:
	var profile := ProfileStore.defaults()
	profile["head"] = 1
	profile = ProfileStore.validated(profile)
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(character.build(profile, false, false), "the second head builds")
	var head: MeshInstance3D = null
	for piece: Dictionary in character.pieces:
		if str(piece.get("slot", "")) == "head":
			head = piece["node"] as MeshInstance3D
	assert_not_null(head, "the second head is on the body")
	if head == null:
		return
	var material := head.material_override as ShaderMaterial
	assert_not_null(material, "the head uses the skin shader")
	if material == null:
		return
	var texture := material.get_shader_parameter("albedo_texture") as Texture2D
	assert_not_null(texture, "the head samples a skin texture, not a bare colour")
	if texture != null:
		assert_string_contains(texture.resource_path, "head_", "it is the head's own diffuse map")
	assert_not_null(head.get_instance_shader_parameter("skin_tint"), "the head takes the skin tone")


func test_the_second_head_hides_the_face_of_the_first() -> void:
	var second := ProfileStore.defaults()
	second["head"] = 1
	second = ProfileStore.validated(second)
	var character := ModularCharacter.new()
	add_child_autofree(character)
	assert_true(character.build(second, false, false), "the second head builds")
	var body := character.get_node_or_null("Body")
	assert_not_null(body, "the body scene is a child")
	if body == null:
		return
	var face_parts := 0
	for part: MeshInstance3D in _meshes_under(body):
		if part == character.body_mesh:
			assert_true(part.visible, "the body skin stays for the arms and legs")
			continue
		face_parts += 1
		assert_false(part.visible, part.name + " is hidden under the second head")
	assert_gte(face_parts, 2, "the eyes and the brows are on the body file")


func _meshes_under(node: Node, out: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_meshes_under(child, out)
	return out


func test_two_people_with_different_skin_share_one_material() -> void:
	var first := ProfileStore.defaults()
	first["skin_tone"] = 1
	first = ProfileStore.validated(first)
	var second := ProfileStore.defaults()
	second["skin_tone"] = 5
	second = ProfileStore.validated(second)
	var a := ModularCharacter.new()
	add_child_autofree(a)
	var b := ModularCharacter.new()
	add_child_autofree(b)
	assert_true(a.build(first, false, false), "the first body builds")
	assert_true(b.build(second, false, false), "the second body builds")
	assert_eq(
		a.body_mesh.material_override,
		b.body_mesh.material_override,
		"the two bodies share one skin material, so they batch"
	)
	assert_ne(
		a.body_mesh.get_instance_shader_parameter("skin_tint"),
		b.body_mesh.get_instance_shader_parameter("skin_tint"),
		"the skin tone is per instance"
	)
	var a_hair := _piece(a, "hair")
	var b_hair := _piece(b, "hair")
	if a_hair != null and b_hair != null:
		assert_eq(
			a_hair.material_override,
			b_hair.material_override,
			"the same hair colour shares one material"
		)


func _piece(character: ModularCharacter, slot: String) -> MeshInstance3D:
	for piece: Dictionary in character.pieces:
		if str(piece.get("slot", "")) == slot:
			return piece["node"] as MeshInstance3D
	return null


func test_every_fabric_albedo_is_bright_enough_to_take_a_tint() -> void:
	for fabric: String in ClothMaterial.FABRICS:
		var path := "%s/%s/albedo.png" % [ClothMaterial.TEXTURE_DIR, fabric]
		var texture := load(path) as Texture2D
		assert_not_null(texture, fabric + " albedo loads")
		if texture == null:
			continue
		var image := texture.get_image()
		image.convert(Image.FORMAT_L8)
		var total := 0.0
		var count := 0
		for y: int in range(0, image.get_height(), 16):
			for x: int in range(0, image.get_width(), 16):
				total += image.get_pixel(x, y).r
				count += 1
		var mean := total / maxf(float(count), 1.0)
		assert_gte(
			mean,
			0.6,
			"%s albedo is bright (%.2f), so the tint is the garment colour" % [fabric, mean]
		)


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
