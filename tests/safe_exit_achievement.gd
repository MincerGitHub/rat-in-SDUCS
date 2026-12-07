extends SceneTree

var failures := 0
var unlock_count := 0

func _initialize() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func tick(frames: int) -> void:
	for i in range(frames):
		await physics_frame

func run() -> void:
	var achievements: Node = root.get_node("Achievements")
	var test_path := "user://safe_exit_test_%d.cfg" % OS.get_process_id()
	achievements.save_path = test_path
	achievements.unlocked.clear()
	achievements.achievement_unlocked.connect(func(_id: String): unlock_count += 1)
	var state: Node = root.get_node("GameState")
	state.finish_match("测试初始化")
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await tick(3)
	var music: Node = achievements.safe_exit_music
	var cat: CharacterBody3D = game.cat
	var paw_volume: float = cat.paw_audio.volume_db
	cat.set_physics_process(false)
	cat.global_position = Vector3(0,-3,0)
	cat.velocity = Vector3.DOWN
	await tick(2)
	check(unlock_count == 0, "fall before match does not unlock")
	state.begin_match()
	game.get_node("Teacher").set_physics_process(false)
	cat.controls_enabled = false
	await tick(2)
	check(unlock_count == 0, "capture control lock cannot unlock")
	cat.controls_enabled = true
	cat.hiding = true
	await tick(2)
	check(unlock_count == 0, "hiding cannot unlock")
	cat.hiding = false
	cat.set_meta("cat_portal_in_transit",true)
	await tick(2)
	check(unlock_count == 0, "portal cinematic cannot unlock")
	cat.set_meta("cat_portal_in_transit",false)
	game.cage_quiz.active = true
	await tick(2)
	check(unlock_count == 0, "quiz staging cannot unlock")
	game.cage_quiz.active = false
	game.finished = true
	await tick(2)
	check(unlock_count == 0, "result screen cannot unlock")
	game.finished = false
	cat.global_position = Vector3(0,0.05,0)
	await tick(2)
	check(unlock_count == 0, "ordinary movement and landing cannot unlock")

	# Exercise the actual exterior door and the real character collisions.
	var door: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_44")
	cat.global_position = door.to_global(Vector3(0,0.05,-1.2))
	cat.velocity = Vector3.ZERO
	cat.rotation = Vector3.ZERO
	cat.camera_pivot.rotation.y = door.global_rotation.y + PI
	cat.visual.rotation.y = door.global_rotation.y + PI
	cat.update_model_collision(cat.visual.rotation.y)
	door.set_open(true)
	cat.set_physics_process(true)
	await tick(35)
	check(unlock_count == 0, "opening an outside door alone does not unlock")
	key(KEY_W,true)
	for i in range(240):
		await physics_frame
		if game.safe_exit_reported:
			break
	key(KEY_W,false)
	check(cat.global_position.y < -2.0 and cat.velocity.y < 0, "actual walking through exterior door falls below building")
	check(not music.player.playing and not achievements.card.visible, "fall starts with silence and no immediate popup")
	check(cat.paw_audio.volume_db == -80.0, "world audio is quiet during void sequence")
	await create_timer(0.25).timeout
	check(not music.player.playing, "music remains silent during first half second")
	await create_timer(0.45).timeout
	check(music.player.playing and music.player.get_playback_position() >= music.MUSIC_START_SECONDS, "Lacrimosa starts after silence at the intended passage")
	await tick(25)
	check(achievements.is_unlocked("safe_exit") and unlock_count == 1, "fall unlocks safe exit exactly once")
	check(achievements.card.visible and achievements.title.text == "安全出口", "achievement card displays correct title")
	var rect: Rect2 = achievements.card.get_global_rect()
	var viewport: Vector2 = root.get_visible_rect().size
	check(rect.position.x > viewport.x * 0.5 and rect.position.y > viewport.y * 0.5 and rect.end.x <= viewport.x and rect.end.y <= viewport.y, "card sits within bottom right of viewport")
	check(achievements.text_rows.get_child_count() == 2, "Steam style card has title and description only")
	check(achievements.card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "notification does not intercept game input")
	check(not achievements.unlock("safe_exit") and unlock_count == 1, "repeated fall does not replay achievement")

	# Use a separate save to preserve the player's actual achievement profile.
	var reloaded: Node = load("res://scripts/systems/achievements.gd").new()
	reloaded.save_path = test_path
	root.add_child(reloaded)
	check(reloaded.is_unlocked("safe_exit"), "unlock survives reloading saved achievement data")
	check(not reloaded.unlock("safe_exit") and not reloaded.card.visible, "saved achievement does not pop up again")
	reloaded.queue_free()
	var old_id := game.get_instance_id()
	game.queue_free()
	await process_frame
	var new_game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	root.add_child(new_game)
	current_scene = new_game
	new_game.get_node("Teacher").set_physics_process(false)
	check(new_game.get_instance_id() != old_id and achievements.card.visible, "notification survives scene changes")
	var previous_toast_id: int = achievements.toast_tween.get_instance_id()
	new_game.cat.set_physics_process(false)
	new_game.cat.global_position = Vector3(0,-3,0)
	new_game.cat.velocity = Vector3.DOWN
	await tick(70)
	check(achievements.card.visible and achievements.toast_tween.get_instance_id() != previous_toast_id, "saved achievement pops up on first fall of next round")
	check(unlock_count == 1, "replaying notification does not award the achievement twice")
	var current_toast_id: int = achievements.toast_tween.get_instance_id()
	var playback_before: float = music.player.get_playback_position()
	await tick(12)
	check(music.player.get_playback_position() > playback_before, "continued fall does not restart music")
	check(achievements.toast_tween.get_instance_id() == current_toast_id, "continuous falling does not restart notification")
	paused = true
	await create_timer(7.6).timeout
	check(not achievements.card.visible, "notification dismisses even while game is paused")
	paused = false
	await tick(3)
	check(not achievements.card.visible, "continuous falling does not reopen dismissed notification")
	check(music.player.playing, "music continues after achievement popup dismisses")
	new_game.return_home("测试返回")
	await tick(2)
	check(music.context == null and new_game.cat.paw_audio.volume_db == paw_volume, "returning home cancels sequence and restores world audio")
	await create_timer(0.95).timeout
	check(not music.player.playing, "returning home fades music out completely")
	# Re-enter a round, then leave during the half-second delay.
	new_game._on_game_started()
	new_game.get_node("Teacher").set_physics_process(false)
	new_game.cat.global_position = Vector3(0,-3,0)
	new_game.cat.velocity = Vector3.DOWN
	await tick(2)
	new_game.return_home("延迟期间返回")
	await create_timer(1.0).timeout
	check(not music.player.playing and not achievements.card.visible, "leaving during silence cancels pending music and popup")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	print("SAFE_EXIT_TEST_FAILURES=", failures)
	quit(failures)
