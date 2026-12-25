class_name MainMenu3D
extends Node3D
## Main menu: a 3D set built in code, with the 2D menu screen on top.
##
## The set is a black wall with holes and fake light shafts, and the menu
## character standing in front of it. The UI is a [MainMenuScreen] on a
## [CanvasLayer], so the buttons and the 3D scene do not fight over input.

const CAMERA_POSITION := Vector3(0.8, 1.95, 5.4)
const CAMERA_TARGET := Vector3(-0.8, 1.18, -1.0)
const UI_LAYER: int = 2

var camera: Camera3D
var stage: MenuStage
var ui: MainMenuScreen
var _time: float = 0.0


func _ready() -> void:
	_build_environment()
	_build_camera()
	stage = MenuStage.new()
	stage.name = "Stage"
	add_child(stage)
	var layer := CanvasLayer.new()
	layer.name = "UI"
	layer.layer = UI_LAYER
	add_child(layer)
	ui = MainMenuScreen.new()
	ui.name = "MainMenuScreen"
	layer.add_child(ui)


## A very slow camera drift keeps the set from looking like a still image.
## Small on purpose: under 6 cm of movement.
func _process(delta: float) -> void:
	_time += delta
	if camera == null:
		return
	var drift := Vector3(sin(_time * 0.21) * 0.05, sin(_time * 0.17 + 1.3) * 0.03, 0.0)
	camera.position = CAMERA_POSITION + drift
	camera.look_at(CAMERA_TARGET, Vector3.UP)
	if stage != null:
		stage.pulse_lights(_time)


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.1, 0.12, 0.18)
	environment.ambient_light_energy = 0.35
	# The same ACES grade as the world, so the menu and the game match.
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	add_child(world)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 46.0
	camera.far = 60.0
	add_child(camera)
	camera.position = CAMERA_POSITION
	camera.look_at(CAMERA_TARGET, Vector3.UP)
