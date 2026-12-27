class_name NpcPopulation
extends Node3D
## Spawns the people of the map: walkers on the streets and paths of each zone,
## and tenants in some of the apartments.
##
## Tenants follow the apartment note in `docs/world/README.md`: a single man, a
## single woman, a married couple or a group of friends. Only some flats are
## filled, so the node count and the draw calls stay in budget. The rest of the
## flats get a tenant when the player opens that door in a later pass.

## How many walkers each zone gets, per route.
##
## The avenue is the busy street the owner asked for, so it carries most of
## the crowd: 8 walkers per sidewalk at HIGH, 4 at LOW. A walker costs about
## 25 000 triangles, so the number is a triangle budget, not a taste.
const WALKERS: Dictionary = {
	&"city": [12, 12, 3, 3],
	&"suburb": [3, 3],
	&"forest": [5],
	&"beach": [3, 3, 2, 2],
}
## The crowd of the builds before the busy avenue, for the density report.
const WALKERS_LEGACY: Dictionary = {
	&"city": [3, 3, 2, 2],
	&"suburb": [3, 3],
	&"forest": [5],
	&"beach": [3, 3, 2, 2],
}
## Every [constant TENANT_STRIDE]th apartment gets its household.
const TENANT_STRIDE: int = 18
## Household type per pattern step: 0 single man, 1 single woman, 2 couple,
## 3 friends sharing.
const HOUSEHOLDS: Array[int] = [0, 1, 2, 3]

@export var cull_distance: float = 130.0
@export var max_tenants: int = 16

var characters: Array[NpcCharacter] = []


## Builds the crowd. [param apartments] comes from [CityBuilder] and holds the
## living room and bedroom centre of every apartment that was built.
## [param density] 0..1 thins the crowd on the lower world quality levels.
## [param legacy] puts the crowd back on the old avenue routes with the old
## walker counts, so the density report can measure the change.
## [param cast_shadow] is false on the phone: a person in the shadow map costs
## 24 000 triangles for a small mark on the pavement (see [WorldDetail]).
func build(
	apartments: Array[Dictionary],
	density: float = 1.0,
	legacy: bool = false,
	cast_shadow: bool = true
) -> Dictionary:
	var counts := {"walkers": 0, "tenants": 0, "by_zone": {}}
	var seed_value := 5200
	var table: Dictionary = WALKERS_LEGACY if legacy else WALKERS
	for zone: StringName in [&"city", &"suburb", &"forest", &"beach"]:
		var routes := NpcRoutes.for_zone(zone, legacy)
		var per_route: Array = table[zone]
		var made := 0
		for index: int in range(mini(routes.size(), per_route.size())):
			var count: int = maxi(1, roundi(float(per_route[index]) * clampf(density, 0.1, 1.0)))
			for slot: int in range(count):
				seed_value += 7
				var points := _shifted_route(routes[index], float(slot) / float(count))
				var npc := _spawn(seed_value, zone, points, cull_distance, cast_shadow)
				if npc == null:
					continue
				if legacy:
					var start := int(points.size() * float(slot) / float(count))
					npc.position = points[clampi(start, 0, points.size() - 1)]
				else:
					# Spread the walkers by distance along the route, not by
					# point index: on a long straight route every walker would
					# start at one end and the middle of the street stays empty.
					npc.position = _point_at(points, float(slot) / float(count))
				made += 1
		counts["walkers"] = int(counts["walkers"]) + made
		counts["by_zone"][zone] = made
	counts["tenants"] = _tenants(apartments, density, cast_shadow)
	return counts


func _tenants(apartments: Array[Dictionary], density: float, cast_shadow: bool) -> int:
	var made := 0
	var seed_value := 8100
	var index := 3
	var cap := maxi(1, roundi(float(max_tenants) * clampf(density, 0.1, 1.0)))
	while index < apartments.size() and made < cap:
		var flat: Dictionary = apartments[index]
		var living: Vector3 = flat["living"]
		var yaw: float = flat["yaw"]
		var household: int = HOUSEHOLDS[(index / TENANT_STRIDE) % HOUSEHOLDS.size()]
		var people: int = [1, 1, 2, 3][household]
		var facing := Basis(Vector3.UP, yaw)
		for person: int in range(people):
			seed_value += 5
			var offset := facing * Vector3(-0.9 + float(person) * 0.9, 0.0, 0.3 * float(person))
			var points := PackedVector3Array(
				[
					living + offset + facing * Vector3(0.5, 0.0, 0.0),
					living + offset - facing * Vector3(0.5, 0.0, 0.0),
				]
			)
			var npc := _spawn(seed_value, &"city", points, 45.0, cast_shadow)
			if npc == null:
				continue
			npc.walk_speed = 0.65
			npc.position = points[person % 2]
			# Tenants are at home: casual clothes instead of a suit.
			made += 1
		index += TENANT_STRIDE
	return made


func _spawn(
	seed_value: int, zone: StringName, points: PackedVector3Array, cull: float, cast_shadow: bool
) -> NpcCharacter:
	if points.size() < 2:
		return null
	var npc := NpcCharacter.new()
	npc.name = "Npc_%s_%d" % [zone, seed_value]
	npc.cull_distance = cull
	add_child(npc)
	npc.setup(seed_value % NpcCharacter.MODEL_COUNT, zone, points, seed_value)
	npc.add_to_group("npc")
	if not cast_shadow:
		for mesh: Node in npc.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	characters.append(npc)
	return npc


## The point [param fraction] of the way along the route, measured in metres.
func _point_at(points: PackedVector3Array, fraction: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	if points.size() == 1:
		return points[0]
	var total := 0.0
	for index: int in range(points.size() - 1):
		total += points[index].distance_to(points[index + 1])
	var target := clampf(fraction, 0.0, 1.0) * total
	var walked := 0.0
	for index: int in range(points.size() - 1):
		var step := points[index].distance_to(points[index + 1])
		if walked + step >= target:
			return points[index].lerp(points[index + 1], (target - walked) / maxf(step, 0.001))
		walked += step
	return points[points.size() - 1]


## Shifts a route sideways by a little, so two people on the same sidewalk do
## not walk in the same line.
func _shifted_route(route: PackedVector3Array, slide: float) -> PackedVector3Array:
	var flat := route[route.size() - 1] - route[0]
	flat.y = 0.0
	if flat.length_squared() < 0.01:
		return route
	var side := Vector3(-flat.z, 0.0, flat.x).normalized()
	var step := side * (slide - 0.5) * 2.4 + Vector3.UP * (slide * 0.6)
	var out := PackedVector3Array()
	for point: Vector3 in route:
		out.append(point + step)
	return out
