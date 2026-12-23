class_name NpcOutfit
extends RefCounted
## What one NPC wears, and the small set of clothing pieces that go with it.
##
## The bodies in `assets/characters/` are bare, so every NPC gets a top and a
## bottom made here. A piece is a simple cylinder or cone that follows one bone
## of the skeleton: a sleeve follows the upper arm, a trouser leg follows the
## thigh. That keeps the clothing cheap and still moves with the walk cycle.
##
## The look follows the design note: city suits and casual wear, the most
## revealing everyday clothes in the detached houses, open outdoor clothes in
## the forest, and bikinis and shorts at the beach.

const TOP_SHIRT: int = 0
const TOP_TANK: int = 1
const TOP_JACKET: int = 2
const TOP_BIKINI: int = 3
const TOP_BLOUSE: int = 4

const BOTTOM_TROUSERS: int = 0
const BOTTOM_SHORTS: int = 1
const BOTTOM_SKIRT: int = 2
const BOTTOM_BIKINI: int = 3

const PALETTE: Dictionary = {
	"navy": Color(0.12, 0.16, 0.26),
	"charcoal": Color(0.15, 0.15, 0.16),
	"grey": Color(0.42, 0.44, 0.47),
	"white": Color(0.88, 0.88, 0.84),
	"cream": Color(0.86, 0.8, 0.68),
	"denim": Color(0.26, 0.34, 0.48),
	"black": Color(0.09, 0.09, 0.1),
	"red": Color(0.6, 0.16, 0.15),
	"teal": Color(0.1, 0.4, 0.42),
	"olive": Color(0.33, 0.36, 0.2),
	"sand": Color(0.75, 0.68, 0.55),
	"pink": Color(0.78, 0.45, 0.5),
	"yellow": Color(0.85, 0.72, 0.3),
	"blue": Color(0.2, 0.4, 0.68),
	"straw": Color(0.82, 0.74, 0.5),
}

static var _materials: Dictionary = {}

var female: bool = false
var top_kind: int = TOP_SHIRT
var bottom_kind: int = BOTTOM_SHORTS
var top_colour: Color = Color(0.7, 0.7, 0.7)
var bottom_colour: Color = Color(0.2, 0.2, 0.2)
var sleeves: bool = false
var hat: bool = false


## Outfit for one NPC in [param zone]. [param variant] picks a look, so a crowd
## is not one uniform.
static func pick(zone: StringName, variant: int, female_body: bool) -> NpcOutfit:
	var outfit := NpcOutfit.new()
	outfit.female = female_body
	match zone:
		&"suburb":
			_suburb(outfit, variant)
		&"forest":
			_forest(outfit, variant)
		&"beach":
			_beach(outfit, variant)
		_:
			_city(outfit, variant)
	return outfit


static func _city(outfit: NpcOutfit, variant: int) -> void:
	match variant % 4:
		0:
			outfit.top_kind = TOP_JACKET
			outfit.bottom_kind = BOTTOM_TROUSERS
			outfit.top_colour = PALETTE["navy"]
			outfit.bottom_colour = PALETTE["navy"]
			outfit.sleeves = true
		1:
			outfit.top_kind = TOP_BLOUSE if outfit.female else TOP_SHIRT
			outfit.bottom_kind = BOTTOM_SKIRT if outfit.female else BOTTOM_TROUSERS
			outfit.top_colour = PALETTE["white"]
			outfit.bottom_colour = PALETTE["charcoal"]
		2:
			outfit.top_kind = TOP_SHIRT
			outfit.bottom_kind = BOTTOM_TROUSERS
			outfit.top_colour = PALETTE["red"] if outfit.female else PALETTE["blue"]
			outfit.bottom_colour = PALETTE["denim"]
		_:
			outfit.top_kind = TOP_SHIRT
			outfit.bottom_kind = BOTTOM_SHORTS
			outfit.top_colour = PALETTE["teal"]
			outfit.bottom_colour = PALETTE["grey"]


static func _suburb(outfit: NpcOutfit, variant: int) -> void:
	outfit.top_kind = TOP_TANK if variant % 2 == 0 else TOP_SHIRT
	outfit.bottom_kind = BOTTOM_SHORTS
	outfit.top_colour = [PALETTE["white"], PALETTE["pink"], PALETTE["yellow"]][variant % 3]
	outfit.bottom_colour = [PALETTE["denim"], PALETTE["sand"], PALETTE["teal"]][variant % 3]


static func _forest(outfit: NpcOutfit, variant: int) -> void:
	outfit.top_kind = TOP_TANK
	outfit.bottom_kind = BOTTOM_SHORTS
	outfit.top_colour = [PALETTE["olive"], PALETTE["cream"], PALETTE["red"]][variant % 3]
	outfit.bottom_colour = [PALETTE["sand"], PALETTE["olive"], PALETTE["grey"]][variant % 3]
	outfit.hat = variant % 3 == 0


static func _beach(outfit: NpcOutfit, variant: int) -> void:
	if outfit.female:
		outfit.top_kind = TOP_BIKINI
		outfit.bottom_kind = BOTTOM_BIKINI
		outfit.top_colour = [PALETTE["red"], PALETTE["teal"], PALETTE["yellow"]][variant % 3]
		outfit.bottom_colour = outfit.top_colour
	else:
		outfit.top_kind = TOP_TANK if variant % 3 != 0 else TOP_SHIRT
		outfit.bottom_kind = BOTTOM_SHORTS
		outfit.top_colour = [PALETTE["white"], PALETTE["blue"], PALETTE["yellow"]][variant % 3]
		outfit.bottom_colour = [PALETTE["red"], PALETTE["denim"], PALETTE["teal"]][variant % 3]
	outfit.hat = variant % 2 == 0


## One material per colour, shared by every NPC.
static func fabric(colour: Color) -> StandardMaterial3D:
	var key := colour.to_html()
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.95
	material.metallic = 0.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_materials[key] = material
	return material


## Clothing pieces. Each piece names the bone it follows and the shape to draw.
func parts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match top_kind:
		TOP_TANK:
			out.append(_torso(&"spine", 0.2, 0.19, 0.42, top_colour, 0.7))
		TOP_JACKET:
			out.append(_torso(&"spine", 0.27, 0.23, 0.54, top_colour, 0.66))
			out.append(_limb(&"arm_l", 0.078, 0.06, 0.24, top_colour))
			out.append(_limb(&"arm_r", 0.078, 0.06, 0.24, top_colour))
		TOP_BLOUSE:
			out.append(_torso(&"spine", 0.24, 0.22, 0.48, top_colour, 0.68))
		TOP_BIKINI:
			out.append(_torso(&"spine", 0.205, 0.2, 0.17, top_colour, 0.72))
		_:
			out.append(_torso(&"spine", 0.25, 0.22, 0.48, top_colour, 0.68))
			if sleeves:
				out.append(_limb(&"arm_l", 0.075, 0.06, 0.2, top_colour))
				out.append(_limb(&"arm_r", 0.075, 0.06, 0.2, top_colour))
	match bottom_kind:
		BOTTOM_TROUSERS:
			out.append(_pelvis(&"pelvis", 0.23, 0.22, 0.24, bottom_colour, 0.75))
			out.append(_limb(&"leg_l", 0.115, 0.088, 0.47, bottom_colour))
			out.append(_limb(&"leg_r", 0.115, 0.088, 0.47, bottom_colour))
		BOTTOM_SKIRT:
			out.append(_pelvis(&"pelvis", 0.22, 0.33, 0.44, bottom_colour, 0.8))
		BOTTOM_BIKINI:
			out.append(_pelvis(&"pelvis", 0.215, 0.2, 0.14, bottom_colour, 0.74))
		_:
			out.append(_pelvis(&"pelvis", 0.23, 0.235, 0.26, bottom_colour, 0.76))
			out.append(_limb(&"leg_l", 0.112, 0.1, 0.24, bottom_colour))
			out.append(_limb(&"leg_r", 0.112, 0.1, 0.24, bottom_colour))
	if hat:
		out.append(_hat())
	return out


func _torso(
	kind: StringName,
	top_radius: float,
	bottom_radius: float,
	height: float,
	colour: Color,
	depth: float
) -> Dictionary:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return {
		"kind": kind,
		"mesh": mesh,
		"material": fabric(colour),
		"scale": Vector3(1.0, 1.0, depth),
	}


func _pelvis(
	kind: StringName,
	top_radius: float,
	bottom_radius: float,
	height: float,
	colour: Color,
	depth: float
) -> Dictionary:
	var piece := _torso(kind, top_radius, bottom_radius, height, colour, depth)
	return piece


func _limb(
	kind: StringName, top_radius: float, bottom_radius: float, height: float, colour: Color
) -> Dictionary:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return {"kind": kind, "mesh": mesh, "material": fabric(colour), "scale": Vector3.ONE}


func _hat() -> Dictionary:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.16
	mesh.bottom_radius = 0.26
	mesh.height = 0.12
	mesh.radial_segments = 10
	mesh.rings = 1
	return {
		"kind": &"head",
		"mesh": mesh,
		"material": fabric(PALETTE["straw"]),
		"scale": Vector3.ONE,
	}
