extends Node3D
## Character gallery: bodies, heads, hair and clothes in a grid, each one
## playing an animation, so a person can see a broken outfit on screen.
##
## Open it from the dev menu (F10) or run it:
##   godot --path . tools/character_gallery.tscn
##
## F12 takes a screenshot, the same key the game uses.
## The camera looks along -Z at the grid; a drag with the right mouse button
## orbits, the wheel zooms. Nothing here is used by the game.

const CHARACTER_SCENE: PackedScene = preload("res://scenes/modular_character.tscn")
const CATALOG: WardrobeCatalog = preload("res://resources/wardrobe_catalog.tres")
const SPACING: Vector3 = Vector3(1.1, 0.0, 1.1)
const COLUMNS: int = 4

var characters: Array[ModularCharacter] = []
var _yaw: float = 0.0
var _distance: float = 6.0
var _camera: Camera3D


func _ready() -> void:
	_build_backdrop()
	_camera = Camera3D.new()
	_camera.position = Vector3(0.0, 1.4, _distance)
	add_child(_camera)
	_camera.look_at(Vector3(0.0, 1.0, 0.0))
	_build_grid()


func _build_backdrop() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14.0, 14.0)
	floor_mesh.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.44, 0.46)
	floor_mesh.material_override = material
	add_child(floor_mesh)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.75)
	env.ambient_light_energy = 1.1
	world.environment = env
	add_child(world)


## The combinations on show: both bodies in both genders with the catalog
## default look, plus every top and bottom the catalog has for that body.
func combinations() -> Array[Dictionary]:
	var looks: Array[Dictionary] = []
	for gender: String in ProfileStore.GENDERS:
		var female := gender == "female"
		for body: String in ProfileStore.BODIES:
			var outfits: Array[Dictionary] = [CATALOG.outfit_indices(CATALOG.defaults(female), 7)]
			for item: WardrobeItem in CATALOG.for_slot("top", female):
				for bottom: WardrobeItem in CATALOG.for_slot("bottom", female):
					(
						outfits
						. append(
							{
								"underwear":
								{
									"id": CATALOG.defaults(female)["underwear"],
									"colour": 0,
									"pattern": 0
								},
								"top": {"id": item.id, "colour": 1, "pattern": 0},
								"bottom": {"id": bottom.id, "colour": 2, "pattern": 0},
								"outfit": {"id": "", "colour": 0, "pattern": 0},
								"feet":
								{"id": CATALOG.defaults(female)["feet"], "colour": 0, "pattern": 0},
							}
						)
					)
			for outfit: Dictionary in outfits:
				(
					looks
					. append(
						{
							"gender": gender,
							"body": body,
							"head": 0,
							"hair_style": ProfileStore.HAIR_STYLES[0],
							"hair_colour": 0,
							"skin": 0,
							"outfit": outfit,
						}
					)
				)
	return looks


func _build_grid() -> void:
	var looks := combinations()
	for index: int in range(looks.size()):
		var character := CHARACTER_SCENE.instantiate() as ModularCharacter
		add_child(character)
		var row := index / COLUMNS
		var column := index % COLUMNS
		character.position = Vector3(
			(float(column) - (float(COLUMNS) - 1.0) * 0.5) * SPACING.x, 0.0, float(row) * SPACING.z
		)
		character.rotation.y = 0.0
		var profile: Dictionary = ProfileStore.validated(looks[index])
		if not character.build(profile):
			continue
		characters.append(character)
		_play(character)


func _play(character: ModularCharacter) -> void:
	var player := character.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		return
	for name: StringName in player.get_animation_list():
		player.play(name)
		return


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_yaw -= (event as InputEventMouseMotion).relative.x * 0.01
	elif event is InputEventMouseButton and event.is_pressed():
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(2.5, _distance - 0.4)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(12.0, _distance + 0.4)
		elif button.button_index == MOUSE_BUTTON_LEFT:
			_yaw = 0.0
	_camera.position = Vector3(sin(_yaw) * _distance, 1.4, cos(_yaw) * _distance)
	_camera.look_at(Vector3(0.0, 1.0, 0.0))
