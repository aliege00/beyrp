extends Node
## Autoload "Dialogue": the one owner of a running conversation.
##
## It takes a partner near the player, builds the graph (small talk for a person
## on the street, a longer talk for the spouse), walks the graph node by node,
## applies the effects and puts everything back when the talk ends. The UI only
## shows what this node emits, so the same talk runs in a test without a screen.
##
## While a talk runs the player cannot move, the ambience bus is turned down and
## the partner stands still and looks at the player. A guard ends the talk after
## [constant STALL_SECONDS], so a broken graph can never freeze the player for
## good.

signal started(partner: Node3D)
signal line_shown(speaker_name: String, text: String, expression: StringName)
signal choices_ready(choices: Array[Dictionary])
signal effect_applied(effect: Dictionary)
signal notice(text: String)
signal finished(reason: StringName)

## How near a person has to be for the talk button and a talk.
const NEAR_RADIUS: float = 2.5
## A person talks this many times before the answers run out.
const TALKS_PER_NPC: int = 3
## Game minutes before the same person talks again.
const COOLDOWN_MINUTES: float = 240.0
## Real seconds a talk may stay open; the guard then closes it.
const STALL_SECONDS: float = 60.0
## Ambience volume while a talk runs, in dB.
const DUCK_DB: float = -14.0

## True while a conversation is on screen.
var active: bool = false
## The person the player talks to, or null.
var partner: Node3D
## The graph that is running.
var graph: DialogueGraph
## The node the UI shows now.
var node_id: String = ""
## The conversation context the conditions read.
var context: Dictionary = {}

var _player: Node3D
var _talks: Dictionary = {}
var _flags: Array[String] = []
var _elapsed: float = 0.0
var _ambience_before: float = 0.0
var _ambience_ducked: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not active:
		return
	_elapsed += delta
	if _elapsed >= STALL_SECONDS:
		stop(&"stall")


## True when a person is inside [constant NEAR_RADIUS].
func can_talk_nearby() -> bool:
	return nearest_partner() != null


## The closest person or spouse inside [constant NEAR_RADIUS], or null.
func nearest_partner() -> Node3D:
	var player := _player_node()
	if player == null or active:
		return null
	var best: Node3D = null
	var best_distance := NEAR_RADIUS
	for group: StringName in [&"npc", &"spouse"]:
		for node: Node in get_tree().get_nodes_in_group(group):
			var person := node as Node3D
			if person == null or person == player:
				continue
			var distance := person.global_position.distance_to(player.global_position)
			if distance <= best_distance:
				best_distance = distance
				best = person
	return best


## Starts a talk with the nearest person. Returns false when nobody is near or
## the person needs a break.
func try_start_nearby() -> bool:
	var person := nearest_partner()
	if person == null:
		return false
	return start_with(person)


## Starts the conversation with [param person]. The caller may be the button,
## the player's interact key or a test.
func start_with(person: Node3D) -> bool:
	if active or person == null:
		return false
	var player := _player_node()
	if player == null:
		return false
	if player.global_position.distance_to(person.global_position) > NEAR_RADIUS + 0.5:
		return false
	_player = player
	partner = person
	context = build_context(person)
	var reason := _blocked_reason(person)
	if not reason.is_empty():
		notice.emit(reason)
		partner = null
		return false
	_flags = []
	graph = _spouse_graph() if person is Spouse else _small_talk_graph(person)
	if graph == null or graph.has_cycle():
		notice.emit("Şu an konuşamıyor.")
		partner = null
		return false
	active = true
	_elapsed = 0.0
	_freeze_player(true)
	_hold_partner(true)
	_duck_ambience(true)
	started.emit(partner)
	_show(graph.start)
	return true


## The choice with this index in the current node.
func choose(index: int) -> void:
	if not active:
		return
	var allowed := graph.choices(node_id, context)
	for choice: Dictionary in allowed:
		if int(choice["index"]) != index:
			continue
		# The node's own effect was applied when the node was shown; applying it
		# here as well would count every node effect twice.
		_apply_effect(choice.get("effect", {}))
		var next := str(choice.get("next", ""))
		_go(next)
		return


## Taps the text: skips the typewriter, then goes on. The UI calls
## [method skip_typewriter] first, so one tap never hides a whole line.
func advance() -> void:
	if not active:
		return
	if not graph.choices(node_id, context).is_empty():
		return
	var next := graph.next_id(node_id, -1, context)
	_go(next)


## Ends the talk and puts the player and the partner back.
func stop(reason: StringName = &"player") -> void:
	if not active:
		return
	active = false
	_elapsed = 0.0
	_freeze_player(false)
	_hold_partner(false)
	_duck_ambience(false)
	partner = null
	graph = null
	node_id = ""
	context = {}
	finished.emit(reason)


## The text of the current node.
func current_text() -> String:
	if graph == null:
		return ""
	return _resolve_text(str(graph.node(node_id).get("text", "")))


## The name over the current line.
func current_speaker() -> String:
	if graph == null:
		return ""
	var speaker := str(graph.node(node_id).get("speaker", "npc"))
	if speaker == "player":
		return DialogueText.line(["speakers", "player"], "Sen")
	if partner is Spouse:
		return DialogueText.line(["speakers", "spouse"], "Eş")
	return DialogueText.line(["speakers", "npc"], "Komşu")


## The expression of the current node.
func current_expression() -> StringName:
	if graph == null:
		return &"neutral"
	return StringName(str(graph.node(node_id).get("expression", "neutral")))


## The allowed choices of the current node.
func current_choices() -> Array[Dictionary]:
	if graph == null:
		return []
	return graph.choices(node_id, context)


## Builds the condition context of a person.
func build_context(person: Node3D) -> Dictionary:
	var married := str(GameSession.world_settings.get("marital_status", "Bekar")) == "Evli"
	var relationship: Relationship = GameSession.relationship
	var personality := &"friendly"
	var zone := &"city"
	var mood := &"neutral"
	if person is Spouse:
		mood = Relationship.mood_name(relationship.mood_for(_hour()))
		zone = &"home"
	elif person is NpcCharacter:
		personality = (person as NpcCharacter).personality
		zone = (person as NpcCharacter).zone
		mood = (person as NpcCharacter).mood
	return {
		"zone": str(zone),
		"hour": _hour(),
		"personality": str(personality),
		"mood": str(mood),
		"married": married,
		"love": relationship.love if relationship != null else 0.0,
		"trust": relationship.trust if relationship != null else 0.0,
		"flags": _flags.duplicate(),
	}


## Saves the talk bookkeeping and the relationship. Called by the session on a
## save, so a reopened world keeps the cooldowns.
func to_dict() -> Dictionary:
	var talks := {}
	for key: Variant in _talks.keys():
		talks[str(key)] = (_talks[key] as Dictionary).duplicate()
	return {"talks": talks, "flags": _flags.duplicate()}


## Reads a save block made by [method to_dict].
func from_dict(data: Variant) -> void:
	_talks.clear()
	_flags.clear()
	if not data is Dictionary:
		return
	var block: Dictionary = data
	if block.get("talks") is Dictionary:
		for key: Variant in (block["talks"] as Dictionary).keys():
			var entry: Variant = block["talks"][key]
			if entry is Dictionary:
				_talks[str(key)] = (entry as Dictionary).duplicate()
	if block.get("flags") is Array:
		for flag: Variant in block["flags"]:
			_flags.append(str(flag))


## The key a person's talk count is kept under. An instance id changes on every
## load, so a saved count would never match again; a person on the street is
## keyed by the name the population gives it (`Npc_<zone>_<seed>`), which is the
## same after a load. A partner that is not a street person keeps its id.
func _talk_key(person: Node3D) -> String:
	if person is NpcCharacter and not person.name.is_empty():
		return "npc/" + person.name
	return "id/" + str(person.get_instance_id())


func _blocked_reason(person: Node3D) -> String:
	if person is Spouse:
		if GameSession.relationship.is_silent(GameSession.day):
			return DialogueText.line(["spouse", "silent"], "Şu an konuşmak istemiyorum.")
		return ""
	var key := _talk_key(person)
	if not _talks.has(key):
		return ""
	var entry: Dictionary = _talks[key]
	if int(entry.get("count", 0)) >= TALKS_PER_NPC:
		return DialogueText.line(["small_talk", "too_soon"], "Sonra konuşalım.")
	var wait := float(entry.get("minute", -10000.0))
	var elapsed := fposmod(GameSession.clock_minutes - wait, 1440.0)
	if elapsed < COOLDOWN_MINUTES:
		return DialogueText.line(["small_talk", "too_soon"], "Az önce konuştuk.")
	return ""


func _small_talk_graph(person: Node3D) -> DialogueGraph:
	var npc := person as NpcCharacter
	var seed_value := int(person.get_instance_id())
	var personality := &"friendly"
	var zone := &"city"
	if npc != null:
		seed_value = npc.seed_value
		personality = npc.personality
		zone = npc.zone
	var key := _talk_key(person)
	var count := 0
	if _talks.has(key):
		count = int((_talks[key] as Dictionary).get("count", 0))
		seed_value += count * 13
	_talks[key] = {"count": count + 1, "minute": GameSession.clock_minutes}
	return SmallTalk.build(seed_value, personality, zone)


## The spouse talk: the day, the money, the chores and the plan. Every answer
## changes love or trust, a bad answer lowers them, and the effects are kept
## under the same conditions as the small talk.
func _spouse_graph() -> DialogueGraph:
	var graph_out := DialogueGraph.new()
	graph_out.id = "spouse_talk"
	graph_out.start = "open"
	var open_text := DialogueText.line(["spouse", "greetings"], "Hoş geldin.")
	var graph_nodes := {
		"open":
		{
			"speaker": "spouse",
			"text": open_text,
			"expression": "smile",
			"choices":
			[
				_spouse_choice("good", "day", 4.0),
				_spouse_choice("tired", "day", 2.0),
				_spouse_choice("wrong", "money", -3.0),
			],
		},
		"day":
		{
			"speaker": "spouse",
			"text": DialogueText.line(["spouse", "how_was_day"], "Günün nasıl geçti?"),
			"expression": "smile",
			"choices":
			[
				_spouse_choice("money", "money", 2.0),
				_spouse_choice("chores", "chores", 2.0),
				{
					"text": DialogueText.line(["spouse", "choices", "wrong"], "Boş ver."),
					"next": "end",
					"effect": {"love": -2.0}
				},
			],
		},
		"money":
		{
			"speaker": "spouse",
			"text": DialogueText.line(["spouse", "money_topic"], "Para sıkışık."),
			"expression": "neutral",
			"choices":
			[
				_spouse_choice("plan", "end", 2.0),
				{"text": "Halledeceğim.", "next": "end", "effect": {"love": 3.0, "trust": 2.0}},
			],
		},
		"chores":
		{
			"speaker": "spouse",
			"text": DialogueText.line(["spouse", "chores_topic"], "Ev işleri birikti."),
			"expression": "neutral",
			"choices": [_spouse_choice("plan", "end", 2.0)],
		},
		"end":
		{
			"speaker": "spouse",
			"text": DialogueText.line(["spouse", "makeup"], "Tamam."),
			"expression": "smile",
			"next": "",
		},
	}
	graph_out.nodes = graph_nodes
	return graph_out


func _spouse_choice(choice_key: String, next: String, love: float) -> Dictionary:
	return {
		"text": DialogueText.line(["spouse", "choices", choice_key], "…"),
		"next": next,
		"effect": {"love": love},
	}


func _go(next: String) -> void:
	if next.is_empty() or graph == null or not graph.has_node(next):
		stop(&"end")
		return
	_show(next)


func _show(target: String) -> void:
	node_id = target
	var entry := graph.node(target)
	_apply_effect(entry.get("effect", {}))
	var text := _resolve_text(str(entry.get("text", "")))
	var expression := StringName(str(entry.get("expression", "neutral")))
	var choices := graph.choices(target, context)
	if text.is_empty() and choices.is_empty():
		var next := str(entry.get("next", ""))
		_go(next)
		return
	line_shown.emit(current_speaker(), text, expression)
	choices_ready.emit(choices)
	if text.is_empty() and not choices.is_empty():
		node_id = target


func _resolve_text(text: String) -> String:
	if not text.begins_with("@"):
		return text
	var keys := text.substr(1).split("/", false)
	var list: Array[String] = []
	for key: String in keys:
		list.append(key)
	return DialogueText.line(list, "…")


func _apply_effect(effect: Variant) -> void:
	if not effect is Dictionary:
		return
	var block: Dictionary = effect
	var relationship: Relationship = GameSession.relationship
	if block.has("love") and relationship != null and partner is Spouse:
		relationship.love = clampf(
			relationship.love + float(block["love"]), 0.0, Relationship.MAX_LOVE
		)
	if block.has("trust") and relationship != null and partner is Spouse:
		relationship.trust = clampf(
			relationship.trust + float(block["trust"]), 0.0, Relationship.MAX_TRUST
		)
	if block.has("money"):
		GameSession.money = maxi(0, GameSession.money + int(block["money"]))
	if block.has("flag"):
		_flags.append(str(block["flag"]))
	if block.has("fight") and relationship != null:
		relationship.fight(int(block["fight"]), GameSession.day)
	effect_applied.emit(block)


func _freeze_player(freeze: bool) -> void:
	var player := _player_node() as SandboxPlayer
	if player != null:
		player.movement_locked = freeze
	if freeze:
		InputActions.release_all()


func _hold_partner(hold: bool) -> void:
	if partner == null or not is_instance_valid(partner):
		return
	if partner is Spouse:
		var spouse := partner as Spouse
		if hold:
			spouse.hold(_player.global_position if _player != null else spouse.global_position)
		else:
			spouse.release()
		return
	if partner is NpcCharacter:
		var npc := partner as NpcCharacter
		if hold:
			npc.hold_for_talk(_player.global_position if _player != null else npc.global_position)
		else:
			npc.resume_route()


func _duck_ambience(duck: bool) -> void:
	var bus := AudioServer.get_bus_index("Ambience")
	if bus < 0:
		return
	if duck and not _ambience_ducked:
		_ambience_before = AudioServer.get_bus_volume_db(bus)
		AudioServer.set_bus_volume_db(bus, DUCK_DB)
		_ambience_ducked = true
	elif not duck and _ambience_ducked:
		AudioServer.set_bus_volume_db(bus, _ambience_before)
		_ambience_ducked = false


func _player_node() -> Node3D:
	if _player != null and is_instance_valid(_player):
		return _player
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	return _player


func _hour() -> int:
	return clampi(int(GameSession.clock_minutes / 60.0), 0, 23)
