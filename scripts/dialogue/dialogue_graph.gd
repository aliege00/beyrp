class_name DialogueGraph
extends Resource
## One conversation: nodes of text, optional choices, conditions and effects.
##
## A node is a dictionary in `assets/dialogue/tr.json`:
## `{"speaker": "npc", "text": "...", "expression": "smile", "condition": {},
##  "effect": {}, "next": "id", "choices": [{"text": "...", "condition": {},
##  "effect": {}, "next": "id"}]}`.
## A text key that starts with `@` names a line in the JSON file, so the same
## graph can hold a template instead of a copy.
##
## [method has_cycle] is the guard the owner asked for: every graph the game
## builds is checked before it runs, so a typing error cannot trap a player in
## an endless conversation.

@export var id: String = ""
@export var start: String = ""
@export var nodes: Dictionary = {}


## A graph from the `graph` section of a section dictionary, or null.
static func from_section(section: Dictionary) -> DialogueGraph:
	if not section.get("nodes") is Dictionary or (section["nodes"] as Dictionary).is_empty():
		return null
	var graph := DialogueGraph.new()
	graph.id = str(section.get("id", "graph"))
	graph.nodes = (section["nodes"] as Dictionary).duplicate(true)
	graph.start = str(section.get("start", graph.nodes.keys()[0]))
	if not graph.nodes.has(graph.start):
		return null
	return graph


## The node with [param node_id], or an empty dictionary.
func node(node_id: String) -> Dictionary:
	if not nodes.get(node_id) is Dictionary:
		return {}
	return nodes[node_id]


func has_node(node_id: String) -> bool:
	return nodes.get(node_id) is Dictionary


## Every node id, in file order. Used by the loop test and the reports.
func node_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in nodes.keys():
		out.append(str(key))
	return out


## The choices of a node that [param context] allows, with their node index
## kept under `index`. A node with no choices gives an empty array.
func choices(node_id: String, context: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var entry := node(node_id)
	var raw: Variant = entry.get("choices", [])
	if not raw is Array:
		return out
	var list: Array = raw
	for index: int in range(list.size()):
		var choice: Variant = list[index]
		if not choice is Dictionary:
			continue
		if not DialogueConditions.matches((choice as Dictionary).get("condition", {}), context):
			continue
		var picked: Dictionary = (choice as Dictionary).duplicate(true)
		picked["index"] = index
		out.append(picked)
	return out


## The next node id after [param node_id]. With a choice index, the choice's
## own `next` wins; -1 follows the node's `next`. An empty string ends.
func next_id(node_id: String, choice_index: int = -1, context: Dictionary = {}) -> String:
	var entry := node(node_id)
	if choice_index >= 0:
		var allowed := choices(node_id, context)
		for choice: Dictionary in allowed:
			if int(choice["index"]) == choice_index:
				return str(choice.get("next", ""))
		return ""
	return str(entry.get("next", ""))


## True when a path from [param from_id] returns to a node it already visited.
## Every graph the game builds is checked with this before it is shown.
func has_cycle(from_id: String = "") -> bool:
	var begin := from_id if not from_id.is_empty() else start
	if not has_node(begin):
		return false
	return _walk(begin, {})


func _walk(node_id: String, seen: Dictionary) -> bool:
	if seen.has(node_id):
		return true
	seen[node_id] = true
	var entry := node(node_id)
	var children: Array[String] = []
	if entry.get("next") is String and not str(entry["next"]).is_empty():
		children.append(str(entry["next"]))
	var raw: Variant = entry.get("choices", [])
	if raw is Array:
		for choice: Variant in raw:
			if choice is Dictionary:
				var target := str((choice as Dictionary).get("next", ""))
				if not target.is_empty():
					children.append(target)
	for child: String in children:
		if not has_node(child):
			continue
		if _walk(child, seen.duplicate()):
			return true
	return false
