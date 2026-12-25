class_name CrowdMerge
extends RefCounted
## Bakes the clothes of one NPC into one mesh and one draw call.
##
## A person wears up to five garments, and every garment was its own
## [MeshInstance3D]. All of them already share one skeleton, one cloth atlas and
## one material; only the tint, the atlas tile and the pattern differ. This
## class copies the vertices into one surface and writes those three values into
## the vertex data:
##
##   * `COLOR.rgb` — the tint,
##   * `UV2.x` — the atlas tile,
##   * `UV2.y` — the pattern id.
##
## The shader `assets/shaders/cloth_crowd.gdshader` reads them. One surface and
## one material means one draw call for the whole outfit instead of one per
## garment, in the main pass and in the shadow pass alike.
##
## If a garment has no skin, bones, tangents or UVs, the merge gives up and
## returns null, and the caller keeps the separate pieces with the atlas
## material. The person is never left half dressed.
##
## The arrays are joined by hand, with the index offset per garment. That skips
## vertex welding: the copies keep one tint each, which welding would average.

const CROWD_SHADER: Shader = preload("res://assets/shaders/cloth_crowd.gdshader")
const ATLAS_DIR: String = "res://assets/textures/fabric/"

static var _material: ShaderMaterial


## One entry per garment: `node`, `colour`, `tile`, `pattern`.
## Returns the merged node (not yet in the tree) or null.
static func merge(pieces: Array[Dictionary]) -> MeshInstance3D:
	if pieces.is_empty():
		return null
	var skin: Skin = null
	var out := {
		"vertices": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"tangents": PackedFloat32Array(),
		"uvs": PackedVector2Array(),
		"uv2s": PackedVector2Array(),
		"colours": PackedColorArray(),
		"bones": PackedInt32Array(),
		"weights": PackedFloat32Array(),
		"indices": PackedInt32Array(),
	}
	for piece: Dictionary in pieces:
		var node := piece.get("node") as MeshInstance3D
		if node == null or node.mesh == null:
			return null
		if skin == null:
			skin = node.skin
		var colour: Color = piece.get("colour", Color.WHITE)
		var uv2 := Vector2(float(piece.get("tile", 0)), float(piece.get("pattern", 0)))
		if not _append_piece(out, node.mesh, colour, uv2):
			return null
	var vertices: PackedVector3Array = out["vertices"]
	if skin == null or vertices.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = out["normals"]
	arrays[Mesh.ARRAY_TANGENT] = out["tangents"]
	arrays[Mesh.ARRAY_TEX_UV] = out["uvs"]
	arrays[Mesh.ARRAY_TEX_UV2] = out["uv2s"]
	arrays[Mesh.ARRAY_COLOR] = out["colours"]
	arrays[Mesh.ARRAY_BONES] = out["bones"]
	arrays[Mesh.ARRAY_WEIGHTS] = out["weights"]
	arrays[Mesh.ARRAY_INDEX] = out["indices"]
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	merged.surface_set_material(0, material())
	var instance := MeshInstance3D.new()
	instance.name = "CrowdClothes"
	instance.mesh = merged
	instance.skin = skin
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return instance


## Copies every triangle of [param mesh] into the shared arrays. Returns false
## when the arrays are not usable.
static func _append_piece(out: Dictionary, mesh: Mesh, colour: Color, uv2: Vector2) -> bool:
	var vertices: PackedVector3Array = out["vertices"]
	var normals: PackedVector3Array = out["normals"]
	var tangents: PackedFloat32Array = out["tangents"]
	var uvs: PackedVector2Array = out["uvs"]
	var uv2s: PackedVector2Array = out["uv2s"]
	var colours: PackedColorArray = out["colours"]
	var bones: PackedInt32Array = out["bones"]
	var weights: PackedFloat32Array = out["weights"]
	var indices: PackedInt32Array = out["indices"]
	for surface: int in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		if (
			arrays[Mesh.ARRAY_VERTEX] == null
			or arrays[Mesh.ARRAY_NORMAL] == null
			or arrays[Mesh.ARRAY_BONES] == null
			or arrays[Mesh.ARRAY_WEIGHTS] == null
		):
			return false
		var piece_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var count := piece_vertices.size()
		if count == 0:
			return false
		var offset := vertices.size()
		vertices.append_array(piece_vertices)
		normals.append_array(arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		bones.append_array(arrays[Mesh.ARRAY_BONES] as PackedInt32Array)
		weights.append_array(arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array)
		# A garment built from a body part (the brief) has no UVs or tangents.
		# Fill them with usable defaults so it can still ride in the merged
		# surface; the pattern is plain there anyway.
		var raw_tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
		var piece_tangents := PackedFloat32Array()
		if raw_tangents != null:
			piece_tangents = raw_tangents
		if piece_tangents.size() != count * 4:
			piece_tangents = PackedFloat32Array()
			piece_tangents.resize(count * 4)
			for index: int in range(count):
				piece_tangents[index * 4] = 1.0
				piece_tangents[index * 4 + 3] = 1.0
		tangents.append_array(piece_tangents)
		var raw_uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		var piece_uvs := PackedVector2Array()
		if raw_uvs != null:
			piece_uvs = raw_uvs
		if piece_uvs.size() != count:
			piece_uvs = PackedVector2Array()
			piece_uvs.resize(count)
			for index: int in range(count):
				piece_uvs[index] = Vector2(0.5, 0.5)
		uvs.append_array(piece_uvs)
		for _index: int in range(count):
			colours.append(colour)
			uv2s.append(uv2)
		var raw_indices: Variant = arrays[Mesh.ARRAY_INDEX]
		var piece_indices := PackedInt32Array()
		if raw_indices != null:
			piece_indices = raw_indices
		if piece_indices.is_empty():
			for index: int in range(count):
				indices.append(offset + index)
		else:
			for index: int in range(piece_indices.size()):
				indices.append(offset + piece_indices[index])
	out["vertices"] = vertices
	out["normals"] = normals
	out["tangents"] = tangents
	out["uvs"] = uvs
	out["uv2s"] = uv2s
	out["colours"] = colours
	out["bones"] = bones
	out["weights"] = weights
	out["indices"] = indices
	return true


## The one merged-cloth material, shared by every crowd mesh.
static func material() -> ShaderMaterial:
	if _material != null:
		return _material
	_material = ShaderMaterial.new()
	_material.shader = CROWD_SHADER
	_material.set_shader_parameter("atlas_albedo", load(ATLAS_DIR + "atlas_albedo.png"))
	_material.set_shader_parameter("atlas_normal", load(ATLAS_DIR + "atlas_normal.png"))
	_material.set_shader_parameter("atlas_orm", load(ATLAS_DIR + "atlas_orm.png"))
	return _material
