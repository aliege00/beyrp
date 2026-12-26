class_name WorldMaterials
extends RefCounted
## One shared material per surface for the whole world map.
##
## Every material is [StandardMaterial3D] with a tiled albedo and normal map, so
## a wall, a floor or a tree never reads as bare plastic. The materials are made
## once and shared by thousands of meshes; that keeps the unique-material count
## inside the budget in `DESIGN.md`.
##
## Textures live in `assets/textures/world/` (made by
## `tools/gen_world_textures.py`) and in the Poly Haven sets under
## `assets/textures/`.

const WORLD_DIR: String = "res://assets/textures/world/"

## Surfaces that only need one colour, no texture. Used for paint, metal and
## fabric details where a 1K map would cost memory for nothing.
const FLAT: Dictionary = {
	"road_paint": {"color": Color(0.92, 0.91, 0.86), "roughness": 0.7},
	"fabric_sofa": {"color": Color(0.31, 0.38, 0.46), "roughness": 0.95},
	"fabric_bed": {"color": Color(0.82, 0.78, 0.7), "roughness": 0.95},
	"fabric_red": {"color": Color(0.55, 0.16, 0.15), "roughness": 0.95},
	"cream": {"color": Color(0.88, 0.83, 0.72), "roughness": 0.95},
	"metal": {"color": Color(0.55, 0.56, 0.57), "roughness": 0.35, "metallic": 0.8},
	"metal_dark": {"color": Color(0.15, 0.16, 0.17), "roughness": 0.45, "metallic": 0.6},
	"ceramic": {"color": Color(0.93, 0.94, 0.93), "roughness": 0.15},
	"foliage_flat": {"color": Color(0.24, 0.42, 0.16), "roughness": 0.9},
	"soil_dark": {"color": Color(0.22, 0.16, 0.11), "roughness": 1.0},
	"glass_dark": {"color": Color(0.12, 0.17, 0.2), "roughness": 0.08, "metallic": 0.5},
	"cloth_teal": {"color": Color(0.1, 0.42, 0.45), "roughness": 0.9},
	"wood_dark": {"color": Color(0.28, 0.19, 0.12), "roughness": 0.85},
	"lamp":
	{
		"color": Color(0.95, 0.94, 0.88),
		"roughness": 0.4,
		"emission": Color(1.0, 0.94, 0.82),
		"emission_energy": 1.6,
	},
}

## Textured surfaces. `albedo` and `normal` are file names without extension in
## [constant WORLD_DIR]; the Poly Haven sets use their own folder.
const TEXTURED: Dictionary = {
	"asphalt": {"set": "asphalt", "tile": 4.0, "tint": Color(1.5, 1.5, 1.55)},
	"sidewalk": {"set": "sidewalk", "tile": 2.0, "tint": Color(1.35, 1.35, 1.34)},
	"grass": {"set": "grass", "tile": 3.0},
	"sand": {"set": "sand", "tile": 5.0},
	"rock": {"set": "rock", "tile": 4.0},
	"dirt": {"set": "dirt", "tile": 3.0},
	"gravel": {"set": "gravel", "tile": 3.0},
	"concrete": {"file": "facade_concrete", "tile": 4.0},
	"glass": {"file": "facade_glass", "tile": 3.6},
	"brick": {"file": "facade_brick", "tile": 3.0},
	"stucco": {"file": "stucco", "tile": 3.0},
	"roof": {"file": "roof_tiles", "tile": 2.4},
	"wood": {"file": "wood", "tile": 2.0},
	"paint": {"file": "paint_wall", "tile": 3.0},
	"tiles": {"file": "floor_tiles", "tile": 1.6},
	"bark": {"file": "bark", "tile": 1.6},
	"awning": {"file": "awning", "tile": 2.0},
	"leaves": {"file": "leaves", "tile": 1.0, "alpha": true},
	"pine": {"file": "pine", "tile": 1.0, "alpha": true},
	"grass_tuft": {"file": "grass_tuft", "tile": 1.0, "alpha": true},
	"palm_frond": {"file": "palm_frond", "tile": 1.0, "alpha": true},
}

var _materials: Dictionary = {}


## The material for [param id]. Unknown ids fall back to a grey surface, so a
## typo shows up as grey geometry instead of a crash.
func get_material(id: StringName) -> StandardMaterial3D:
	var key := String(id)
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var made := _build(key)
	_materials[key] = made
	return made


## All ids the kit knows, for the build report.
func ids() -> Array[String]:
	var out: Array[String] = []
	out.append_array(FLAT.keys())
	out.append_array(TEXTURED.keys())
	return out


## Natural tile size in metres for [param id], used as the default UV scale.
func tile_meters(id: StringName) -> float:
	var key := String(id)
	if TEXTURED.has(key):
		return float(TEXTURED[key]["tile"])
	return 1.0


func _build(key: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.uv1_scale = Vector3.ONE
	material.texture_repeat = false
	material.roughness = 0.9
	if FLAT.has(key):
		var data: Dictionary = FLAT[key]
		material.albedo_color = data["color"]
		material.roughness = float(data.get("roughness", 0.9))
		material.metallic = float(data.get("metallic", 0.0))
		if data.has("emission"):
			material.emission_enabled = true
			material.emission = data["emission"]
			material.emission_energy_multiplier = float(data.get("emission_energy", 1.0))
		return material
	if not TEXTURED.has(key):
		material.albedo_color = Color(0.7, 0.6, 0.6)
		return material
	var data: Dictionary = TEXTURED[key]
	# The road and the pavement are close to real reflectance, which reads
	# almost black under the ACES grade. The tint lifts them to the look.
	if data.has("tint"):
		material.albedo_color = data["tint"]
	var albedo := _load_albedo(data)
	if albedo != null:
		material.albedo_texture = albedo
	var normal := _load_normal(data)
	if normal != null:
		material.normal_enabled = true
		material.normal_texture = normal
		material.normal_scale = 1.0
	# The natural sets ship one ORM map: R ambient occlusion, G roughness,
	# B metal. One texture drives two channels, so roofs, roads, rocks and
	# grass get both a roughness map and contact AO for one sample.
	var orm := _load_orm(data)
	if orm != null:
		material.roughness_texture = orm
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		material.ao_enabled = true
		material.ao_texture = orm
		material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		material.ao_light_affect = 0.25
	if bool(data.get("alpha", false)):
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.42
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_texture_force_srgb = true
	return material


func _dir(data: Dictionary) -> String:
	if data.has("file"):
		return WORLD_DIR
	return "res://assets/textures/%s/" % data["set"]


func _load_albedo(data: Dictionary) -> Texture2D:
	if data.has("file"):
		var path := "%s%s.%s" % [_dir(data), data["file"], data.get("ext", "png")]
		if not ResourceLoader.exists(path):
			return null
		return load(path) as Texture2D
	return load("%s%s_albedo_1k.jpg" % [_dir(data), data["set"]]) as Texture2D


func _load_orm(data: Dictionary) -> Texture2D:
	if data.has("file"):
		# The facade and prop sets have no ORM map.
		return null
	var path := "%s%s_orm_1k.jpg" % [_dir(data), data["set"]]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _load_normal(data: Dictionary) -> Texture2D:
	var path := (
		"%s%s_normal.%s" % [_dir(data), data["file"], data.get("ext", "png")]
		if data.has("file")
		else "%s%s_normal_1k.jpg" % [_dir(data), data["set"]]
	)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
