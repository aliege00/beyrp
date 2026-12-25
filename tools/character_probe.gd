extends SceneTree
## Measures the skinned position of the body, the hair and the clothes, the way
## the renderer builds them.
##
## Godot draws a skinned mesh as `bone_global_pose * bind_pose * vertex`. This
## tool does the same sum on the CPU, so a headless run can tell where the hair
## sits, where a shirt ends and where the body shader would cut, without a GPU.
## Height is Y: the glTF exporter writes Y-up.
##
##   godot --headless --path . -s tools/character_probe.gd

const DIR: String = "res://assets/characters/wardrobe/"


func _initialize() -> void:
	for body: String in ["male_athletic", "male_normal", "female_normal", "female_athletic"]:
		var gender := "female" if body.begins_with("female") else "male"
		var scene := _load("body_%s_game.glb" % body)
		if scene == null:
			print("MISSING body ", body)
			continue
		var skeleton := _skeleton(scene)
		var skin_mesh: MeshInstance3D = null
		for part: MeshInstance3D in _meshes(scene):
			if _has_region(part):
				skin_mesh = part
				break
		if skeleton == null or skin_mesh == null:
			print("BROKEN body ", body)
			continue
		var head_y := skeleton.get_bone_global_rest(skeleton.find_bone("head")).origin.y
		var box := _box(skin_mesh, skeleton)
		print(
			"BODY %s head_bone_y=%.3f body_y=%.3f..%.3f" % [body, head_y, box.position.y, box.end.y]
		)
		print(
			(
				"  torso_top_y=%.3f head_bottom_y=%.3f"
				% [_region_top(skin_mesh, skeleton, 1), _region_bottom(skin_mesh, skeleton, 0)]
			)
		)
		_hair_row("hair_%s_short01.glb" % gender, skeleton, head_y)
		_hair_row("tee_male.glb" if gender == "male" else "tee_female.glb", skeleton, head_y)
		scene.queue_free()


func _hair_row(name: String, skeleton: Skeleton3D, head_y: float) -> void:
	var scene := _load(name)
	if scene == null:
		print("  %s missing" % name)
		return
	var mesh := _mesh(scene)
	if mesh == null:
		return
	var box := _box(mesh, skeleton)
	print(
		(
			"  %-28s y %.3f..%.3f  top_minus_head=%.3f"
			% [name, box.position.y, box.end.y, box.end.y - head_y]
		)
	)
	scene.queue_free()


func _load(name: String) -> Node:
	if not ResourceLoader.exists(DIR + name):
		return null
	var packed := load(DIR + name) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	return scene


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	_walk(node, out)
	return out


func _walk(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_walk(child, out)


func _mesh(node: Node) -> MeshInstance3D:
	var found := _meshes(node)
	return found[0] if not found.is_empty() else null


func _skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _skeleton(child)
		if found != null:
			return found
	return null


func _has_region(mesh_instance: MeshInstance3D) -> bool:
	var mesh := mesh_instance.mesh
	if mesh.get_surface_count() == 0:
		return false
	var colours: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	return colours is PackedColorArray and (colours as PackedColorArray).size() > 0


## Every skinned vertex of [param mesh_instance], in the shared skeleton space.
## The game puts each piece at identity, so no extra mesh transform is used.
func _skinned(mesh_instance: MeshInstance3D, skeleton: Skeleton3D) -> PackedVector3Array:
	var mesh := mesh_instance.mesh
	var skin := mesh_instance.skin
	var out := PackedVector3Array()
	for surface: int in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if skin == null or bones.is_empty():
			out.append_array(vertices)
			continue
		var per_vertex := bones.size() / maxi(vertices.size(), 1)
		for index: int in range(vertices.size()):
			var source := vertices[index]
			var total := Vector3.ZERO
			for slot: int in range(per_vertex):
				var weight := weights[index * per_vertex + slot]
				if weight <= 0.0:
					continue
				var bone := bones[index * per_vertex + slot]
				if bone < 0 or bone >= skeleton.get_bone_count():
					continue
				total += (
					((skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(bone)) * source)
					* weight
				)
			out.append(total)
	return out


func _box(mesh_instance: MeshInstance3D, skeleton: Skeleton3D) -> AABB:
	var points := _skinned(mesh_instance, skeleton)
	if points.is_empty():
		return AABB()
	var box := AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		box = box.expand(point)
	return box


func _region_top(mesh_instance: MeshInstance3D, skeleton: Skeleton3D, region: int) -> float:
	return _region_edge(mesh_instance, skeleton, region, 1.0)


func _region_bottom(mesh_instance: MeshInstance3D, skeleton: Skeleton3D, region: int) -> float:
	return _region_edge(mesh_instance, skeleton, region, -1.0)


## Highest or lowest Y of the surface-0 vertices of one region. The body GLB
## puts the skin in surface 0, so the vertex order matches the colour array.
func _region_edge(
	mesh_instance: MeshInstance3D, skeleton: Skeleton3D, region: int, sign: float
) -> float:
	var colours: PackedColorArray = mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var points := _skinned(mesh_instance, skeleton)
	var edge := -1.0e9
	var found := false
	for index: int in range(mini(points.size(), colours.size())):
		if int(round(colours[index].r * 255.0)) != region:
			continue
		var height := points[index].y
		if not found:
			edge = height
			found = true
		elif sign > 0.0:
			edge = maxf(edge, height)
		else:
			edge = minf(edge, height)
	return edge
