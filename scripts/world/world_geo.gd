class_name WorldGeo
extends RefCounted
## Batches boxes, quads and cylinders into one [ArrayMesh] per surface and
## chunk, so thousands of small pieces cost a few draw calls instead of a few
## thousand.
##
## UVs are world-projected: each surface gets one texture scale in metres and
## neighbouring boxes line up, which hides the box edges in a wall or a floor.
##
## The builder adds every piece through this object and calls [method commit]
## once at the end. A chunk is [constant CHUNK_METERS] wide; the chunks are
## separate meshes so the camera culls most of the map.

const CHUNK_METERS: float = 120.0


## One material inside one chunk. Plain data, so a partial surface is cheap.
class Surface:
	extends RefCounted
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	func add_triangle(
		a: Vector3,
		b: Vector3,
		c: Vector3,
		normal: Vector3,
		uva: Vector2,
		uvb: Vector2,
		uvc: Vector2
	) -> void:
		var base := vertices.size()
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		for _index: int in range(3):
			normals.append(normal)
		uvs.append(uva)
		uvs.append(uvb)
		uvs.append(uvc)
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)

	func add_quad(
		a: Vector3,
		b: Vector3,
		c: Vector3,
		d: Vector3,
		normal: Vector3,
		uva: Vector2,
		uvb: Vector2,
		uvc: Vector2,
		uvd: Vector2
	) -> void:
		var base := vertices.size()
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		vertices.append(d)
		for _index: int in range(4):
			normals.append(normal)
		uvs.append(uva)
		uvs.append(uvb)
		uvs.append(uvc)
		uvs.append(uvd)
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 3)

	func triangle_count() -> int:
		return indices.size() / 3


var materials: WorldMaterials
## Turned on by [code]tools/density_report.gd[/code] only: every box call is
## logged so the density report can count what stands in each map cell. Off in
## the game, so the build costs nothing extra.
var record_boxes: bool = false
var boxes: Array[Dictionary] = []
var _surfaces: Dictionary = {}
var _chunks: int = 0


func _init(shared_materials: WorldMaterials) -> void:
	materials = shared_materials


## Axis-aligned box, rotated around Y by [param yaw]. [param uv_meters] sets the
## texture repeat in metres.
func add_box(
	id: StringName, center: Vector3, size: Vector3, yaw: float = 0.0, uv_meters: float = 0.0
) -> void:
	if record_boxes:
		boxes.append({"id": id, "pos": center, "size": size})
	var scale_uv := uv_meters if uv_meters > 0.0 else materials.tile_meters(id)
	var basis := Basis(Vector3.UP, yaw)
	var half := size * 0.5
	var corners: Array[Vector3] = []
	for index: int in range(8):
		var local := Vector3(
			half.x if (index & 1) != 0 else -half.x,
			half.y if (index & 2) != 0 else -half.y,
			half.z if (index & 4) != 0 else -half.z
		)
		corners.append(center + basis * local)
	# Bottom, top, then the four sides. Godot keeps the face whose winding is
	# clockwise seen from outside, so the cross product of the triangle points
	# INTO the box and the supplied normal points OUT. Getting the order wrong
	# makes the face invisible from outside and shows the inside of the box
	# instead: the owner saw exactly that (missing walls, open roofs).
	_face(id, corners[0], corners[4], corners[5], corners[1], -basis.y, scale_uv)
	_face(id, corners[2], corners[3], corners[7], corners[6], basis.y, scale_uv)
	_face(id, corners[0], corners[1], corners[3], corners[2], -basis.z, scale_uv)
	_face(id, corners[4], corners[6], corners[7], corners[5], basis.z, scale_uv)
	_face(id, corners[0], corners[2], corners[6], corners[4], -basis.x, scale_uv)
	_face(id, corners[1], corners[5], corners[7], corners[3], basis.x, scale_uv)


## Flat rectangle on the ground plane. [param size] is (x, z).
##
## A floor longer than a chunk is cut into chunk-sized tiles, so one long road
## or promenade does not become one huge mesh that frustum culling can never
## drop. A single big quad is cheap; a big mesh full of triangles is not.
func add_floor(
	id: StringName, center: Vector3, size: Vector2, yaw: float = 0.0, uv_meters: float = 0.0
) -> void:
	var limit := CHUNK_METERS * 0.9
	if size.x > limit or size.y > limit:
		_split_floor(id, center, size, yaw, uv_meters, limit)
		return
	var scale_uv := uv_meters if uv_meters > 0.0 else materials.tile_meters(id)
	var basis := Basis(Vector3.UP, yaw)
	var half := Vector3(size.x * 0.5, 0.0, size.y * 0.5)
	var a := center + basis * Vector3(-half.x, 0.0, -half.z)
	var b := center + basis * Vector3(-half.x, 0.0, half.z)
	var c := center + basis * Vector3(half.x, 0.0, half.z)
	var d := center + basis * Vector3(half.x, 0.0, -half.z)
	# Reversed, so the winding faces up: a floor built the other way is culled
	# from the camera above and the road or the pavement disappears.
	_face(id, a, d, c, b, basis.y, scale_uv)


func _split_floor(
	id: StringName, center: Vector3, size: Vector2, yaw: float, uv_meters: float, limit: float
) -> void:
	var columns := maxi(1, ceili(size.x / limit))
	var rows := maxi(1, ceili(size.y / limit))
	var step := Vector2(size.x / float(columns), size.y / float(rows))
	var basis := Basis(Vector3.UP, yaw)
	for column: int in range(columns):
		for row: int in range(rows):
			var local := Vector3(
				(float(column) + 0.5) * step.x - size.x * 0.5,
				0.0,
				(float(row) + 0.5) * step.y - size.y * 0.5
			)
			add_floor(id, center + basis * local, step, yaw, uv_meters)


## Vertical wall from [param from] to [param to] on the ground, with a height.
func add_wall(
	id: StringName, from: Vector3, to: Vector3, height: float, uv_meters: float = 0.0
) -> void:
	var centre := (from + to) * 0.5 + Vector3.UP * height * 0.5
	var delta := to - from
	var length := delta.length()
	if length < 0.001:
		return
	var yaw := atan2(delta.x, delta.z)
	add_box(id, centre, Vector3(0.24, height, length), yaw, uv_meters)


## A cylinder standing on [param base]. [param sides] 6 to 12 is enough for a
## trunk or a lamp post.
func add_cylinder(
	id: StringName,
	base: Vector3,
	radius: float,
	height: float,
	sides: int = 8,
	top_radius: float = -1.0,
	uv_meters: float = 0.0
) -> void:
	var scale_uv := uv_meters if uv_meters > 0.0 else materials.tile_meters(id)
	var cap_radius := radius if top_radius < 0.0 else top_radius
	for index: int in range(sides):
		var a0 := TAU * float(index) / float(sides)
		var a1 := TAU * float(index + 1) / float(sides)
		var bottom_a := base + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var bottom_b := base + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var top_a := base + Vector3(cos(a0) * cap_radius, height, sin(a0) * cap_radius)
		var top_b := base + Vector3(cos(a1) * cap_radius, height, sin(a1) * cap_radius)
		var mid := (a0 + a1) * 0.5
		# The side normal leans with the wall: straight out on a cylinder, up
		# and out on a cone. A radial normal on a cone sits 70 degrees off the
		# face and shades it as if it caught no sun.
		var normal := (
			Vector3(cos(mid) * height, radius - cap_radius, sin(mid) * height).normalized()
		)
		var uv_normal := Vector3(cos(mid), 0.0, sin(mid))
		_face(id, bottom_a, bottom_b, top_b, top_a, normal, scale_uv, false, uv_normal)
	if cap_radius > 0.001:
		var top_centre := base + Vector3.UP * height
		for index: int in range(sides):
			var a0 := TAU * float(index) / float(sides)
			var a1 := TAU * float(index + 1) / float(sides)
			var pa := top_centre + Vector3(cos(a0) * cap_radius, 0.0, sin(a0) * cap_radius)
			var pb := top_centre + Vector3(cos(a1) * cap_radius, 0.0, sin(a1) * cap_radius)
			_face(id, top_centre, pa, pb, top_centre, Vector3.UP, scale_uv)


## A tapered cone standing on [param base]: tree crowns, roofs, umbrellas.
func add_cone(
	id: StringName,
	base: Vector3,
	radius: float,
	height: float,
	sides: int = 10,
	uv_meters: float = 0.0
) -> void:
	add_cylinder(id, base, radius, height, sides, 0.02, uv_meters)


## A single free quad, for signs, leaves and canvas awnings.
## The caller's corner order names the side the face must be seen from: the
## normal is `(b - a) x (c - a)`. Godot culls the side the cross product points
## away from, so the quad is stored in the reversed order to be visible from
## the normal side.
func add_quad(
	id: StringName, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv_meters: float = 0.0
) -> void:
	var scale_uv := uv_meters if uv_meters > 0.0 else materials.tile_meters(id)
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.000001:
		return
	normal = normal.normalized()
	_face(id, d, c, b, a, normal, scale_uv, true)


## A roof plane that has to face up.
##
## A gable roof is built from two quads whose corner order depends on the side
## of the ridge. One of the two then winds downhill, so its face points into the
## house and the camera sees straight through the roof: the house looks like an
## open box. The order is reversed here when the face would point down, so every
## roof is visible from above whatever the caller passes.
func add_roof_quad(
	id: StringName, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv_meters: float = 0.0
) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.000001:
		return
	if normal.y < 0.0:
		add_quad(id, d, c, b, a, uv_meters)
		return
	add_quad(id, a, b, c, d, uv_meters)


## A single free triangle, for roof gables.
func add_triangle(
	id: StringName, a: Vector3, b: Vector3, c: Vector3, uv_meters: float = 0.0
) -> void:
	var scale_uv := uv_meters if uv_meters > 0.0 else materials.tile_meters(id)
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.000001:
		return
	normal = normal.normalized()
	var scale := 1.0 / maxf(scale_uv, 0.1)
	var key := _key(id, (a + b + c) / 3.0)
	var surface: Surface = _surfaces.get(key)
	if surface == null:
		surface = Surface.new()
		_surfaces[key] = surface
	# Reversed for the same reason as [method add_quad].
	surface.add_triangle(
		a, c, b, normal, _uv(a, normal) * scale, _uv(c, normal) * scale, _uv(b, normal) * scale
	)


## Triangles in the batch so far, for the build report.
func triangle_count() -> int:
	var total := 0
	for surface: Surface in _surfaces.values():
		total += surface.triangle_count()
	return total


## Makes one [MeshInstance3D] per surface and chunk under [param parent].
func commit(parent: Node3D) -> int:
	var meshes := 0
	var keys := _surfaces.keys()
	keys.sort()
	for key: String in keys:
		var surface: Surface = _surfaces[key]
		if surface.indices.is_empty():
			continue
		var parts := key.split("|")
		var material_id := StringName(parts[0])
		var array_mesh := ArrayMesh.new()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface.vertices
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
		arrays[Mesh.ARRAY_INDEX] = surface.indices
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		array_mesh.surface_set_material(0, materials.get_material(material_id))
		var instance := MeshInstance3D.new()
		instance.name = "Batch_%s_%s" % [material_id, parts[1]]
		instance.mesh = array_mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(instance)
		meshes += 1
	_chunks = meshes
	_surfaces.clear()
	return meshes


## How many chunks the last [method commit] made. Read by the build report.
func mesh_count() -> int:
	return _chunks


func _face(
	id: StringName,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	normal: Vector3,
	uv_meters: float,
	free_quad: bool = false,
	uv_normal: Vector3 = Vector3.ZERO
) -> void:
	var key := _key(id, (a + b + c + d) * 0.25)
	var surface: Surface = _surfaces.get(key)
	if surface == null:
		surface = Surface.new()
		_surfaces[key] = surface
	var scale := 1.0 / maxf(uv_meters, 0.1)
	var projection := normal if uv_normal == Vector3.ZERO else uv_normal
	var uva := _uv(a, projection) * scale
	var uvb := _uv(b, projection) * scale
	var uvc := _uv(c, projection) * scale
	var uvd := _uv(d, projection) * scale
	if free_quad:
		surface.add_quad(a, b, c, d, normal, uva, uvb, uvc, uvd)
	else:
		surface.add_quad(a, b, c, d, normal, uva, uvb, uvc, uvd)


## Project a point onto the two axes that face [param normal], so a texture
## never stretches on a box side.
func _uv(point: Vector3, normal: Vector3) -> Vector2:
	if absf(normal.y) >= absf(normal.x) and absf(normal.y) >= absf(normal.z):
		return Vector2(point.x, point.z)
	if absf(normal.x) >= absf(normal.z):
		return Vector2(point.z, point.y)
	return Vector2(point.x, point.y)


func _key(id: StringName, center: Vector3) -> String:
	var chunk := Vector2i(floori(center.x / CHUNK_METERS), floori(center.z / CHUNK_METERS))
	return "%s|%d_%d" % [id, chunk.x, chunk.y]
