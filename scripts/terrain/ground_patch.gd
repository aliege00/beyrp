class_name GroundPatch
extends MeshInstance3D
## A ground mesh that blends up to four texture sets with one shader.
##
## The material comes from `assets/shaders/ground_blend.gdshader`. The four
## arrays come from one of two places:
##   * **Imported.** When [member GroundLayers.albedo_array] and its three
##     siblings are set, the arrays are `CompressedTexture2DArray` files that
##     the Godot importer made from strip images (`tools/build_ground_arrays.gd`).
##     They are VRAM compressed (S3TC/BPTC on desktop, ETC2/ASTC on Android)
##     and need no work at run time.
##   * **Run time.** Otherwise the four [Texture2D] lists of
##     [member ground_layers] are converted to RGB8/R8 images with mipmaps and
##     turned into [Texture2DArray]s here. This path is uncompressed and is kept
##     as a fallback for a layer set without imported arrays.
##
## [member quality] picks LOW, MEDIUM or HIGH (see [GroundQuality]); -1 follows
## the player setting and the project default.
##
## The arrays are sampled by the shader with the world position, so the ground
## never stretches and never repeats on a visible grid.

const GROUND_SHADER: Shader = preload("res://assets/shaders/ground_blend.gdshader")
const ARRAY_PARAMS: Array[String] = [
	"albedo_layers", "normal_layers", "orm_layers", "height_layers"
]

## Texture sets, one per zone channel: R, G, B, A.
@export var ground_layers: GroundLayers
## World-space mask. 1 pixel = 1 m is the intended size.
@export var zone_map: Texture2D
## Bottom-left corner of the area the zone map covers, in metres (x, z).
@export var world_origin: Vector2 = Vector2(-120.0, -120.0)
## Side length of the area the zone map covers, in metres.
@export var world_extent: float = 240.0
## Size of one texture tile, in metres.
@export var tile_meters: float = 6.0
## How far noise may move a border, in metres.
@export var edge_warp_meters: float = 2.5
## Height-map strength on the border. 0 = zone map only.
@export var height_sharpness: float = 0.6
## Strength of the large-scale brightness noise that hides tiling.
@export var macro_strength: float = 0.18
## Normal map strength.
@export var normal_strength: float = 1.0
## Brightness of the blended albedo. 1.0 is the raw texture. The asphalt set is
## close to real reflectance, which reads almost black under the ACES grade, so
## the default lifts the ground into the stylised look.
@export var albedo_gain: float = 1.7
## Drop pixels with no zone channel. Used by the road overlay.
@export var cut_empty: bool = false
## Downscale the arrays on build. 0 keeps the imported size. Run-time path only.
@export var array_size_limit: int = 0
## Quality level: -1 follows [GameSettings.ground_quality] and the project
## setting `ground/quality`; 0 = LOW, 1 = MEDIUM, 2 = HIGH.
@export var quality: int = -1

var _built: ShaderMaterial
var _source: String = "none"


func _ready() -> void:
	material_override = build_material()
	var settings := get_node_or_null("/root/Settings")
	if settings != null and settings.has_signal("changed"):
		settings.changed.connect(_on_settings_changed)


func _on_settings_changed() -> void:
	if quality < 0:
		material_override = build_material()


## The level this patch draws with, after the fixed export, the player setting
## and the project default are applied in that order.
func resolved_quality() -> int:
	if quality >= 0:
		return GroundQuality.clamp_level(quality)
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		var stored: Variant = settings.get("ground_quality")
		if stored is int:
			return GroundQuality.clamp_level(stored)
	return GroundQuality.default_level()


## Builds the shader material. Safe to call again after a change.
func build_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.set_shader_parameter("zone_map", zone_map)
	material.set_shader_parameter("world_origin", world_origin)
	material.set_shader_parameter("world_extent", world_extent)
	material.set_shader_parameter("tile_meters", tile_meters)
	material.set_shader_parameter("edge_warp_meters", edge_warp_meters)
	material.set_shader_parameter("height_sharpness", height_sharpness)
	material.set_shader_parameter("macro_strength", macro_strength)
	material.set_shader_parameter("normal_strength", normal_strength)
	material.set_shader_parameter("albedo_gain", albedo_gain)
	material.set_shader_parameter("cut_empty", cut_empty)
	material.set_shader_parameter("layer_count", 1)
	_source = "none"
	var level := resolved_quality()
	material.set_shader_parameter("height_enabled", GroundQuality.uses_height(level))
	material.set_shader_parameter("anti_tiling", GroundQuality.uses_anti_tiling(level))
	if (
		ground_layers == null
		or not ground_layers.is_consistent()
		or ground_layers.layer_count() == 0
	):
		push_warning("GroundPatch: no usable layers, the ground will be plain.")
		_built = material
		return material
	var wanted := mini(ground_layers.layer_count(), GroundQuality.layer_limit(level))
	var count := wanted
	var albedo: TextureLayered
	var normals: TextureLayered
	var orm: TextureLayered
	var heights: TextureLayered
	if ground_layers.has_imported_arrays():
		albedo = ground_layers.albedo_array
		normals = ground_layers.normal_array
		orm = ground_layers.orm_array
		heights = ground_layers.height_array
		count = mini(wanted, mini(albedo.get_layers(), heights.get_layers()))
		_source = "imported"
	else:
		albedo = _make_array(ground_layers.albedo, count, Image.FORMAT_RGB8)
		normals = _make_array(ground_layers.normal, count, Image.FORMAT_RGB8)
		orm = _make_array(ground_layers.orm, count, Image.FORMAT_RGB8)
		heights = _make_array(ground_layers.height, count, Image.FORMAT_R8)
		_source = "runtime"
	material.set_shader_parameter("layer_count", count)
	material.set_shader_parameter("albedo_layers", albedo)
	material.set_shader_parameter("normal_layers", normals)
	material.set_shader_parameter("orm_layers", orm)
	material.set_shader_parameter("height_layers", heights)
	_built = material
	return material


## The material built in [method build_material], or null before [method _ready].
func built_material() -> ShaderMaterial:
	return _built


## "imported" when the arrays came from the importer, "runtime" when they were
## built here from images, "none" before the first build.
func array_source() -> String:
	return _source


## Total size of the four arrays, in bytes, for the debug report.
func array_memory_bytes() -> int:
	if _built == null:
		return 0
	var total := 0
	for map_name: String in ARRAY_PARAMS:
		var array := _built.get_shader_parameter(map_name) as TextureLayered
		if array != null:
			total += _array_bytes(array)
	return total


func _array_bytes(array: TextureLayered) -> int:
	var pixels := float(array.get_width() * array.get_height() * array.get_layers())
	return int(pixels * _bytes_per_pixel(array.get_format()) * 4.0 / 3.0)


func _bytes_per_pixel(format: int) -> float:
	match format:
		Image.FORMAT_DXT1, Image.FORMAT_ETC2_RGB8, Image.FORMAT_ETC2_RGB8A1:
			return 0.5
		Image.FORMAT_DXT3, Image.FORMAT_DXT5, Image.FORMAT_ETC2_RGBA8, Image.FORMAT_BPTC_RGBA:
			return 1.0
		Image.FORMAT_R8:
			return 1.0
		Image.FORMAT_RGB8:
			return 3.0
	return 4.0


func _make_array(source: Array[Texture2D], count: int, format: Image.Format) -> Texture2DArray:
	var images: Array[Image] = []
	for index: int in range(count):
		var texture := source[index]
		if texture == null:
			return null
		var image := texture.get_image()
		if image == null or image.is_empty():
			return null
		if image.is_compressed():
			image.decompress()
		if array_size_limit > 0:
			var longest := maxi(image.get_width(), image.get_height())
			if longest > array_size_limit:
				var ratio := float(array_size_limit) / float(longest)
				image.resize(
					maxi(1, int(image.get_width() * ratio)),
					maxi(1, int(image.get_height() * ratio)),
					Image.INTERPOLATE_CUBIC
				)
		if image.get_format() != format:
			image.convert(format)
		if not image.has_mipmaps():
			image.generate_mipmaps()
		images.append(image)
	var array := Texture2DArray.new()
	var error := array.create_from_images(images)
	if error != OK:
		push_warning("GroundPatch: texture array failed with error %d." % error)
		return null
	return array
