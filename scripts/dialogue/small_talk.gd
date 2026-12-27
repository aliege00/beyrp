class_name SmallTalk
extends RefCounted
## The short conversation an ordinary person on the street has with the player.
##
## The lines are templates from `assets/dialogue/tr.json`, filled with the
## person's personality, the zone and the seed. The same seed always gives the
## same conversation, so a test can pin it. A graph has four beats: the greeting
## with the player's replies, the person's answer, one middle topic and a
## closing. Some people cut the talk short or refuse it; [method build] takes
## that from the seed, never from a random call.
##
## The graph never loops: [DialogueGraph.has_cycle] is checked here, and a
## graph that fails is replaced by the safe closing-only one.

const PERSONALITIES: Array[StringName] = [&"friendly", &"cold", &"hurried", &"elderly", &"tourist"]
## Every personality opens, answers and closes with its own lines.
const ZONES: Array[StringName] = [&"city", &"suburb", &"forest", &"beach"]
## One in [constant REFUSAL_STRIDE] people does not want to talk.
const REFUSAL_STRIDE: int = 7


## The personality of a person built with [param seed_value].
static func personality_for(seed_value: int) -> StringName:
	return PERSONALITIES[posmod(seed_value, PERSONALITIES.size())]


## True when the person built with [param seed_value] refuses a conversation.
static func refuses(seed_value: int) -> bool:
	return posmod(seed_value, REFUSAL_STRIDE) == 0


## The conversation for a person. [param zone] picks the middle topic.
static func build(seed_value: int, personality: StringName, zone: StringName) -> DialogueGraph:
	var graph := _build(seed_value, personality, zone)
	if graph.has_cycle():
		graph = _fallback()
	return graph


static func _build(seed_value: int, personality: StringName, zone: StringName) -> DialogueGraph:
	var graph := DialogueGraph.new()
	graph.id = "small_talk_%d" % seed_value
	graph.start = "open"
	var lines := _lines(personality)
	var graph_nodes := {}
	if refuses(seed_value):
		graph_nodes["open"] = _node(_pick(lines["refusals"], seed_value), "neutral")
		graph_nodes["end"] = {"speaker": "npc", "text": "", "expression": "neutral", "next": ""}
		graph.nodes = graph_nodes
		return graph
	graph_nodes["open"] = _node(_pick(lines["openings"], seed_value), "smile")
	graph_nodes["open"]["choices"] = [
		_choice("Naber?", "reply"),
		_choice("İyi günler.", "end"),
	]
	graph_nodes["reply"] = _node(_pick(lines["answers"], seed_value + 1), "smile")
	graph_nodes["reply"]["choices"] = [
		_choice("Ben de iyiyim.", "middle"),
		_choice("İdare ediyorum.", "middle"),
	]
	var topics := DialogueText.strings(["small_talk", "middle", str(zone)])
	if topics.is_empty():
		topics = DialogueText.strings(["small_talk", "middle", "city"])
	graph_nodes["middle"] = _node(_pick(topics, seed_value + 2), "neutral")
	graph_nodes["middle"]["choices"] = [
		_choice("Güzel.", "close"),
		_choice(_theme_line(seed_value), "close"),
	]
	graph_nodes["close"] = _node(_pick(lines["closings"], seed_value + 3), "smile")
	graph_nodes["close"]["choices"] = [
		_choice("Sana da.", "end"),
		_choice("Görüşürüz.", "end"),
	]
	graph_nodes["end"] = {"speaker": "npc", "text": "", "expression": "smile", "next": ""}
	graph.nodes = graph_nodes
	return graph


## The closing-only graph used when a built graph has a cycle. It cannot fail.
static func _fallback() -> DialogueGraph:
	var graph := DialogueGraph.new()
	graph.id = "small_talk_fallback"
	graph.start = "end"
	graph.nodes = {
		"end":
		{
			"speaker": "npc",
			"text": DialogueText.line(["small_talk", "closings"], "İyi günler."),
			"expression": "neutral",
			"next": "",
		}
	}
	return graph


static func _lines(personality: StringName) -> Dictionary:
	var key := str(personality)
	var override: Variant = DialogueText.section(["small_talk", "personality", key])
	var openings := DialogueText.strings(["small_talk", "openings"])
	var answers := DialogueText.strings(["small_talk", "answers"])
	var closings := DialogueText.strings(["small_talk", "closings"])
	if override is Dictionary:
		var block: Dictionary = override
		if block.get("openings") is Array and not (block["openings"] as Array).is_empty():
			openings = _as_strings(block["openings"])
		if block.get("answers") is Array and not (block["answers"] as Array).is_empty():
			answers = _as_strings(block["answers"])
		if block.get("closings") is Array and not (block["closings"] as Array).is_empty():
			closings = _as_strings(block["closings"])
	var refusals := DialogueText.strings(["small_talk", "refusals", key])
	if refusals.is_empty():
		refusals = DialogueText.strings(["small_talk", "refusals", "friendly"])
	if refusals.is_empty():
		refusals = DialogueText.strings(["small_talk", "closings"])
	return {"openings": openings, "answers": answers, "closings": closings, "refusals": refusals}


static func _as_strings(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if not value is Array:
		return out
	for item: Variant in value:
		out.append(str(item))
	return out


static func _pick(list: Array[String], index: int) -> String:
	if list.is_empty():
		return "…"
	return list[posmod(index, list.size())]


static func _theme_line(seed_value: int) -> String:
	var themes: Variant = DialogueText.section(["small_talk", "themes"])
	if themes is Dictionary and not (themes as Dictionary).is_empty():
		var keys: Array = (themes as Dictionary).keys()
		return str((themes as Dictionary).get(str(keys[posmod(seed_value, keys.size())]), "Tamam."))
	return "Tamam."


static func _choice(text: String, next: String) -> Dictionary:
	return {"text": text, "next": next}


static func _node(text: String, expression: String) -> Dictionary:
	return {"speaker": "npc", "text": text, "expression": expression, "next": ""}
