extends Node3D

const HOME_SCENE_PATH := "res://scenes/levels/cat_home.tscn"
const CAT_SCENE := preload("res://scenes/characters/cat.tscn")
const TEACHER_SCENE := preload("res://scenes/characters/teacher.tscn")
const OBJECTIVES_SCENE := preload("res://scenes/levels/prototype_objectives.tscn")
const GEOMETRY_SCENE := preload("res://scenes/levels/prototype_geometry.tscn")

var cat: CharacterBody3D
var teacher: CharacterBody3D
var objectives: Node3D
var classroom: Node3D
var completed := {}
var current_target := ""
var hold_time := 0.0
var chew_noise_timer := 0.0
var result_label: Label
var prompt_label: Label
var status_label: Label
var finished := false
var spawn_index := 0
var spawn_nodes := ["Spawn_A", "Spawn_B", "Spawn_C", "Spawn_D"]
var spawn_colors := [Color("#3b82f6"), Color("#ef4444"), Color("#22c55e"), Color("#eab308")]
var objectives_map := {}
var hiding_entrance := Vector3.ZERO
var hiding_inside := Vector3.ZERO
var pad_colors := [Color("#3b82f6"), Color("#ef4444"), Color("#22c55e"), Color("#eab308")]
var pad_names := ["蓝色 A · 西端走廊", "红色 B · 西侧走廊", "绿色 C · 中段走廊", "黄色 D · 中央大厅"]
var pads: Array[StaticBody3D] = []
var game_state: Node

func _ready() -> void:
	game_state = get_node("/root/GameState")
	if not game_state.match_active:
		game_state.begin_match()
	spawn_index = int(get_meta("spawn_index", game_state.selected_spawn if game_state.selected_spawn >= 0 else game_state.active_spawns[0]))
	classroom = GEOMETRY_SCENE.instantiate()
	classroom.name = "LevelGeometry"
	classroom.position = Vector3.ZERO
	add_child(classroom)
	hiding_entrance = classroom.get_node("HideEntrance").position
	hiding_inside = classroom.get_node("HideInside").position
	var spawn: Marker3D = classroom.get_node(spawn_nodes[spawn_index])
	cat = CAT_SCENE.instantiate()
	cat.name = "Cat"
	cat.position = spawn.position
	add_child(cat)
	teacher = TEACHER_SCENE.instantiate()
	teacher.name = "Teacher"
	teacher.position = classroom.get_node("TeacherSpawn").position
	teacher.points.assign([Vector3(-62, 0, 0), Vector3(-32, 0, 0), Vector3(-5, 0, 0), Vector3(3, 0, 10)])
	add_child(teacher)
	build_return_pads()
	objectives = OBJECTIVES_SCENE.instantiate()
	objectives.name = "Objectives"
	add_child(objectives)
	objectives.get_node("Exit").visible = false
	objectives.get_node("Exit").collision_layer = 0
	for key in ["cable", "mouse", "bell"]:
		objectives_map[key] = objectives.get_node(key)
		if game_state.completed.has(key):
			objectives_map[key].visible = false
			objectives_map[key].collision_layer = 0
	build_ui()
	cat.interact_pressed.connect(interact)
	cat.noise_made.connect(func(location: Vector3, radius: float): teacher.hear(location, radius))
	teacher.caught.connect(func(): end_game(false))
	update_status()

func build_return_pads() -> void:
	for i in game_state.active_spawns:
		var marker: Marker3D = classroom.get_node(spawn_nodes[i])
		var pad := StaticBody3D.new()
		pad.name = "ReturnPad_%d" % i
		pad.position = marker.position + (Vector3(1.8, -0.08, 0) if i == 0 else Vector3(0, -0.08, 1.8))
		add_child(pad)
		var visual := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.5, 0.05, 1.5)
		var material := StandardMaterial3D.new()
		material.albedo_color = spawn_colors[i]
		mesh.material = material
		visual.mesh = mesh
		pad.add_child(visual)
		pads.append(pad)
		var label := Label3D.new()
		label.text = "%s：返回猫窝" % ["蓝色 A · 西端走廊", "红色 B · 西侧走廊", "绿色 C · 中段走廊", "黄色 D · 中央大厅"][i]
		label.position.y = 1.0
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pad.add_child(label)

func build_ui() -> void:
	var layer := CanvasLayer.new()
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

func update_status() -> void:
	status_label.text = "出生点：%s\n目标：%s 啃断电线  %s 偷走鼠标  %s 触发铃声\nWASD 移动 | Shift 潜行 | 空格跳跃 | E互动 | R回猫窝" % [spawn_nodes[spawn_index], "[完成]" if game_state.completed.has("cable") else "[ ]", "[完成]" if game_state.completed.has("mouse") else "[ ]", "[完成]" if game_state.completed.has("bell") else "[ ]"]

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		return_home("中途返回")

func _process(delta: float) -> void:
	if finished:
		return
	if cat.hiding:
		current_target = "hiding"
		prompt_label.text = "躲藏中：按 E 离开柜子"
		return
	current_target = ""
	var closest := 1.6
	for key in objectives_map:
		if game_state.completed.has(key):
			continue
		var p: Vector3 = objectives_map[key].global_position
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
			teacher.hear(cat.global_position, 4.5)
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
			_: prompt_label.text = "完成全部目标后可从任意位置按 R 回猫窝"
	for pad in pads:
		if Vector2(cat.global_position.x - pad.global_position.x, cat.global_position.z - pad.global_position.z).length() < 1.0:
			prompt_label.text = "按 E 返回猫窝"
			if Input.is_physical_key_pressed(KEY_E):
				return_home("色块返回")
				return
	if game_state.completed.size() == 3:
		end_game(true)

func interact() -> void:
	if current_target == "hiding":
		cat.hiding = not cat.hiding
		cat.global_position = hiding_inside if cat.hiding else hiding_entrance
		cat.velocity = Vector3.ZERO
	elif current_target in ["mouse", "bell"]:
		complete_objective(current_target)

func complete_objective(key: String) -> void:
	if game_state.completed.has(key):
		return
	game_state.complete_objective(key)
	objectives_map[key].visible = false
	objectives_map[key].collision_layer = 0
	update_status()

func end_game(won: bool) -> void:
	if finished:
		return
	finished = true
	cat.controls_enabled = false
	teacher.set_physics_process(false)
	game_state.finish_match("完成任务" if won else "被教师抓住")
	result_label.text = "任务完成！" if won else "被教师抓住！返回猫窝"
	prompt_label.text = ""
	if not won:
		await get_tree().create_timer(1.0).timeout
		return_home("失败返回")

func return_home(_reason: String) -> void:
	if not game_state.match_active and not finished:
		return
	game_state.leave_classroom()
	var home: Node = load(HOME_SCENE_PATH).instantiate()
	get_tree().root.add_child(home)
	get_tree().current_scene = home
	queue_free()
