extends RefCounted
## A running cat must lose ground in an open corridor, but hiding still works.
var checks: Array[Dictionary] = []

func check(ok: bool, message: String) -> void:
	checks.append({"passed": ok, "check": message})

func run(tree: SceneTree) -> Dictionary:
	var old_scene := tree.current_scene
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
	var cat: CharacterBody3D = game.get_node("Cat")
	var teacher: CharacterBody3D = game.get_node("Teacher")
	cat.global_position = Vector3(-52, 0.05, 0)
	cat.velocity = Vector3.ZERO
	cat.camera_pivot.rotation.y = 0.0
	teacher.global_position = Vector3(-57, 0.05, 0)
	teacher.velocity = Vector3.ZERO
	teacher.facing = Vector3.RIGHT
	teacher.state = "巡逻"
	teacher.path_timer = 0.0
	var cat_start := cat.global_position
	var teacher_start := teacher.global_position
	var move := InputEventKey.new()
	move.keycode = KEY_D
	move.physical_keycode = KEY_D
	move.pressed = true
	Input.parse_input_event(move)
	for i in range(150):
		await tree.physics_frame
	move.pressed = false
	Input.parse_input_event(move)
	var gap := teacher.global_position.distance_to(cat.global_position)
	check(not game.cage_quiz.active and teacher.state == "追逐", "assistant pursues a fleeing cat")
	check(cat.global_position.distance_to(cat_start) > 6.0, "cat runs through corridor")
	check(teacher.global_position.distance_to(teacher_start) > cat.global_position.distance_to(cat_start), "assistant covers more ground than running cat")
	check(gap < 4.0, "straight running no longer preserves starting gap")
	check(Vector2(teacher.velocity.x, teacher.velocity.z).length() > 3.5, "assistant sustains faster chase speed")
	var visual: Node3D = teacher.get_node("TeacherVisual")
	check(visual.animation_player.current_animation == visual.RUN_ANIMATION and visual.animation_player.is_playing(), "chase uses skeletal running animation")
	check(visual.skeleton.find_bone("head") >= 0 and visual.skeleton.find_bone("torso") >= 0 and visual.skeleton.find_bone("leg-left") >= 0, "assistant has the imported mini character skeleton")
	cat.hiding = true
	for i in range(195):
		await tree.physics_frame
	check(not game.cage_quiz.active and teacher.state == "搜索", "hiding still breaks pursuit and starts search")
	cat.hiding = false
	teacher.facing = (cat.global_position - teacher.global_position).normalized()
	for i in range(120):
		if game.capturing or game.cage_quiz.active:
			break
		await tree.physics_frame
	check(game.capturing and teacher.get_node("TeacherVisual").capture_playing, "actual catch starts grab animation")
	for i in range(120):
		if not game.capturing:
			break
		await tree.physics_frame
	check(game.cage_quiz.active and not game.finished, "assistant catches exposed cat and starts rescue quiz")
	if game.cage_quiz.active:
		game.cage_quiz.fail_round("测试结束")
	else:
		game.end_game(false, "测试结束")
	game.result_button.pressed.emit()
	await tree.process_frame
	var failures: Array = []
	for entry in checks:
		if not entry.passed:
			failures.append(entry.check)
	return {"total": checks.size(), "passed": checks.size() - failures.size(), "failures": failures}
