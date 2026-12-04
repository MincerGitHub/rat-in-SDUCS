extends Node3D
var opened := false
var animation: Tween
func _ready() -> void:
	add_to_group("interactive_wood_doors")
func toggle() -> void:
	opened = not opened
	$LeftLeaf.rotation.y = 0.0
	if animation: animation.kill()
	animation = create_tween().set_parallel(true)

	animation.tween_property($RightLeaf,"rotation:y",PI*0.49 if opened else 0.0,0.45)
func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_E: return
	var scene = get_tree().current_scene
	if scene == null: scene = get_parent().get_parent()
	var player = scene.get_node_or_null("Cat")
	if player == null or not player.controls_enabled: return
	if scene.get("current_target") != "": return
	var nearest: Node3D
	var best := 2.5
	for door in get_tree().get_nodes_in_group("interactive_wood_doors"):
		var distance: float = Vector2(door.global_position.x-player.global_position.x,door.global_position.z-player.global_position.z).length()
		if distance < best:
			best = distance
			nearest = door
	if nearest == self:
		toggle()
		get_viewport().set_input_as_handled()