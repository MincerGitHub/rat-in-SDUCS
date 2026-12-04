extends Node3D

# 关卡交互、目标和胜负管理。
var cat: CharacterBody3D
var objectives := {}
var completed := {}
var current_target := ""
var hold_time := 0.0
var chew_noise_timer := 0.0
var exit_position := Vector3(-14, 0, 0)
var status_label: Label
var prompt_label: Label
var result_label: Label
var finished := false
var hiding_entrance := Vector3(-12, 0, 6.4)
var hiding_inside := Vector3(-12, 0, 7.4)

func _ready() -> void:
	cat = $Cat
	build_objectives()
	build_ui()
	cat.interact_pressed.connect(interact)
	cat.noise_made.connect(func(location: Vector3, radius: float):
		emit_noise(location, radius)
		play_sound(preload("res://assets/audio/footstep_stone.ogg"), location, -22.0 if radius < 2 else -12.0)
	)
	$Teacher.caught.connect(func(): end_game(false))


func build_objectives() -> void:
	for key in ["cable", "mouse", "bell"]:
		objectives[key] = $Objectives.get_node(key)
	exit_position = $Objectives/Exit.global_position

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
	result_label = Label.new()
	result_label.position = Vector2(20, 175)
	layer.add_child(result_label)
	update_status()

func update_status() -> void:
	status_label.text = "目标：\n%s 啃断电线  %s 偷走鼠标  %s 触发铃声\nWASD 移动 | Shift 潜行 | 空格 跳跃 | E 互动 | 鼠标旋转视角" % ["[完成]" if completed.has("cable") else "[ ]", "[完成]" if completed.has("mouse") else "[ ]", "[完成]" if completed.has("bell") else "[ ]"]

func _unhandled_input(event: InputEvent) -> void:
	if finished and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()

func _process(delta: float) -> void:
	if finished:
		return
	if cat.hiding:
		current_target = "hiding"
		prompt_label.text = "躲藏中：按 E 离开柜子"
		return
	current_target = ""
	var closest := 1.6
	for key in objectives:
		if completed.has(key):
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
			_:
				prompt_label.text = "完成全部目标后返回绿色出口"
	if completed.size() == 3 and Vector2(cat.global_position.x - exit_position.x, cat.global_position.z - exit_position.z).length() < 1.0:
		end_game(true)

func interact() -> void:
	if current_target == "hiding":
		cat.hiding = not cat.hiding
		cat.global_position = hiding_inside if cat.hiding else hiding_entrance
		cat.velocity = Vector3.ZERO
		return
	if current_target in ["mouse", "bell"]:
		complete_objective(current_target)

func complete_objective(key: String) -> void:
	if completed.has(key):
		return
	completed[key] = true
	var object: Node3D = objectives[key]
	emit_noise(object.global_position, 9.0 if key == "bell" else 5.0)
	var sound: AudioStream = preload("res://assets/audio/bell.wav") if key == "bell" else (preload("res://assets/audio/chew.wav") if key == "cable" else preload("res://assets/audio/pickup.wav"))
	play_sound(sound, object.global_position)
	object.visible = false
	object.collision_layer = 0
	var trace := box(get_node("Objectives"), "Trace", Vector3(0.4, 0.06, 0.4), Vector3(object.position.x, 0.05, object.position.z), Color.ORANGE_RED)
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

func end_game(won: bool) -> void:
	finished = true
	cat.controls_enabled = false
	$Teacher.set_physics_process(false)
	result_label.text = "成功！按 R 重新开始" if won else "被教师抓住！按 R 重新开始"
	prompt_label.text = ""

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


