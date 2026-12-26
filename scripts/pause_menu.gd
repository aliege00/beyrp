class_name PauseMenu
extends CanvasLayer
## Pause button and pause menu of the running world.
##
## One big pause button sits in the top-right corner of the safe area, so a
## thumb can reach it and a notch cannot cover it. Pressing it pauses the tree
## and opens the menu: Devam, Ayarlar, Kaydet, Ana menüye dön. Every pause also
## writes an automatic save. Leaving for the main menu asks first.
##
## The layer keeps processing while the tree is paused
## ([constant PROCESS_MODE_ALWAYS]), so the buttons still work.

signal resumed
signal saved(ok: bool)

const MAIN_MENU_SCENE: String = "res://scenes/menu/main_menu.tscn"
const PAUSE_BUTTON_SIZE := Vector2(132.0, 96.0)
const MENU_BUTTON_SIZE := Vector2(460.0, 84.0)
const CONFIRM_BUTTON_SIZE := Vector2(210.0, 72.0)
const EDGE_MARGIN: float = 24.0
const TEXT_PAUSED: String = "DURAKLATILDI"
const TEXT_SAVED: String = "Kaydedildi"
const TEXT_SAVE_FAILED: String = "Kayıt yazılamadı"
const TEXT_CONFIRM: String = "Ana menüye dönülsün mü?\nKaydedilmemiş ilerleme kaybolur."

var _pause_button: Button
var _menu: Control
var _settings: PanelContainer
var _confirm: PanelContainer
var _status: Label
var _resume_button: Button
var _save_button: Button
var _sliders: Array[HSlider] = []


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_menu.visible = false
	_settings.visible = false
	_confirm.visible = false
	get_viewport().size_changed.connect(_layout_pause_button)
	_layout_pause_button()


## True while the menu panel is open.
func is_paused() -> bool:
	return _menu != null and _menu.visible


## True while the tree is paused by this menu.
func is_tree_paused() -> bool:
	return get_tree().paused


## The big pause button, for the layout tests.
func pause_button() -> Button:
	return _pause_button


## The four menu buttons, in order: Devam, Ayarlar, Kaydet, Ana menüye dön.
func menu_buttons() -> Array[Button]:
	return [_resume_button, _button("Settings"), _save_button, _button("MainMenu")]


## Rectangle of the pause button in canvas pixels.
func pause_button_rect() -> Rect2:
	var size := get_viewport().get_visible_rect().size
	var safe := SafeArea.canvas_rect(size)
	var rect := Rect2(Vector2.ZERO, PAUSE_BUTTON_SIZE)
	var max_x := maxf(safe.position.x, safe.end.x - rect.size.x - EDGE_MARGIN)
	var max_y := maxf(safe.position.y, safe.end.y - rect.size.y - EDGE_MARGIN)
	rect.position = Vector2(max_x, safe.position.y + EDGE_MARGIN)
	if rect.position.y > max_y:
		rect.position.y = max_y
	return rect


## Pauses the tree, opens the menu and writes the automatic save.
func pause() -> void:
	if is_paused():
		return
	# A finger that is still down when the menu opens must not leave gas or the
	# joystick pressed behind the menu.
	InputActions.release_all()
	_menu.visible = true
	_settings.visible = false
	_confirm.visible = false
	_status.text = ""
	get_tree().paused = true
	_pause_button.visible = false
	if _resume_button != null:
		_resume_button.grab_focus.call_deferred()
	var ok := GameSession.save(true)
	if ok:
		_status.text = TEXT_SAVED
	saved.emit(ok)


## Closes the menu and resumes the tree.
func resume() -> void:
	if not is_paused():
		return
	InputActions.release_all()
	_menu.visible = false
	_settings.visible = false
	_confirm.visible = false
	_pause_button.visible = true
	get_tree().paused = false
	resumed.emit()


## Writes the save now and shows the result under the buttons.
func save_now() -> bool:
	var ok := GameSession.save(true)
	_status.text = TEXT_SAVED if ok else TEXT_SAVE_FAILED
	saved.emit(ok)
	return ok


## Opens the small settings panel: three volumes and world quality.
func open_settings() -> void:
	_settings.visible = true
	_confirm.visible = false
	_status.text = ""


func close_settings() -> void:
	_settings.visible = false


## Shows or hides the leave confirmation.
func ask_main_menu() -> void:
	_confirm.visible = true
	_settings.visible = false


func cancel_main_menu() -> void:
	_confirm.visible = false


## Leaves the world for the main menu. The session ends and the tree unpauses.
func confirm_main_menu() -> void:
	_confirm.visible = false
	_menu.visible = false
	get_tree().paused = false
	GameSession.stop()
	SceneTransition.change_scene(MAIN_MENU_SCENE)


func status_text() -> String:
	return _status.text if _status != null else ""


## The app went to the background: release every held action, so the player does
## not walk or drive on its own when it comes back.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		InputActions.release_all()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE and not is_paused():
			pause()
			get_viewport().set_input_as_handled()


func _layout_pause_button() -> void:
	if _pause_button == null:
		return
	var rect := pause_button_rect()
	_pause_button.position = rect.position
	_pause_button.size = rect.size


func _button(node_name: String) -> Button:
	return _menu.find_child(node_name, true, false) as Button


func _build() -> void:
	_pause_button = Button.new()
	_pause_button.name = "PauseButton"
	_pause_button.text = "II"
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.add_theme_font_size_override("font_size", 38)
	_pause_button.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	_pause_button.add_theme_stylebox_override(
		"normal", _panel(Color(0.05, 0.07, 0.1, 0.72), Color(0.5, 0.62, 0.72))
	)
	_pause_button.add_theme_stylebox_override(
		"pressed", _panel(Color(0.14, 0.2, 0.26, 0.9), Color(0.9, 0.97, 1.0))
	)
	_pause_button.pressed.connect(pause)
	add_child(_pause_button)
	_layout_pause_button()
	_menu = Control.new()
	_menu.name = "Menu"
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_menu)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.02, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(dim)
	var safe := SafeAreaContainer.new()
	safe.extra_margin = 24
	_menu.add_child(safe)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	var title := Label.new()
	title.text = TEXT_PAUSED
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", MenuFonts.display())
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	column.add_child(title)
	_resume_button = _menu_button("Devam", "Resume", resume)
	column.add_child(_resume_button)
	column.add_child(_menu_button("Ayarlar", "Settings", open_settings))
	_save_button = _menu_button("Kaydet", "Save", save_now)
	column.add_child(_save_button)
	column.add_child(_menu_button("Ana menüye dön", "MainMenu", ask_main_menu))
	_status = Label.new()
	_status.name = "Status"
	_status.text = ""
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 24)
	_status.add_theme_color_override("font_color", Color(0.62, 0.88, 0.72))
	column.add_child(_status)
	_build_settings()
	_build_confirm()


func _menu_button(text: String, node_name: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = MENU_BUTTON_SIZE
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 30)
	button.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	button.add_theme_stylebox_override(
		"normal", _panel(Color(0.08, 0.09, 0.12), Color(0.35, 0.4, 0.5))
	)
	button.add_theme_stylebox_override(
		"pressed", _panel(Color(0.24, 0.28, 0.34), Color(1.0, 1.0, 1.0))
	)
	button.pressed.connect(action)
	return button


func _build_settings() -> void:
	_settings = _overlay_panel("SettingsPanel", Vector2(280.0, 250.0))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_settings.add_child(column)
	column.add_child(_overlay_title("AYARLAR"))
	_add_slider(column, "Ana ses", Settings.master_volume, Settings.set_master_volume)
	_add_slider(column, "Müzik", Settings.music_volume, Settings.set_music_volume)
	_add_slider(column, "Efekt", Settings.sfx_volume, Settings.set_sfx_volume)
	column.add_child(_overlay_button("KAPAT", close_settings))


func _add_slider(parent: VBoxContainer, label: String, value: float, setter: Callable) -> void:
	var text := Label.new()
	text.text = label
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 22)
	parent.add_child(text)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(440.0, 56.0)
	slider.value_changed.connect(setter)
	parent.add_child(slider)
	_sliders.append(slider)


func _build_confirm() -> void:
	_confirm = _overlay_panel("ConfirmPanel", Vector2(300.0, 170.0))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	_confirm.add_child(column)
	column.add_child(_overlay_title(TEXT_CONFIRM))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	var yes := _overlay_button("EVET", confirm_main_menu)
	yes.name = "ConfirmYes"
	yes.custom_minimum_size = CONFIRM_BUTTON_SIZE
	row.add_child(yes)
	var no := _overlay_button("VAZGEÇ", cancel_main_menu)
	no.name = "ConfirmNo"
	no.custom_minimum_size = CONFIRM_BUTTON_SIZE
	row.add_child(no)


func _overlay_panel(node_name: String, half_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.add_theme_stylebox_override(
		"panel", _panel(Color(0.07, 0.08, 0.11, 0.98), Color(0.35, 0.82, 1.0))
	)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -half_size.x
	panel.offset_right = half_size.x
	panel.offset_top = -half_size.y
	panel.offset_bottom = half_size.y
	panel.visible = false
	_menu.add_child(panel)
	return panel


func _overlay_title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	return label


func _overlay_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(200.0, 64.0)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	button.add_theme_stylebox_override(
		"normal", _panel(Color(0.08, 0.09, 0.12), Color(0.35, 0.4, 0.5))
	)
	button.add_theme_stylebox_override(
		"pressed", _panel(Color(0.24, 0.28, 0.34), Color(1.0, 1.0, 1.0))
	)
	button.pressed.connect(action)
	return button


func _panel(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style
