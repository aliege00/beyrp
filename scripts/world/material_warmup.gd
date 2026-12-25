class_name MaterialWarmup
extends Node
## Draws the critical world materials once into a tiny off-screen viewport
## before the first chunk is shown.
##
## Godot 4.7 on Mobile can stall for hundreds of milliseconds when a shader
## variant is compiled on the frame it first appears. The ground, water, skin,
## cloth and glass shaders all appear at once when the city chunk lands, so the
## stall lands in the first second of play. Drawing one quad per material behind
## the loading screen compiles those variants while the bar is still moving.
##
## The viewport is 64 × 64 with its own world and camera, so the cost is one
## tiny frame and no scene state. A headless run has no renderer: [method warm]
## returns false at once and the game continues, because there is nothing to
## compile there.

## Material keys, in the order they are warmed.
const MATERIALS: Array[String] = ["ground", "water", "skin", "cloth", "glass"]

const GROUND_SHADER: Shader = preload("res://assets/shaders/ground_blend.gdshader")
const WATER_SHADER: Shader = preload("res://assets/shaders/water.gdshader")
const BODY_SHADER: Shader = preload("res://assets/shaders/body_mask.gdshader")
const CLOTH_SHADER: Shader = preload("res://assets/shaders/cloth_tint.gdshader")

var _viewport: SubViewport
var _drawn: int = 0


## True when a renderer exists. Headless servers and CI return false.
static func is_supported() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null


## Warms the five materials under [param host] and frees itself. Returns true
## when the frame was drawn, false on a headless run.
static func warm(host: Node) -> bool:
	if host == null or not is_supported():
		return false
	var warmer := MaterialWarmup.new()
	warmer.name = "MaterialWarmup"
	host.add_child(warmer)
	var drawn := await warmer.run()
	warmer.queue_free()
	return drawn


## Builds the viewport, draws one frame and tears the viewport down.
func run() -> bool:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(64, 64)
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.transparent_bg = false
	add_child(_viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.1, 0.1, 0.12)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_viewport.add_child(world_environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(MATERIALS.size()) + 1.0
	camera.position = Vector3(0.0, 0.0, 4.0)
	camera.current = true
	_viewport.add_child(camera)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	for index: int in range(MATERIALS.size()):
		var mesh := MeshInstance3D.new()
		mesh.name = "Warm_" + MATERIALS[index]
		mesh.mesh = quad
		mesh.material_override = material_for(MATERIALS[index])
		mesh.position = Vector3(float(index) - (MATERIALS.size() - 1) * 0.5, 0.0, 0.0)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_viewport.add_child(mesh)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_drawn = MATERIALS.size()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return true


## How many materials were drawn. Zero on a headless run.
func drawn_count() -> int:
	return _drawn


## The material for a key. Unknown keys return the ground material.
static func material_for(key: String) -> Material:
	match key:
		"water":
			return _shader_material(WATER_SHADER)
		"skin":
			return _shader_material(BODY_SHADER)
		"cloth":
			return _shader_material(CLOTH_SHADER)
		"glass":
			var glass := StandardMaterial3D.new()
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.albedo_color = Color(0.6, 0.75, 0.8, 0.35)
			glass.roughness = 0.08
			glass.metallic = 0.4
			return glass
		_:
			return _shader_material(GROUND_SHADER)


static func _shader_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
