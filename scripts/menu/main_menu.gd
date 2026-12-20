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


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.1, 0.12, 0.18)
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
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
