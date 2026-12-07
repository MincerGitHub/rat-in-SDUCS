extends RefCounted
var checks: Array[Dictionary] = []

func check(ok: bool, message: String) -> void:
	checks.append({"passed": ok, "check": message})
	print("PASS " if ok else "FAIL ", message)

func tick(tree: SceneTree, count: int) -> void:
	for i in range(count):
		await tree.physics_frame

func path_size(teacher: CharacterBody3D, a: Vector3, b: Vector3) -> int:
	return teacher.grid.get_id_path(teacher.cell_from_world(a), teacher.cell_from_world(b)).size()

func run(tree: SceneTree) -> Dictionary:
	var old := tree.current_scene
	if is_instance_valid(old):
		old.queue_free()
		await tree.process_frame
	tree.root.get_node("GameState").begin_match()
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	await tick(tree, 3)
	var teacher: CharacterBody3D = game.get_node("Teacher")
	var cat: CharacterBody3D = game.get_node("Cat")
	var door: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_00")
	var a := Vector3(-44.25, 0, -2.75)
	var b := Vector3(-44.25, 0, -5.75)
	cat.hiding = true
	cat.set_physics_process(false)
	var start: Vector2i = teacher.cell_from_world(a)
	var goal: Vector2i = teacher.cell_from_world(b)
	check(path_size(teacher,a,b) == 0, "closed door blocks physical navigation")
	check(not teacher.door_grid.get_id_path(start,goal).is_empty(), "assistant can plan to open closed door")
	check(not door.request_open(teacher) and not door.opened, "assistant cannot open a remote door")

	# Keep the assistant away while testing actual player E interaction.
	teacher.global_position = Vector3(-10,0.12,0)
	teacher.destination = teacher.global_position
	teacher.state = "巡逻"
	teacher.wait_timer = 0
	cat.hiding = false
	cat.global_position = a + Vector3.UP * 0.05
	game.current_target = ""
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	await tick(tree,1)
	var release := InputEventKey.new()
	release.keycode = KEY_E
	release.physical_keycode = KEY_E
	release.pressed = false
	Input.parse_input_event(release)
	await tick(tree,35)
	check(door.opened and not door.moving, "player E opens both door leaves")
	check(path_size(teacher,a,b) > 0, "player-opened door automatically becomes navigable")
	var revision: int = teacher.navigation_revision
	cat.hiding = true
	cat.global_position = Vector3(6.48,4.4,16.6)
	door.toggle()
	await tick(tree,35)
	check(not door.opened and path_size(teacher,a,b) == 0, "closing door removes path immediately after swing")
	check(teacher.navigation_revision > revision, "door close refreshes local grid without rebaking level")
	door.toggle()
	await tick(tree,8)
	door.toggle()
	await tick(tree,8)
	door.toggle()
	await tick(tree,35)
	check(door.opened and not door.moving and path_size(teacher,a,b) > 0, "rapid direction changes leave navigation matching final door state")
	door.toggle()
	await tick(tree,35)

	teacher.global_position = a + Vector3.UP * 0.12
	teacher.velocity = Vector3.ZERO
	teacher.state = "调查声音"
	teacher.destination = b
	teacher.wait_timer = 0
	teacher.path_timer = 0
	var overlapped := false
	for i in range(180):
		await tree.physics_frame
		var query: PhysicsShapeQueryParameters3D = teacher.navigation_query(teacher.cell_from_world(teacher.global_position))
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.27
		capsule.height = 1.68
		query.shape = capsule
		query.transform = Transform3D(Basis.IDENTITY, teacher.global_position + Vector3.UP * 0.85)
		for hit in teacher.get_world_3d().direct_space_state.intersect_shape(query, 12):
			if teacher.leaf_owners.has(hit.rid) and not door.opened:
				overlapped = true
	check(door.opened, "assistant opens door on investigation route")
	check(teacher.global_position.z < -4.8, "assistant physically passes into room")
	check(not overlapped, "assistant does not walk through closed door")
	teacher.state = "调查声音"
	teacher.destination = a
	teacher.path_timer = 0
	door.set_open(false)
	for i in range(180):
		await tree.physics_frame
	check(door.opened and teacher.global_position.z > -3.6, "assistant reopens and exits from inside room")

	# Simulate a cat disappearing into a room and closing the door mid-chase.
	teacher.global_position = a + Vector3.UP * 0.12
	teacher.velocity = Vector3.ZERO
	teacher.state = "追逐"
	teacher.last_seen = b
	teacher.lost_timer = 3.0
	teacher.path_timer = 0
	door.set_open(false)
	for i in range(180):
		await tree.physics_frame
	check(door.opened and teacher.global_position.z < -4.8, "chase reopens door closed behind cat")
	teacher.set_physics_process(false)
	var other: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_02")
	var c := Vector3(-12.25,0,-2.75)
	var d := Vector3(-12.25,0,-5.75)
	teacher.global_position = c + Vector3.UP * 0.12
	teacher.velocity = Vector3.ZERO
	teacher.state = "调查声音"
	teacher.destination = d
	teacher.path_timer = 0
	teacher.wait_timer = 0
	teacher.set_physics_process(true)
	for i in range(180):
		await tree.physics_frame
	check(other.opened and teacher.global_position.z < -4.8, "second classroom doorway also supports assistant passage")
	teacher.set_physics_process(false)
	var rotated: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_28")
	teacher.global_position = Vector3(-55.25,0.12,6.25)
	teacher.velocity = Vector3.ZERO
	teacher.state = "调查声音"
	teacher.destination = Vector3(-58.75,0,6.25)
	teacher.wait_timer = 0
	teacher.path_timer = 0
	teacher.set_physics_process(true)
	for i in range(180):
		await tree.physics_frame
	check(rotated.opened and teacher.global_position.x < -58.0, "rotated doorway updates navigation and allows passage")
	teacher.set_physics_process(false)
	# With the cat exposed inside, opening must lead to a real capture,
	# rather than merely reaching a scripted navigation target.
	cat.global_position = d + Vector3.UP * 0.05
	cat.hiding = false
	teacher.global_position = c + Vector3.UP * 0.12
	teacher.velocity = Vector3.ZERO
	teacher.state = "追逐"
	teacher.last_seen = d
	teacher.lost_timer = 3.0
	teacher.path_timer = 0.0
	teacher.set_physics_process(true)
	other.set_open(false)
	for i in range(240):
		if game.capturing or game.cage_quiz.active:
			break
		await tree.physics_frame
	check(other.opened and (game.capturing or game.cage_quiz.active), "assistant pursues real cat through closed classroom door and catches it")

	var failures: Array = []
	for entry in checks:
		if not entry.passed:
			failures.append(entry.check)
	print("DOOR_FINAL_POS=",teacher.global_position," NAV_REVISION=",teacher.navigation_revision)
	game.end_game(false,"开门检查结束")
	game.return_home("开门检查结束")
	await tree.process_frame
	await tree.process_frame
	return {"total":checks.size(),"passed":checks.size()-failures.size(),"failures":failures}
