extends RefCounted
## Full rescue sequences, invoked by tests/college_integration.gd.
var checks: Array[Dictionary] = []

func check(ok: bool, message: String) -> void:
	checks.append({"passed": ok, "check": message})

func new_game(tree: SceneTree) -> Node3D:
	var old_scene := tree.current_scene
	if is_instance_valid(old_scene):
		old_scene.queue_free()
		await tree.process_frame
	var state := tree.root.get_node("GameState")
	state.begin_match()
	state.select_spawn(state.active_spawns[0])
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	await tree.physics_frame
	await tree.physics_frame
	game.get_node("Teacher").set_physics_process(false)
	return game

func wait_for_capture(tree: SceneTree, game: Node3D) -> void:
	for i in range(120):
		if not game.capturing:
			return
		await tree.physics_frame

func answer_round(quiz: Node3D, results: Array) -> void:
	for correct in results:
		var answer: int = quiz.current_answer_index
		quiz.submit_answer(answer if correct else (answer + 1) % 4)
		if quiz.active and not quiz.escaping:
			quiz.next_question()

func wait_for_escape(tree: SceneTree, quiz: Node3D) -> void:
	for i in range(240):
		if not quiz.active:
			return
		await tree.physics_frame

func run(tree: SceneTree) -> Dictionary:
	checks.clear()
	var game: Node3D = await new_game(tree)
	var state := tree.root.get_node("GameState")
	game.complete_objective("mouse")
	var before: Transform3D = game.cat.global_transform
	var visual_before: Transform3D = game.cat.visual.transform
	var head_before: Transform3D = game.cat.visual.get_node("Head").transform
	var tail_before: Transform3D = game.cat.visual.get_node("Tail").transform
	game.get_node("Teacher").caught.emit()
	check(game.capturing and not game.cage_quiz.active, "capture action plays before quiz begins")
	check(game.capture_camera.current and not game.cat.controls_enabled, "capture camera and input lock start immediately")
	check(game.get_node("Teacher/TeacherVisual").capture_playing, "assistant plays grab animation")
	var captured_position: Vector3 = game.captured_transform.origin
	game.get_node("Teacher").caught.emit()
	game.complete_objective("bell")
	game.return_home("capture test")
	check(tree.current_scene == game and game.captured_transform.origin == captured_position and not state.completed.has("bell"), "capture blocks duplicate capture, task interaction and portals")
	await wait_for_capture(tree, game)
	var quiz: Node3D = game.cage_quiz
	check(quiz.time_left > 59.0, "quiz countdown starts after grab action")
	check(quiz.active and not game.finished and state.match_active, "capture starts quiz instead of ending match")
	check(not game.cat.controls_enabled and not game.cat.is_physics_processing(), "cat cannot move in cage")
	check(not game.get_node("Teacher").is_physics_processing() and game.get_node("LevelGeometry").process_mode == Node.PROCESS_MODE_DISABLED, "outside world freezes")
	check(game.cat.global_position.is_equal_approx(quiz.get_node("Prisoner").global_position) and quiz.get_node("CageCamera").current, "cat and camera move into cage")
	check(quiz.question_bank.size() >= 5 and quiz.round_questions.size() == 5, "five questions drawn from bank")
	var unique_questions := {}
	for question in quiz.round_questions:
		check(question.options.size() == 4 and int(question.answer) in range(4), "question has four choices and valid answer")
		unique_questions[question.question] = true
	check(unique_questions.size() == 5, "questions do not repeat in round")
	var deadline: int = quiz.deadline_msec
	quiz.start()
	check(quiz.deadline_msec == deadline, "duplicate capture cannot reset timer")
	game.return_home("test")
	game.complete_objective("bell")
	check(tree.current_scene == game and not state.completed.has("bell"), "quiz blocks portals and task interactions")
	quiz.submit_answer((quiz.current_answer_index + 1) % 4)
	quiz.submit_answer(quiz.current_answer_index)
	check(quiz.answered_count == 1 and quiz.correct_count == 0, "repeated clicks cannot score twice")
	quiz.next_question()
	quiz.submit_answer(quiz.current_answer_index)
	check(quiz.correct_count == 1, "correct answer opens lock")
	quiz.next_question()
	quiz.submit_answer((quiz.current_answer_index + 1) % 4)
	check(quiz.correct_count == 1 and quiz.active, "wrong answer preserves score")
	quiz.next_question()
	answer_round(quiz, [true, true])
	check(quiz.escaping and quiz.answered_count == 5 and quiz.correct_count == 3, "third correct on final question wins")
	for i in range(150):
		if game.cat.escape_taunting and game.cat.escape_taunt_audio.playing:
			break
		await tree.physics_frame
	check(game.cat.escape_taunting and quiz.escape_taunt_started, "escape plays a taunt before returning to gameplay")
	check(not quiz.question_panel.visible and quiz.get_node("CageCamera").current, "cinematic shows the cat without the question panel")
	check(game.cat.escape_taunt_audio.playing and game.cat.escape_taunt_audio.stream.get_length() > 0.5, "taunt plays its sound clip")
	check(not game.cat.controls_enabled and game.get_node("Teacher").capture_grace_left == 0, "cinematic does not consume protection time")
	await wait_for_escape(tree, quiz)
	check(not game.cat.escape_taunting and not game.cat.escape_taunt_audio.playing, "taunt and sound finish before control returns")
	check(game.cat.visual.transform.is_equal_approx(visual_before) and game.cat.visual.get_node("Head").transform.is_equal_approx(head_before) and game.cat.visual.get_node("Tail").transform.is_equal_approx(tail_before), "taunt resets visual pose")
	check(not quiz.active and not quiz.visible and game.cat.controls_enabled and game.cat.is_physics_processing(), "door opening restores controls")
	check(game.cat.global_transform.is_equal_approx(before) and game.cat.camera.current, "position and player camera restored")
	check(state.completed.has("mouse") and not game.objectives["mouse"].visible, "completed objectives preserved")
	check(game.get_node("LevelGeometry").process_mode != Node.PROCESS_MODE_DISABLED, "world resumes")
	check(game.get_node("Teacher").capture_grace_left > 0, "escape gives safety period")
	game.get_node("Teacher").caught.emit()
	await wait_for_capture(tree, game)
	check(not quiz.active, "safety blocks immediate recapture")
	game.get_node("Teacher").capture_grace_left = 0
	game.get_node("Teacher").caught.emit()
	await wait_for_capture(tree, game)
	check(quiz.active and quiz.correct_count == 0 and quiz.answered_count == 0, "second capture gets fresh quiz without limit")
	check(quiz.question_panel.visible and quiz.get_node("CageCamera").transform.is_equal_approx(quiz.cage_camera_transform), "next capture restores question layout and camera")
	answer_round(quiz, [true, true, true])
	await wait_for_escape(tree, quiz)
	check(not quiz.active and not game.finished, "second escape works")
	game.complete_objective("cable")
	game.complete_objective("bell")
	game._process(0.016)
	check(game.finished and game.result_label.text == "成功", "task victory works after escape")
	game.result_button.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check(tree.current_scene.scene_file_path == "res://scenes/levels/prototype.tscn", "victory returns home")
	game = await new_game(tree)
	game.get_node("Teacher").caught.emit()
	await wait_for_capture(tree, game)
	quiz = game.cage_quiz
	answer_round(quiz, [true, false, true, false, false])
	check(game.finished and not quiz.active and quiz.correct_count == 2, "five questions below threshold fails")
	check(not game.cat.escape_taunting and not game.cat.escape_taunt_audio.playing, "failed quiz never plays escape celebration")
	check(game.result_label.text == "失败" and game.result_detail.text.contains("Game Over"), "failure shows game over")
	check(not state.match_active and not game.cat.controls_enabled, "failure ends match")
	game.result_button.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check(tree.current_scene.scene_file_path == "res://scenes/levels/prototype.tscn", "failure returns home")
	game = await new_game(tree)
	game.get_node("Teacher").caught.emit()
	await wait_for_capture(tree, game)
	quiz = game.cage_quiz
	quiz.deadline_msec = Time.get_ticks_msec() - 1
	quiz.submit_answer(quiz.current_answer_index)
	check(game.finished and quiz.correct_count == 0 and game.result_detail.text.contains("超时"), "late answer cannot beat timeout")
	game.result_button.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	game = await new_game(tree)
	game.get_node("Teacher").caught.emit()
	await wait_for_capture(tree, game)
	quiz = game.cage_quiz
	quiz.deadline_msec = Time.get_ticks_msec() - 1
	quiz._process(0.016)
	check(game.finished and game.result_detail.text.contains("超时"), "idle timeout fails")
	game.result_button.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	var failures: Array = []
	for entry in checks:
		if not entry.passed:
			failures.append(entry.check)
	return {"total": checks.size(), "passed": checks.size() - failures.size(), "failures": failures}
