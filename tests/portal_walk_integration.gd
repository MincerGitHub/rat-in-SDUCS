extends RefCounted
var checks: Array[Dictionary] = []

func check(ok: bool, message: String) -> void:
	checks.append({"passed":ok, "check":message})
	print("PASS " if ok else "FAIL ", message)

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func tick(tree: SceneTree, frames: int) -> void:
	for i in range(frames):
		await tree.physics_frame

func place(cat: CharacterBody3D, position: Vector3, yaw: float) -> void:
	cat.global_position = position
	cat.velocity = Vector3.ZERO
	cat.rotation = Vector3.ZERO
	cat.camera_pivot.rotation.y = yaw
	cat.visual.rotation.y = yaw
	cat.update_model_collision(yaw)
	cat.set_meta("cat_portal_ready_at", 0)

func activate(tree: SceneTree) -> void:
	key(KEY_E,true)
	await tick(tree,70)
	key(KEY_E,false)
	await tick(tree,1)

func enter(tree: SceneTree, portal: Node3D, frames: int = 80) -> bool:
	key(KEY_W,true)
	for i in range(frames):
		await tree.physics_frame
		if not portal.ascent.is_empty():
			break
	key(KEY_W,false)
	return not portal.ascent.is_empty()

func run(tree: SceneTree) -> Dictionary:
	var old := tree.current_scene
	if is_instance_valid(old):
		old.queue_free()
		await tree.process_frame
	tree.root.get_node("GameState").begin_match()
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	await tick(tree,3)
	game.get_node("Teacher").set_physics_process(false)
	var cat: CharacterBody3D = game.get_node("Cat")
	var portal: Node3D = game.get_node("LevelGeometry/RooftopCatHouse/CatPortal")
	game.complete_objective("mouse")
	for entry_name in ["Wall116", "Wall211", "Lower"]:
		var position: Vector3
		var yaw: float
		if entry_name == "Lower":
			position = portal.get_node("LowerArrival").global_position - Vector3(0.7,0,0)
			yaw = -PI * 0.5
		else:
			var entry: Node3D = portal.get_node(entry_name)
			position = entry.to_global(Vector3(0,0.05,1.2))
			yaw = entry.global_rotation.y
		place(cat,position,yaw)
		await tick(tree,4)
		await activate(tree)
		check(portal.active_remaining > 0, entry_name + ": holding E activates portal")
		check(await enter(tree,portal), entry_name + ": actual walking starts return ascent")
		check(not cat.controls_enabled and cat.get_meta("cat_portal_in_transit",false), entry_name + ": ascent locks controls")
		for i in range(240):
			if portal.ascent.is_empty():
				break
			await tree.physics_frame
		check(portal.ascent.is_empty() and cat.controls_enabled and cat.global_position.y > 4, entry_name + ": animation completes at rooftop with controls restored")
		check(game.game_state.completed.has("mouse"), entry_name + ": task progress preserved")

	place(cat,portal.get_node("UpperArrival").global_position + Vector3(0,0,0.8),0.0)
	await tick(tree,4)
	key(KEY_W,true)
	for i in range(100):
		await tree.physics_frame
		if cat.global_position.y < 2:
			break
	key(KEY_W,false)
	check(cat.global_position.y < 2, "rooftop walk-in portal still departs to level")
	check(cat.controls_enabled and not cat.get_meta("cat_portal_in_transit",false), "rooftop departure leaves normal controls")

	var entry: Node3D = portal.get_node("Wall116")
	place(cat,entry.to_global(Vector3(0,0.05,0.65)),entry.global_rotation.y)
	await tick(tree,4)
	await activate(tree)
	await tick(tree,20)
	check(portal.ascent.is_empty(), "standing in activated contact zone does not teleport")
	key(KEY_A,true)
	await tick(tree,10)
	key(KEY_A,false)
	check(portal.ascent.is_empty(), "walking alongside portal does not count as entering")

	place(cat,entry.to_global(Vector3(0,0.05,0.65)),entry.global_rotation.y)
	await tick(tree,4)
	# Portal remains active from the preceding activation. Cooldown blocks a
	# new transfer even while movement intent points into its surface.
	cat.set_meta("cat_portal_ready_at",Time.get_ticks_msec()+1500)
	key(KEY_W,true)
	await tick(tree,15)
	check(portal.ascent.is_empty(), "cooldown blocks immediate return")
	cat.set_meta("cat_portal_ready_at",0)
	for i in range(50):
		await tree.physics_frame
		if not portal.ascent.is_empty():
			break
	key(KEY_W,false)
	check(not portal.ascent.is_empty(), "walking into surface succeeds once cooldown clears")
	for i in range(240):
		if portal.ascent.is_empty():
			break
		await tree.physics_frame

	place(cat,entry.to_global(Vector3(0,0.05,1.2)),entry.global_rotation.y)
	await tick(tree,4)
	await activate(tree)
	await tick(tree,200)
	check(portal.active_remaining <= 0, "portal activation expires normally")
	check(not await enter(tree,portal,30), "expired portal cannot be entered")
	place(cat,entry.to_global(Vector3(0,0.05,0.65)),entry.global_rotation.y)
	await tick(tree,4)
	cat.controls_enabled=false
	key(KEY_E,true)
	await tick(tree,70)
	key(KEY_E,false)
	check(portal.active_remaining <= 0 and portal.ascent.is_empty(), "capture or quiz control lock prevents activation")
	cat.controls_enabled=true

	var failures: Array = []
	for item in checks:
		if not item.passed:
			failures.append(item.check)
	game.end_game(false,"传送门检查结束")
	game.return_home("传送门检查结束")
	await tree.process_frame
	await tree.process_frame
	return {"total":checks.size(),"passed":checks.size()-failures.size(),"failures":failures}
