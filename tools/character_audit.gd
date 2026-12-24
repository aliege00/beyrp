extends Node3D
## Audits a character GLB before it goes on screen.
##
## It lists every MeshInstance3D of the imported scene, its triangle count, its
## world AABB and its skin, then compares the rest AABB with a posed AABB. A
## posed box much bigger than the rest box means the skin and the skeleton do
## not agree, and the body will look torn.
##
##     godot --headless --path . tools/character_audit.tscn -- <model.glb> [report.md]

const DEFAULT_MODEL: String = "res://assets/characters/hero/hero_high.glb"
const POSE_ANGLE: float = 0.9
const EXPLODE_LIMIT: float = 2.0

var _lines: Array[String] = []


func _ready() -> void:
	var model_path := DEFAULT_MODEL
	var report_path := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		model_path = args[0]
	if args.size() > 1:
		report_path = args[1]
	_audit(model_path)
	var text := "\n".join(_lines)
	print(text)
	if not report_path.is_empty():
		DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		if file != null:
			file.store_string(text + "\n")
	get_tree().quit(0)


func _audit(model_path: String) -> void:
	_log("# Character audit: %s" % model_path.get_file())
	if not ResourceLoader.exists(model_path):
		_log("FAIL: the file is not imported")
		return
	var packed := load(model_path) as PackedScene
	var root := packed.instantiate()
	add_child(root)
	_log("")
	_log("## Scene tree")
	_dump_tree(root, 0)
	_log("")
	_log("## Mesh instances")
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	var total := 0
	for instance: MeshInstance3D in meshes:
		total += _report_mesh(instance)
	_log("")
	_log("Total triangles: %d in %d mesh instances" % [total, meshes.size()])
	_log("")
	_log("## Skin check")
	_report_skin(root)
	_log("")
	_log("## Rest against posed AABB")
	_report_poses(meshes)


func _dump_tree(node: Node, depth: int) -> void:
	var extra := ""
	if node is Node3D:
		var node3d := node as Node3D
		extra = " pos=%s scale=%s" % [node3d.position, node3d.scale]
	if node is MeshInstance3D:
		extra += " mesh=%s" % (node as MeshInstance3D).mesh
	_log("%s%s (%s)%s" % ["  ".repeat(depth), node.name, node.get_class(), extra])
	for child: Node in node.get_children():
		_dump_tree(child, depth + 1)


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)


func _report_mesh(instance: MeshInstance3D) -> int:
	var mesh := instance.mesh
	var triangles := 0
	var surfaces := 0
	var blend_shapes: Array[String] = []
	if mesh != null:
		surfaces = mesh.get_surface_count()
		for surface: int in range(surfaces):
			var arrays := mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.size() > 0:
				triangles += indices.size() / 3
			else:
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				triangles += vertices.size() / 3
		for shape: int in range(mesh.get_blend_shape_count()):
			blend_shapes.append(mesh.get_blend_shape_name(shape))
	var box := instance.global_transform * instance.get_aabb()
	_log(
		(
			"- %s | visible=%s | surfaces=%d | tris=%d | AABB pos=%s size=%s | skin=%s | shapes=%s"
			% [
				instance.name,
				instance.visible,
				surfaces,
				triangles,
				box.position.snappedf(0.001),
				box.size.snappedf(0.001),
				instance.skin != null,
				blend_shapes,
			]
		)
	)
	return triangles


func _report_skin(root: Node) -> void:
	var skeleton := _find_skeleton(root)
	if skeleton == null:
		_log("FAIL: no Skeleton3D in the scene")
		return
	_log("Skeleton: %s, %d bones" % [skeleton.name, skeleton.get_bone_count()])
	var names: Array[String] = []
	for index: int in range(skeleton.get_bone_count()):
		names.append(skeleton.get_bone_name(index))
	_log("Bones: %s" % ", ".join(names))


func _report_poses(meshes: Array[MeshInstance3D]) -> void:
	var skeleton := _find_skeleton(self)
	if skeleton == null:
		_log("FAIL: no skeleton, the pose check needs one")
		return
	for instance: MeshInstance3D in meshes:
		if instance.skin == null:
			_log("WARNING: %s has no skin, it will not follow the bones" % instance.name)
	var rest := _skinned_box(meshes)
	_log("Rest skinned AABB size: %s" % rest.size.snappedf(0.001))
	for index: int in range(skeleton.get_bone_count()):
		var rest_pose := skeleton.get_bone_rest(index)
		skeleton.set_bone_pose_rotation(
			index, rest_pose.basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, POSE_ANGLE)
		)
	skeleton.force_update_all_bone_transforms()
	var posed := _skinned_box(meshes)
	_log("Posed skinned AABB size: %s" % posed.size.snappedf(0.001))
	var ratio := posed.size.length() / maxf(rest.size.length(), 0.0001)
	_log("Posed / rest diagonal ratio: %.2f (limit %.2f)" % [ratio, EXPLODE_LIMIT])
	_log(
		(
			"RESULT: %s"
			% ("FAIL - the skin and the skeleton disagree" if ratio > EXPLODE_LIMIT else "PASS")
		)
	)


## Walks the skin itself, not just the mesh box: a bind pose that does not
## match the skeleton moves vertices far away and the box grows.
func _skinned_box(meshes: Array[MeshInstance3D]) -> AABB:
	var out := AABB()
	var first := true
	for instance: MeshInstance3D in meshes:
		if instance.mesh == null:
			continue
		if instance.skin == null:
			var plain := instance.global_transform * instance.get_aabb()
			out = plain if first else out.merge(plain)
			first = false
			continue
		var skeleton := _find_skeleton(self)
		if skeleton == null:
			continue
		var innate: Transform3D = (
			skeleton.global_transform.affine_inverse() * instance.global_transform
		)
		var skin := instance.skin
		for surface: int in range(instance.mesh.get_surface_count()):
			var arrays := instance.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if bones.size() < vertices.size() * 4:
				continue
			for index: int in range(vertices.size()):
				var point: Vector3 = innate * vertices[index]
				var moved := Vector3.ZERO
				for slot: int in range(4):
					var bind := bones[index * 4 + slot]
					var weight := weights[index * 4 + slot]
					if weight <= 0.0 or bind < 0 or bind >= skin.get_bind_count():
						continue
					var bone: int = skin.get_bind_bone(bind)
					if bone < 0:
						bone = skeleton.find_bone(skin.get_bind_name(bind))
					if bone < 0:
						continue
					var bone_xform: Transform3D = (
						skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bind)
					)
					moved += weight * (bone_xform * point)
				var world: Vector3 = skeleton.global_transform * moved
				if first:
					out = AABB(world, Vector3.ZERO)
					first = false
				else:
					out = out.expand(world)
	return out


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _log(line: String) -> void:
	_lines.append(line)
