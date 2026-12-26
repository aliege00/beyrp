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
## The cheap screen space sun shafts; see [GodRays].
var god_rays: GodRays
var sky_material: ShaderMaterial
## The water material the reflection and the caustics are wired into.
var water_material: ShaderMaterial
## Resolved quality of the last [method apply_quality] call.
var quality: int = WorldDetail.Level.HIGH
## Grade index from the settings; -1 follows the hour and the zone.
var look_index: int = -1
## The grade that is on screen now, after the blend.
var current_look: int = 0
var _blend: float = 1.0


## Builds the sun, the sky, the fog and the reflection pass.
func build(level: int = -1) -> void:
	_sun()
	_environment()
	reflection = PlanarReflection.new()
	reflection.name = "SeaReflection"
	add_child(reflection)
	god_rays = GodRays.new()
	god_rays.name = "GodRays"
	god_rays.sun = sun
	add_child(god_rays)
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
		var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
		if forward_plus:
			environment.volumetric_fog_enabled = quality >= WorldDetail.Level.MEDIUM
			if environment.volumetric_fog_enabled:
				environment.volumetric_fog_density = (
					0.004 if quality == WorldDetail.Level.HIGH else 0.002
				)
				environment.volumetric_fog_length = 90.0
			# Real GI only on a desktop card. A phone keeps the sky ambient and
			# the ORM maps; the fake light in LookProfiles stands in for it.
			environment.sdfgi_enabled = quality == WorldDetail.Level.HIGH
			if environment.sdfgi_enabled:
				environment.sdfgi_use_occlusion = true
				environment.sdfgi_min_cell_size = 0.2 if quality == WorldDetail.Level.HIGH else 0.4
				environment.sdfgi_cascades = 4
				environment.sdfgi_bounce_feedback = 0.5
				environment.sdfgi_read_sky_light = true
	if reflection != null:
		reflection.set_quality(quality)
	if god_rays != null:
		god_rays.set_quality(quality)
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


## True when real time GI (SDFGI) is on. Forward+ HIGH only.
func uses_sdfgi() -> bool:
	return environment != null and environment.sdfgi_enabled


## True when the cheap god rays are built. They exist on every renderer; the
## strength comes from [method GodRays.max_intensity].
func uses_god_rays() -> bool:
	return god_rays != null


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
	# The sky gives most of the fill light, and the grade's ambient colour adds
	# the rest. Without a sky contribution the grade's colour is ignored and a
	# night look keeps a day sky's fill.
	environment.ambient_light_sky_contribution = 0.7
	environment.ambient_light_energy = 1.15
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	# Height fog: it pools in the streets and over the water and takes the flat
	# edge off the far mountains. Aerial perspective tints the distance.
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.76, 0.81, 0.85)
	environment.fog_light_energy = 1.0
	# The owner said the fog sat too close. The density is about 60 % of the old
	# value, the first 150 m stay clear, and the height layer is a thin sheet
	# near the ground. The distance itself is aerial perspective, not milk.
	environment.fog_density = 0.00035
	environment.fog_sky_affect = 0.1
	environment.fog_aerial_perspective = 0.5
	environment.fog_height = 6.0
	environment.fog_height_density = 0.03
	# Present in 4.7; set() keeps an older build from failing on the name.
	environment.set("fog_depth_begin", 150.0)
	environment.set("fog_depth_curve", 1.2)
	# Forward+ only; ignored on the Mobile renderer.
	environment.volumetric_fog_enabled = false
	environment.volumetric_fog_density = 0.012
	environment.volumetric_fog_albedo = Color(0.86, 0.9, 0.97)
	environment.volumetric_fog_length = 90.0
	environment.volumetric_fog_detail_spread = 1.5
	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)
	# Glow and Adjustments work on every renderer, so one grade fits every
	# phone and the desktop. The grade itself is applied by _apply_look.
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	environment.glow_bloom = 0.05
	environment.glow_hdr_threshold = 1.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.02
	environment.adjustment_saturation = 1.05
	environment.adjustment_brightness = 1.0
	_apply_look(LookProfiles.profile(0))


## Sets the grade at once, without a blend. The tests call this one.
func apply_look(index: int) -> void:
	if index >= 0:
		current_look = index
	else:
		current_look = LookProfiles.auto_index(GameSession.clock_minutes / 60.0, _zone())
	_blend = 1.0
	_apply_look(LookProfiles.profile(current_look))


## The grade name for the debug panel.
func look_name() -> String:
	return LookProfiles.name_of(current_look)


## True when the glow pass is on. Glow exists on every renderer.
func uses_glow() -> bool:
	return environment != null and environment.glow_enabled


## True when the colour grade is on. Adjustments exist on every renderer.
func uses_grade() -> bool:
	return environment != null and environment.adjustment_enabled


func _process(delta: float) -> void:
	if environment == null:
		return
	var target := look_index
	if target < 0:
		target = LookProfiles.auto_index(GameSession.clock_minutes / 60.0, _zone())
	if target != current_look:
		# A soft change, so a sunset does not snap in one frame.
		current_look = target
		_blend = 0.0
	if _blend >= 1.0:
		return
	_blend = minf(1.0, _blend + delta * 0.5)
	_apply_look(LookProfiles.profile(current_look), _blend)


## The zone the player stands in, for the automatic grade.
func _zone() -> StringName:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return &"city"
	var z := player.global_position.z
	if z >= WorldLayout.BEACH_START_Z:
		return &"beach"
	if z >= WorldLayout.CITY_Z.y:
		return &"suburb"
	if z >= WorldLayout.CITY_Z.x:
		return &"city"
	return &"forest"


func _apply_look(profile: Dictionary, blend: float = 1.0) -> void:
	if environment == null:
		return
	var fog: Color = profile["fog"]
	var ambient: Color = profile["ambient"]
	environment.fog_light_color = environment.fog_light_color.lerp(fog, blend)
	environment.fog_density = lerpf(environment.fog_density, float(profile["fog_density"]), blend)
	environment.ambient_light_color = environment.ambient_light_color.lerp(ambient, blend)
	environment.adjustment_contrast = lerpf(
		environment.adjustment_contrast, float(profile["contrast"]), blend
	)
	environment.adjustment_saturation = lerpf(
		environment.adjustment_saturation, float(profile["saturation"]), blend
	)
	environment.adjustment_brightness = lerpf(
		environment.adjustment_brightness, float(profile["brightness"]), blend
	)
	environment.tonemap_exposure = lerpf(
		environment.tonemap_exposure, float(profile["exposure"]), blend
	)
	environment.glow_intensity = lerpf(environment.glow_intensity, float(profile["glow"]), blend)


func _reflection_strength(level: int) -> float:
	match WorldDetail.clamp_level(level):
		WorldDetail.Level.LOW:
			return 0.0
		WorldDetail.Level.MEDIUM:
			return 0.35
	return 0.55
