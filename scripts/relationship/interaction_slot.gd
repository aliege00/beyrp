class_name InteractionSlot
extends Node3D
## A place two people can use together: a bed, a sofa, a table, two café
## chairs on the sand.
##
## The slot holds the two seat points in its own space, so moving the node
## moves both. It also remembers the day it was used, because a bed, a dinner
## or a TV evening is a once-a-day event. The spouse controller creates the
## slots around the home spawn point; the baked house geometry has no named
## furniture, so the points are placed from the floor plan, not from a node.

enum Kind { BED, SOFA, TABLE, COFFEE, SAND }

const DAILY_LIMIT: int = 1

## What the slot is used for. It picks the pose and the menu line.
@export var kind: Kind = Kind.SOFA
## Where the first person sits or lies, in local metres.
@export var seat_a: Vector3 = Vector3(-0.5, 0.0, 0.0)
## Where the second person sits or lies.
@export var seat_b: Vector3 = Vector3(0.5, 0.0, 0.0)
## Facing of both people, in degrees around +Y.
@export var yaw_degrees: float = 0.0

## Day the slot was last used. -1 means never.
var used_day: int = -1


## The world point of seat [param index] (0 or 1).
func seat(index: int) -> Vector3:
	return to_global(seat_a if index == 0 else seat_b)


## Facing in radians.
func yaw() -> float:
	return deg_to_rad(yaw_degrees)


## True when the slot can be used on [param day].
func available(day: int) -> bool:
	return used_day != day


## Marks the slot used on [param day].
func mark_used(day: int) -> void:
	used_day = day


## A fresh slot with the seat points of [param kind]. The controller uses this
## instead of editing the scene for every home.
static func make(
	slot_name: String, kind_value: Kind, at: Vector3, facing_degrees: float
) -> InteractionSlot:
	var slot := InteractionSlot.new()
	slot.name = slot_name
	slot.kind = kind_value
	slot.yaw_degrees = facing_degrees
	slot.position = at
	match kind_value:
		Kind.BED:
			slot.seat_a = Vector3(-0.45, 0.55, 0.0)
			slot.seat_b = Vector3(0.45, 0.55, 0.0)
		Kind.SOFA:
			slot.seat_a = Vector3(-0.5, 0.45, 0.0)
			slot.seat_b = Vector3(0.5, 0.45, 0.0)
		Kind.SAND:
			slot.seat_a = Vector3(-0.8, 0.25, 0.0)
			slot.seat_b = Vector3(0.8, 0.25, 0.0)
		_:
			slot.seat_a = Vector3(0.0, 0.45, 0.7)
			slot.seat_b = Vector3(0.0, 0.45, -0.7)
	return slot
