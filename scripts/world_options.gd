class_name WorldOptions
extends Resource
## Every choice the world creation screen offers, in one Inspector-editable
## resource: `resources/world_options.tres`.
##
## The lists are data only. Add or remove entries there; the screen builds its
## option buttons from these arrays and picks up the change with no code edit.
## Weapons have no gameplay yet: only the identity of each choice is stored in
## the save.

@export_group("World")
## Allowed world name length. The LineEdit and the check use the same value.
@export var max_name_length: int = 24
## Difficulty labels, in the order they are shown.
@export var difficulties: Array[String] = ["Kolay", "Normal", "Zor"]
## Lowest police level. 0 means no police at all.
@export var police_level_min: int = 0
## Highest police level.
@export var police_level_max: int = 5

@export_group("Starting kit")
## Weapon identities. There is no combat yet; the save keeps the chosen ids.
@export var weapon_ids: Array[String] = ["pistol", "shotgun", "smg", "bat"]
## Homes the player can start at.
@export var home_ids: Array[String] = ["liman_evi", "merkez_daire", "tepe_villa", "baraka"]
## Cars the player can start with.
@export var car_ids: Array[String] = ["sedan", "kamyonet", "spor", "motosiklet"]
## Jobs the player can start with.
@export var job_ids: Array[String] = ["issiz", "taksi", "kurye", "guvenlik"]
## Marital status labels.
@export var marital_statuses: Array[String] = ["Evli", "Bekar"]
## Spouse gender labels the creation screen shows. The ids are `female` and
## `male`; the first one is the default and the opposite of the player.
@export var spouse_gender_labels: Array[String] = ["Kadın", "Erkek"]
## Spouse style labels. The ids are `sade`, `spor`, `sik` and `rahat`.
@export var spouse_look_labels: Array[String] = ["Sade", "Spor", "Şık", "Rahat"]


## The id of a gender label, or the first id.
static func spouse_gender_id(label: String) -> String:
	return "male" if label == "Erkek" else "female"


## The label of a gender id, or the first label.
static func spouse_gender_label(id: String) -> String:
	return "Erkek" if id == "male" else "Kadın"


## True when [param id] is one of [param ids].
static func has_id(ids: Array[String], id: String) -> bool:
	return ids.has(id)
