class_name SafeArea
extends RefCounted
## Turns the display safe area from physical pixels into canvas pixels.
##
## With stretch mode `canvas_items` the game draws in a smaller canvas than the
## window, so the notch inset must be divided by the same factor Godot uses.
## Sizes come back in canvas pixels, ready for a [Control] or a [CanvasItem].


## Safe rectangle in canvas pixels for a viewport of [param viewport_size].
## Returns the whole viewport when the display reports no safe area (desktop,
## headless).
static func canvas_rect(viewport_size: Vector2) -> Rect2:
	var window := Vector2(DisplayServer.window_get_size())
	var safe_px := Rect2(DisplayServer.get_display_safe_area())
	if (
		window.x <= 0.0
		or window.y <= 0.0
		or viewport_size.x <= 0.0
		or viewport_size.y <= 0.0
		or safe_px.size.x <= 0.0
		or safe_px.size.y <= 0.0
	):
		return Rect2(Vector2.ZERO, viewport_size)
	var factor := minf(window.x / viewport_size.x, window.y / viewport_size.y)
	if factor <= 0.0:
		return Rect2(Vector2.ZERO, viewport_size)
	var safe := Rect2(safe_px.position / factor, safe_px.size / factor)
	safe.position.x = clampf(safe.position.x, 0.0, viewport_size.x)
	safe.position.y = clampf(safe.position.y, 0.0, viewport_size.y)
	safe.size.x = clampf(safe.size.x, 0.0, viewport_size.x - safe.position.x)
	safe.size.y = clampf(safe.size.y, 0.0, viewport_size.y - safe.position.y)
	return safe
