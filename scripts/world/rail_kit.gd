class_name RailKit
extends RefCounted
## Shared railing so the building kit and the beach builder make the same one.


## Thin rail built from posts and two bars, from [param from] to [param to].
static func railing(geo: WorldGeo, from: Vector3, to: Vector3, height: float = 1.05) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.2:
		return
	var yaw := atan2(delta.x, delta.z)
	var direction := delta / length
	var posts := maxi(2, int(length / 1.8) + 1)
	for index: int in range(posts):
		var point := from + direction * (length * float(index) / float(posts - 1))
		geo.add_box("metal_dark", point + Vector3.UP * (height * 0.5), Vector3(0.06, height, 0.06))
	var centre := (from + to) * 0.5
	geo.add_box(
		"metal_dark", Vector3(centre.x, from.y + height, centre.z), Vector3(0.08, 0.06, length), yaw
	)
	geo.add_box(
		"metal_dark",
		Vector3(centre.x, from.y + height * 0.55, centre.z),
		Vector3(0.05, 0.04, length),
		yaw
	)
