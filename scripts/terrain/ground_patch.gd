class_name GroundPatch
extends MeshInstance3D
## A ground mesh that blends up to four texture sets with one shader.
##
## The material comes from `assets/shaders/ground_blend.gdshader`. This script
## turns the four [Texture2D] lists of [member ground_layers] into four
## [Texture2DArray] uniforms, because Godot cannot import a texture array from
## separate JPG files. All sizes and formats are made equal here:
##   * albedo, normal and ORM are converted to RGB8 with mipmaps,
##   * the height map is converted to R8 with mipmaps.
## The arrays are then sampled by the shader with the world position, so the
## ground never stretches and never repeats on a visible grid.
##
## [b]Memory[/b]: one 1K RGB8 layer with mipmaps is 4 MiB. A four-layer RGB8
## array is 16 MiB, so the default terrain (albedo + normal + ORM + R8 height)
## costs about 53 MiB of texture memory. Lower [member array_size_limit] to 512
## on a weak phone; the shader does not change.

const GROUND_SHADER: Shader = preload("res://assets/shaders/ground_blend.gdshader")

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
## Drop pixels with no zone channel. Used by the road overlay.
@export var cut_empty: bool = false
## Downscale the arrays on build. 0 keeps the imported size.
@export var array_size_limit: int = 0

var _built: ShaderMaterial


func _ready() -> void:
	material_override = build_material()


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
	material.set_shader_parameter("cut_empty", cut_empty)
	material.set_shader_parameter("layer_count", 1)
	if (
		ground_layers == null
		or not ground_layers.is_consistent()
		or ground_layers.layer_count() == 0
	):
		push_warning("GroundPatch: no usable layers, the ground will be plain.")
		_built = material
		return material
	var count := ground_layers.layer_count()
	material.set_shader_parameter("layer_count", count)
	var albedo := _make_array(ground_layers.albedo, count, Image.FORMAT_RGB8)
	var normals := _make_array(ground_layers.normal, count, Image.FORMAT_RGB8)
	var orm := _make_array(ground_layers.orm, count, Image.FORMAT_RGB8)
	var heights := _make_array(ground_layers.height, count, Image.FORMAT_R8)
	if albedo != null:
		material.set_shader_parameter("albedo_layers", albedo)
	if normals != null:
		material.set_shader_parameter("normal_layers", normals)
	if orm != null:
		material.set_shader_parameter("orm_layers", orm)
	if heights != null:
		material.set_shader_parameter("height_layers", heights)
	_built = material
	return material


## The material built in [method build_material], or null before [method _ready].
func built_material() -> ShaderMaterial:
	return _built


## Total size of the four arrays, in bytes, for the debug report.
func array_memory_bytes() -> int:
	if _built == null:
		return 0
	var total := 0
	for map_name: String in ["albedo_layers", "normal_layers", "orm_layers", "height_layers"]:
		var array := _built.get_shader_parameter(map_name) as Texture2DArray
		if array != null:
			total += _array_bytes(array, map_name == "height_layers")
	return total


func _array_bytes(array: Texture2DArray, single_channel: bool) -> int:
	var side := array.get_width() * array.get_height()
	var channels := 1 if single_channel else 3
	return int(float(side * channels * array.get_layers()) * 4.0 / 3.0)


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
