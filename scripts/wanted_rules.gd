class_name WantedRules
extends Resource
## Every number of the wanted system in one Inspector-editable place.
##
## [WantedSystem] reads these values only. Heat is a float from 0 to
## [member max_heat]; the star count comes from [member star_thresholds].

## Heat added per crime id. A witnessed crime uses the full value.
## "vehicle_theft": stealing any car. "ram_vehicle": hitting a car.
## "ram_police": hitting a police car. "hit_pedestrian": hitting a person.
@export var crime_points: Dictionary[String, float] = {
	"vehicle_theft": 22.0,
	"ram_vehicle": 18.0,
	"ram_police": 30.0,
	"hit_pedestrian": 26.0,
}
## Heat needed for each star. Five values = five stars.
@export
var star_thresholds: PackedFloat32Array = PackedFloat32Array([20.0, 40.0, 60.0, 80.0, 100.0])
## Heat multiplier when a witness saw the crime. 1.0 = full points.
@export var witnessed_multiplier: float = 1.0
## Heat share when nobody saw the crime. 0.35 = 35 percent of the points.
@export var unwitnessed_share: float = 0.35
## Seconds in which the same crime counts only once (double-count lock).
@export var duplicate_cooldown_seconds: float = 0.65
## Seconds without police sight before heat starts to fall.
@export var decay_delay_seconds: float = 5.0
## Heat lost per second after that delay, at one star.
@export var decay_per_second: float = 4.0
## Extra heat lost per second for each star above one.
@export var decay_per_star: float = 1.5
## Heat never goes above this value.
@export var max_heat: float = 100.0


## Heat for one crime, after the witness share. 0.0 for an unknown id.
func points_for(crime: String, witnessed: bool) -> float:
	if not crime_points.has(crime):
		return 0.0
	var base: float = crime_points[crime]
	return base * (witnessed_multiplier if witnessed else unwitnessed_share)


## Number of stars for [param heat]. 0 heat is always 0 stars.
func stars_for(heat: float) -> int:
	var count := 0
	for threshold: float in star_thresholds:
		if heat >= threshold:
			count += 1
	return count


## Heat at the bottom of [param level] stars, clamped to the star range.
func heat_for_stars(level: int) -> float:
	var clamped := clampi(level, 0, star_thresholds.size())
	if clamped == 0:
		return 0.0
	return star_thresholds[clamped - 1]
