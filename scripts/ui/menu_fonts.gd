class_name MenuFonts
extends RefCounted
## The one place the menu fonts are chosen.
##
## To change the display font, drop another font file into `assets/fonts/` and
## point [constant DISPLAY_FONT_PATH] at it. Nothing else needs to change. The
## fallback is Godot's own bold font, so a missing file never breaks a screen.

const DISPLAY_FONT_PATH: String = "res://assets/fonts/RubikGlitch-Regular.ttf"

static var _display: Font = null


## The display font used for titles and for the BEYRP splash.
static func display() -> Font:
	if _display != null:
		return _display
	var loaded := load(DISPLAY_FONT_PATH)
	if loaded is Font:
		_display = loaded as Font
	else:
		push_error("MenuFonts: could not load %s, using the fallback font" % DISPLAY_FONT_PATH)
		_display = ThemeDB.fallback_font
	return _display
