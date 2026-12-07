extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var report: Dictionary = await load("res://tests/portal_walk_integration.gd").new().run(self)
	print("PORTAL_WALK_RESULT=",report)
	quit(report.failures.size())
