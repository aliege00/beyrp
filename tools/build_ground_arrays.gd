extends SceneTree
## Builds one strip image per map type, so Godot can import the ground as
## VRAM-compressed [Texture2DArray] files instead of building 80 MiB of
## uncompressed arrays at run time.
##
## Each strip is `layer_count` square tiles in one row, left to right, in zone
## order. The `.import` file written next to it tells the layered importer
## (`2d_array_texture`) how many slices the strip holds. Albedo and ORM strips
## are lossy WebP at quality 0.9: the importer turns them into ETC2 (lossy)
## anyway, so the eye does not see the difference. Normal and height strips must
## stay lossless: lossy WebP turned them into banded noise. `save_webp(path,
## lossy, quality)` has the *lossy* flag as its second argument, not the first.
##
## Run, then open the project once so the editor imports the strips:
##   godot --headless --path . -s tools/build_ground_arrays.gd
##   godot --headless --path . --editor --quit

const STRIP_DIR: String = "res://assets/textures/arrays"
const MAPS: Array[String] = ["albedo", "normal", "orm", "height"]
## Maps that may lose pixels. The rest stay lossless.
const LOSSY_MAPS: Dictionary = {"albedo": 0.9, "orm": 0.9}
const SETS: Array[Dictionary] = [
	{"name": "terrain", "resource": "res://resources/ground_terrain.tres"},
	{"name": "road", "resource": "res://resources/ground_road.tres"},
]
const IMPORT_TEMPLATE: String = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://assets/textures/arrays/%s.webp"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=%d
slices/vertical=1
"""


func _initialize() -> void:
	var absolute := ProjectSettings.globalize_path(STRIP_DIR)
	DirAccess.make_dir_recursive_absolute(absolute)
	for entry: Dictionary in SETS:
		var layers := load(entry["resource"]) as GroundLayers
		if layers == null:
			push_error("build_ground_arrays: %s does not load." % entry["resource"])
			continue
		for map_name: String in MAPS:
			var textures: Array[Texture2D] = layers.get(map_name)
			_write_strip("%s_%s" % [entry["name"], map_name], textures)
	quit()


func _write_strip(name: String, textures: Array[Texture2D]) -> void:
	if textures.is_empty():
		push_error("build_ground_arrays: %s has no layers." % name)
		return
	var images: Array[Image] = []
	for texture: Texture2D in textures:
		var image := texture.get_image()
		if image == null or image.is_empty():
			push_error("build_ground_arrays: %s has an unreadable layer." % name)
			return
		if image.is_compressed():
			image.decompress()
		if image.get_format() != Image.FORMAT_RGB8:
			image.convert(Image.FORMAT_RGB8)
		images.append(image)
	var side := images[0].get_width()
	for image: Image in images:
		if image.get_width() != side or image.get_height() != side:
			push_error("build_ground_arrays: %s mixes tile sizes." % name)
			return
	var strip := Image.create(side * images.size(), side, false, Image.FORMAT_RGB8)
	for index: int in range(images.size()):
		strip.blit_rect(images[index], Rect2i(0, 0, side, side), Vector2i(side * index, 0))
	var webp_path := "%s/%s.webp" % [STRIP_DIR, name]
	# Albedo and ORM take lossy VP8 at high quality. Normal and height get
	# `lossy = false`, which keeps every pixel. The first argument is the path.
	var map_name := name.split("_")[-1]
	var lossy := LOSSY_MAPS.has(map_name)
	var quality: float = LOSSY_MAPS.get(map_name, 1.0)
	var error := strip.save_webp(ProjectSettings.globalize_path(webp_path), lossy, quality)
	if error != OK:
		push_error("build_ground_arrays: %s failed to save (error %d)." % [webp_path, error])
		return
	var file := FileAccess.open(
		ProjectSettings.globalize_path("%s.import" % webp_path), FileAccess.WRITE
	)
	if file == null:
		push_error("build_ground_arrays: %s.import failed to write." % webp_path)
		return
	file.store_string(IMPORT_TEMPLATE % [name, images.size()])
	file.close()
	print(
		(
			"build_ground_arrays: %s, %d x %d, %d slices"
			% [webp_path, strip.get_width(), side, images.size()]
		)
	)
