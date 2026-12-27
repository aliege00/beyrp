extends GutTest
## The dialogue data, the conditions and the small talk graph. The graph is
## checked for a loop because a loop would trap the player in the talk screen.


func test_a_condition_matches_zone_hour_and_love() -> void:
	var context := {
		"zone": "beach",
		"hour": 19,
		"personality": "friendly",
		"married": true,
		"love": 72.0,
		"trust": 40.0,
		"flags": ["kissed"],
	}
	assert_true(
		DialogueConditions.matches({"zone": "beach", "hour_min": 18, "love_min": 70}, context),
		"every check passes"
	)
	assert_false(
		DialogueConditions.matches({"zone": "city"}, context), "a wrong zone fails the check"
	)
	assert_false(
		DialogueConditions.matches({"hour_min": 20}, context), "a late hour fails the check"
	)
	assert_false(
		DialogueConditions.matches({"love_min": 90}, context), "too little love fails the check"
	)
	assert_true(
		DialogueConditions.matches({"married": true, "flag": "kissed"}, context),
		"the marriage flag and a saved flag pass"
	)
	assert_true(DialogueConditions.matches({}, context), "no condition always passes")


func test_a_graph_with_no_loop_is_clean() -> void:
	var graph := DialogueGraph.from_section(DialogueText.section(["graph"]))
	assert_not_null(graph, "the sample graph in the JSON loads")
	if graph == null:
		return
	assert_false(graph.has_cycle(), "the sample graph has no loop")
	assert_true(graph.has_node(graph.start), "the start node exists")
	var choices := graph.choices(graph.start, {})
	assert_eq(choices.size(), 2, "the opening offers two answers")


func test_a_graph_with_a_loop_is_reported() -> void:
	var graph := DialogueGraph.new()
	graph.start = "a"
	graph.nodes = {
		"a": {"text": "a", "next": "b"},
		"b": {"text": "b", "choices": [{"text": "back", "next": "a"}]},
	}
	assert_true(graph.has_cycle(), "a back edge is a loop")


func test_small_talk_has_four_beats_and_no_loop() -> void:
	for seed_value: int in range(3, 40):
		var graph := SmallTalk.build(seed_value, &"friendly", &"city")
		assert_false(graph.has_cycle(), "seed %d has no loop" % seed_value)
		assert_true(graph.has_node("open"), "the talk opens")
		if SmallTalk.refuses(seed_value):
			assert_false(graph.has_node("reply"), "a refusal has no middle")
		else:
			assert_true(graph.has_node("middle"), "the talk has a middle")
			assert_true(graph.has_node("close"), "the talk has a closing")


func test_some_people_refuse_and_the_cold_one_is_short() -> void:
	assert_true(SmallTalk.refuses(0), "the first seed refuses")
	assert_true(SmallTalk.refuses(SmallTalk.REFUSAL_STRIDE), "every seventh seed refuses")
	assert_false(SmallTalk.refuses(1), "the next seed talks")
	var graph := SmallTalk.build(0, &"friendly", &"city")
	assert_eq(graph.node_ids().size(), 2, "a refusal is a line and an end")


func test_the_same_seed_gives_the_same_talk() -> void:
	var first := SmallTalk.build(52, &"elderly", &"forest")
	var second := SmallTalk.build(52, &"elderly", &"forest")
	assert_eq(first.node("open")["text"], second.node("open")["text"], "same opening")
	assert_eq(first.node("middle")["text"], second.node("middle")["text"], "same middle")
	assert_ne(first.node("open")["text"], "", "the line is not empty")


func test_every_personality_has_lines() -> void:
	for personality: StringName in SmallTalk.PERSONALITIES:
		var graph := SmallTalk.build(31, personality, &"beach")
		assert_ne(str(graph.node("open").get("text", "")), "", "%s opens" % personality)


func test_the_spouse_action_labels_come_from_the_json() -> void:
	assert_eq(
		DialogueText.line(["spouse", "actions", "hug"]), "Sarıl", "the hug label is in the file"
	)
	assert_eq(DialogueText.line(["ui", "heart"]), "♥", "the heart is in the file")
	assert_eq(
		DialogueText.line(["missing", "key"], "fallback"), "fallback", "a missing key falls back"
	)
