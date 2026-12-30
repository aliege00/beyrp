extends Node
## Grid of every garment on every body it fits, one PNG per gender pair.
##
##   tools/char_grid.sh --out=docs/audit/after
##
## Rows are the catalog items in catalog order, columns are the four bodies
## (athletic and normal, male and female). A cell stays empty when the garment
## is not cut for that sex. Every cell is a real ModularCharacter in its own
## SubViewport, dressed with the same profile rules as the game, so the picture
## shows exactly the material and the skin mask the player sees.

const TILE := Vector2i(190, 250)
const BODIES: Array[Dictionary] = [
	{"gender": "male", "body": "athletic"},
	{"gender": "male", "body": "normal"},
	{"gender": "female", "body": "athletic"},
	{"gender": "female", "body": "normal"},
]
const SLOT_ORDER: Array[String] = ["underwear", "top", "bottom", "outfit", "feet"]

var _out: String = "docs/audit/shots"
var _catalog: WardrobeCatalog


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	_catalog = load("res://resources/wardrobe_catalog.tres") as WardrobeCatalog
	if _catalog == null:
		printerr("char_grid: no catalog")
		get_tree().quit(1)
		return
	var items: Array[WardrobeItem] = []
	for slot: String in SLOT_ORDER:
		for item: WardrobeItem in _catalog.items:
			if item.slot == slot:
				items.append(item)
	DirAccess.make_dir_recursive_absolute(_out)
	for pass_index: int in range(2):
		await _render_sheet(items, pass_index)
	get_tree().quit(0)


## [param pass_index] 0 is the male bodies, 1 the female bodies.
func _render_sheet(items: Array[WardrobeItem], pass_index: int) -> void:
	var columns := 2
	var image := Image.create(TILE.x * columns, TILE.y * items.size(), false, Image.FORMAT_RGBA8)
	image.fill(Color(0.22, 0.24, 0.27, 1.0))
	for row: int in range(items.size()):
		var item := items[row]
		for column: int in range(columns):
			var body := BODIES[pass_index * 2 + column]
			var female: bool = body["gender"] == "female"
			if not item.fits(female):
				continue
			var tile := await _render_tile(item, body)
			if tile != null:
				image.blit_rect(
					tile, Rect2i(Vector2i.ZERO, TILE), Vector2i(column * TILE.x, row * TILE.y)
				)
	var path := "%s/char_grid_%s.png" % [_out, "female" if pass_index == 1 else "male"]
	var error := image.save_png(path)
	print(
		(
			"char_grid: %s %s (%d items)"
			% [path, "ok" if error == OK else "error %d" % error, items.size()]
		)
	)


func _render_tile(item: WardrobeItem, body: Dictionary) -> Image:
	var viewport := SubViewport.new()
	viewport.size = TILE
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	add_child(viewport)
	var root := Node3D.new()
	viewport.add_child(root)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.2, 0.22, 0.25)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	environment.ambient_light_energy = 0.7
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	root.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 35.0, 0.0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 28.0
	camera.near = 0.1
	root.add_child(camera)
	camera.position = Vector3(0.75, 1.2, 3.4)
	camera.look_at_from_position(camera.position, Vector3(0.0, 0.92, 0.0), Vector3.UP)
	camera.current = true
	var character := ModularCharacter.new()
	root.add_child(character)
	var female: bool = body["gender"] == "female"
	var base := _catalog.defaults(female)
	var outfit := {}
	for slot: String in ["underwear", "top", "bottom", "feet"]:
		outfit[slot] = {"id": str(base.get(slot, "")), "colour": 0, "pattern": 0}
	outfit["outfit"] = {"id": "", "colour": 0, "pattern": 0}
	outfit[item.slot] = {"id": item.id, "colour": 1, "pattern": 1}
	var profile := ProfileStore.defaults()
	profile["gender"] = str(body["gender"])
	profile["body"] = body["body"]
	profile["outfit"] = outfit
	character.build(profile, false, false, false)
	var label := Label.new()
	label.text = item.id
	label.position = Vector2(4.0, 2.0)
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	viewport.add_child(label)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image != null:
		image.convert(Image.FORMAT_RGBA8)
	viewport.queue_free()
	await get_tree().process_frame
	return image
