class_name SettingsScreen
extends MenuScreen
## Settings: master, music and effect volume, and the camera sensitivity.
## Every slider writes into [Settings] right away, so the change is saved.

const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"
const SLIDER_WIDTH: float = 460.0
const SLIDER_HEIGHT: float = 48.0

var _sliders: Array[HSlider] = []
var _value_labels: Array[Label] = []
var _titles: Array[String] = []
var _quality_button: OptionButton
var _world_button: OptionButton
var _look_button: OptionButton
var _report_button: Button
var _report_panel: Control
var _report_text: RichTextLabel


func _ready() -> void:
	back_scene = MAIN_MENU_SCENE
	title_text = "AYARLAR"
	super()


func build() -> void:
	var outer := VBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 8)
	content.add_child(outer)
	outer.add_child(make_title(title_text, 52))
	var scroll := ScrollContainer.new()
	scroll.name = "FormScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 14)
	scroll.add_child(column)
	_add_slider(column, "Ana ses", 0.0, 1.0, 0.05, Settings.master_volume)
	_add_slider(column, "Müzik", 0.0, 1.0, 0.05, Settings.music_volume)
	_add_slider(column, "Efektler", 0.0, 1.0, 0.05, Settings.sfx_volume)
	_add_slider(
		column,
		"Kamera hassasiyeti",
		Settings.MIN_SENSITIVITY,
		Settings.MAX_SENSITIVITY,
		0.05,
		Settings.camera_sensitivity
	)
	_add_quality(column)
	_add_look(column)
	_add_hud_settings(column)
	_report_button = make_button("HATA RAPORU", Vector2(260.0, 60.0))
	_report_button.name = "ErrorReport"
	_report_button.pressed.connect(show_error_report)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 14)
	actions.add_child(_report_button)
	actions.add_child(make_back_button())
	outer.add_child(actions)
	_build_report_panel()


## Every slider of the screen, in the order they are drawn.
func sliders() -> Array[HSlider]:
	return _sliders


## The ground quality picker: LOW, MEDIUM, HIGH.
func quality_button() -> OptionButton:
	return _quality_button


## The world quality picker: LOW, MEDIUM, HIGH.
func world_button() -> OptionButton:
	return _world_button


## The colour grade picker: automatic, then the five looks.
func look_button() -> OptionButton:
	return _look_button


## The button that opens the error report.
func error_button() -> Button:
	return _report_button


## The text of the open error report, with the log path and the last lines.
func error_text() -> String:
	return _report_text.text if _report_text != null else ""


## Opens the overlay and fills it with the path and the last 50 log lines.
func show_error_report() -> void:
	if _report_panel == null:
		return
	var lines := Diagnostics.last_lines(Diagnostics.REPORT_LINES)
	if lines.is_empty():
		lines = "(log henüz boş)"
	_report_text.text = (
		"Günlük: %s\nEkran görüntüleri: %s\n\n%s"
		% [Diagnostics.log_path(), Diagnostics.screenshot_dir(), lines]
	)
	_report_panel.visible = true
	_report_panel.move_to_front()


func hide_error_report() -> void:
	if _report_panel != null:
		_report_panel.visible = false


func _build_report_panel() -> void:
	_report_panel = ColorRect.new()
	_report_panel.name = "ErrorReportPanel"
	_report_panel.color = Color(0.0, 0.0, 0.0, 0.82)
	_report_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_report_panel.visible = false
	_report_panel.z_index = 50
	add_child(_report_panel)
	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	_report_panel.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	frame.add_child(column)
	var title := make_title("HATA RAPORU", 34)
	column.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_report_text = RichTextLabel.new()
	_report_text.name = "Log"
	_report_text.fit_content = true
	_report_text.custom_minimum_size = Vector2(0.0, 420.0)
	_report_text.add_theme_font_size_override("normal_font_size", 16)
	scroll.add_child(_report_text)
	var close := make_button("KAPAT", Vector2(200.0, 60.0))
	close.pressed.connect(hide_error_report)
	column.add_child(center(close, 200.0))


## Both quality pickers in one row, so the screen still fits a 720p phone.
func _add_quality(column: VBoxContainer) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(make_label("Kalite", 22))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	_quality_button = _make_picker("Zemin", Settings.ground_quality, _on_quality_selected)
	_world_button = _make_picker("Dünya", Settings.world_quality, _on_world_selected)
	line.add_child(_quality_button)
	line.add_child(_world_button)
	row.add_child(center(line, SLIDER_WIDTH))
	column.add_child(row)


## Colour grade: "Otomatik" plus the five look profiles.
func _add_look(column: VBoxContainer) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(make_label("Görünüm", 22))
	_look_button = OptionButton.new()
	_look_button.name = "LookPicker"
	_look_button.custom_minimum_size = Vector2(SLIDER_WIDTH, SLIDER_HEIGHT)
	_look_button.focus_mode = Control.FOCUS_ALL
	_look_button.add_item("Otomatik (saat ve bölge)")
	for look_name: String in LookProfiles.NAMES:
		_look_button.add_item(look_name)
	_look_button.selected = Settings.look_profile + 1
	_look_button.item_selected.connect(
		func(index: int) -> void: Settings.set_look_profile(index - 1)
	)
	row.add_child(center(_look_button, SLIDER_WIDTH))
	column.add_child(row)


func _make_picker(prefix: String, selected: int, handler: Callable) -> OptionButton:
	var button := OptionButton.new()
	button.custom_minimum_size = Vector2(SLIDER_WIDTH * 0.5 - 6.0, SLIDER_HEIGHT)
	button.focus_mode = Control.FOCUS_ALL
	for level: int in range(WorldDetail.NAMES.size()):
		button.add_item("%s %s" % [prefix, WorldDetail.level_name(level)], level)
	button.selected = selected
	button.item_selected.connect(handler)
	return button


func _on_quality_selected(index: int) -> void:
	Settings.set_ground_quality(index)


func _on_world_selected(index: int) -> void:
	Settings.set_world_quality(index)


## HUD size, opacity, handedness, joystick type, steering type and haptics.
func _add_hud_settings(column: VBoxContainer) -> void:
	column.add_child(make_label("Arayüz", 24))
	_add_slider(
		column,
		"HUD ölçeği",
		Settings.MIN_HUD_SCALE,
		Settings.MAX_HUD_SCALE,
		0.05,
		Settings.hud_scale
	)
	_add_slider(
		column,
		"HUD saydamlığı",
		Settings.MIN_HUD_OPACITY,
		Settings.MAX_HUD_OPACITY,
		0.05,
		Settings.hud_opacity
	)
	var stick := _make_choice(
		"Joystick", ["Kayan", "Sabit"], 0 if Settings.hud_floating_stick else 1
	)
	stick.item_selected.connect(
		func(index: int) -> void: Settings.set_hud_floating_stick(index == 0)
	)
	var steer := _make_choice(
		"Direksiyon", ["Joystick", "Butonlar"], 1 if Settings.hud_steering_buttons else 0
	)
	steer.item_selected.connect(
		func(index: int) -> void: Settings.set_hud_steering_buttons(index == 1)
	)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.add_child(stick)
	row.add_child(steer)
	column.add_child(center(row, SLIDER_WIDTH))
	var checks := HBoxContainer.new()
	checks.alignment = BoxContainer.ALIGNMENT_CENTER
	checks.add_theme_constant_override("separation", 12)
	var left := CheckButton.new()
	left.text = "Sol elli"
	left.button_pressed = Settings.hud_left_handed
	left.custom_minimum_size = Vector2(210.0, 56.0)
	left.toggled.connect(Settings.set_hud_left_handed)
	checks.add_child(left)
	var buzz := CheckButton.new()
	buzz.text = "Titreşim"
	buzz.button_pressed = Settings.hud_haptics
	buzz.custom_minimum_size = Vector2(210.0, 56.0)
	buzz.toggled.connect(Settings.set_hud_haptics)
	checks.add_child(buzz)
	column.add_child(center(checks, SLIDER_WIDTH))


func _make_choice(prefix: String, items: Array[String], selected: int) -> OptionButton:
	var button := OptionButton.new()
	button.custom_minimum_size = Vector2(SLIDER_WIDTH * 0.5 - 6.0, SLIDER_HEIGHT)
	button.focus_mode = Control.FOCUS_ALL
	for item: String in items:
		button.add_item("%s: %s" % [prefix, item])
	button.selected = clampi(selected, 0, items.size() - 1)
	return button


func _add_slider(
	column: VBoxContainer,
	title: String,
	min_value: float,
	max_value: float,
	step: float,
	value: float
) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var label := make_label("", 22)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(SLIDER_WIDTH, SLIDER_HEIGHT)
	slider.focus_mode = Control.FOCUS_ALL
	row.add_child(center(slider, SLIDER_WIDTH))
	column.add_child(row)
	_sliders.append(slider)
	_value_labels.append(label)
	_titles.append(title)
	var index := _sliders.size() - 1
	slider.value_changed.connect(_on_slider_changed.bind(index))
	_update_label(index)


func _on_slider_changed(value: float, index: int) -> void:
	match index:
		0:
			Settings.set_master_volume(value)
		1:
			Settings.set_music_volume(value)
		2:
			Settings.set_sfx_volume(value)
		3:
			Settings.set_camera_sensitivity(value)
	_update_label(index)


func _update_label(index: int) -> void:
	var value := _sliders[index].value
	if index < 3:
		_value_labels[index].text = "%s: %d%%" % [_titles[index], int(round(value * 100.0))]
	else:
		_value_labels[index].text = "%s: x%.2f" % [_titles[index], value]
