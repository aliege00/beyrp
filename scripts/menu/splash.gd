class_name SplashScreen
extends MenuScreen
## Opening screen: a black screen with the game name, then the main menu.
##
## The name is drawn with the display font and a slice/scan-line/RGB-shift
## shader. It goes on after [constant HOLD_SECONDS], or at once on a tap, a
## click or the accept action. `--dev-start` on the command line skips it and
## opens the game scene, which is how development runs stay fast.

const NEXT_SCENE: String = "res://scenes/menu/main_menu.tscn"
const HOLD_SECONDS: float = 3.0
## Ignore input this soon after the screen opens, to drop the tap that launched
## the game.
const INPUT_GUARD_SECONDS: float = 0.15
const SPLASH_FONT_SIZE: int = 168

const TITLE_SHADER := preload("res://assets/shaders/splash_title.gdshader")

var _elapsed: float = 0.0
var _done: bool = false
var _hint: Label


func _ready() -> void:
	back_scene = ""
	title_text = "BEYRP"
	super()
	if SceneTransition.wants_dev_start:
		_done = true
		SceneTransition.change_scene_now(SceneTransition.GAME_SCENE)


func build() -> void:
	var column := make_center_column(6)
	var title := make_title(title_text, SPLASH_FONT_SIZE)
	title.name = "Title"
	title.material = title_material()
	column.add_child(title)
	_hint = make_label("DOKUN VE DEVAM ET", 22)
	_hint.name = "Hint"
	_hint.modulate = Color(1.0, 1.0, 1.0, 0.0)
	column.add_child(_hint)


## The shader material of the title. Public so the test can look at it.
func title_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TITLE_SHADER
	material.set_shader_parameter("glitch_amount", 1.0)
	return material


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _hint != null:
		var ramp := clampf((_elapsed - 0.3) / 0.6, 0.0, 1.0)
		_hint.modulate.a = ramp * (0.34 + 0.18 * (0.5 + 0.5 * sin(_elapsed * 2.4)))
	if _elapsed >= HOLD_SECONDS:
		_continue()


func _unhandled_input(event: InputEvent) -> void:
	if _done or _elapsed < INPUT_GUARD_SECONDS:
		return
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_continue()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_continue()
	elif event.is_action_pressed(&"ui_accept"):
		_continue()


func _continue() -> void:
	if _done:
		return
	_done = true
	SceneTransition.change_scene(NEXT_SCENE)
