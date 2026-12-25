class_name ModularCharacter
extends Node3D
## One person made of a body and separate clothing meshes on one skeleton.
##
## The body, the hair, the second head and every garment are separate GLBs.
## Each is fitted to the same MPFB skeleton by `tools/blender/build_wardrobe.py`,
## so all of them share one [Skeleton3D] here: a garment mesh is moved under the
## body and its `skeleton` path is pointed at that one skeleton. Bone names and
## bind poses match, so the skin resolves.
##
## Covered skin is hidden by the body shader, not by a second body: the body
## mesh carries a region vertex colour and `body_mask.gdshader` discards the
## covered regions through an instance uniform.
##
## This node builds itself from a profile dictionary. It does not animate; a
## [CharacterAnimator] is added by the menu, the player or an NPC on top.

signal built

const BODY_DIR: String = "res://assets/characters/wardrobe/"
const CATALOG := preload("res://resources/wardrobe_catalog.tres")
## Region bit per coverage name. Bit 0 (head) is only cleared by a head variant.
const REGION_BITS: Dictionary = {
	"torso": 1 << 1,
	"arms": 1 << 2,
	"thighs": 1 << 3,
	"calves": 1 << 4,
}
const ALL_REGIONS: int = 31

## Loaded GLB scenes, shared by every body. A crowd of 47 would otherwise ask
## the loader for the same dozen files 47 times.
static var _scenes: Dictionary = {}
## One skin material per skin texture. The tint and the mask are instance
## uniforms, so people with different skin tones still share one material.
static var _body_materials: Dictionary = {}
## One hair material per colour index, shared by every person with that hair.
static var _hair_materials: Dictionary = {}

## The one skeleton every mesh follows.
var skeleton: Skeleton3D
## The body skin mesh; its material is the shared skin shader.
var body_mesh: MeshInstance3D
## One entry per attached piece: `{"node", "slot", "item"}`.
var pieces: Array[Dictionary] = []
## Coverage bits the body shader hides.
var covered_mask: int = 0
## True when the clothes use the shared crowd material instead of own ones.
var crowd: bool = false
var low_detail: bool = false
var _body_material: ShaderMaterial
var _body_texture: Texture2D
## Every mesh of the body GLB: the skin plus the eyes, brows and lashes.
var _body_parts: Array[MeshInstance3D] = []


## Builds the whole look. [param high] picks the menu mesh, [param is_crowd]
## uses the atlas cloth material so a street shares one material.
func build(
	profile: Dictionary, high: bool = false, is_crowd: bool = false, use_lod1: bool = false
) -> bool:
	clear()
	crowd = is_crowd
	low_detail = use_lod1
	# A screen or an NPC may hand in a damaged profile; repair it first so a
	# bad id can never load a missing file or leave the body bare.
	var safe: Dictionary = ProfileStore.validated(profile)
	var gender := str(safe.get("gender", "male"))
	var body := str(safe.get("body", "athletic"))
	var path := "%sbody_%s_%s_%s.glb" % [BODY_DIR, gender, body, "high" if high else "game"]
	var packed := _scene(path)
	if packed == null:
		push_warning("ModularCharacter: missing body %s" % path)
		return false
	var scene := packed.instantiate()
	scene.name = "Body"
	add_child(scene)
	skeleton = _find_skeleton(scene)
	if skeleton == null:
		push_warning("ModularCharacter: body %s has no skeleton" % path)
		return false
	body_mesh = _find_body_mesh(scene)
	if body_mesh != null:
		# Read the skin texture before the override hides the GLB material.
		_body_texture = _skin_texture_of(body_mesh)
		_apply_body_material(safe)
	_body_parts = _mesh_parts(scene)
	_attach_head(safe, gender)
	_attach_hair(safe, gender)
	if not _attach_outfit(safe):
		return false
	_update_body_mask()
	built.emit()
	return true


## Removes every child and the skeleton reference.
func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	pieces.clear()
	body_parts_clear()
	body_mesh = null
	_body_texture = null
	skeleton = null
	covered_mask = 0


## Empties the body mesh list. Kept as a call so [method clear] stays short.
func body_parts_clear() -> void:
	_body_parts.clear()


## All garment mesh nodes, for the tests and for the stats.
func garment_nodes() -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	for piece: Dictionary in pieces:
		nodes.append(piece["node"] as MeshInstance3D)
	return nodes


## True when every attached mesh points at [member skeleton].
func shares_one_skeleton() -> bool:
	if skeleton == null:
		return false
	for node: MeshInstance3D in garment_nodes():
		if node.skeleton != node.get_path_to(skeleton):
			return false
	return true


func _attach_outfit(profile: Dictionary) -> bool:
	var female := str(profile.get("gender", "male")) == "female"
	var outfit: Dictionary = profile.get("outfit", {})
	var slots: Array[String] = ["underwear", "top", "bottom", "outfit", "feet"]
	var worn := false
	var crowd_parts: Array[Dictionary] = []
	for slot: String in slots:
		var entry: Dictionary = outfit.get(slot, {}) if outfit.get(slot) is Dictionary else {}
		var id := str(entry.get("id", ""))
		if id.is_empty():
			continue
		var item := CATALOG.resolve(id, slot, female)
		var mesh_path := item.mesh_for(female) if item != null else ""
		if item == null or mesh_path.is_empty():
			continue
		if low_detail:
			# Every garment has a `<name>_lod1.glb` next to its LOD0 file.
			mesh_path = mesh_path.replace(".glb", "_lod1.glb")
		var node := attach(mesh_path, slot)
		if node == null:
			continue
		var colour := item.colour(int(entry.get("colour", 0)))
		var pattern := item.pattern(int(entry.get("pattern", 0)))
		for cover: String in item.covers:
			covered_mask |= int(REGION_BITS.get(cover, 0))
		if crowd:
			# Baked into one mesh after the loop. The crowd shader reads the
			# tint and the tile from the vertex data, so the people can share
			# one draw call.
			(
				crowd_parts
				. append(
					{
						"node": node,
						"colour": colour,
						"tile": ClothMaterial.tile_for(item.fabric),
						"pattern": mini(int(ClothMaterial.PATTERNS.get(pattern, 0)), 3),
					}
				)
			)
		else:
			node.material_override = ClothMaterial.material(item.fabric, colour, pattern)
			pieces.append({"node": node, "slot": slot, "item": item})
		worn = true
	if crowd and not crowd_parts.is_empty():
		_finish_crowd(crowd_parts)
	return worn


## Merges the garments of a crowd person into one mesh. If the merge cannot
## run, the separate pieces keep the shared atlas material instead, so the
## person is never left half dressed or without a material.
func _finish_crowd(parts: Array[Dictionary]) -> void:
	var merged: MeshInstance3D = null
	if parts.size() > 1:
		merged = CrowdMerge.merge(parts)
	if merged != null:
		add_child(merged)
		merged.skeleton = merged.get_path_to(skeleton)
		for part: Dictionary in parts:
			var node := part["node"] as MeshInstance3D
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.queue_free()
		pieces.append({"node": merged, "slot": "crowd", "item": null})
		return
	for part: Dictionary in parts:
		var node := part["node"] as MeshInstance3D
		node.material_override = ClothMaterial.atlas_material()
		node.set_instance_shader_parameter("tile", int(part["tile"]))
		node.set_instance_shader_parameter("tint", part["colour"])
		node.set_instance_shader_parameter("pattern", int(part["pattern"]))
		var colour: Color = part["colour"]
		node.set_instance_shader_parameter(
			"pattern_color", colour.lerp(Color.WHITE, 0.35).darkened(0.15)
		)
		pieces.append({"node": node, "slot": "crowd", "item": null})


## Loads one GLB, moves its mesh under this node and points it at the shared
## skeleton. The GLB's own skeleton is thrown away.
func attach(path: String, piece_name: String) -> MeshInstance3D:
	var packed := _scene(path)
	if packed == null:
		push_warning("ModularCharacter: missing piece %s" % piece_name)
		return null
	var scene := packed.instantiate()
	add_child(scene)
	var mesh := _find_mesh(scene)
	if mesh == null:
		remove_child(scene)
		scene.queue_free()
		return null
	mesh.get_parent().remove_child(mesh)
	remove_child(scene)
	scene.queue_free()
	mesh.name = "Piece_" + piece_name
	add_child(mesh)
	mesh.transform = Transform3D.IDENTITY
	mesh.skeleton = mesh.get_path_to(skeleton)
	mesh.visible = true
	return mesh


func _apply_body_material(profile: Dictionary) -> void:
	_body_material = shared_body_material(_body_texture)
	body_mesh.material_override = _body_material
	_apply_skin(body_mesh, profile, ALL_REGIONS)


## One skin material per skin texture, shared by every body that uses it. The
## tint and the visible mask are instance uniforms, so the renderer batches
## people with different skin tones.
static func shared_body_material(texture: Texture2D) -> ShaderMaterial:
	var key := "" if texture == null else texture.resource_path
	if _body_materials.has(key):
		return _body_materials[key] as ShaderMaterial
	var material := ClothMaterial.body_material().duplicate() as ShaderMaterial
	material.set_shader_parameter("albedo_texture", texture)
	_body_materials[key] = material
	return material


## Sets the per-person tint and visible regions on one skin mesh.
func _apply_skin(node: MeshInstance3D, profile: Dictionary, mask: int) -> void:
	var tint_index := clampi(
		int(profile.get("skin_tone", 0)), 0, ProfileStore.SKIN_TINTS.size() - 1
	)
	node.set_instance_shader_parameter("skin_tint", ProfileStore.SKIN_TINTS[tint_index])
	node.set_instance_shader_parameter("visible_mask", mask)


## The albedo texture of the GLB material of [param node]. Read it before a
## material override is set: after that the GLB material is no longer active.
func _skin_texture_of(node: MeshInstance3D) -> Texture2D:
	var source := node.get_active_material(0) as StandardMaterial3D
	return source.albedo_texture if source != null else null


func _attach_head(profile: Dictionary, gender: String) -> void:
	if int(profile.get("head", 0)) == 0:
		return
	var node := attach("%shead_%s_b.glb" % [BODY_DIR, gender], "head")
	if node == null:
		return
	# The B head has its own face and its own diffuse map in the same atlas
	# layout. It must sample that map, not the body skin of the first head.
	node.material_override = shared_body_material(_skin_texture_of(node))
	_apply_skin(node, profile, ALL_REGIONS)
	covered_mask |= 1 << 0
	pieces.append({"node": node, "slot": "head", "item": null})
	_hide_body_face()


## The body GLB carries the eyes, brows and lashes as their own meshes. The B
## head brings its own face, so those must not stay on top of it.
func _hide_body_face() -> void:
	for part: MeshInstance3D in _body_parts:
		if part != body_mesh:
			part.visible = false


func _attach_hair(profile: Dictionary, gender: String) -> void:
	var style := str(profile.get("hair_style", "short01"))
	if not ProfileStore.HAIR_STYLES.has(style):
		style = "short01"
	var node := attach("%shair_%s_%s.glb" % [BODY_DIR, gender, style], "hair")
	if node == null:
		return
	var colour_index := clampi(
		int(profile.get("hair_colour", 0)), 0, ProfileStore.HAIR_COLOURS.size() - 1
	)
	node.material_override = shared_hair_material(colour_index)
	pieces.append({"node": node, "slot": "hair", "item": null})


## One hair material per colour, shared by every person with that hair.
static func shared_hair_material(colour_index: int) -> StandardMaterial3D:
	if _hair_materials.has(colour_index):
		return _hair_materials[colour_index] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = ProfileStore.HAIR_COLOURS[colour_index]
	material.roughness = 0.9
	material.metallic = 0.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_hair_materials[colour_index] = material
	return material


func _update_body_mask() -> void:
	if body_mesh == null:
		return
	var visible := ALL_REGIONS & ~covered_mask
	body_mesh.set_instance_shader_parameter("visible_mask", visible)


func _scene(path: String) -> PackedScene:
	if _scenes.has(path):
		return _scenes[path] as PackedScene
	var packed := load(path) as PackedScene
	if packed != null:
		_scenes[path] = packed
	return packed


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


## The body is the skinned mesh that carries the region colour array.
func _find_body_mesh(node: Node) -> MeshInstance3D:
	var fallback: MeshInstance3D = null
	for child: Node in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var mesh := (child as MeshInstance3D).mesh
			if fallback == null:
				fallback = child as MeshInstance3D
			if mesh.get_surface_count() > 0:
				var arrays := mesh.surface_get_arrays(0)
				if arrays[Mesh.ARRAY_COLOR] != null and arrays[Mesh.ARRAY_COLOR].size() > 0:
					return child as MeshInstance3D
		var found := _find_body_mesh(child)
		if found != null:
			return found
	return fallback


## Every rendered mesh of the body GLB, in tree order.
func _mesh_parts(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	_push_meshes(node, out)
	return out


func _push_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_push_meshes(child, out)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child: Node in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
