extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func run() -> void:
	var state: Node = root.get_node("GameState")
	state.begin_match()
	state.select_spawn(state.active_spawns[0])
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await physics_frame
	await physics_frame
	var teacher: CharacterBody3D = game.get_node("Teacher")
	var cat: CharacterBody3D = game.get_node("Cat")
	teacher.set_physics_process(false)
	cat.set_physics_process(false)
	var geometry: Node3D = game.get_node("LevelGeometry")
	var positions := {}
	for marker_name in ["Spawn_A", "Spawn_B", "Spawn_C", "Spawn_D", "HideEntrance", "HideInside"]:
		positions[marker_name] = geometry.get_node(marker_name).global_position
	for key in ["cable", "mouse", "bell"]:
		positions[key] = game.objectives[key].global_position + Vector3(0, 0, -0.8)
	for marker_name in ["Spawn_A", "Spawn_B", "Spawn_C", "Spawn_D"]:
		var marker_position: Vector3 = positions[marker_name]
		var ray := PhysicsRayQueryParameters3D.create(marker_position + Vector3.UP * 0.4, marker_position - Vector3.UP * 0.5, 1)
		check(not game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), marker_name + " has floor")
		check(geometry.get_node(marker_name) is Marker3D, marker_name + " marker exists")
	check(state.active_spawns.size() == 2, "two active classroom spawns")
	check(game.spawn_markers.size() == 4, "four classroom spawn markers connected")
	check(game.return_pads.size() == 2, "two active return pads")
	cat.global_position = positions["mouse"]
	game._process(0.016)
	check(game.current_target == "mouse", "mouse interaction range")
	game.interact()
	check(state.completed.has("mouse"), "objective completion")
	var next_spawn: int = state.active_spawns[1]
	cat.global_position = game.return_pads[1].global_position
	game._process(0.016)
	await process_frame
	var home: Node = current_scene
	check(home.scene_file_path == "res://scenes/levels/prototype.tscn", "return pad leads to cat home")
	home.cat.global_position = home.spawn_markers[next_spawn].global_position
	await physics_frame
	await physics_frame
	game = current_scene
	teacher = game.get_node("Teacher")
	cat = game.get_node("Cat")
	teacher.set_physics_process(false)
	cat.set_physics_process(false)
	check(cat.global_position.distance_to(game.spawn_markers[next_spawn].global_position) < 0.2, "selected pad uses matching classroom spawn")
	check(not game.objectives["mouse"].visible, "objective persists after reentry")
	for key in ["cable", "bell"]:
		game.complete_objective(key)
	game._process(0.016)
	check(game.finished and not state.match_active, "all objectives end match successfully")
	check(game.result_overlay.visible and game.result_label.text == "成功", "success result is displayed")
	game.result_button.pressed.emit()
	await process_frame
	await process_frame
	check(current_scene.scene_file_path == "res://scenes/levels/prototype.tscn", "success button returns to cat home")
	state.begin_match()
	state.select_spawn(state.active_spawns[0])
	home = current_scene
	home._on_game_started()
	await physics_frame
	await physics_frame
	game = current_scene
	game.get_node("Teacher").set_physics_process(false)
	game.get_node("Teacher").caught.emit()
	for i in range(120):
		if not game.capturing:
			break
		await physics_frame
	check(game.cage_quiz.active and not game.finished, "caught state starts cage quiz")
	game.cage_quiz.deadline_msec = Time.get_ticks_msec() - 1
	game.cage_quiz._process(0.016)
	check(game.finished and game.result_overlay.visible and game.result_label.text == "失败", "quiz timeout displays failure result")
	game.result_button.pressed.emit()
	await process_frame
	await process_frame
	check(current_scene.scene_file_path == "res://scenes/levels/prototype.tscn", "failure button returns to cat home")
	var quiz_report: Dictionary = await load("res://tests/cage_quiz_integration.gd").new().run(self)
	for issue in quiz_report.failures:
		check(false, str(issue))
	check(quiz_report.failures.is_empty(), "cage quiz integration: %d checks" % quiz_report.total)
	var teacher_report: Dictionary = await load("res://tests/teacher_behavior_integration.gd").new().run(self)
	for issue in teacher_report.failures:
		check(false, str(issue))
	check(teacher_report.failures.is_empty(), "teacher behavior integration: %d checks" % teacher_report.total)
	print("COLLEGE_TEST_FAILURES=", failures)
	quit(failures)
