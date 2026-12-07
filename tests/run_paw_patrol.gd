extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var result: Dictionary = await load("res://tests/paw_patrol_integration.gd").new().run(self)
	print("PAW_PATROL_RESULT=",result)
	quit(result.failures.size())
