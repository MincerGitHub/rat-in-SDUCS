extends Node

const SILENCE_SECONDS := 0.5
const POPUP_DELAY_SECONDS := 0.35
const MUSIC_START_SECONDS := 17.8
const MUSIC_VOLUME_DB := -8.0
const FADE_OUT_SECONDS := 0.8

var player: AudioStreamPlayer
var sequence: Tween
var fade: Tween
var context: WeakRef
var muted_players: Array[Dictionary] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.name = "Lacrimosa"
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	var stream: AudioStreamOggVorbis = preload("res://assets/audio/lacrimosa_karajan_1960.ogg").duplicate()
	stream.loop = true
	stream.loop_offset = MUSIC_START_SECONDS
	player.stream = stream
	player.volume_db = MUSIC_VOLUME_DB
	add_child(player)

func begin(level: Node3D) -> void:
	if context != null and context.get_ref() == level:
		return
	stop()
	if fade:
		fade.kill()
	player.stop()
	context = weakref(level)
	if not valid_context():
		context = null
		return
	mute_world_audio(level)
	sequence = create_tween()
	sequence.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	sequence.tween_interval(SILENCE_SECONDS)
	sequence.tween_callback(start_music)
	sequence.tween_interval(POPUP_DELAY_SECONDS)
	sequence.tween_callback(announce)

func valid_context() -> bool:
	if context == null:
		return false
	var level = context.get_ref()
	if not is_instance_valid(level) or level.is_queued_for_deletion() or get_tree().current_scene != level:
		return false
	var cat = level.cat
	return level.game_state.match_active and not level.finished and not level.capturing and not level.cage_quiz.active and cat.controls_enabled and not cat.hiding and not cat.get_meta("cat_portal_in_transit", false) and cat.global_position.y < -2.0

func _process(_delta: float) -> void:
	if context != null and not valid_context():
		stop()

func start_music() -> void:
	if not valid_context():
		return
	player.volume_db = -40.0
	player.play(MUSIC_START_SECONDS)
	fade = create_tween()
	fade.tween_property(player, "volume_db", MUSIC_VOLUME_DB, 0.2)

func announce() -> void:
	if valid_context():
		get_parent().notify_safe_exit()

func mute_world_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		muted_players.append({"player": weakref(node), "volume_db": node.volume_db})
		node.volume_db = -80.0
	for child in node.get_children():
		mute_world_audio(child)

func stop() -> void:
	context = null
	if sequence:
		sequence.kill()
		sequence = null
	for entry in muted_players:
		var world_player = entry.player.get_ref()
		if is_instance_valid(world_player):
			world_player.volume_db = entry.volume_db
	muted_players.clear()
	if fade:
		fade.kill()
	if player != null and player.playing:
		fade = create_tween()
		fade.tween_property(player, "volume_db", -60.0, FADE_OUT_SECONDS)
		fade.tween_callback(player.stop)
