extends GutTest
## The menu character has the idle, blink and scratch interface, breathes, and
## closes its eyes for a moment when it blinks.

const CharacterScene := preload("res://scenes/menu/menu_character.tscn")


func _character() -> MenuCharacter:
	var character: MenuCharacter = CharacterScene.instantiate()
	add_child_autofree(character)
	character.set_process(false)
	return character


func test_the_interface_exists() -> void:
	var character := _character()
	character.play_idle()
	character.play_blink()
	character.play_scratch()
	assert_true(character.is_scratching(), "scratch starts")


func test_a_blink_closes_the_eyes_then_opens_them() -> void:
	var character := _character()
	assert_false(character.eyes_closed(), "eyes open at rest")
	character.play_blink()
	character._process(0.02)
	assert_true(character.eyes_closed(), "eyes shut right after the blink")
	character._process(MenuCharacter.BLINK_SECONDS)
	assert_false(character.eyes_closed(), "eyes open again")


func test_breathing_moves_the_body() -> void:
	var character := _character()
	var body := character.get_node("Rig") as Node3D
	character._process(0.0)
	var start := body.scale.y
	character._process(0.6)
	assert_ne(body.scale.y, start, "the body scale follows the breath")


func test_the_real_model_is_used_when_it_is_imported() -> void:
	if not ResourceLoader.exists(MenuCharacter.HERO_MODEL_PATH):
		pending("the hero glb is not imported yet")
		return
	var character := _character()
	assert_not_null(character.get_node_or_null("Rig"), "the model sits under Rig")
	assert_true(character.has_blink_shape(), "the hero carries the Blink shape key")


func test_the_random_timers_are_in_the_asked_range() -> void:
	assert_almost_eq(MenuCharacter.BLINK_MIN_SECONDS, 3.0, 0.01, "blinks start at 3 s")
	assert_almost_eq(MenuCharacter.BLINK_MAX_SECONDS, 6.0, 0.01, "blinks stop at 6 s")
	assert_almost_eq(MenuCharacter.SCRATCH_MIN_SECONDS, 10.0, 0.01, "scratches start at 10 s")
	assert_almost_eq(MenuCharacter.SCRATCH_MAX_SECONDS, 20.0, 0.01, "scratches stop at 20 s")
