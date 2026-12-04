extends SceneTree
var failures := 0
func _initialize():
	call_deferred("run")
func check(ok: bool, message: String):
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1
func run():
	var game = load("res://scenes/levels/classroom_game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await physics_frame
	await physics_frame
	game.teacher.set_physics_process(false)
	game.cat.set_physics_process(false)
	var space = game.get_world_3d().direct_space_state
	var positions := {}
	for n in ["Spawn_A", "Spawn_B", "Spawn_C", "Spawn_D", "HideEntrance", "HideInside"]:
		positions[n] = game.classroom.get_node(n).global_position
	for n in ["cable", "mouse", "bell"]:
		positions[n] = game.objectives_map[n].global_position + Vector3(0,0,-0.8)
	for n in ["Spawn_A", "Spawn_B", "Spawn_C", "Spawn_D"]:
		positions[n+"Return"] = positions[n]+(Vector3(1.8,0,0) if n == "Spawn_A" else Vector3(0,0,1.8))
	var start = game.teacher.find_open_cell(game.teacher.cell_from_world(positions["Spawn_A"]))
	for n in positions:
		var p: Vector3 = positions[n]
		var ray = PhysicsRayQueryParameters3D.create(Vector3(p.x,.4,p.z),Vector3(p.x,-.5,p.z),1)
		check(not space.intersect_ray(ray).is_empty(), n+" has floor")
		var capsule := CapsuleShape3D.new()
		capsule.radius=.22
		capsule.height=.5
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape=capsule
		query.collision_mask=1
		query.transform=Transform3D(Basis.IDENTITY,Vector3(p.x,.35,p.z))
		check(space.intersect_shape(query).is_empty(),n+" clearance")
		if n != "HideInside":
			var end = game.teacher.find_open_cell(game.teacher.cell_from_world(p))
			check(not game.teacher.grid.get_id_path(start,end).is_empty(),n+" connected")
	game.cat.global_position=positions["mouse"]
	game._process(.016)
	check(game.current_target=="mouse","mouse interaction range")
	game.interact()
	check(root.get_node("GameState").completed.has("mouse"),"objective completion")
	game.return_home("test")
	await process_frame
	var home=current_scene
	check(home.scene_file_path=="res://scenes/levels/cat_home.tscn","return home")
	home.enter_classroom(root.get_node("GameState").active_spawns[0])
	await physics_frame
	await physics_frame
	game=current_scene
	game.teacher.set_physics_process(false)
	check(not game.objectives_map["mouse"].visible,"objective persists after reentry")
	for key in ["cable","bell"]:game.complete_objective(key)
	game._process(.016)
	check(game.finished and not root.get_node("GameState").match_active,"win state")
	print("COLLEGE_TEST_FAILURES=",failures)
	quit(failures)
