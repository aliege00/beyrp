class_name SaveSlotsScreen
extends MenuScreen
## The three save slots.
##
## - Empty slot: opens world creation for that slot.
## - Full slot: shows the world name, difficulty and creation date. Pressing it
##   loads that world and opens the game. Delete asks first.
## - Broken file: the slot says so and offers delete; nothing crashes.

const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"
const WORLD_CREATION_SCENE: String = "res://scenes/menu/world_creation.tscn"
const SLOT_BUTTON_SIZE := Vector2(620.0, 84.0)
const DELETE_BUTTON_SIZE := Vector2(160.0, 84.0)
const CONFIRM_HALF_SIZE := Vector2(250.0, 110.0)

const TEXT_CORRUPT_HINT: String = "Bu kayıt bozuk. Silip yeniden oluşturabilirsin."
const TEXT_ENTER_FAILED: String = "Dünya açılamadı. Kaydı silip yeniden oluşturabilirsin."
const TEXT_DELETED: String = "Slot silindi"

var _slot_buttons: Array[Button] = []
var _delete_buttons: Array[Button] = []
var _message: Label
var _confirm_panel: PanelContainer
var _confirm_label: Label
var _confirm_button: Button
var _confirm_index: int = -1


func _ready() -> void:
	back_scene = MAIN_MENU_SCENE
	title_text = "KAYITLAR"
	super()


func build() -> void:
	var column := make_center_column(12)
	column.add_child(make_title(title_text, 52))
	for index: int in range(SaveManager.SLOT_COUNT):
		column.add_child(_make_slot_row(index))
	_message = make_label("", 24)
	_message.name = "Message"
	column.add_child(_message)
	column.add_child(center(make_back_button()))
	_build_confirm_panel()
	refresh()


## Slot buttons, in slot order. Used by the tests.
func slot_buttons() -> Array[Button]:
	return _slot_buttons


## Delete buttons, in slot order. Hidden for empty slots.
func delete_buttons() -> Array[Button]:
	return _delete_buttons


## Message shown under the slots. Used by the tests.
func message() -> String:
	return _message.text if _message != null else ""


func is_confirm_visible() -> bool:
	return _confirm_panel != null and _confirm_panel.visible


## Reads all slots again and updates the texts.
func refresh() -> void:
	var slots := SaveManager.list_slots()
	for index: int in range(slots.size()):
		var entry: Dictionary = slots[index]
		var state: String = entry["state"]
		var button := _slot_buttons[index]
		var delete_button := _delete_buttons[index]
		match state:
			SaveManager.STATE_EMPTY:
				button.text = "SLOT %d — BOŞ" % (index + 1)
				delete_button.visible = false
			SaveManager.STATE_CORRUPT:
				button.text = "SLOT %d — BOZUK DOSYA" % (index + 1)
				delete_button.visible = true
			_:
				button.text = (
					"SLOT %d — %s" % [index + 1, slot_summary(entry["save"] as Dictionary)]
				)
				delete_button.visible = true


## One line summary of a save: world name, difficulty, creation date (UTC).
static func slot_summary(record: Dictionary) -> String:
	var world := str(record.get("world_name", "Dünya"))
	var difficulty := str(record.get("difficulty", "Normal"))
	var created := int(record.get("created_at", 0))
	var date := "-"
	if created > 0:
		var stamp := Time.get_datetime_string_from_unix_time(created, true)
		date = stamp.substr(0, 16)
	return "%s · %s · %s" % [world, difficulty, date]


func _make_slot_row(index: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Row%d" % (index + 1)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var slot := make_button("", SLOT_BUTTON_SIZE)
	slot.name = "Slot%d" % (index + 1)
	slot.clip_text = true
	slot.pressed.connect(_open_slot.bind(index))
	row.add_child(slot)
	_slot_buttons.append(slot)
	var delete_button := make_button("SİL", DELETE_BUTTON_SIZE)
	delete_button.name = "Delete%d" % (index + 1)
	delete_button.add_theme_font_size_override("font_size", 24)
	delete_button.pressed.connect(_ask_delete.bind(index))
	row.add_child(delete_button)
	_delete_buttons.append(delete_button)
	return row


func _build_confirm_panel() -> void:
	_confirm_panel = PanelContainer.new()
	_confirm_panel.name = "Confirm"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.98)
	style.border_color = Color(0.9, 0.35, 0.35)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24.0)
	_confirm_panel.add_theme_stylebox_override("panel", style)
	_confirm_panel.anchor_left = 0.5
	_confirm_panel.anchor_top = 0.5
	_confirm_panel.anchor_right = 0.5
	_confirm_panel.anchor_bottom = 0.5
	_confirm_panel.offset_left = -CONFIRM_HALF_SIZE.x
	_confirm_panel.offset_right = CONFIRM_HALF_SIZE.x
	_confirm_panel.offset_top = -CONFIRM_HALF_SIZE.y
	_confirm_panel.offset_bottom = CONFIRM_HALF_SIZE.y
	_confirm_panel.visible = false
	content.add_child(_confirm_panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	_confirm_panel.add_child(box)
	_confirm_label = make_label("", 26)
	box.add_child(_confirm_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_confirm_button = make_button("SİL", Vector2(180.0, 68.0))
	_confirm_button.name = "ConfirmDelete"
	_confirm_button.pressed.connect(_confirm_delete)
	row.add_child(_confirm_button)
	var cancel := make_button("VAZGEÇ", Vector2(180.0, 68.0))
	cancel.name = "CancelDelete"
	cancel.pressed.connect(_cancel_delete)
	row.add_child(cancel)


## Loads the saved world at [param index] as the running one. Returns true when
## the game can open; the caller does the scene change.
func enter_world(index: int) -> bool:
	if SaveManager.is_corrupt(index):
		_show_message(TEXT_CORRUPT_HINT)
		return false
	if not GameSession.start_from_slot(index):
		var reason := GameSession.last_error
		_show_message(reason if not reason.is_empty() else TEXT_ENTER_FAILED)
		return false
	return true


func _open_slot(index: int) -> void:
	if SaveManager.has_save(index):
		if enter_world(index):
			go_to(SceneTransition.GAME_SCENE)
		return
	SaveManager.pending_slot = index
	go_to(WORLD_CREATION_SCENE)


func _ask_delete(index: int) -> void:
	_confirm_index = index
	_confirm_label.text = "Slot %d silinsin mi?" % (index + 1)
	_confirm_panel.visible = true
	if _confirm_button != null:
		_confirm_button.grab_focus.call_deferred()


func _confirm_delete() -> void:
	if _confirm_index < 0:
		return
	var index := _confirm_index
	_confirm_index = -1
	_confirm_panel.visible = false
	if SaveManager.delete_slot(index):
		_show_message(TEXT_DELETED)
	refresh()


func _cancel_delete() -> void:
	_confirm_index = -1
	_confirm_panel.visible = false


func _show_message(text: String) -> void:
	if _message == null:
		return
	_message.text = text
	_message.modulate.a = 0.0
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(_message, "modulate:a", 1.0, 0.18)
