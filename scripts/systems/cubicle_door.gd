extends Node3D

var opened := false
var animation: Tween
var closed_center := Vector3.ZERO
var prompt: Label3D

func _ready() -> void:
	add_to_group("interactive_wood_doors")
	add_to_group("interactive_cubicle_doors")
	prompt = Label3D.new()
	prompt.text = "E 开门"
	prompt.font_size = 32
	prompt.pixel_size = 0.003
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.no_depth_test = false
	add_child(prompt)
	prompt.visible = false

func nearest_door(player: Node3D) -> Node3D:
	var nearest: Node3D
	var best := 1.45
	for door in get_tree().get_nodes_in_group("interactive_wood_doors"):
		var target: Vector3 = door.closed_center if door.is_in_group("interactive_cubicle_doors") else door.global_position
		var distance := Vector2(target.x-player.global_position.x, target.z-player.global_position.z).length()
		if absf(target.y-player.global_position.y) < 2.0 and distance < best:
			best = distance
			nearest = door
	return nearest

func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	var player := scene.get_node_or_null("Cat")
	prompt.visible = player != null and player.controls_enabled and scene.get("current_target") == "" and nearest_door(player) == self
	prompt.global_position = closed_center + Vector3(0, 0.1, 0)
	prompt.text = "E 关门" if opened else "E 开门"

func toggle() -> void:
	opened = not opened
	if animation:
		animation.kill()
	animation = create_tween()
	animation.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation.tween_property(self, "rotation:y", -PI * 0.49 if opened else 0.0, 0.4)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_E:
		return
	var scene := get_tree().current_scene
	var player := scene.get_node_or_null("Cat")
	if player == null or not player.controls_enabled or scene.get("current_target") != "":
		return
	if nearest_door(player) == self:
		toggle()
		get_viewport().set_input_as_handled()
