extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var report: Dictionary = await load("res://tests/teacher_door_integration.gd").new().run(self)
	print("TEACHER_DOOR_RESULT=",report)
	quit(report.failures.size())
