class_name WorldCreationScreen
extends MenuScreen
## World creation for the slot picked on the slot screen.
##
## The lists come from `resources/world_options.tres`, so new homes, cars, jobs
## or weapons do not need a code change. The form scrolls, and the create and
## back buttons sit outside the scroll area, so an open phone keyboard cannot
## hide them. Creating a world writes the slot and returns to the slot screen.

const SLOTS_SCENE: String = "res://scenes/menu/save_slots.tscn"
const WORLD_OPTIONS := preload("res://resources/world_options.tres")
const FIELD_WIDTH: float = 380.0
const FIELD_HEIGHT: float = 64.0
const TEXT_SAVED: String = "Kayıt yazıldı"
const TEXT_NO_SLOT: String = "Slot seçilmedi. Kayıtlar ekranına dön."
const TEXT_WRITE_FAILED: String = "Kayıt yazılamadı."

var name_edit: LineEdit
var difficulty_option: OptionButton
var police_option: OptionButton
var home_option: OptionButton
var car_option: OptionButton
var job_option: OptionButton
var marriage_option: OptionButton
var spouse_gender_option: OptionButton
var spouse_look_option: OptionButton
var weapon_checks: Array[CheckButton] = []
var message: Label

var _options: WorldOptions
var _scroll: ScrollContainer


func _ready() -> void:
	back_scene = SLOTS_SCENE
	title_text = "DÜNYA OLUŞTUR"
	if SaveManager.is_valid_slot(SaveManager.pending_slot):
		title_text = "DÜNYA OLUŞTUR · SLOT %d" % (SaveManager.pending_slot + 1)
	_options = WORLD_OPTIONS
	super()


func build() -> void:
	var outer := VBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 10)
	content.add_child(outer)
	outer.add_child(make_title(title_text, 46))
	_scroll = ScrollContainer.new()
	_scroll.name = "FormScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_scroll)
	var form := VBoxContainer.new()
	form.name = "Form"
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 8)
	_scroll.add_child(form)
	_build_fields(form)
	message = make_label("", 22)
	message.name = "Message"
	outer.add_child(message)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	outer.add_child(actions)
	var create_button := make_button("OLUŞTUR", Vector2(260.0, 76.0))
	create_button.name = "Create"
	create_button.pressed.connect(_on_create_pressed)
	actions.add_child(create_button)
	actions.add_child(make_back_button())


## The values the form holds right now.
func form_values() -> Dictionary:
	return {
		"world_name": name_edit.text.strip_edges(),
		"difficulty": _selected_text(difficulty_option),
		"police_level": _selected_text(police_option).to_int(),
		"weapons": _checked_weapons(),
		"home": _selected_text(home_option),
		"car": _selected_text(car_option),
		"job": _selected_text(job_option),
		"marital_status": _selected_text(marriage_option),
		"spouse_gender": WorldOptions.spouse_gender_id(_selected_text(spouse_gender_option)),
		"spouse_look": _spouse_look_id(),
	}


## Writes the form into the picked slot. Returns true when the save was
## written. Shows the reason in [member message] and returns false otherwise.
func create_world() -> bool:
	var values := form_values()
	var error := validate_values(values, _options)
	if not error.is_empty():
		_show_message(error)
		return false
	if not SaveManager.is_valid_slot(SaveManager.pending_slot):
		_show_message(TEXT_NO_SLOT)
		return false
	values["created_at"] = int(Time.get_unix_time_from_system())
	values["character_profile"] = ProfileStore.for_save()
	if str(values.get("marital_status", "")) == "Evli":
		values["spouse_profile"] = SpouseProfile.make(
			str(values.get("spouse_gender", "female")),
			str(values.get("spouse_look", "sade")),
			int(values["created_at"])
		)
	if not SaveManager.save_slot(SaveManager.pending_slot, values):
		_show_message(TEXT_WRITE_FAILED)
		return false
	_show_message(TEXT_SAVED)
	return true


## Checks a full form against the options. Returns an empty string when the
## values are fine, or a short Turkish message about the first bad value.
static func validate_values(values: Dictionary, options: WorldOptions) -> String:
	var error := ""
	var world_name := str(values.get("world_name", "")).strip_edges()
	if world_name.is_empty():
		error = "Dünya adı boş olamaz."
	elif world_name.length() > options.max_name_length:
		error = "Dünya adı en fazla %d karakter olabilir." % options.max_name_length
	elif not options.difficulties.has(str(values.get("difficulty", ""))):
		error = "Zorluk seçilemedi."
	elif not options.home_ids.has(str(values.get("home", ""))):
		error = "Ev seçilemedi."
	elif not options.car_ids.has(str(values.get("car", ""))):
		error = "Araba seçilemedi."
	elif not options.job_ids.has(str(values.get("job", ""))):
		error = "Meslek seçilemedi."
	elif not options.marital_statuses.has(str(values.get("marital_status", ""))):
		error = "Medeni durum seçilemedi."
	else:
		error = _validate_police_and_weapons(values, options)
	return error


static func _validate_police_and_weapons(values: Dictionary, options: WorldOptions) -> String:
	var error := ""
	var police_level := int(values.get("police_level", -1))
	if police_level < options.police_level_min or police_level > options.police_level_max:
		error = (
			"Polis seviyesi %d ile %d arasında olmalı."
			% [options.police_level_min, options.police_level_max]
		)
		return error
	var weapons: Array = values.get("weapons", [])
	for weapon: Variant in weapons:
		if not options.weapon_ids.has(str(weapon)):
			error = "Bilinmeyen silah: %s" % str(weapon)
			break
	return error


func _build_fields(form: VBoxContainer) -> void:
	name_edit = LineEdit.new()
	name_edit.name = "WorldName"
	name_edit.max_length = _options.max_name_length
	name_edit.placeholder_text = "Dünya adı"
	name_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	name_edit.custom_minimum_size = Vector2(FIELD_WIDTH, FIELD_HEIGHT)
	name_edit.add_theme_font_size_override("font_size", 26)
	name_edit.focus_entered.connect(_scroll_to_name)
	name_edit.text_submitted.connect(_on_name_submitted)
	_add_field(form, "Dünya adı", name_edit)
	difficulty_option = _add_option(form, "Zorluk", _options.difficulties)
	var levels: Array[String] = []
	for level: int in range(_options.police_level_min, _options.police_level_max + 1):
		levels.append(str(level))
	police_option = _add_option(form, "Polis seviyesi (0 = polis yok)", levels)
	_add_weapon_row(form)
	home_option = _add_option(form, "Ev", _options.home_ids)
	car_option = _add_option(form, "Araba", _options.car_ids)
	job_option = _add_option(form, "Meslek", _options.job_ids)
	marriage_option = _add_option(form, "Evli mi", _options.marital_statuses)
	spouse_gender_option = _add_option(form, "Eş cinsiyeti", _options.spouse_gender_labels)
	spouse_gender_option.selected = _default_spouse_gender()
	spouse_look_option = _add_option(form, "Eş görünümü", _options.spouse_look_labels)


func _add_weapon_row(form: VBoxContainer) -> void:
	var label := make_label("Başlangıç silahları", 22)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	form.add_child(label)
	var row := HBoxContainer.new()
	row.name = "Weapons"
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	form.add_child(row)
	for weapon: String in _options.weapon_ids:
		var check := CheckButton.new()
		check.name = "Weapon_%s" % weapon
		check.text = weapon.to_upper()
		check.custom_minimum_size = Vector2(160.0, 56.0)
		check.add_theme_font_size_override("font_size", 22)
		check.focus_mode = Control.FOCUS_ALL
		row.add_child(check)
		weapon_checks.append(check)


func _add_option(form: VBoxContainer, title: String, items: Array[String]) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(FIELD_WIDTH, FIELD_HEIGHT)
	option.add_theme_font_size_override("font_size", 24)
	option.focus_mode = Control.FOCUS_ALL
	for item: String in items:
		option.add_item(item)
	option.selected = 0
	_add_field(form, title, option)
	return option


func _add_field(form: VBoxContainer, title: String, control: Control) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var label := make_label(title, 20)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(label)
	row.add_child(center(control, FIELD_WIDTH))
	form.add_child(row)


func _selected_text(option: OptionButton) -> String:
	if option == null or option.selected < 0:
		return ""
	return option.get_item_text(option.selected)


## The spouse gender of the player's opposite by default, as the owner asked.
func _default_spouse_gender() -> int:
	var player_gender := str(ProfileStore.profile.get("gender", "male"))
	var wanted := WorldOptions.spouse_gender_label(SpouseProfile.opposite(player_gender))
	for index: int in range(_options.spouse_gender_labels.size()):
		if _options.spouse_gender_labels[index] == wanted:
			return index
	return 0


## The style id of the picked style label.
func _spouse_look_id() -> String:
	if spouse_look_option == null or spouse_look_option.selected < 0:
		return SpouseProfile.LOOKS[0]
	return SpouseProfile.LOOKS[clampi(
		spouse_look_option.selected, 0, SpouseProfile.LOOKS.size() - 1
	)]


func _checked_weapons() -> Array[String]:
	var chosen: Array[String] = []
	for check: CheckButton in weapon_checks:
		if check.button_pressed:
			chosen.append(check.name.trim_prefix("Weapon_"))
	return chosen


## A new world goes straight into the game: that is the whole point of creating
## it. The saved record is the running one from here on.
func _on_create_pressed() -> void:
	if not create_world():
		return
	if not GameSession.start_from_slot(SaveManager.pending_slot):
		var reason := GameSession.last_error
		_show_message(reason if not reason.is_empty() else TEXT_WRITE_FAILED)
		return
	go_to(SceneTransition.GAME_SCENE)


func _on_name_submitted(_text: String) -> void:
	_scroll_to_name()


func _scroll_to_name() -> void:
	if _scroll != null and name_edit != null:
		_scroll.ensure_control_visible(name_edit)


func _show_message(text: String) -> void:
	if message != null:
		message.text = text
