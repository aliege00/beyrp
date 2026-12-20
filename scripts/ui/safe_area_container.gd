class_name SafeAreaContainer
extends MarginContainer
## Keeps its children inside the display safe area: notches, rounded corners
## and the gesture bar of a phone. The margins are the safe-area insets plus
## [member extra_margin], in canvas pixels.

@export var extra_margin: int = 24


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	apply()
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(apply):
		viewport.size_changed.connect(apply)


## Reads the safe area again and writes the four margins.
func apply() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var size := viewport.get_visible_rect().size
	var safe := SafeArea.canvas_rect(size)
	var left := maxf(float(extra_margin), safe.position.x)
	var top := maxf(float(extra_margin), safe.position.y)
	var right := maxf(float(extra_margin), size.x - safe.end.x)
	var bottom := maxf(float(extra_margin), size.y - safe.end.y)
	add_theme_constant_override("margin_left", int(round(left)))
	add_theme_constant_override("margin_top", int(round(top)))
	add_theme_constant_override("margin_right", int(round(right)))
	add_theme_constant_override("margin_bottom", int(round(bottom)))
