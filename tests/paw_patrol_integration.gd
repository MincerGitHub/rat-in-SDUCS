extends RefCounted
## Exercise real movement/audio and one complete patrol circuit through the level.
var checks: Array[Dictionary] = []
var paw_events: Array[Dictionary] = []

func check(ok: bool, message: String) -> void:
	checks.append({"passed": ok, "check": message})
	print("PASS " if ok else "FAIL ", message)

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func on_paw(quiet: bool, landing: bool, cat: CharacterBody3D) -> void:
	paw_events.append({"quiet": quiet, "landing": landing, "db": cat.paw_audio.volume_db, "sound": cat.paw_audio.stream.resource_path})

func run(tree: SceneTree) -> Dictionary:
	var old_scene := tree.current_scene
	if is_instance_valid(old_scene):
		old_scene.queue_free()
		await tree.process_frame
	var state := tree.root.get_node("GameState")
	state.begin_match()
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	await tree.physics_frame
	await tree.physics_frame
	var cat: CharacterBody3D = game.get_node("Cat")
	var teacher: CharacterBody3D = game.get_node("Teacher")
	teacher.set_physics_process(false)
	cat.paw_step_made.connect(on_paw.bind(cat))
	cat.global_position = Vector3(-52, 0.05, 0)
	cat.camera_pivot.rotation.y = 0.0
	cat.velocity = Vector3.ZERO
	for i in range(12):
		await tree.physics_frame
	paw_events.clear()
	for i in range(30):
		await tree.physics_frame
	check(paw_events.is_empty(), "idle cat makes no footsteps")
	key(KEY_D, true)
	for i in range(90):
		await tree.physics_frame
	key(KEY_D, false)
	check(paw_events.size() >= 5 and paw_events.size() <= 12, "running produces quick small-paw rhythm")
	var normal_db: float = paw_events[0].db if not paw_events.is_empty() else 0.0
	var sounds := {}
	for event in paw_events:
		sounds[event.sound] = true
	check(sounds.size() > 1, "paw sounds vary between steps")
	for i in range(15):
		await tree.physics_frame
	paw_events.clear()
	key(KEY_SHIFT, true)
	key(KEY_D, true)
	for i in range(90):
		await tree.physics_frame
	key(KEY_D, false)
	key(KEY_SHIFT, false)
	check(not paw_events.is_empty() and paw_events[0].quiet and paw_events[0].db < normal_db - 5.0, "sneaking has softer paw sounds")
	for i in range(15):
		await tree.physics_frame
	cat.global_position = Vector3(-52, 2.0, 0)
	cat.velocity = Vector3.UP
	paw_events.clear()
	for i in range(18):
		await tree.physics_frame
	check(paw_events.is_empty(), "airborne cat makes no walking sounds")
	for i in range(75):
		await tree.physics_frame
	check(paw_events.size() == 1 and paw_events[0].landing, "landing makes one padded impact")
	var wall_query := PhysicsRayQueryParameters3D.create(Vector3(-52,0.3,0), Vector3(-52,0.3,-8), 1)
	var wall := game.get_world_3d().direct_space_state.intersect_ray(wall_query)
	check(not wall.is_empty(), "wall available for blocked movement check")
	if not wall.is_empty():
		cat.global_position = wall.position + wall.normal * 0.24 - Vector3.UP * 0.3
		cat.velocity = Vector3.ZERO
		key(KEY_W, true)
		for i in range(60):
			await tree.physics_frame
		paw_events.clear()
		for i in range(45):
			await tree.physics_frame
		key(KEY_W, false)
		check(paw_events.is_empty(), "pushing into a wall does not play footsteps")

	cat.set_physics_process(false)
	cat.hiding = true
	cat.global_position = Vector3(6.48,4.4,16.6)
	var minimum_x := 1000.0
	var maximum_x := -1000.0
	var maximum_z := -1000.0
	var all_reachable := true
	for i in range(teacher.points.size()):
		var point: Vector3 = teacher.points[i]
		minimum_x = minf(minimum_x,point.x)
		maximum_x = maxf(maximum_x,point.x)
		maximum_z = maxf(maximum_z,point.z)
		var next: Vector3 = teacher.points[(i+1) % teacher.points.size()]
		if teacher.grid.get_id_path(teacher.cell_from_world(point),teacher.cell_from_world(next)).is_empty():
			all_reachable = false
	check(maximum_x - minimum_x >= 68.0 and maximum_z >= 12.0, "patrol covers west end, lab approach and lobby")
	check(all_reachable, "all patrol legs have connected collision-aware paths")
	teacher.global_position = Vector3(-10, 0.12, 0)
	teacher.velocity = Vector3.ZERO
	teacher.state = "巡逻"
	teacher.patrol_index = 0
	teacher.destination = teacher.points[0]
	teacher.wait_timer = 0.0
	teacher.path_timer = 0.0
	teacher.set_physics_process(true)
	var saved_time_scale := Engine.time_scale
	var saved_physics_ticks := Engine.physics_ticks_per_second
	# Simulate with ordinary movement speed and small steps, faster than real time.
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 8.0
	var visited := {}
	var previous_index := 0
	var wrapped := false
	var simulation_seconds := 0.0
	for i in range(9000):
		await tree.physics_frame
		simulation_seconds += 8.0 / 240.0
		if teacher.patrol_index != previous_index:
			visited[previous_index] = true
			previous_index = teacher.patrol_index
			if teacher.patrol_index == 0:
				wrapped = true
				break
	Engine.time_scale = saved_time_scale
	Engine.physics_ticks_per_second = saved_physics_ticks
	teacher.set_physics_process(false)
	check(wrapped and visited.size() == teacher.points.size(), "assistant physically completes expanded patrol circuit")
	print("PATROL_VISITED=", visited.size(), "/", teacher.points.size(), " TIME=", simulation_seconds, " POS=", teacher.global_position, " TARGET=", teacher.destination)
	var failures: Array = []
	for entry in checks:
		if not entry.passed:
			failures.append(entry.check)
	game.end_game(false, "测试结束")
	game.return_home("测试结束")
	await tree.process_frame
	await tree.process_frame
	return {"total": checks.size(), "passed": checks.size()-failures.size(), "failures": failures}
