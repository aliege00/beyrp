class_name DevMenu
extends CanvasLayer
## The debug-only developer panel. It is built only in a debug build; a release
## build frees the node at once.
##
## F10 opens and closes it. It is built for a thumb: a column of big buttons on
## the right, so the left thumb can still drive the car while the right hand
## jumps between zones.
##
## Buttons: jump to the city, the detached houses, the forest, the beach, the
## sea or the first apartment; pick the world quality; show or hide the crowd;
## set the hour of the day. This is how each zone is checked on a phone without
## driving the whole map.

const TOGGLE_KEY: int = KEY_F10
const REGION_NAMES: Array[String] = ["Şehir", "Müstakil", "Orman", "Plaj", "Deniz", "Daire"]
const REGIONS: Dictionary = {
	"Şehir": Vector3(0.0, 0.2, -540.0),
	"Müstakil": Vector3(0.0, 0.2, -235.0),
	"Orman": Vector3(0.0, 0.2, 150.0),
	"Plaj": Vector3(0.0, 0.2, 500.0),
	"Deniz": Vector3(0.0, 0.2, 650.0),
}

var _root: PanelContainer
var _quality: OptionButton
var _npc_check: CheckButton
var _hour: HSlider
var _hour_label: Label


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 30
	_build()
	_root.visible = false


## Opens or closes the menu. Returns the new state.
func toggle() -> bool:
	if _root == null:
		return false
	_root.visible = not _root.visible
	return _root.visible


func is_open() -> bool:
	return _root != null and _root.visible


## Moves the player to a named region. Returns false for an unknown name.
func go_to_region(region: String) -> bool:
	var point: Variant = REGIONS.get(region)
	if point == null and region == "Daire":
		point = _apartment_position()
	if point == null:
		return false
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return false
	player.global_position = point as Vector3
	return true


## Changes the world quality and applies it to the light and the stream radius.
func set_quality(level: int) -> void:
	Settings.set_world_quality(level)
	var world := get_tree().get_first_node_in_group("world") as WorldBuilder
	if world != null and world.environment_rig != null:
		world.environment_rig.apply_quality(level)
	if _quality != null:
		_quality.selected = WorldDetail.clamp_level(level)


## Shows or hides the crowd.
func set_npc_visible(visible_now: bool) -> void:
	var world := get_tree().get_first_node_in_group("world") as WorldBuilder
	if world != null and world.npcs != null:
		world.npcs.visible = visible_now
	if _npc_check != null:
		_npc_check.button_pressed = visible_now


## Sets the sun to an hour, 0..24. 6 is sunrise, 12 noon, 18 sunset.
func set_hour(hour: float) -> void:
	var sun := get_tree().get_first_node_in_group("sun") as DirectionalLight3D
	if sun == null:
		sun = _find_sun()
	if sun == null:
		return
	var wrapped := fposmod(hour, 24.0)
	sun.rotation_degrees.x = -10.0 - 70.0 * sin((wrapped - 6.0) / 24.0 * TAU)
	sun.rotation_degrees.y = 38.0
	sun.light_energy = clampf(0.25 + 1.1 * sin((wrapped - 6.0) / 24.0 * TAU), 0.15, 1.3)
	if _hour != null:
		_hour.value = wrapped
	if _hour_label != null:
		_hour_label.text = "Saat %02d:00" % int(wrapped)


## Opens and closes the touch diagnosis overlay. Returns its new state.
## Leaves the game for the character gallery. It is a viewer, not a game scene.
func open_character_gallery() -> bool:
	if not ResourceLoader.exists("res://tools/character_gallery.tscn"):
		return false
	InputActions.release_all()
	get_tree().change_scene_to_file("res://tools/character_gallery.tscn")
	return true


func toggle_touch_debug() -> bool:
	var overlay := get_tree().get_first_node_in_group(&"touch_debug")
	if overlay == null:
		for node: Node in get_tree().get_root().find_children(
			"*", "TouchDebugOverlay", true, false
		):
			overlay = node
			break
	if overlay == null:
		return false
	return bool(overlay.call("toggle"))


## The quality picker, for the tests.
func quality_button() -> OptionButton:
	return _quality


func npc_check() -> CheckButton:
	return _npc_check


func hour_slider() -> HSlider:
	return _hour


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == TOGGLE_KEY:
			toggle()
			get_viewport().set_input_as_handled()


func _build() -> void:
	_root = PanelContainer.new()
	_root.name = "Panel"
	_root.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	_root.custom_minimum_size = Vector2(330.0, 0.0)
	add_child(_root)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_root.add_child(column)
	var title := Label.new()
	title.text = "GELİŞTİRİCİ (F10)"
	title.add_theme_font_override("font", MenuFonts.display())
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	column.add_child(grid)
	for region: String in REGION_NAMES:
		var button := Button.new()
		button.text = region
		button.custom_minimum_size = Vector2(150.0, 52.0)
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(go_to_region.bind(region))
		grid.add_child(button)
	_quality = OptionButton.new()
	_quality.custom_minimum_size = Vector2(300.0, 48.0)
	for level: int in range(WorldDetail.NAMES.size()):
		_quality.add_item("Dünya " + WorldDetail.level_name(level), level)
	_quality.selected = Settings.world_quality
	_quality.item_selected.connect(set_quality)
	column.add_child(_quality)
	_npc_check = CheckButton.new()
	_npc_check.text = "NPC görünür"
	_npc_check.button_pressed = true
	_npc_check.custom_minimum_size = Vector2(300.0, 48.0)
	_npc_check.toggled.connect(set_npc_visible)
	column.add_child(_npc_check)
	var gallery_button := Button.new()
	gallery_button.name = "CharacterGallery"
	gallery_button.text = "Karakter galerisi"
	gallery_button.custom_minimum_size = Vector2(300.0, 52.0)
	gallery_button.focus_mode = Control.FOCUS_ALL
	gallery_button.pressed.connect(open_character_gallery)
	column.add_child(gallery_button)
	var touch_button := Button.new()
	touch_button.name = "TouchDebug"
	touch_button.text = "Dokunma teşhisi"
	touch_button.custom_minimum_size = Vector2(300.0, 52.0)
	touch_button.focus_mode = Control.FOCUS_ALL
	touch_button.pressed.connect(toggle_touch_debug)
	column.add_child(touch_button)
	_hour_label = Label.new()
	_hour_label.text = "Saat 08:00"
	column.add_child(_hour_label)
	_hour = HSlider.new()
	_hour.min_value = 0.0
	_hour.max_value = 24.0
	_hour.step = 0.5
	_hour.value = 8.0
	_hour.custom_minimum_size = Vector2(300.0, 48.0)
	_hour.value_changed.connect(set_hour)
	column.add_child(_hour)


func _apartment_position() -> Vector3:
	var world := get_tree().get_first_node_in_group("world") as WorldBuilder
	if world == null or world.apartments.is_empty():
		return Vector3(0.0, 1.2, -540.0)
	var flat: Dictionary = world.apartments[0]
	var living: Vector3 = flat.get("living", Vector3.ZERO)
	return living + Vector3.UP * 1.1


func _find_sun() -> DirectionalLight3D:
	var world := get_tree().get_first_node_in_group("world") as WorldBuilder
	if world != null and world.environment_rig != null:
		return world.environment_rig.sun
	return null
