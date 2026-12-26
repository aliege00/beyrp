class_name WorldStarts
extends Resource
## Starting data for a new world: home spawn points, difficulty multipliers and
## the starting money of each job. It lives in `resources/world_starts.tres`.
##
## The lists are data only. The world creation screen picks the ids, the save
## keeps them, and `GameSession` turns the ids into a spawn point and a money
## value here. Add a home or a job here; no code changes.

## One [HomeDefinition] per home id in `WorldOptions.home_ids`.
@export var homes: Array[Resource] = []
## One [DifficultyDefinition] per difficulty label in `WorldOptions.difficulties`.
@export var difficulties: Array[Resource] = []
## Money the player starts with, per job id in `WorldOptions.job_ids`.
@export var job_start_money: Dictionary = {}


## The home with [param id], or null.
func home_for(id: String) -> HomeDefinition:
	for entry: Resource in homes:
		var home := entry as HomeDefinition
		if home != null and home.id == id:
			return home
	return null


## The difficulty with [param label], or null.
func difficulty_for(label: String) -> DifficultyDefinition:
	for entry: Resource in difficulties:
		var level := entry as DifficultyDefinition
		if level != null and level.label == label:
			return level
	return null


## Money for [param job], 0 when the job has no entry.
func start_money(job: String) -> int:
	return int(job_start_money.get(job, 0))
