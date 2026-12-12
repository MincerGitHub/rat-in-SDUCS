extends Node3D

signal navigation_changed(door: Node3D)

const OPEN_ANGLE := PI * 0.49
const OPEN_SECONDS := 0.45
@export var locked := false
var opened := false
var moving := false
var animation: Tween
var navigation_tick := 0.0

func _ready() -> void:
	add_to_group("interactive_wood_doors")

func navigation_bounds() -> AABB:
	# Cover both leaves' complete swing plus the assistant's clearance.
	return global_transform * AABB(Vector3(-1.9, 0, -1.9), Vector3(3.8, 3, 3.8))

func toggle() -> void:
	set_open(not opened)

func request_open(actor: Node3D) -> bool:
	if locked:
		return false
	if Vector2(actor.global_position.x - global_position.x, actor.global_position.z - global_position.z).length() > 2.3:
		return false
	if not opened:
		set_open(true)
	return true

func set_open(value: bool) -> void:
	if value and locked:
		return
	if opened == value:
		return
	opened = value
	moving = true
	navigation_tick = 0.0
	if animation:
		animation.kill()
	animation = create_tween().set_parallel(true)
	# Both halves open so the humanoid has a full-width doorway.
	animation.tween_property($LeftLeaf, "rotation:y", -OPEN_ANGLE if opened else 0.0, OPEN_SECONDS)
	animation.tween_property($RightLeaf, "rotation:y", OPEN_ANGLE if opened else 0.0, OPEN_SECONDS)
	animation.chain().tween_callback(func():
		moving = false
		navigation_changed.emit(self)
	)
	navigation_changed.emit(self)

func _physics_process(delta: float) -> void:
	if not moving:
		return
	navigation_tick -= delta
	if navigation_tick <= 0.0:
		navigation_tick = 0.08
		navigation_changed.emit(self)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_E:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var player := scene.get_node_or_null("Cat")
	if player == null or not player.controls_enabled or scene.get("current_target") != "":
		return
	var nearest: Node3D
	var best := 2.5
	for door in get_tree().get_nodes_in_group("interactive_wood_doors"):
		var distance: float = Vector2(door.global_position.x - player.global_position.x, door.global_position.z - player.global_position.z).length()
		if distance < best:
			best = distance
			nearest = door
	if nearest == self:
		toggle()
		get_viewport().set_input_as_handled()
