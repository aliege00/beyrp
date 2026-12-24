class_name ClothMaterial
extends RefCounted
## Builds and caches the cloth materials.
##
## A player garment gets its own [ShaderMaterial] from `cloth_tint.gdshader`,
## keyed by fabric, colour and pattern, so two identical jackets share one
## material. The crowd uses `cloth_atlas.gdshader`: one material for everyone,
## with per-instance tile, tint and pattern values.

const CLOTH_SHADER: Shader = preload("res://assets/shaders/cloth_tint.gdshader")
const ATLAS_SHADER: Shader = preload("res://assets/shaders/cloth_atlas.gdshader")
const BODY_SHADER: Shader = preload("res://assets/shaders/body_mask.gdshader")
const TEXTURE_DIR: String = "res://assets/textures/fabric"
const FABRICS: Array[String] = ["cotton", "denim", "wool", "sports", "leather"]
const PATTERNS: Dictionary = {
	"plain": 0,
	"stripes": 1,
	"checks": 2,
	"pinstripe": 3,
	"wash": 4,
	"print": 5,
}

static var _materials: Dictionary = {}
static var _atlas: ShaderMaterial
static var _body: ShaderMaterial


## One shared material per fabric set and [param colour]. [param pattern] is a
## name from [constant PATTERNS].
static func material(fabric: String, colour: Color, pattern: String = "plain") -> ShaderMaterial:
	var key := "%s|%s|%s" % [fabric, colour.to_html(), pattern]
	if _materials.has(key):
		return _materials[key] as ShaderMaterial
	var shader_material := ShaderMaterial.new()
	shader_material.shader = CLOTH_SHADER
	var folder := "%s/%s/" % [TEXTURE_DIR, fabric if FABRICS.has(fabric) else "cotton"]
	shader_material.set_shader_parameter("albedo_texture", load(folder + "albedo.png"))
	shader_material.set_shader_parameter("normal_texture", load(folder + "normal.png"))
	shader_material.set_shader_parameter("orm_texture", load(folder + "orm.png"))
	shader_material.set_shader_parameter("tint", colour)
	shader_material.set_shader_parameter("pattern", int(PATTERNS.get(pattern, 0)))
	shader_material.set_shader_parameter(
		"pattern_color", colour.lerp(Color(1.0, 1.0, 1.0), 0.35).darkened(0.15)
	)
	_materials[key] = shader_material
	return shader_material


## The one crowd material. Set [param instance] values after assigning it.
static func atlas_material() -> ShaderMaterial:
	if _atlas != null:
		return _atlas
	_atlas = ShaderMaterial.new()
	_atlas.shader = ATLAS_SHADER
	_atlas.set_shader_parameter("atlas_albedo", load(TEXTURE_DIR + "/atlas_albedo.png"))
	_atlas.set_shader_parameter("atlas_normal", load(TEXTURE_DIR + "/atlas_normal.png"))
	_atlas.set_shader_parameter("atlas_orm", load(TEXTURE_DIR + "/atlas_orm.png"))
	return _atlas


## Fabric tile index in the atlas, in the order of [constant FABRICS].
static func tile_for(fabric: String) -> int:
	var index := FABRICS.find(fabric)
	return maxi(index, 0)


## The body skin shader. The caller sets `albedo_texture`, `skin_tint` and the
## instance `visible_mask`.
static func body_material() -> ShaderMaterial:
	if _body != null:
		return _body
	_body = ShaderMaterial.new()
	_body.shader = BODY_SHADER
	return _body
