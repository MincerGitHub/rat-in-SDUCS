extends Node3D

const CLASSROOM_SCENE_PATH := "res://scenes/levels/classroom_game.tscn"
var cat: CharacterBody3D
var start_rug: StaticBody3D
var pads: Array[StaticBody3D] = []
var pad_colors := [Color("#3b82f6"), Color("#ef4444"), Color("#22c55e"), Color("#eab308")]
var pad_names := ["蓝色 A · 西端走廊", "红色 B · 西侧走廊", "绿色 C · 中段走廊", "黄色 D · 中央大厅"]
var busy := false
var status_label: Label
var game_state: Node

func _ready() -> void:
	game_state = get_node("/root/GameState")
	build_room()
	build_cat()
	build_ui()
	refresh_pads()

func build_room() -> void:
	box("Floor", Vector3(20, 0.3, 16), Vector3(0, -0.15, 0), Color("#596676"), true)
	box("NorthWall", Vector3(20, 3.5, 0.3), Vector3(0, 1.75, -8), Color("#adb9c4"), true)
	box("SouthWall", Vector3(20, 3.5, 0.3), Vector3(0, 1.75, 8), Color("#adb9c4"), true)
	box("WestWall", Vector3(0.3, 3.5, 16), Vector3(-10, 1.75, 0), Color("#adb9c4"), true)
	box("EastWall", Vector3(0.3, 3.5, 16), Vector3(10, 1.75, 0), Color("#adb9c4"), true)
	start_rug = box("StartRug", Vector3(5, 0.06, 3), Vector3(0, 0.04, -4.5), Color("#b45309"), false)
	add_label(start_rug, "出发地毯\n站上开始游戏", 1.0)
	for i in range(4):
		var pad := box("Pad_%d" % i, Vector3(2.4, 0.08, 1.8), Vector3(-6.0 + (i % 2) * 12.0, 0.06, 2.5 + (float(i) / 2.0) * 3.2), pad_colors[i], false)
		pads.append(pad)
		add_label(pad, pad_names[i], 0.8)

func build_cat() -> void:
	cat = preload("res://scenes/characters/cat.tscn").instantiate()
	cat.name = "Cat"
	cat.position = Vector3(0, 0.3, 0)
	add_child(cat)
	cat.interact_pressed.connect(_on_cat_interact)

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	status_label = Label.new()
	status_label.position = Vector2(20, 20)
	layer.add_child(status_label)

func _process(_delta: float) -> void:
	if busy:
		return
	refresh_pads()
	if near(cat.global_position, start_rug.global_position, Vector2(2.5, 1.5)) and not game_state.match_active:
		start_match()
		return
	elif not game_state.match_active:
		status_label.text = "猫窝：站到出发地毯开始游戏"
	else:
		status_label.text = "猫窝：选择一个启用色块，按 E 回到对应出生点"
	for i in range(pads.size()):
		if game_state.is_spawn_active(i) and near(cat.global_position, pads[i].global_position, Vector2(1.2, 0.9)):
			enter_classroom(i)
			return

func _on_cat_interact() -> void:
	if busy:
		return
	if not game_state.match_active and near(cat.global_position, start_rug.global_position, Vector2(2.5, 1.5)):
		start_match()
		return
	for i in range(pads.size()):
		if game_state.is_spawn_active(i) and near(cat.global_position, pads[i].global_position, Vector2(1.2, 0.9)):
			enter_classroom(i)
			return

func start_match() -> void:
	game_state.begin_match()
	refresh_pads()

func enter_classroom(index: int) -> void:
	if game_state.match_active and not game_state.is_spawn_active(index):
		return
	busy = true
	game_state.select_spawn(index)
	var scene: Node = load(CLASSROOM_SCENE_PATH).instantiate()
	scene.set_meta("spawn_index", index)
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	queue_free()

func refresh_pads() -> void:
	for i in range(pads.size()):
		var mesh := pads[i].get_child(0) as MeshInstance3D
		if mesh:
			var material := mesh.mesh.material as StandardMaterial3D
			material.albedo_color = pad_colors[i] if game_state.is_spawn_active(i) else Color("#252b35")

func near(pos: Vector3, target: Vector3, half_size: Vector2) -> bool:
	return abs(pos.x - target.x) <= half_size.x and abs(pos.z - target.z) <= half_size.y

func box(object_name: String, size: Vector3, pos: Vector3, color: Color, collision: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = object_name
	body.position = pos
	add_child(body)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	visual.mesh = mesh
	body.add_child(visual)
	if collision:
		var shape_node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		shape_node.shape = shape
		body.add_child(shape_node)
	return body

func add_label(parent: Node3D, text: String, height: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.position.y = height
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	parent.add_child(label)
