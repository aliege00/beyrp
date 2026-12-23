extends GutTest
## The blended ground: zone maps, layer sets and the material builder.
##
## These tests run headless, so they check the data and the texture arrays, not
## the pixels the GPU draws. The shader itself only compiles on a real renderer.

const TERRAIN: GroundLayers = preload("res://resources/ground_terrain.tres")
const ROAD: GroundLayers = preload("res://resources/ground_road.tres")
const TERRAIN_ZONES: Texture2D = preload("res://assets/textures/zones/terrain_zones.png")
const ROAD_ZONES: Texture2D = preload("res://assets/textures/zones/road_zones.png")
const SHADER_PATH: String = "res://assets/shaders/ground_blend.gdshader"
const ARRAY_DIR: String = "res://assets/textures/arrays/"


func test_terrain_has_four_matching_layers() -> void:
	assert_true(TERRAIN.is_consistent(), "every map type has the same length")
	assert_eq(TERRAIN.layer_count(), 4, "grass, sand, dirt, gravel")


func test_road_has_two_layers() -> void:
	assert_true(ROAD.is_consistent(), "every map type has the same length")
	assert_eq(ROAD.layer_count(), 2, "asphalt and paving")


func _zones(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	return image


func test_zone_maps_are_one_pixel_per_metre() -> void:
	var terrain := _zones(TERRAIN_ZONES)
	var road := _zones(ROAD_ZONES)
	assert_eq(Vector2i(terrain.get_width(), terrain.get_height()), Vector2i(240, 240))
	assert_eq(Vector2i(road.get_width(), road.get_height()), Vector2i(240, 240))
	assert_eq(road.get_format(), Image.FORMAT_RGBA8, "alpha channel is part of the mask")


func test_zone_channels_point_where_expected() -> void:
	var terrain := _zones(TERRAIN_ZONES)
	var road := _zones(ROAD_ZONES)
	# (0, 0) is the top-left pixel, so it is world (-120, +120).
	var far_grass := terrain.get_pixel(10, 10)
	assert_gt(far_grass.r, 0.9, "far corner is grass")
	# World (0, 0) sits at the middle of the map.
	var centre := terrain.get_pixel(120, 120)
	assert_gt(centre.r + centre.g + centre.b + centre.a, 0.5, "some layer under the block")
	# World (22, 0): the asphalt ring.
	var asphalt := road.get_pixel(142, 120)
	assert_gt(asphalt.r, 0.9, "ring is asphalt")
	assert_lt(asphalt.g, 0.1, "ring is not paving")
	# World (16, 0): the pavement ring.
	var paving := road.get_pixel(136, 120)
	assert_gt(paving.g, 0.9, "inside the road is pavement")
	assert_lt(paving.r, 0.1, "pavement is not asphalt")
	# World (74, -66): the middle of the north-east dune. Pixel x = x + 120,
	# pixel y = 120 - z - 0.5.
	var dune := terrain.get_pixel(194, 186)
	assert_gt(dune.g, 0.5, "the north-east dune is sand")


func test_shader_file_is_present() -> void:
	var shader := load(SHADER_PATH) as Shader
	assert_not_null(shader, "ground_blend.gdshader loads")


func test_imported_arrays_are_vram_compressed() -> void:
	for name: String in ["terrain_albedo", "terrain_orm", "road_height"]:
		var array := load(ARRAY_DIR + name + ".webp") as TextureLayered
		assert_not_null(array, name + " loads as a layered texture")
		if array == null:
			continue
		assert_eq(array.get_class(), "CompressedTexture2DArray", name + " is imported, not built")
		assert_eq(array.get_width(), 1024, name + " keeps 1K tiles")
		assert_true(array.has_mipmaps(), name + " has mipmaps")
		var format := array.get_format()
		var compressed: Array[int] = [
			Image.FORMAT_DXT1,
			Image.FORMAT_DXT5,
			Image.FORMAT_ETC2_RGB8,
			Image.FORMAT_ETC2_RGBA8,
			Image.FORMAT_BPTC_RGBA,
		]
		assert_has(compressed, format, name + " is VRAM compressed (format %d)" % format)
	assert_eq(
		(load(ARRAY_DIR + "terrain_height.webp") as TextureLayered).get_layers(),
		4,
		"the terrain strip holds four layers"
	)
	assert_eq(
		(load(ARRAY_DIR + "road_orm.webp") as TextureLayered).get_layers(),
		2,
		"the road strip holds two layers"
	)


func test_patch_builds_four_layer_arrays() -> void:
	var patch := GroundPatch.new()
	patch.ground_layers = TERRAIN
	patch.zone_map = TERRAIN_ZONES
	patch.array_size_limit = 64
	add_child_autofree(patch)
	await get_tree().process_frame
	var material := patch.built_material()
	assert_not_null(material, "material built in _ready")
	assert_eq(material.get_shader_parameter("layer_count"), 4)
	assert_eq(patch.array_source(), "imported", "the imported arrays win over the images")
	for map_name: String in ["albedo_layers", "normal_layers", "orm_layers", "height_layers"]:
		var array := material.get_shader_parameter(map_name) as TextureLayered
		assert_not_null(array, "%s is a texture array" % map_name)
		if array != null:
			assert_eq(array.get_layers(), 4, "%s has one layer per set" % map_name)
	assert_gt(patch.array_memory_bytes(), 0, "memory report is not empty")
	assert_lt(
		patch.array_memory_bytes(),
		30 * 1024 * 1024,
		"the compressed terrain arrays stay under 30 MiB"
	)


func test_low_quality_samples_two_layers() -> void:
	var patch := GroundPatch.new()
	patch.ground_layers = TERRAIN
	patch.zone_map = TERRAIN_ZONES
	patch.quality = GroundQuality.Level.LOW
	add_child_autofree(patch)
	await get_tree().process_frame
	var material := patch.built_material()
	assert_eq(patch.resolved_quality(), GroundQuality.Level.LOW, "the export wins")
	assert_eq(material.get_shader_parameter("layer_count"), 2, "LOW stops at two layers")
	assert_false(material.get_shader_parameter("height_enabled"), "LOW has no height blend")
	assert_false(material.get_shader_parameter("anti_tiling"), "LOW has no anti tiling")


func test_medium_quality_samples_three_layers() -> void:
	var patch := GroundPatch.new()
	patch.ground_layers = TERRAIN
	patch.zone_map = TERRAIN_ZONES
	patch.quality = GroundQuality.Level.MEDIUM
	add_child_autofree(patch)
	await get_tree().process_frame
	var material := patch.built_material()
	assert_eq(material.get_shader_parameter("layer_count"), 3, "MEDIUM samples three layers")
	assert_true(material.get_shader_parameter("height_enabled"), "MEDIUM keeps the height blend")
	assert_true(material.get_shader_parameter("anti_tiling"), "MEDIUM keeps anti tiling")


func test_runtime_path_still_builds_from_images() -> void:
	var layers := GroundLayers.new()
	layers.albedo = TERRAIN.albedo
	layers.normal = TERRAIN.normal
	layers.orm = TERRAIN.orm
	layers.height = TERRAIN.height
	assert_false(layers.has_imported_arrays(), "a copy without arrays is the fallback")
	var patch := GroundPatch.new()
	patch.ground_layers = layers
	patch.zone_map = TERRAIN_ZONES
	patch.array_size_limit = 64
	patch.quality = GroundQuality.Level.LOW
	add_child_autofree(patch)
	await get_tree().process_frame
	assert_eq(patch.array_source(), "runtime", "the images are used as a fallback")
	assert_eq(patch.built_material().get_shader_parameter("layer_count"), 2)


func test_patch_survives_empty_layers() -> void:
	var patch := GroundPatch.new()
	patch.ground_layers = GroundLayers.new()
	patch.zone_map = TERRAIN_ZONES
	add_child_autofree(patch)
	await get_tree().process_frame
	assert_not_null(patch.built_material(), "a broken layer set does not crash")
	assert_eq(patch.built_material().get_shader_parameter("layer_count"), 1)
