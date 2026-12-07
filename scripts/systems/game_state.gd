extends Node

var match_active := false
var return_reason := ""
var completed := {}

func begin_match() -> void:
	completed.clear()
	match_active = true
	return_reason = ""

func complete_objective(key: String) -> void:
	completed[key] = true

func finish_match(reason: String) -> void:
	match_active = false
	return_reason = reason

func leave_classroom() -> void:
	return_reason = "中途返回"
