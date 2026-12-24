extends GutTest
## The menu character has the idle, blink and gesture interface, plays a real
## clip, sways slowly, and closes the eyes with the shape key.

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
	if not character.has_animation():
		pending("the animation library is not imported yet")
		return
	assert_true(character.is_scratching(), "the gesture clip starts")


func test_the_real_idle_clip_is_playing() -> void:
	var character := _character()
	if not ResourceLoader.exists(MenuCharacter.HERO_MODEL_PATH):
		pending("the hero glb is not imported yet")
		return
	assert_true(character.has_animation(), "the animator was built")
	assert_eq(character.current_clip(), &"idle", "the idle clip is playing")


func test_a_blink_closes_the_eyes_then_opens_them() -> void:
	var character := _character()
	assert_false(character.eyes_closed(), "eyes open at rest")
	character.play_blink()
	character._process(0.02)
	assert_true(character.eyes_closed(), "eyes shut right after the blink")
	character._process(MenuCharacter.BLINK_SECONDS)
	assert_false(character.eyes_closed(), "eyes open again")


func test_the_whole_body_sways_slowly() -> void:
	var character := _character()
	var rig := character.get_node("Rig") as Node3D
	character._process(0.0)
	var start := rig.rotation.y
	character._process(MenuCharacter.SWAY_SECONDS * 0.5)
	assert_ne(rig.rotation.y, start, "the sway turns the body")
	assert_lt(absf(rig.rotation.y), deg_to_rad(3.0), "the sway stays small")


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
	assert_almost_eq(MenuCharacter.SCRATCH_MIN_SECONDS, 10.0, 0.01, "gestures start at 10 s")
	assert_almost_eq(MenuCharacter.SCRATCH_MAX_SECONDS, 20.0, 0.01, "gestures stop at 20 s")
