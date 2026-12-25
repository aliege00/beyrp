class_name WorldEnvironmentRig
extends Node3D
## Sun, sky, fog and the water reflection for the whole map.
##
## The look is split from [WorldBuilder] so the light and the post effects can
## be tested and changed without building 1600 m of streets. [method build]
## makes the nodes once; [method apply_quality] sets the cost of the frame:
##
##   * LOW keeps one soft shadow band, no SSAO and no reflection pass.
##   * MEDIUM adds SSAO and a small reflection target that updates every other
##     frame.
##   * HIGH adds a larger reflection target and a longer, softer shadow.
##
## The sky is a procedural cloud shader (`assets/shaders/sky_clouds.gdshader`),
## so it needs no texture and no cube map.
##
## True volumetric fog only exists in the Forward+ renderer. The project runs
## the Mobile renderer, so the guard in [method apply_quality] keeps the height
## fog and skips volumetric fog there. The menu and the world both use ACES
## tone mapping, so the two places grade the same way.

const SKY_SHADER: Shader = preload("res://assets/shaders/sky_clouds.gdshader")

var sun: DirectionalLight3D
var environment: Environment
var world_environment: WorldEnvironment
var reflection: PlanarReflection
var sky_material: ShaderMaterial
## The water material the reflection and the caustics are wired into.
var water_material: ShaderMaterial
## Resolved quality of the last [method apply_quality] call.
var quality: int = WorldDetail.Level.HIGH


## Builds the sun, the sky, the fog and the reflection pass.
func build(level: int = -1) -> void:
	_sun()
	_environment()
	reflection = PlanarReflection.new()
	reflection.name = "SeaReflection"
	add_child(reflection)
	apply_quality(level if level >= 0 else WorldDetail.default_level())


## Applies a quality level to the light, the effects and the reflection.
func apply_quality(level: int) -> void:
	quality = WorldDetail.clamp_level(level)
	if sun != null:
		sun.directional_shadow_max_distance = WorldDetail.shadow_distance(quality)
		sun.directional_shadow_mode = (
			DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			if quality == WorldDetail.Level.LOW
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		)
		# A small angular size gives the sun a soft edge instead of a razor line.
		sun.light_angular_distance = 0.15 if quality == WorldDetail.Level.LOW else 0.45
		sun.shadow_blur = 1.2 if quality == WorldDetail.Level.LOW else 2.0
	if environment != null:
		# Engine rule: SSAO exists in Forward+ and Compatibility only. The
		# Mobile renderer gets its AO from the ORM maps on the materials.
		var ssao := quality >= WorldDetail.Level.MEDIUM and _supports_ssao()
		environment.ssao_enabled = ssao
		if ssao:
			environment.ssao_radius = 1.4
			environment.ssao_intensity = 1.4
			environment.ssao_power = 1.3
			environment.ssao_detail = 0.5
			environment.ssao_horizon = 0.06
			environment.ssao_sharpness = 0.98
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			environment.volumetric_fog_enabled = quality >= WorldDetail.Level.MEDIUM
	if reflection != null:
		reflection.set_quality(quality)
	if water_material != null:
		water_material.set_shader_parameter("reflection_texture", reflection_texture())
		water_material.set_shader_parameter("reflection_strength", _reflection_strength(quality))
		water_material.set_shader_parameter(
			"caustic_strength", 0.0 if quality == WorldDetail.Level.LOW else 0.55
		)


## Binds the sea material to the reflection and the caustics, then applies the
## current quality again so the new parameters take effect at once.
func bind_water(material: ShaderMaterial) -> void:
	water_material = material
	apply_quality(quality)


## The reflection image, or null when the pass is off (LOW).
func reflection_texture() -> Texture2D:
	return reflection.reflection_texture() if reflection != null else null


## True when true volumetric fog is on. On the Mobile renderer this is always
## false and the height fog does the work.
func uses_volumetric_fog() -> bool:
	return environment != null and environment.volumetric_fog_enabled


## True when the renderer can do screen-space ambient occlusion at all.
func uses_ssao() -> bool:
	return environment != null and environment.ssao_enabled


func _supports_ssao() -> bool:
	var method := RenderingServer.get_current_rendering_method()
	return method == "forward_plus" or method == "gl_compatibility"


## Distance of the sun shadow in metres, for the stats and the debug panel.
func shadow_distance() -> float:
	return sun.directional_shadow_max_distance if sun != null else 0.0


func _sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.9
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.add_to_group("sun")
	add_child(sun)


func _environment() -> void:
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_material.set_shader_parameter("sun_direction", sun.global_transform.basis.z.normalized())
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.0
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	# Height fog: it pools in the streets and over the water and takes the flat
	# edge off the far mountains. Aerial perspective tints the distance.
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.76, 0.81, 0.85)
	environment.fog_light_energy = 1.0
	environment.fog_density = 0.0009
	environment.fog_sky_affect = 0.2
	environment.fog_aerial_perspective = 0.35
	environment.fog_height = 12.0
	environment.fog_height_density = 0.06
	# Forward+ only; ignored on the Mobile renderer.
	environment.volumetric_fog_enabled = false
	environment.volumetric_fog_density = 0.012
	environment.volumetric_fog_albedo = Color(0.86, 0.9, 0.97)
	environment.volumetric_fog_length = 48.0
	environment.volumetric_fog_detail_spread = 1.5
	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)


func _reflection_strength(level: int) -> float:
	match WorldDetail.clamp_level(level):
		WorldDetail.Level.LOW:
			return 0.0
		WorldDetail.Level.MEDIUM:
			return 0.35
	return 0.55
