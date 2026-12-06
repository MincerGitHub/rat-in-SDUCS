extends Node3D

const COLLEGE_SPAWNS := ["Spawn_A", "Spawn_B", "Spawn_C", "Spawn_D"]

var cat: CharacterBody3D
var objectives := {}
var game_state: Node
var current_target := ""
var hold_time := 0.0
var chew_noise_timer := 0.0
var status_label: Label
var prompt_label: Label
var result_label: Label
var result_detail: Label
var cage_quiz: Node3D
var captured_transform := Transform3D.IDENTITY
var captured_visual_rotation := Vector3.ZERO
var captured_physics_enabled := true
var geometry_process_mode := Node.PROCESS_MODE_INHERIT
var result_overlay: Control
var result_button: Button
var finished := false
var hiding_entrance := Vector3(-12, 0, 6.4)
var hiding_inside := Vector3(-12, 0, 7.4)
var spawn_markers: Array[Marker3D] = []
var spawn_colors := [Color("#3b82f6"), Color("#ef4444"), Color("#22c55e"), Color("#eab308")]
var return_offsets := [Vector3(1.8, -0.08, 0), Vector3(0, -0.08, 1.8), Vector3(0, -0.08, 1.8), Vector3(0, -0.08, 1.8)]
var return_pads: Array[StaticBody3D] = []

func _ready() -> void:
	game_state = get_node("/root/GameState")
	cat = $Cat
	for marker_name in COLLEGE_SPAWNS:
		spawn_markers.append($LevelGeometry.get_node(marker_name))
	cat.global_position = Vector3(6.48, 4.4, 16.6)
	cat.camera_pivot.rotation.y = PI
	$LevelGeometry/RooftopCatHouse/StartSign.game_started.connect(_on_game_started)
	$Teacher.global_position = $LevelGeometry/TeacherSpawn.global_position
	hiding_entrance = $LevelGeometry/HideEntrance.global_position
	hiding_inside = $LevelGeometry/HideInside.global_position
	for key in ["cable", "mouse", "bell"]:
		objectives[key] = $Objectives.get_node(key)
		if game_state.completed.has(key):
			objectives[key].visible = false
			objectives[key].collision_layer = 0
	$Objectives/Exit.visible = false
	$Objectives/Exit.collision_layer = 0
	build_return_pads()
	build_ui()
	cat.interact_pressed.connect(interact)
	cat.noise_made.connect(func(location: Vector3, radius: float):
		emit_noise(location, radius)
		play_sound(preload("res://assets/audio/footstep_stone.ogg"), location, -22.0 if radius < 2 else -12.0)
	)
	cage_quiz = preload("res://scenes/objects/quiz_cage.tscn").instantiate()
	add_child(cage_quiz)
	cage_quiz.escaped.connect(escape_cage)
	cage_quiz.failed.connect(func(reason: String): end_game(false, reason))
	$Teacher.caught.connect(capture_cat)
	update_status()
	$Teacher.set_physics_process(game_state.match_active)
	status_label.visible = game_state.match_active

func _on_game_started() -> void:
	$Teacher.set_physics_process(true)
	status_label.show()
	update_status()

func build_return_pads() -> void:
	for index in game_state.active_spawns:
		var pad := StaticBody3D.new()
		pad.name = "ReturnPad_%d" % index
		pad.position = spawn_markers[index].global_position + return_offsets[index]
		add_child(pad)
		var marker := spawn_markers[index]
		var badge := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.8
		cylinder.bottom_radius = 0.8
		cylinder.height = 0.05
		var badge_material := StandardMaterial3D.new()
		badge_material.albedo_color = spawn_colors[index]
		cylinder.material = badge_material
		badge.mesh = cylinder
		badge.position = marker.global_position + Vector3(0, -0.02, 0)
		add_child(badge)
		var mesh := MeshInstance3D.new()
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(1.5, 0.05, 1.5)
		var material := StandardMaterial3D.new()
		material.albedo_color = spawn_colors[index]
		box_mesh.material = material
		mesh.mesh = box_mesh
		pad.add_child(mesh)
		var label := Label3D.new()
		label.text = "站上色块返回猫窝"
		label.position.y = 0.8
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pad.add_child(label)
		return_pads.append(pad)

func build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	status_label = Label.new()
	status_label.position = Vector2(20, 20)
	layer.add_child(status_label)
	prompt_label = Label.new()
	prompt_label.position = Vector2(20, 110)
	layer.add_child(prompt_label)
	result_overlay = Control.new()
	result_overlay.name = "ResultOverlay"
	result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.visible = false
	layer.add_child(result_overlay)
	var background := ColorRect.new()
	background.color = Color(0, 0, 0, 0.75)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.add_child(center)
	var layout := VBoxContainer.new()
	center.add_child(layout)
	result_label = Label.new()
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.add_theme_font_size_override("font_size", 36)
	layout.add_child(result_label)
	result_detail = Label.new()
	result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_detail.custom_minimum_size.x = 420
	layout.add_child(result_detail)
	result_button = Button.new()
	result_button.text = "返回猫窝"
	result_button.custom_minimum_size = Vector2(180, 48)
	result_button.pressed.connect(func(): return_home("结算返回"))
	layout.add_child(result_button)

func update_status() -> void:
	status_label.text = "任务：%s 啃断电线  %s 偷走鼠标  %s 触发铃声\nWASD 移动 | Shift 潜行 | 空格跳跃 | E互动 | 站到色块回猫窝" % ["[完成]" if game_state.completed.has("cable") else "[ ]", "[完成]" if game_state.completed.has("mouse") else "[ ]", "[完成]" if game_state.completed.has("bell") else "[ ]"]

func _process(delta: float) -> void:
	if not game_state.match_active or finished or cage_quiz.active:
		return
	for pad in return_pads:
		if Vector2(cat.global_position.x - pad.global_position.x, cat.global_position.z - pad.global_position.z).length() < 1.0:
			return_home("色块返回")
			return
	if cat.hiding:
		current_target = "hiding"
		prompt_label.text = "躲藏中：按 E 离开柜子"
		return
	current_target = ""
	var closest := 1.6
	for key in objectives:
		if game_state.completed.has(key):
			continue
		var p: Vector3 = objectives[key].global_position
		var distance := Vector2(p.x - cat.global_position.x, p.z - cat.global_position.z).length()
		if distance < closest:
			closest = distance
			current_target = key
	if Vector2(cat.global_position.x - hiding_entrance.x, cat.global_position.z - hiding_entrance.z).length() < 1.0 and current_target == "":
		current_target = "hiding"
	if current_target == "cable" and Input.is_physical_key_pressed(KEY_E):
		hold_time += delta
		chew_noise_timer -= delta
		if chew_noise_timer <= 0:
			play_sound(preload("res://assets/audio/chew.wav"), cat.global_position)
			emit_noise(cat.global_position, 4.5)
			chew_noise_timer = 0.7
		prompt_label.text = "按住 E 啃断电线：%d%%" % int(min(hold_time / 2.0, 1.0) * 100)
		if hold_time >= 2.0:
			complete_objective("cable")
	else:
		hold_time = 0
		chew_noise_timer = 0
		match current_target:
			"cable": prompt_label.text = "按住 E 啃断电线"
			"mouse": prompt_label.text = "按 E 偷走鼠标"
			"bell": prompt_label.text = "按 E 触发铃声"
			"hiding": prompt_label.text = "按 E 躲进柜子"
			_: prompt_label.text = "完成三个任务即获胜，可随时返回猫窝"
	if $Teacher.capture_grace_left > 0:
		prompt_label.text += "\n脱笼保护：%d 秒，快离开这里！" % ceili($Teacher.capture_grace_left)
	if game_state.completed.size() == 3:
		end_game(true)

func interact() -> void:
	if not game_state.match_active or finished or cage_quiz.active:
		return
	if current_target == "hiding":
		cat.hiding = not cat.hiding
		cat.global_position = hiding_inside if cat.hiding else hiding_entrance
		cat.velocity = Vector3.ZERO
	elif current_target in ["mouse", "bell"]:
		complete_objective(current_target)

func complete_objective(key: String) -> void:
	if not game_state.match_active or finished or cage_quiz.active or game_state.completed.has(key):
		return
	game_state.complete_objective(key)
	var object: Node3D = objectives[key]
	emit_noise(object.global_position, 9.0 if key == "bell" else 5.0)
	var sound: AudioStream = preload("res://assets/audio/bell.wav") if key == "bell" else (preload("res://assets/audio/chew.wav") if key == "cable" else preload("res://assets/audio/pickup.wav"))
	play_sound(sound, object.global_position)
	object.visible = false
	object.collision_layer = 0
	var trace := box($Objectives, "Trace", Vector3(0.4, 0.06, 0.4), Vector3(object.position.x, 0.05, object.position.z), Color.ORANGE_RED)
	trace.collision_layer = 0
	trace.add_to_group("traces")
	update_status()

func play_sound(stream: AudioStream, location: Vector3, volume: float = -5.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume
	add_child(player)
	player.global_position = location
	player.finished.connect(player.queue_free)
	player.play()

func emit_noise(location: Vector3, radius: float) -> void:
	$Teacher.hear(location, radius)

func capture_cat() -> void:
	if not game_state.match_active or finished or cage_quiz.active or $Teacher.capture_grace_left > 0:
		return
	captured_transform = cat.global_transform
	captured_visual_rotation = cat.visual.rotation
	captured_physics_enabled = cat.is_physics_processing()
	geometry_process_mode = $LevelGeometry.process_mode
	current_target = ""
	hold_time = 0.0
	chew_noise_timer = 0.0
	cat.hiding = false
	cat.controls_enabled = false
	cat.velocity = Vector3.ZERO
	cat.set_physics_process(false)
	$Teacher.set_physics_process(false)
	$LevelGeometry.process_mode = Node.PROCESS_MODE_DISABLED
	cat.global_position = cage_quiz.get_node("Prisoner").global_position
	cat.visual.rotation = Vector3.ZERO
	status_label.hide()
	prompt_label.hide()
	cage_quiz.start()

func escape_cage() -> void:
	cat.global_transform = captured_transform
	cat.visual.rotation = captured_visual_rotation
	cat.velocity = Vector3.ZERO
	cat.controls_enabled = true
	cat.set_physics_process(captured_physics_enabled)
	cat.camera.make_current()
	cage_quiz.hide()
	$LevelGeometry.process_mode = geometry_process_mode
	$Teacher.resume_after_escape(5.0)
	status_label.show()
	prompt_label.show()
	update_status()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func end_game(won: bool, reason: String = "") -> void:
	if finished:
		return
	finished = true
	cage_quiz.active = false
	cage_quiz.overlay.hide()
	cat.set_physics_process(false)
	$LevelGeometry.process_mode = Node.PROCESS_MODE_DISABLED
	cat.controls_enabled = false
	$Teacher.set_physics_process(false)
	game_state.finish_match("完成任务" if won else reason)
	result_detail.text = "三个任务全部完成！" if won else "Game Over\n" + reason
	result_label.text = "成功" if won else "失败"
	status_label.visible = false
	prompt_label.visible = false
	result_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	result_button.grab_focus()

func return_home(_reason: String) -> void:
	if cage_quiz.active:
		return
	if not finished:
		game_state.leave_classroom()
	if finished:
		get_tree().reload_current_scene()
		return
	cat.global_position = Vector3(6.48, 4.4, 16.6)
	cat.velocity = Vector3.ZERO
	cat.camera_pivot.rotation.y = PI


func box(parent: Node3D, object_name: String, size: Vector3, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = object_name
	parent.add_child(body)
	body.position = pos
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	shape.material = material
	mesh.mesh = shape
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var collider := BoxShape3D.new()
	collider.size = size
	collision.shape = collider
	body.add_child(collision)
	return body
