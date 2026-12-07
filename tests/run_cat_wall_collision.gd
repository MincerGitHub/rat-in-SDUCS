extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var report: Dictionary = await load("res://tests/cat_wall_collision.gd").new().run(self)
	print("CAT_WALL_RESULT=", report)
	quit(report.failures.size())
