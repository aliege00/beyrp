class_name DialogueUI
extends CanvasLayer
## The talk screen: a bottom panel that fades out towards the top, two close-up
## faces and the text with two to four big answers.
##
## The panel covers the bottom [constant PANEL_RATIO] of the screen and reaches
## the very bottom edge, so the gradient runs under the notch and the navigation
## bar. The text and the buttons stay inside the safe area, moved by the display
## cutout. A phone in landscape therefore loses no button to the corner of the
## screen.
##
## The text types itself out. One tap on the text finishes the line, the next
## tap goes on. The answers only appear when the line is complete, so a thumb
## cannot press an answer it has not read yet.

const PANEL_RATIO: float = 0.42
const TYPE_SPEED: float = 45.0
const MIN_PANEL: float = 220.0
const MARGIN: float = 16.0
const PORTRAIT_RATIO: float = 0.26

var panel: Control
var backdrop: TextureRect
var portrait_player: DialoguePortrait
var portrait_npc: DialoguePortrait
var name_label: Label
var text_label: Label
var choices_box: GridContainer
var hint_label: Label
var tap_area: Button

var _root: Control
var _typing: bool = false
var _full_text: String = ""
var _shown: float = 0.0
var _pending_choices: Array[Dictionary] = []


func _ready() -> void:
	layer = 6
	_build()
	Dialogue.started.connect(_on_started)
	Dialogue.line_shown.connect(_on_line)
	Dialogue.choices_ready.connect(_on_choices)
	Dialogue.notice.connect(_on_notice)
	Dialogue.finished.connect(_on_finished)
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(layout)
	layout()
	visible = false


## Panel and content rectangles for a screen of [param size] with [param safe]
## as the safe rectangle, both in canvas pixels. The panel is the testable part:
## its height is under half the screen and its bottom edge is the screen edge.
func panel_rect(size: Vector2) -> Rect2:
	var height := maxf(MIN_PANEL, size.y * PANEL_RATIO)
	height = minf(height, size.y * 0.49)
	return Rect2(0.0, size.y - height, size.x, height)


## The inner rectangle the text and the buttons live in. It respects the bottom
## inset of the safe area, so the notch and the navigation bar never cover a
## button.
func content_rect(size: Vector2, safe: Rect2) -> Rect2:
	var panel := panel_rect(size)
	var bottom_inset := maxf(0.0, size.y - safe.end.y)
	var top := panel.position.y + MARGIN
	var bottom := size.y - bottom_inset - MARGIN
	return Rect2(MARGIN, top, maxf(0.0, size.x - MARGIN * 2.0), maxf(0.0, bottom - top))


func layout() -> void:
	var viewport := get_viewport()
	var size := viewport.get_visible_rect().size if viewport != null else Vector2(1280.0, 720.0)
	layout_in(size, SafeArea.canvas_rect(size))


## Places every control for [param size] and [param safe].
func layout_in(size: Vector2, safe: Rect2) -> void:
	var rect := panel_rect(size)
	if backdrop != null:
		backdrop.position = rect.position
		backdrop.size = rect.size
	var content := content_rect(size, safe)
	var portrait_size := minf(size.y * PORTRAIT_RATIO, content.size.y * 0.72)
	portrait_size = maxf(portrait_size, 72.0)
	if portrait_player != null:
		portrait_player.custom_minimum_size = Vector2.ONE * portrait_size
		portrait_player.position = Vector2(content.position.x, content.end.y - portrait_size)
		portrait_player.size = Vector2.ONE * portrait_size
	if portrait_npc != null:
		portrait_npc.custom_minimum_size = Vector2.ONE * portrait_size
		portrait_npc.size = Vector2.ONE * portrait_size
		portrait_npc.position = Vector2(
			content.end.x - portrait_size, content.end.y - portrait_size
		)
	var column_left := content.position.x + portrait_size + MARGIN
	var column_width := maxf(0.0, content.size.x - (portrait_size + MARGIN) * 2.0)
	if name_label != null:
		name_label.position = Vector2(column_left, content.position.y)
		name_label.size = Vector2(column_width, 30.0)
	var choices_height := 2.0 * 62.0 + 8.0
	var text_height := maxf(40.0, content.size.y - 36.0 - choices_height)
	if text_label != null:
		text_label.position = Vector2(column_left, content.position.y + 34.0)
		text_label.size = Vector2(column_width, text_height)
		# A long line is cut at the edge of its box, never drawn over the
		# answers. Four lines at 720p, more on a taller screen.
		text_label.max_lines_visible = maxi(1, int(text_height / 26.0))
	if choices_box != null:
		choices_box.position = Vector2(column_left, content.end.y - choices_height)
		choices_box.size = Vector2(column_width, choices_height)
		choices_box.columns = 2 if column_width >= 320.0 else 1
	if hint_label != null:
		hint_label.position = Vector2(column_left, content.end.y - 22.0)
		hint_label.size = Vector2(column_width, 20.0)
	if tap_area != null:
		tap_area.position = Vector2(column_left, content.position.y + 30.0)
		tap_area.size = Vector2(column_width, text_height)


## Shows a line and starts the typewriter.
func show_line(speaker_name: String, text: String, _expression: StringName) -> void:
	visible = true
	name_label.text = speaker_name
	_full_text = text
	_shown = 0.0
	_typing = true
	text_label.text = text
	text_label.visible_characters = 0
	hint_label.visible = true
	_clear_choices()


## True while the text still types itself out.
func is_typing() -> bool:
	return _typing


## Finishes the line at once.
func skip_typewriter() -> void:
	if not _typing:
		return
	_shown = float(_full_text.length())
	text_label.visible_characters = -1
	_finish_typing()


func _process(delta: float) -> void:
	if not _typing:
		return
	_shown += delta * TYPE_SPEED
	text_label.visible_characters = int(_shown)
	if _shown >= float(_full_text.length()):
		text_label.visible_characters = -1
		_finish_typing()


func _finish_typing() -> void:
	_typing = false
	hint_label.visible = false
	_show_choices(_pending_choices)


func _on_started(partner: Node3D) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	portrait_player.setup(player)
	portrait_npc.setup(partner)
	_show_portraits()
	layout()


func _on_line(speaker_name: String, text: String, expression: StringName) -> void:
	show_line(speaker_name, text, expression)
	var npc: Node3D = Dialogue.partner
	if npc != null and npc.has_method("set_expression"):
		npc.call("set_expression", expression)
	_show_portraits()


func _on_choices(choices: Array[Dictionary]) -> void:
	_pending_choices = choices
	if not _typing:
		_show_choices(choices)


func _on_finished(_reason: StringName) -> void:
	visible = false
	_typing = false
	_clear_choices()
	if portrait_player != null:
		portrait_player.clear()
	if portrait_npc != null:
		portrait_npc.clear()


func _on_notice(text: String) -> void:
	visible = true
	name_label.text = ""
	_full_text = text
	text_label.text = text
	text_label.visible_characters = -1
	_typing = false
	_clear_choices()
	hint_label.visible = false
	var timer := get_tree().create_timer(2.0)
	timer.timeout.connect(_hide_notice)


func _hide_notice() -> void:
	if not Dialogue.active:
		visible = false


## The speaker portrait is bright, the listener a little darker.
func _show_portraits() -> void:
	var speaker_is_npc := name_label.text != DialogueText.line(["speakers", "player"], "Sen")
	portrait_player.modulate = Color(1.0, 1.0, 1.0, 1.0 if not speaker_is_npc else 0.55)
	portrait_npc.modulate = Color(1.0, 1.0, 1.0, 1.0 if speaker_is_npc else 0.55)


func _show_choices(choices: Array[Dictionary]) -> void:
	_clear_choices()
	if choices.is_empty():
		return
	var shown := 0
	for choice: Dictionary in choices:
		if shown >= 4:
			break
		var button := GlitchButton.new()
		button.text = str(choice.get("text", "…"))
		button.custom_minimum_size = Vector2(220.0, 58.0)
		button.add_theme_font_size_override("font_size", 22)
		var index := int(choice.get("index", shown))
		button.pressed.connect(_on_choice_pressed.bind(index))
		choices_box.add_child(button)
		shown += 1


func _on_choice_pressed(index: int) -> void:
	Dialogue.choose(index)


func _on_tap() -> void:
	if _typing:
		skip_typewriter()
		return
	Dialogue.advance()


func _clear_choices() -> void:
	if choices_box == null:
		return
	for child: Node in choices_box.get_children():
		choices_box.remove_child(child)
		child.queue_free()


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	backdrop = TextureRect.new()
	backdrop.name = "Backdrop"
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.texture = _gradient()
	_root.add_child(backdrop)
	portrait_player = DialoguePortrait.new()
	portrait_player.name = "PlayerPortrait"
	_root.add_child(portrait_player)
	portrait_npc = DialoguePortrait.new()
	portrait_npc.name = "NpcPortrait"
	_root.add_child(portrait_npc)
	name_label = Label.new()
	name_label.name = "SpeakerName"
	name_label.add_theme_font_size_override("font_size", 26)
	name_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	name_label.add_theme_constant_override("outline_size", 6)
	_root.add_child(name_label)
	text_label = Label.new()
	text_label.name = "Text"
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text_label.add_theme_font_size_override("font_size", 24)
	text_label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	text_label.add_theme_color_override("font_outline_color", Color.BLACK)
	text_label.add_theme_constant_override("outline_size", 6)
	_root.add_child(text_label)
	choices_box = GridContainer.new()
	choices_box.name = "Choices"
	choices_box.add_theme_constant_override("h_separation", 10)
	choices_box.add_theme_constant_override("v_separation", 8)
	_root.add_child(choices_box)
	hint_label = Label.new()
	hint_label.name = "Hint"
	hint_label.text = DialogueText.line(["ui", "skip_hint"], "Dokun: atla")
	hint_label.add_theme_font_size_override("font_size", 16)
	hint_label.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95, 0.7))
	hint_label.visible = false
	_root.add_child(hint_label)
	tap_area = Button.new()
	tap_area.name = "TapArea"
	tap_area.flat = true
	tap_area.focus_mode = Control.FOCUS_NONE
	tap_area.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	tap_area.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	tap_area.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	tap_area.pressed.connect(_on_tap)
	_root.add_child(tap_area)


## The panel background: opaque at the bottom edge, fully clear at the top.
func _gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray(
		[
			Color(0.01, 0.015, 0.025, 0.0),
			Color(0.01, 0.015, 0.025, 0.55),
			Color(0.01, 0.015, 0.025, 0.97),
		]
	)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 4
	texture.height = 128
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	return texture
