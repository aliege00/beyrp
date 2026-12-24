class_name CustomizeScreen
extends MenuScreen
## The character customization screen.
##
## The left side is a live 3D preview on a [SubViewport]; the right side (under
## it on a narrow phone) is a list of big rows: gender, body, skin tone, hair,
## head shape, and one row per clothing slot with the piece, the colour and the
## pattern. Each click rebuilds the preview from the profile at once and saves
## `user://character_profile.json`, so the main menu character has the same look
## on the next open.
##
## Drag the preview to turn the character. No text field, no keyboard.

const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"
const CATALOG := preload("res://resources/wardrobe_catalog.tres")
const ROW_SIZE := Vector2(272.0, 56.0)
const SMALL_SIZE := Vector2(64.0, 56.0)
const PREVIEW_SIZE := Vector2(380.0, 400.0)

const SLOT_NAMES: Array[String] = ["underwear", "top", "bottom", "outfit", "feet"]
const SLOT_TITLES: Dictionary = {
	"underwear": "İÇ GİYİM",
	"top": "ÜST",
	"bottom": "ALT",
	"outfit": "TAKIM",
	"feet": "AYAKKABI",
}

var preview: ModularCharacter
var _preview_viewport: SubViewport
var _preview_root: Node3D
var _profile: Dictionary
var _rows: Dictionary = {}
var _status: Label
var _dragging: bool = false


func _ready() -> void:
	back_scene = MAIN_MENU_SCENE
	title_text = "KARAKTER ÖZELLEŞTİR"
	_profile = ProfileStore.profile.duplicate(true)
	super()


func build() -> void:
	var split := VBoxContainer.new()
	split.name = "Split"
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 10)
	content.add_child(split)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.custom_minimum_size = Vector2(PREVIEW_SIZE.x, 0.0)
	split.add_child(left)
	left.add_child(make_title(title_text, 40))
	left.add_child(_build_preview())
	var hint := make_label("Sürükle: döndür", 18)
	left.add_child(hint)
	_status = make_label("", 18)
	left.add_child(_status)
	# The back button stays outside the scroll, so it is always reachable.
	left.add_child(center(make_back_button()))
	var scroll := ScrollContainer.new()
	scroll.name = "Options"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	_add_cycle_row(column, "gender", "Cinsiyet")
	_add_cycle_row(column, "body", "Gövde")
	_add_cycle_row(column, "skin_tone", "Ten tonu")
	_add_cycle_row(column, "hair_style", "Saç")
	_add_cycle_row(column, "hair_colour", "Saç rengi")
	_add_cycle_row(column, "head", "Kafa")
	for slot: String in SLOT_NAMES:
		_add_slot_rows(column, slot)
	_refresh_labels()
	_rebuild_preview()


func _build_preview() -> Control:
	_preview_viewport = SubViewport.new()
	_preview_viewport.name = "PreviewViewport"
	_preview_viewport.size = Vector2i(int(PREVIEW_SIZE.x), int(PREVIEW_SIZE.y))
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_preview_viewport.own_world_3d = true
	_preview_viewport.transparent_bg = true
	_preview_root = Node3D.new()
	_preview_root.name = "PreviewRoot"
	_preview_viewport.add_child(_preview_root)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38.0, 24.0, 0.0)
	light.light_energy = 1.4
	light.shadow_enabled = false
	_preview_root.add_child(light)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.2, 2.0, -1.4)
	rim.light_energy = 1.6
	rim.omni_range = 6.0
	_preview_root.add_child(rim)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.05, 3.1)
	camera.fov = 34.0
	camera.rotation_degrees = Vector3(-1.0, 0.0, 0.0)
	_preview_root.add_child(camera)
	var container := SubViewportContainer.new()
	container.name = "Preview"
	container.stretch = true
	container.custom_minimum_size = PREVIEW_SIZE
	container.add_child(_preview_viewport)
	container.gui_input.connect(_on_preview_input)
	return container


func _rebuild_preview() -> void:
	if _preview_root == null:
		return
	if preview != null and is_instance_valid(preview):
		preview.queue_free()
	preview = ModularCharacter.new()
	preview.name = "PreviewCharacter"
	_preview_root.add_child(preview)
	var ok := preview.build(_profile, false, false)
	if _status != null:
		_status.text = "Canlı önizleme" if ok else "Model yüklenemedi"


func _add_cycle_row(parent: VBoxContainer, key: String, title: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := make_label(title, 20)
	label.custom_minimum_size = Vector2(150.0, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(label)
	var previous := _small_button("<")
	previous.name = "Prev_" + key
	previous.pressed.connect(_cycle.bind(key, -1))
	row.add_child(previous)
	var value := make_button("", ROW_SIZE)
	value.name = "Value_" + key
	value.pressed.connect(_cycle.bind(key, 1))
	row.add_child(value)
	var next := _small_button(">")
	next.name = "Next_" + key
	next.pressed.connect(_cycle.bind(key, 1))
	row.add_child(next)
	parent.add_child(row)
	_rows[key] = value


func _add_slot_rows(parent: VBoxContainer, slot: String) -> void:
	var title := make_label(str(SLOT_TITLES.get(slot, slot)), 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(title)
	for part: String in ["id", "colour", "pattern"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var key := "%s_%s" % [slot, part]
		var previous := _small_button("<")
		previous.name = "Prev_" + key
		previous.pressed.connect(_cycle_slot.bind(slot, part, -1))
		row.add_child(previous)
		var value := make_button("", ROW_SIZE)
		value.name = "Value_" + key
		value.pressed.connect(_cycle_slot.bind(slot, part, 1))
		row.add_child(value)
		var next := _small_button(">")
		next.name = "Next_" + key
		next.pressed.connect(_cycle_slot.bind(slot, part, 1))
		row.add_child(next)
		parent.add_child(row)
		_rows[key] = value


func _small_button(text: String) -> Button:
	var button := make_button(text, SMALL_SIZE)
	return button


func _cycle(key: String, direction: int) -> void:
	if key == "gender":
		_profile["gender"] = "female" if _profile["gender"] == "male" else "male"
		_profile["outfit"] = ProfileStore.validated(_profile)["outfit"]
	elif key == "body":
		_profile["body"] = "normal" if _profile["body"] == "athletic" else "athletic"
	elif key == "skin_tone":
		_profile["skin_tone"] = wrapi(
			int(_profile["skin_tone"]) + direction, 0, ProfileStore.SKIN_TINTS.size()
		)
	elif key == "hair_style":
		_profile["hair_style"] = ProfileStore.HAIR_STYLES[wrapi(
			ProfileStore.HAIR_STYLES.find(str(_profile["hair_style"])) + direction,
			0,
			ProfileStore.HAIR_STYLES.size()
		)]
	elif key == "hair_colour":
		_profile["hair_colour"] = wrapi(
			int(_profile["hair_colour"]) + direction, 0, ProfileStore.HAIR_COLOURS.size()
		)
	elif key == "head":
		_profile["head"] = wrapi(int(_profile["head"]) + direction, 0, ProfileStore.HEAD_VARIANTS)
	_commit()


func _cycle_slot(slot: String, part: String, direction: int) -> void:
	var female := str(_profile["gender"]) == "female"
	var entry: Dictionary = _profile["outfit"][slot]
	if part == "id":
		var choices := CATALOG.for_slot(slot, female)
		if choices.is_empty():
			return
		var index := 0
		for choice: int in range(choices.size()):
			if choices[choice].id == str(entry["id"]):
				index = choice
		entry["id"] = choices[wrapi(index + direction, 0, choices.size())].id
		entry["colour"] = 0
		entry["pattern"] = 0
	elif part == "colour":
		var item := CATALOG.find(str(entry["id"]))
		if item != null and not item.colours.is_empty():
			entry["colour"] = wrapi(int(entry["colour"]) + direction, 0, item.colours.size())
	elif part == "pattern":
		var item := CATALOG.find(str(entry["id"]))
		if item != null and not item.patterns.is_empty():
			entry["pattern"] = wrapi(int(entry["pattern"]) + direction, 0, item.patterns.size())
	_profile["outfit"][slot] = entry
	_commit()


func _commit() -> void:
	_profile = ProfileStore.apply(_profile)
	_refresh_labels()
	_rebuild_preview()


func _refresh_labels() -> void:
	if _rows.is_empty():
		return
	(_rows["gender"] as Button).text = "Kadın" if _profile["gender"] == "female" else "Erkek"
	(_rows["body"] as Button).text = "Atletik" if _profile["body"] == "athletic" else "Normal"
	(_rows["skin_tone"] as Button).text = (
		"%d / %d" % [int(_profile["skin_tone"]) + 1, ProfileStore.SKIN_TINTS.size()]
	)
	(_rows["hair_style"] as Button).text = str(_profile["hair_style"])
	(_rows["hair_colour"] as Button).text = (
		"%d / %d" % [int(_profile["hair_colour"]) + 1, ProfileStore.HAIR_COLOURS.size()]
	)
	(_rows["head"] as Button).text = "A" if int(_profile["head"]) == 0 else "B"
	for slot: String in SLOT_NAMES:
		var entry: Dictionary = _profile["outfit"][slot]
		var item := CATALOG.find(str(entry["id"]))
		var name := item.display_name if item != null else "—"
		(_rows["%s_id" % slot] as Button).text = name
		(_rows["%s_colour" % slot] as Button).text = _colour_name(item, int(entry["colour"]))
		(_rows["%s_pattern" % slot] as Button).text = (
			item.pattern(int(entry["pattern"])) if item != null else "—"
		)


func _colour_name(item: WardrobeItem, index: int) -> String:
	if item == null or item.colours.is_empty():
		return "—"
	var colour := item.colour(index)
	return "Renk %d  #%s" % [index + 1, colour.to_html(false)]


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		if preview != null:
			preview.rotation.y += motion.relative.x * 0.012
	elif event is InputEventScreenTouch:
		_dragging = (event as InputEventScreenTouch).pressed
	elif event is InputEventScreenDrag and preview != null:
		preview.rotation.y += (event as InputEventScreenDrag).relative.x * 0.012
