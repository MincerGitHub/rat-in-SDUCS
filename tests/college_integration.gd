extends SceneTree

var failures := 0
const GAME_PATH := "res://scenes/levels/prototype.tscn"
const ROOF_POSITION := Vector3(6.48, 4.4, 16.6)

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func settle_scene() -> void:
	for i in range(4):
		await process_frame
	await physics_frame
	await physics_frame

func check_no_old_pads(game: Node, phase: String) -> void:
	var legacy_nodes := 0
	var pending: Array[Node] = [game]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if str(node.name).begins_with("ReturnPad_"):
			legacy_nodes += 1
		if node is Label3D and node.text.contains("色块"):
			legacy_nodes += 1
		for child in node.get_children():
			pending.append(child)
	check(legacy_nodes == 0, phase + ": no legacy return pads or labels")
	check(game.get_node_or_null("HUD/TaskPanel") != null, phase + ": task-only HUD remains available")

func start_from_sign(game: Node3D) -> void:
	game.cat.set_physics_process(false)
	var sign_node: Node3D = game.get_node("LevelGeometry/RooftopCatHouse/StartSign")
	game.cat.global_position = Vector3(sign_node.global_position.x, 4.4, sign_node.global_position.z - 1.2)
	await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	key.pressed = false
	Input.parse_input_event(key)
	check(sign_node.busy and not game.game_state.match_active, "E starts sign countdown before match")
	# Finish audio countdown deterministically; exercise the actual start callback.
	sign_node.countdown_audio.stop()
	sign_node._finish_countdown()
	game.get_node("Teacher").set_physics_process(false)
	check(game.game_state.match_active and sign_node.letter_material.albedo_color == sign_node.ON_COLOR, "countdown starts match and lights sign")
	check_no_old_pads(game, "match started")

func finish_and_return(game: Node3D, won: bool) -> Node3D:
	check(game.finished and game.result_overlay.visible, "result panel is shown")
	check(game.result_label.text == ("成功" if won else "失败"), "expected result text")
	var old_id: int = game.get_instance_id()
	game.result_button.pressed.emit()
	await settle_scene()
	var home := current_scene as Node3D
	check(home.scene_file_path == GAME_PATH and home.get_instance_id() != old_id, "result returns to a fresh rooftop scene")
	check(home.cat.global_position.distance_to(ROOF_POSITION) < 0.2, "cat returns to rooftop home")
	check(not home.game_state.match_active and not home.get_node("Teacher").is_physics_processing(), "new scene waits for countdown")
	check_no_old_pads(home, "returned home")
	return home

func run() -> void:
	var state: Node = root.get_node("GameState")
	state.begin_match()
	state.finish_match("测试初始化")
	var game: Node3D = load(GAME_PATH).instantiate()
	root.add_child(game)
	current_scene = game
	await settle_scene()
	check(not state.match_active and state.completed.is_empty(), "fresh launch has no active match")
	check(game.cat.global_position.distance_to(ROOF_POSITION) < 0.2, "fresh launch starts in rooftop cat home")
	check_no_old_pads(game, "fresh launch")
	await start_from_sign(game)

	game.cat.global_position = game.objectives["mouse"].global_position + Vector3(0, 0, -0.8)
	game._process(0.016)
	check(game.current_target == "mouse", "mouse interaction range")
	game.interact()
	check(state.completed.has("mouse"), "objective completion")
	var portal: Node3D = game.get_node("LevelGeometry/RooftopCatHouse/CatPortal")
	portal._transport(game.cat, portal.get_node("UpperArrival"))
	await process_frame
	check(not portal.ascent.is_empty(), "return portal starts rooftop ascent")
	portal._finish_ascent()
	check(game.cat.global_position.is_equal_approx(portal.get_node("UpperArrival").global_position), "return portal arrives at rooftop")
	check(state.completed.has("mouse") and not game.objectives["mouse"].visible, "portal return keeps task progress")
	game.cat.set_meta("cat_portal_ready_at", 0)
	portal._random_transport(game.cat)
	await process_frame
	var arrived := false
	for arrival in [portal.get_node("LowerArrival"), portal.get_node("Wall211/Arrival"), portal.get_node("Wall116/Arrival")]:
		if game.cat.global_position.distance_to(arrival.global_position) < 0.1:
			arrived = true
	check(arrived and state.completed.has("mouse"), "rooftop portal reenters level without losing progress")
	for objective in ["cable", "bell"]:
		game.complete_objective(objective)
	game._process(0.016)
	game = await finish_and_return(game, true)

	# A new round after winning must reset tasks and never create old pads.
	await start_from_sign(game)
	check(state.completed.is_empty() and game.objectives["mouse"].visible, "second round resets tasks")
	game.cat.global_position = Vector3(-60.2, 0.04, 0)
	game._process(0.016)
	check(game.cat.global_position.y < 0.5, "former pad position no longer teleports cat")
	game.get_node("Teacher").caught.emit()
	for i in range(120):
		if not game.capturing:
			break
		await physics_frame
	check(game.cage_quiz.active and not game.finished, "caught state starts cage quiz")
	game.cage_quiz.deadline_msec = Time.get_ticks_msec() - 1
	game.cage_quiz._process(0.016)
	game = await finish_and_return(game, false)

	# Cover another start after failure, then another successful replay.
	await start_from_sign(game)
	check(state.completed.is_empty(), "third round after failure starts with clean progress")
	for objective in ["cable", "mouse", "bell"]:
		game.complete_objective(objective)
	game._process(0.016)
	game = await finish_and_return(game, true)
	await start_from_sign(game)
	check(state.completed.is_empty(), "fourth start remains clean")
	check_no_old_pads(game, "fourth start")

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
