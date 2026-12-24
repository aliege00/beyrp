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
const WALKERS: Dictionary = {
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
func build(apartments: Array[Dictionary], density: float = 1.0) -> Dictionary:
	var counts := {"walkers": 0, "tenants": 0, "by_zone": {}}
	var seed_value := 5200
	for zone: StringName in [&"city", &"suburb", &"forest", &"beach"]:
		var routes := NpcRoutes.for_zone(zone)
		var per_route: Array = WALKERS[zone]
		var made := 0
		for index: int in range(mini(routes.size(), per_route.size())):
			var count: int = maxi(1, roundi(float(per_route[index]) * clampf(density, 0.1, 1.0)))
			for slot: int in range(count):
				seed_value += 7
				var points := _shifted_route(routes[index], float(slot) / float(count))
				var npc := _spawn(seed_value, zone, points, cull_distance)
				if npc == null:
					continue
				var start := int(points.size() * float(slot) / float(count))
				npc.position = points[clampi(start, 0, points.size() - 1)]
				made += 1
		counts["walkers"] = int(counts["walkers"]) + made
		counts["by_zone"][zone] = made
	counts["tenants"] = _tenants(apartments, density)
	return counts


func _tenants(apartments: Array[Dictionary], density: float) -> int:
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
			var npc := _spawn(seed_value, &"city", points, 45.0)
			if npc == null:
				continue
			npc.walk_speed = 0.65
			npc.position = points[person % 2]
			# Tenants are at home: casual clothes instead of a suit.
			made += 1
		index += TENANT_STRIDE
	return made


func _spawn(
	seed_value: int, zone: StringName, points: PackedVector3Array, cull: float
) -> NpcCharacter:
	if points.size() < 2:
		return null
	var npc := NpcCharacter.new()
	npc.name = "Npc_%s_%d" % [zone, seed_value]
	npc.cull_distance = cull
	add_child(npc)
	npc.setup(seed_value % NpcCharacter.MODELS.size(), zone, points, seed_value)
	npc.add_to_group("npc")
	characters.append(npc)
	return npc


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
