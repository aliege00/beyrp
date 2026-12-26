class_name LookProfiles
extends RefCounted
## The five colour grades the owner asked for, plus the automatic pick by hour
## and by zone.
##
## A grade is not a LUT texture: it is the Environment adjustments, the fog
## tint and density, the ambient light and the exposure. That is the part Glow
## and Adjustments do on every renderer, Mobile included, so one grade looks
## the same on a phone and on the desktop. A LUT can be added later without
## changing the names.

const NAMES: Array[String] = [
	"Doğal", "Sıcak gün batımı", "Soğuk gece", "Gri-mavi şehir", "Canlı plaj"
]
const PROFILES: Array[Dictionary] = [
	{
		"ambient": Color(0.7, 0.74, 0.8),
		"fog": Color(0.76, 0.81, 0.85),
		"fog_density": 0.00035,
		"saturation": 1.05,
		"contrast": 1.02,
		"brightness": 1.0,
		"exposure": 1.0,
		"glow": 0.6,
	},
	{
		"ambient": Color(0.95, 0.7, 0.5),
		"fog": Color(0.95, 0.72, 0.52),
		"fog_density": 0.0005,
		"saturation": 1.15,
		"contrast": 1.05,
		"brightness": 1.02,
		"exposure": 1.05,
		"glow": 1.0,
	},
	{
		"ambient": Color(0.3, 0.38, 0.55),
		"fog": Color(0.2, 0.26, 0.36),
		"fog_density": 0.0007,
		"saturation": 0.85,
		"contrast": 1.12,
		"brightness": 0.92,
		"exposure": 0.9,
		"glow": 0.9,
	},
	{
		"ambient": Color(0.6, 0.66, 0.72),
		"fog": Color(0.66, 0.72, 0.78),
		"fog_density": 0.0004,
		"saturation": 0.72,
		"contrast": 1.2,
		"brightness": 0.98,
		"exposure": 1.0,
		"glow": 0.5,
	},
	{
		"ambient": Color(0.78, 0.85, 0.9),
		"fog": Color(0.8, 0.88, 0.95),
		"fog_density": 0.00025,
		"saturation": 1.28,
		"contrast": 1.08,
		"brightness": 1.04,
		"exposure": 1.08,
		"glow": 0.8,
	},
]


## A grade by index; an out of range index gives the natural grade.
static func profile(index: int) -> Dictionary:
	if index < 0 or index >= PROFILES.size():
		return PROFILES[0]
	return PROFILES[index]


static func name_of(index: int) -> String:
	if index < 0 or index >= NAMES.size():
		return NAMES[0]
	return NAMES[index]


## The grade that fits the hour and the zone, for the automatic setting.
## The sun sets around 19:00 and the night takes over after 21:00.
static func auto_index(hour: float, zone: StringName) -> int:
	if zone == &"beach":
		return 4
	if hour >= 21.0 or hour < 5.5:
		return 2
	if hour >= 16.5:
		return 1
	if zone == &"city":
		return 3
	return 0
