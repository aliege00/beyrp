extends GutTest
## The forest meadow is one MultiMesh per cell, and the density report and the
## triangle gate both read its count. The number has to be exact, so the four
## triangles per plant and the cell split are tested here.


## A plant is two crossed cards: four triangles.
func test_a_plant_is_two_crossed_cards() -> void:
	var field := PlantField.new(null)
	field.add(Vector3(0.0, 0.0, 0.0), 1.0, 1.0, 0.0)
	assert_eq(field.count(), 1, "one plant")
	assert_eq(field.triangles(), 4, "four triangles")


## One [MultiMeshInstance3D] per 160 m cell, and no shadow, because a plant in
## the shadow map would cost more than the plant.
func test_the_field_makes_one_node_per_cell_and_casts_no_shadow() -> void:
	var field := PlantField.new(null)
	field.add(Vector3(0.0, 0.0, 0.0), 1.0, 1.0, 0.0)
	field.add(Vector3(12.0, 0.0, 12.0), 1.0, 1.0, 1.0)
	field.add(Vector3(500.0, 0.0, 0.0), 1.0, 1.0, 0.0)
	assert_eq(field.count(), 3, "three plants")
	var parent := Node3D.new()
	add_child_autofree(parent)
	assert_eq(field.commit(parent), 2, "two cells")
	var nodes := parent.find_children("Batch_plants_*", "MultiMeshInstance3D", true, false)
	assert_eq(nodes.size(), 2, "two MultiMesh nodes")
	for node: Node in nodes:
		var multi := node as MultiMeshInstance3D
		assert_eq(
			multi.cast_shadow,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"a plant casts no sun shadow"
		)
		assert_not_null(multi.multimesh, "the node has its buffer")


## The forest asks for 400 ground plants per hectare; the meadow builder
## follows it. The map value is the goal the owner set, so it is pinned here.
func test_the_forest_goal_is_400_plants_per_hectare() -> void:
	assert_eq(ForestBuilder.PLANTS_PER_HECTARE, 400.0, "plants per hectare")


## A person costs about 24 000 triangles, so the phone keeps them out of the
## sun's shadow map.
func test_the_phone_crowd_casts_no_sun_shadow() -> void:
	assert_false(WorldDetail.npc_cast_shadow(WorldDetail.Level.LOW), "LOW")
	assert_false(WorldDetail.npc_cast_shadow(WorldDetail.Level.MEDIUM), "MEDIUM")
	assert_true(WorldDetail.npc_cast_shadow(WorldDetail.Level.HIGH), "HIGH")
