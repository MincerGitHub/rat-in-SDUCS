extends Node3D

signal game_started
const OFF_COLOR := Color(0.55, 0.55, 0.55)
const ON_COLOR := Color(0.15, 1.0, 0.35)
var lettering: MeshInstance3D
var letter_material: StandardMaterial3D
var prompt: Label
var busy := false
var blink_elapsed := 0.0
var countdown_audio: AudioStreamPlayer
const BLINK_HALF_PERIOD := 0.15
var cat: CharacterBody3D
var game_state: Node

func _ready() -> void:
	game_state = get_node("/root/GameState")
	countdown_audio = AudioStreamPlayer.new()
	countdown_audio.name = "CountdownAudio"
	countdown_audio.stream = preload("res://assets/audio/start_countdown.wav")
	countdown_audio.volume_db = -8.0
	add_child(countdown_audio)
	countdown_audio.finished.connect(_finish_countdown)
	# Centered on the south wall opposite the portal.
	position = Vector3(9.980296, 6.35, 19.75)
	var frame := MeshInstance3D.new()
	var frame_quad := QuadMesh.new()
	frame_quad.size = Vector2(6.8, 3.06)
	frame.mesh = frame_quad
	frame.material_override = _tube_material("res://assets/signs/mischief_neon_frame.svg")
	frame.position.z = 0.05
	add_child(frame)
	lettering = MeshInstance3D.new()
	lettering.name = "Lettering"
	var letters_quad := QuadMesh.new()
	letters_quad.size = Vector2(5.45, 1.59)
	lettering.mesh = letters_quad
	letter_material = _tube_material("res://assets/signs/mischief_tube_letters.svg")
	lettering.material_override = letter_material
	lettering.position = Vector3(0, -0.42, 0.07)
	add_child(lettering)
	_set_text_color(ON_COLOR if game_state.match_active else OFF_COLOR)
	var layer := CanvasLayer.new()
	add_child(layer)
	prompt = Label.new()
	layer.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -220
	prompt.offset_right = 220
	prompt.offset_top = -185
	prompt.offset_bottom = -145
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override("font_size", 26)
	prompt.text = "按 E 开始游戏"
	prompt.hide()

func _near_cat() -> bool:
	return is_instance_valid(cat) and Vector2(cat.global_position.x - global_position.x, cat.global_position.z - global_position.z).length() <= 2.8 and absf(cat.global_position.y - 4.32) < 1.2

func _process(_delta: float) -> void:
	if not is_instance_valid(cat):
		cat = get_tree().current_scene.get_node_or_null("Cat") as CharacterBody3D
	if busy:
		blink_elapsed = countdown_audio.get_playback_position()
		_set_text_color(ON_COLOR if int(blink_elapsed / BLINK_HALF_PERIOD) % 2 == 0 else OFF_COLOR)
	prompt.visible = not busy and not game_state.match_active and _near_cat()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if not busy and not game_state.match_active and _near_cat():
			busy = true
			blink_elapsed = 0.0
			_set_text_color(ON_COLOR)
			countdown_audio.play()
			prompt.hide()
			get_viewport().set_input_as_handled()

func _tube_material(path: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = load(path)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _set_text_color(color: Color) -> void:
	letter_material.albedo_color = color

func _finish_countdown() -> void:
	if not busy:
		return
	busy = false
	game_state.begin_match()
	_set_text_color(ON_COLOR)
	game_started.emit()
