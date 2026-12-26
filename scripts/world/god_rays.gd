class_name GodRays
extends MeshInstance3D
## Cheap sun shafts for every renderer, Mobile included.
##
## One 2x2 quad is put on the whole screen by
## `assets/shaders/god_ray.gdshader`; the shader draws the streaks and the glow
## around the sun's screen position. That is one additive pass, one draw call,
## no depth texture and no blur, so a phone can afford it.
##
## The effect knows three things:
##   * Where the sun is on screen, from the sun light's direction.
##   * Whether the sun is up; a sun below the horizon fades the shafts out.
##   * Whether something stands between the camera and the sun. One raycast
##     every [constant OCCLUSION_SECONDS] turns the shafts off behind a
##     building.
##
## [method status_text] is what F3 shows. The world builds this node and hands
## it the sun; see [WorldEnvironmentRig].

const GOD_RAY_SHADER: Shader = preload("res://assets/shaders/god_ray.gdshader")
## Seconds between two occlusion raycasts. Four or five rays a second are free.
const OCCLUSION_SECONDS: float = 0.2
## How fast the shafts fade in and out.
const FADE_SPEED: float = 2.0
## Highest strength per quality level: LOW, MEDIUM, HIGH.
const MAX_INTENSITY: Array[float] = [0.35, 0.55, 0.8]
## Radius and streak count per quality level.
const RADIUS: Array[float] = [0.5, 0.6, 0.7]
const SHAFTS: Array[float] = [8.0, 11.0, 14.0]

## The sun the shafts point at.
var sun: DirectionalLight3D
## Quality level in use; see [WorldDetail].
var quality: int = WorldDetail.Level.LOW
## Strength on screen now, 0..1. F3 reads this.
var intensity: float = 0.0
## True when a raycast found something between the camera and the sun.
var occluded: bool = false

var _material: ShaderMaterial
var _sun_screen: Vector2 = Vector2(0.5, 0.5)
var _target: float = 0.0
var _occlusion_timer: float = 0.0


func _ready() -> void:
	add_to_group(&"god_rays")
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	_material = ShaderMaterial.new()
	_material.shader = GOD_RAY_SHADER
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The vertex stage moves the quad into clip space, so the real bounds mean
	# nothing to the culling code. A huge box keeps it from being culled.
	custom_aabb = AABB(Vector3(-4096.0, -4096.0, -4096.0), Vector3(8192.0, 8192.0, 8192.0))
	set_quality(quality)


## Applies a quality level: how strong and how wide the shafts are.
func set_quality(level: int) -> void:
	quality = WorldDetail.clamp_level(level)
	if _material == null:
		return
	_material.set_shader_parameter("radius", RADIUS[quality])
	_material.set_shader_parameter("shaft_density", SHAFTS[quality])


## Strength this quality level can reach.
func max_intensity() -> float:
	return MAX_INTENSITY[WorldDetail.clamp_level(quality)]


## Turn the effect off at once, for the tests and for a cut.
func disable() -> void:
	intensity = 0.0
	_target = 0.0
	_apply()


## The line F3 shows.
func status_text() -> String:
	if _material == null:
		return "god ray yok"
	if intensity <= 0.01:
		var reason := "güneş yok"
		if occluded:
			reason = "güneş kapalı"
		elif _target > 0.0:
			reason = "soluk"
		return "god ray gerçek (ekran ışını), kapalı: %s" % reason
	return (
		"god ray gerçek (ekran ışını) %% %d, %d çizgi"
		% [int(round(intensity / maxf(max_intensity(), 0.001) * 100.0)), int(SHAFTS[quality])]
	)


func _process(delta: float) -> void:
	if _material == null or sun == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_target = 0.0
		intensity = move_toward(intensity, 0.0, delta * FADE_SPEED)
		_apply()
		return
	# The light shines along its own -Z, so +Z points at the sun.
	var to_sun := sun.global_transform.basis.z.normalized()
	var far_point := camera.global_position + to_sun * 400.0
	var on_screen := false
	if not camera.is_position_behind(far_point):
		var size := get_viewport().get_visible_rect().size
		if size.x > 0.0 and size.y > 0.0:
			_sun_screen = camera.unproject_position(far_point) / size
			on_screen = (
				_sun_screen.x > -0.15
				and _sun_screen.x < 1.15
				and _sun_screen.y > -0.15
				and _sun_screen.y < 1.15
			)
	# Above the horizon only, and with a soft edge at sunset.
	var horizon := clampf((to_sun.y - 0.02) / 0.15, 0.0, 1.0)
	_target = max_intensity() * horizon * (1.0 if on_screen and not occluded else 0.0)
	intensity = move_toward(intensity, _target, delta * FADE_SPEED)
	_apply()
	_occlusion_timer -= delta
	if _occlusion_timer <= 0.0:
		_occlusion_timer = OCCLUSION_SECONDS
		_test_occlusion(camera, to_sun)


func _apply() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("sun_screen", _sun_screen)
	_material.set_shader_parameter("intensity", intensity)


## One ray from the camera toward the sun. A hit means a wall or a hill; the
## shafts then fade out over [constant FADE_SPEED].
func _test_occlusion(camera: Camera3D, to_sun: Vector3) -> void:
	var world := get_world_3d()
	if world == null:
		return
	var query := PhysicsRayQueryParameters3D.create(
		camera.global_position, camera.global_position + to_sun * 300.0
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	occluded = not world.direct_space_state.intersect_ray(query).is_empty()
