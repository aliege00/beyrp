class_name MenuStage
extends Node3D
## The 3D set behind the main menu: a black wall with irregular holes, fake
## light shafts that come through the holes, a little dust, two shadowless
## spot lights on the character, and the character itself.
##
## Mobile renderer: no volumetric fog, no glow, no shadows. The shafts are
## additive quads with one small shader, and the dust is one particle system
## with 24 particles. Draw cost stays low on purpose.

const SHAFT_SHADER := preload("res://assets/shaders/light_shaft.gdshader")
const CHARACTER_SCENE := preload("res://scenes/menu/menu_character.tscn")

const WALL_Z: float = -6.0
const WALL_SIZE := Vector3(26.0, 14.0, 0.5)
const SHAFT_TILT_DEG: float = 52.0
const SHAFT_LENGTH: float = 7.0
const DUST_AMOUNT: int = 24
## x, y, width, height of each hole in the wall. Irregular on purpose.
const HOLES: Array[Vector4] = [
	Vector4(-3.4, 7.6, 0.9, 0.45),
	Vector4(-1.2, 8.9, 1.7, 0.75),
	Vector4(0.8, 6.4, 0.6, 0.9),
	Vector4(2.6, 8.2, 1.2, 0.5),
	Vector4(4.4, 7.0, 0.8, 1.1),
	Vector4(-4.6, 5.8, 0.7, 0.5),
]

var character: MenuCharacter
var _key_light: SpotLight3D
var _rim_light: SpotLight3D


func _ready() -> void:
	_build_floor()
	_build_wall()
	for hole: Vector4 in HOLES:
		_build_hole(hole)
		_build_shaft(hole)
	_build_character()
	_build_lights()
	_build_dust()


func shaft_material() -> ShaderMaterial:
	var instance := get_node_or_null("Shafts/Shaft0") as MeshInstance3D
	if instance == null:
		return null
	return instance.material_override as ShaderMaterial


func _build_floor() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(36.0, 36.0)
	var instance := _mesh_node(mesh, Vector3(0.0, 0.0, 0.0), "Floor", false)
	instance.material_override = _matte(Color(0.025, 0.027, 0.033))


func _build_wall() -> void:
	var mesh := BoxMesh.new()
	mesh.size = WALL_SIZE
	var instance := _mesh_node(mesh, Vector3(0.0, WALL_SIZE.y * 0.5, WALL_Z), "Wall", false)
	instance.material_override = _matte(Color(0.006, 0.006, 0.008))


func _build_hole(hole: Vector4) -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(hole.z, hole.w)
	var instance := _mesh_node(
		mesh, Vector3(hole.x, hole.y, WALL_Z + WALL_SIZE.z * 0.5 + 0.02), "Hole", true
	)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.85, 0.9, 1.0)
	instance.material_override = material


func _build_shaft(hole: Vector4) -> void:
	var shafts := get_node_or_null("Shafts") as Node3D
	if shafts == null:
		shafts = Node3D.new()
		shafts.name = "Shafts"
		add_child(shafts)
	var tilt := deg_to_rad(SHAFT_TILT_DEG)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(hole.z * 2.6, SHAFT_LENGTH)
	var down_forward := Vector3(0.0, -cos(tilt), sin(tilt))
	var start := Vector3(hole.x, hole.y, WALL_Z + WALL_SIZE.z * 0.5 + 0.04)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = start + down_forward * SHAFT_LENGTH * 0.5
	instance.rotation.x = -tilt
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = SHAFT_SHADER
	instance.material_override = material
	shafts.add_child(instance)


func _build_character() -> void:
	character = CHARACTER_SCENE.instantiate() as MenuCharacter
	character.name = "Character"
	character.position = Vector3(-1.4, 0.0, -1.0)
	add_child(character)


func _build_lights() -> void:
	var key := SpotLight3D.new()
	key.name = "KeyLight"
	key.position = Vector3(-2.6, 4.2, 2.2)
	key.spot_range = 11.0
	key.spot_angle = 26.0
	key.light_energy = 6.0
	key.light_color = Color(1.0, 0.95, 0.86)
	key.shadow_enabled = false
	add_child(key)
	key.look_at(Vector3(-1.4, 1.2, -1.0), Vector3.UP)
	_key_light = key
	var rim := SpotLight3D.new()
	rim.name = "RimLight"
	rim.position = Vector3(0.4, 4.0, 1.6)
	rim.spot_range = 10.0
	rim.spot_angle = 30.0
	rim.light_energy = 2.6
	rim.light_color = Color(0.6, 0.78, 1.0)
	rim.shadow_enabled = false
	add_child(rim)
	rim.look_at(Vector3(-1.2, 1.3, -1.0), Vector3.UP)
	_rim_light = rim


func _build_dust() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "Dust"
	particles.amount = DUST_AMOUNT
	particles.lifetime = 7.0
	particles.preprocess = 2.0
	particles.position = Vector3(0.0, 1.9, -1.0)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(3.2, 1.4, 1.6)
	process.direction = Vector3(0.0, -1.0, 0.0)
	process.gravity = Vector3(0.0, -0.01, 0.0)
	process.initial_velocity_min = 0.02
	process.initial_velocity_max = 0.07
	process.scale_min = 0.6
	process.scale_max = 1.2
	particles.process_material = process
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.03, 0.03)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(1.0, 0.97, 0.9, 0.45)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	mesh.material = material
	particles.draw_pass_1 = mesh
	add_child(particles)


## Breathes the two spot lights a little, so the set feels lit by something
## alive. About 4 percent of energy, no shadow work at all.
func pulse_lights(time: float) -> void:
	if _key_light != null:
		_key_light.light_energy = 6.0 * (1.0 + 0.04 * sin(time * 1.7))
	if _rim_light != null:
		_rim_light.light_energy = 2.6 * (1.0 + 0.05 * sin(time * 1.1 + 2.0))


func _mesh_node(
	mesh: Mesh, position: Vector3, name_prefix: String, no_shadow: bool
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = "%s%d" % [name_prefix, get_child_count()]
	instance.mesh = mesh
	instance.position = position
	if no_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _matte(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material
