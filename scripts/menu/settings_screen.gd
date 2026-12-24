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


func _ready() -> void:
	back_scene = MAIN_MENU_SCENE
	title_text = "AYARLAR"
	super()


func build() -> void:
	var column := make_center_column(14)
	column.add_child(make_title(title_text, 52))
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
	column.add_child(center(make_back_button()))


## Every slider of the screen, in the order they are drawn.
func sliders() -> Array[HSlider]:
	return _sliders


## The ground quality picker: LOW, MEDIUM, HIGH.
func quality_button() -> OptionButton:
	return _quality_button


## The world quality picker: LOW, MEDIUM, HIGH.
func world_button() -> OptionButton:
	return _world_button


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
