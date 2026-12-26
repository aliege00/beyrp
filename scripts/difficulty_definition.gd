class_name DifficultyDefinition
extends Resource
## The multipliers of one difficulty level.
##
## The values are defined here but nothing reads them yet: money, damage and
## police heat have no gameplay to scale in this build. `GameSession` exposes
## the chosen entry so the later systems can multiply their numbers in.

## Label. It must match an entry of `WorldOptions.difficulties`.
@export var label: String = ""
## Starting money and mission pay are multiplied by this.
@export var money_multiplier: float = 1.0
## Damage the player takes is multiplied by this.
@export var damage_taken_multiplier: float = 1.0
## Damage the player deals is multiplied by this.
@export var damage_dealt_multiplier: float = 1.0
## Heat from a crime is multiplied by this.
@export var police_heat_multiplier: float = 1.0
