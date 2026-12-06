extends Node3D
## Kenney Mini Characters locomotion, driven by the assistant's actual velocity.
signal capture_grabbed
signal capture_finished

const CAPTURE_ANIMATION := "pick-up"
const HOLD_ANIMATION := "holding-both"
const IDLE_ANIMATION := "idle"
const WALK_ANIMATION := "walk"
const RUN_ANIMATION := "sprint"

var animation_player: AnimationPlayer
var skeleton: Skeleton3D
var locomotion := IDLE_ANIMATION
var capture_playing := false
var capture_tween: Tween

func _ready() -> void:
	animation_player = $Model/AnimationPlayer
	skeleton = get_node("Model/character-male-e/Skeleton3D")
	for clip in [IDLE_ANIMATION, WALK_ANIMATION, RUN_ANIMATION]:
		animation_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	for clip in [CAPTURE_ANIMATION, HOLD_ANIMATION]:
		animation_player.get_animation(clip).loop_mode = Animation.LOOP_NONE
	animation_player.play(locomotion)
	add_assistant_badge()

func add_badge_part(parent: Node3D, part_name: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mesh.material = material
	part.mesh = mesh
	part.position = pos
	parent.add_child(part)

func add_assistant_badge() -> void:
	var attachment := BoneAttachment3D.new()
	attachment.name = "AssistantBadge"
	attachment.bone_name = "torso"
	skeleton.add_child(attachment)
	# Source model faces +Z. Coordinates are in the imported model's units.
	var origin := Vector3(0.0, 0.105, 0.125)
	add_badge_part(attachment, "Card", origin, Vector3(0.047, 0.064, 0.008), Color("#faf5dc"))
	add_badge_part(attachment, "Clip", origin + Vector3(0, 0.036, 0), Vector3(0.018, 0.012, 0.012), Color("#54667b"))
	add_badge_part(attachment, "Header", origin + Vector3(0, 0.021, 0.005), Vector3(0.04, 0.011, 0.004), Color("#3c9194"))
	add_badge_part(attachment, "Photo", origin + Vector3(-0.009, 0.001, 0.005), Vector3(0.014, 0.018, 0.004), Color("#83bcb5"))
	add_badge_part(attachment, "Text", origin + Vector3(0.01, -0.002, 0.005), Vector3(0.014, 0.004, 0.004), Color("#54667b"))

func play_capture() -> void:
	if capture_playing:
		return
	capture_playing = true
	animation_player.speed_scale = 0.65
	animation_player.play(CAPTURE_ANIMATION, 0.06)
	capture_tween = create_tween()
	capture_tween.tween_interval(animation_player.get_animation(CAPTURE_ANIMATION).length / 0.65)
	capture_tween.tween_callback(func():
		animation_player.speed_scale = 1.0
		animation_player.play(HOLD_ANIMATION, 0.08)
		capture_grabbed.emit()
	)
	capture_tween.tween_interval(animation_player.get_animation(HOLD_ANIMATION).length)
	capture_tween.tween_callback(animation_player.pause)
	capture_tween.tween_interval(0.4)
	capture_tween.tween_callback(func():
		capture_playing = false
		capture_finished.emit()
	)

func cancel_capture() -> void:
	if capture_tween:
		capture_tween.kill()
	capture_playing = false
	animation_player.pause()

func _process(_delta: float) -> void:
	if capture_playing:
		return
	var actor := get_parent() as CharacterBody3D
	if actor == null:
		return
	if not actor.is_physics_processing():
		if animation_player.is_playing():
			animation_player.pause()
		return
	var speed := Vector2(actor.velocity.x, actor.velocity.z).length()
	var next_clip := IDLE_ANIMATION
	if speed > 0.15:
		next_clip = RUN_ANIMATION if actor.state == "追逐" else WALK_ANIMATION
	if next_clip != locomotion or not animation_player.is_playing():
		locomotion = next_clip
		animation_player.play(locomotion, 0.15)
	match locomotion:
		RUN_ANIMATION: animation_player.speed_scale = clampf(speed / 4.0, 0.75, 1.3)
		WALK_ANIMATION: animation_player.speed_scale = clampf(speed / 1.8, 0.65, 1.5)
		_: animation_player.speed_scale = 1.0
