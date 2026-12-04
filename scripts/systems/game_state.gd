extends Node

var active_spawns: Array[int] = []
var selected_spawn := -1
var match_active := false
var return_reason := ""
var completed := {}

func begin_match() -> void:
	var candidates: Array[int] = [0, 1, 2, 3]
	candidates.shuffle()
	active_spawns = [candidates[0], candidates[1]]
	selected_spawn = -1
	completed.clear()
	match_active = true
	return_reason = ""

func is_spawn_active(index: int) -> bool:
	return match_active and active_spawns.has(index)

func select_spawn(index: int) -> bool:
	if not is_spawn_active(index):
		return false
	selected_spawn = index
	return true

func complete_objective(key: String) -> void:
	completed[key] = true

func finish_match(reason: String) -> void:
	match_active = false
	return_reason = reason
	selected_spawn = -1

func leave_classroom() -> void:
	return_reason = "中途返回"
