extends GutTest
## The running conversation: start, branch, effects, the repeat limit, the
## 60-second guard and the spouse talk. The partner is a bare node, so the test
## needs no wardrobe and no GPU.

var _player: SandboxPlayer
var _partner: Node3D
var _lines: Array[String] = []
var _finished: Array[StringName] = []


func before_each() -> void:
	GameSession.world_settings = {"marital_status": "Bekar"}
	GameSession.clock_minutes = 600.0
	GameSession.day = 2
	GameSession.relationship = Relationship.new()
	GameSession.money = 100
	_player = SandboxPlayer.new()
	_player.name = "TalkPlayer"
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	_player.add_child(shape)
	add_child_autofree(_player)
	_partner = Node3D.new()
	_partner.name = "TalkPartner"
	add_child_autofree(_partner)
	_partner.global_position = _player.global_position + Vector3(1.0, 0.0, 0.0)
	_lines.clear()
	_finished.clear()
	Dialogue.line_shown.connect(_on_line)
	Dialogue.finished.connect(_on_finished)


func after_each() -> void:
	Dialogue.stop(&"test")
	if Dialogue.line_shown.is_connected(_on_line):
		Dialogue.line_shown.disconnect(_on_line)
	if Dialogue.finished.is_connected(_on_finished):
		Dialogue.finished.disconnect(_on_finished)
	GameSession.stop()


func _on_line(_speaker: String, text: String, _expression: StringName) -> void:
	_lines.append(text)


func _on_finished(reason: StringName) -> void:
	_finished.append(reason)


func _walk_to_end() -> void:
	var guard := 0
	while Dialogue.active and guard < 20:
		guard += 1
		var choices := Dialogue.current_choices()
		if choices.is_empty():
			Dialogue.advance()
		else:
			Dialogue.choose(int(choices[0]["index"]))


func test_a_talk_freezes_the_player_and_gives_it_back() -> void:
	assert_true(Dialogue.start_with(_partner), "the talk starts")
	assert_true(Dialogue.active, "the manager is active")
	assert_true(_player.movement_locked, "the player cannot walk during the talk")
	assert_gt(_lines.size(), 0, "the first line was shown")
	_walk_to_end()
	assert_false(Dialogue.active, "the talk ended")
	assert_false(_player.movement_locked, "the player can walk again")
	assert_eq(_finished.size(), 1, "the end signal fired once")


func test_the_same_person_has_a_repeat_limit_and_a_cooldown() -> void:
	for round_index: int in range(Dialogue.TALKS_PER_NPC):
		assert_true(Dialogue.start_with(_partner), "talk %d starts" % round_index)
		Dialogue.stop(&"test")
		GameSession.clock_minutes += Dialogue.COOLDOWN_MINUTES + 1.0
	var notices: Array[String] = []
	var capture := func(text: String) -> void: notices.append(text)
	Dialogue.notice.connect(capture)
	assert_false(Dialogue.start_with(_partner), "the fourth talk is refused")
	assert_eq(notices.size(), 1, "the player is told why")
	Dialogue.notice.disconnect(capture)


func test_the_talk_count_follows_the_person_after_a_reload() -> void:
	var first := NpcCharacter.new()
	first.name = "Npc_city_5200"
	add_child_autofree(first)
	first.global_position = _player.global_position + Vector3(1.0, 0.0, 0.0)
	assert_true(Dialogue.start_with(first), "the first talk starts")
	Dialogue.stop(&"test")
	# The old body leaves the tree first, so the new one can take its name.
	remove_child(first)
	first.queue_free()
	# A saved world builds its people again: same name, new node, new id.
	var loaded := NpcCharacter.new()
	loaded.name = "Npc_city_5200"
	add_child_autofree(loaded)
	loaded.global_position = _player.global_position + Vector3(1.0, 0.0, 0.0)
	var notices: Array[String] = []
	var capture := func(text: String) -> void: notices.append(text)
	Dialogue.notice.connect(capture)
	assert_false(Dialogue.start_with(loaded), "the cooldown survives a reload")
	Dialogue.notice.disconnect(capture)
	assert_eq(notices.size(), 1, "the player is told why")


func test_the_guard_closes_a_stalled_talk() -> void:
	assert_true(Dialogue.start_with(_partner), "the talk starts")
	Dialogue._elapsed = Dialogue.STALL_SECONDS
	Dialogue._process(0.0)
	assert_false(Dialogue.active, "the guard closed the talk")
	assert_false(_player.movement_locked, "the player is free again")
	assert_eq(_finished, [&"stall"], "the reason is the stall")


func test_the_spouse_talk_changes_love() -> void:
	GameSession.world_settings = {"marital_status": "Evli"}
	var spouse := Spouse.new()
	add_child_autofree(spouse)
	spouse.global_position = _player.global_position + Vector3(1.0, 0.0, 0.0)
	GameSession.relationship.love = 50.0
	assert_true(Dialogue.start_with(spouse), "the spouse talk starts")
	var before := GameSession.relationship.love
	var choices := Dialogue.current_choices()
	assert_gte(choices.size(), 2, "the spouse offers answers")
	Dialogue.choose(int(choices[0]["index"]))
	assert_gt(GameSession.relationship.love, before, "the kind answer raised love")
	_walk_to_end()
	assert_false(Dialogue.active, "the spouse talk ends")


func test_a_silent_spouse_refuses_the_talk() -> void:
	GameSession.world_settings = {"marital_status": "Evli"}
	var spouse := Spouse.new()
	add_child_autofree(spouse)
	spouse.global_position = _player.global_position + Vector3(1.0, 0.0, 0.0)
	GameSession.relationship.fight(2, GameSession.day)
	assert_true(GameSession.relationship.is_silent(GameSession.day), "the spouse is silent")
	assert_false(Dialogue.start_with(spouse), "a silent spouse does not start a talk")
	assert_false(Dialogue.active, "no talk is open")


func test_a_person_holds_still_and_walks_again() -> void:
	var npc := NpcCharacter.new()
	add_child_autofree(npc)
	npc.position = Vector3(2.0, 0.0, 0.0)
	npc.hold_for_talk(Vector3.ZERO)
	assert_eq(npc.mode, NpcCharacter.Mode.PAUSE, "the person stopped")
	npc.resume_route()
	assert_eq(npc.mode, NpcCharacter.Mode.WALK, "the person walks again")
