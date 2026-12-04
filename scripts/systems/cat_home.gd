extends Node3D

const CLASSROOM_SCENE_PATH := "res://scenes/levels/prototype.tscn"

@export_category("CatHome")
@export var rug_trigger_size := Vector2(2.5, 1.5)
@export var pad_trigger_size := Vector2(1.2, 0.9)

var cat: CharacterBody3D
var start_rug: StaticBody3D
var pads: Array[StaticBody3D] = []
var pad_colors := [Color("#3b82f6"), Color("#ef4444"), Color("#22c55e"), Color("#eab308")]
var busy := false
var status_label: Label
var game_state: Node

func _ready() -> void:
	game_state = get_node("/root/GameState")
	start_rug = $StartRug
	pads = [$Pad_0, $Pad_1, $Pad_2, $Pad_3]
	cat = $Cat
	build_ui()
	cat.interact_pressed.connect(_on_cat_interact)
	refresh_pads()

func build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	status_label = Label.new()
	status_label.position = Vector2(20, 20)
	layer.add_child(status_label)

func _process(_delta: float) -> void:
	if busy:
		return
	refresh_pads()
	if near(cat.global_position, start_rug.global_position, rug_trigger_size) and not game_state.match_active:
		start_match()
		return
	if not game_state.match_active:
		status_label.text = "猫窝：站到出发地毯开始游戏"
	else:
		status_label.text = "猫窝：站到启用色块进入 classroom"
	for i in range(pads.size()):
		if game_state.is_spawn_active(i) and near(cat.global_position, pads[i].global_position, pad_trigger_size):
			enter_classroom(i)
			return

func _on_cat_interact() -> void:
	if busy:
		return
	if not game_state.match_active and near(cat.global_position, start_rug.global_position, rug_trigger_size):
		start_match()
		return
	for i in range(pads.size()):
		if game_state.is_spawn_active(i) and near(cat.global_position, pads[i].global_position, pad_trigger_size):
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
		var mesh := pads[i].get_node("Mesh") as MeshInstance3D
		var material := mesh.mesh.material as StandardMaterial3D
		material.albedo_color = pad_colors[i] if game_state.is_spawn_active(i) else Color("#252b35")

func near(pos: Vector3, target: Vector3, half_size: Vector2) -> bool:
	return abs(pos.x - target.x) <= half_size.x and abs(pos.z - target.z) <= half_size.y
