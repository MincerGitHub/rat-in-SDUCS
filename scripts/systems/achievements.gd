extends CanvasLayer

signal achievement_unlocked(id: String)

const SAVE_PATH := "user://achievements.cfg"
const SAFE_EXIT := "safe_exit"
const DISPLAY_SECONDS := 7.0

var save_path := SAVE_PATH
var unlocked: Dictionary = {}
var card: PanelContainer
var rows: HBoxContainer
var text_rows: VBoxContainer
var icon: TextureRect
var title: Label
var detail: Label
var card_style: StyleBoxFlat
var toast_tween: Tween
var reveal := 0.0
var safe_exit_music: Node

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_achievements()
	build_notification()
	safe_exit_music = preload("res://scripts/systems/safe_exit_music.gd").new()
	safe_exit_music.name = "SafeExitMusic"
	add_child(safe_exit_music)
	get_viewport().size_changed.connect(layout_notification)

func load_achievements() -> void:
	unlocked.clear()
	var data := ConfigFile.new()
	if data.load(save_path) == OK:
		unlocked[SAFE_EXIT] = bool(data.get_value("unlocked", SAFE_EXIT, false))

func is_unlocked(id: String) -> bool:
	return bool(unlocked.get(id, false))

func unlock(id: String) -> bool:
	if id != SAFE_EXIT or is_unlocked(id):
		return false
	unlocked[id] = true
	var data := ConfigFile.new()
	data.set_value("unlocked", SAFE_EXIT, true)
	if data.save(save_path) != OK:
		push_warning("Could not save achievement: " + id)
	show_safe_exit()
	achievement_unlocked.emit(id)
	return true

func notify_safe_exit() -> void:
	# Keep the permanent record, but allow the first fall of each round to show it.
	# The level owns the round guard so continuous falling never restarts the toast.
	if not unlock(SAFE_EXIT):
		show_safe_exit()

func build_notification() -> void:
	card = PanelContainer.new()
	card.name = "AchievementNotification"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.visible = false
	add_child(card)
	card_style = StyleBoxFlat.new()
	card_style.bg_color = Color("#171923")
	card_style.border_color = Color("#343741")
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(2)
	card_style.shadow_color = Color(0, 0, 0, 0.4)
	card_style.shadow_size = 7
	card_style.shadow_offset = Vector2(0, 3)
	card.add_theme_stylebox_override("panel", card_style)
	var pattern := TextureRect.new()
	pattern.name = "SteamStylePattern"
	pattern.texture = preload("res://assets/ui/achievement_toast_pattern.svg")
	pattern.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pattern.stretch_mode = TextureRect.STRETCH_SCALE
	pattern.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(pattern)
	rows = HBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(rows)
	icon = TextureRect.new()
	icon.name = "SafeExitBadge"
	icon.texture = preload("res://assets/ui/achievement_safe_exit.svg")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(icon)
	text_rows = VBoxContainer.new()
	text_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_rows.alignment = BoxContainer.ALIGNMENT_CENTER
	text_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(text_rows)
	title = make_label("安全出口", Color("#f5f5f7"))
	detail = make_label("找到了一条意想不到的出路。", Color("#d1d3dc"))
	layout_notification()

func make_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	text_rows.add_child(label)
	return label

func layout_notification() -> void:
	if card == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var unit := clampf(viewport_size.y / 1080.0, 0.85, 1.8)
	var padding := roundf(16.0 * unit)
	card_style.content_margin_left = padding
	card_style.content_margin_right = padding
	card_style.content_margin_top = padding
	card_style.content_margin_bottom = padding
	rows.add_theme_constant_override("separation", roundi(20.0 * unit))
	text_rows.add_theme_constant_override("separation", roundi(5.0 * unit))
	icon.custom_minimum_size = Vector2.ONE * roundf(88.0 * unit)
	title.add_theme_font_size_override("font_size", roundi(23.0 * unit))
	detail.add_theme_font_size_override("font_size", roundi(17.0 * unit))
	card.custom_minimum_size = Vector2(roundf(448.0 * unit), roundf(126.0 * unit))
	card.size = card.custom_minimum_size
	var margin := roundf(12.0 * unit)
	card.position = Vector2(
		viewport_size.x - card.size.x - margin,
		viewport_size.y - card.size.y - margin + (1.0 - reveal) * (card.size.y + margin + 8.0)
	)

func set_reveal(value: float) -> void:
	reveal = value
	card.modulate.a = value
	layout_notification()

func show_safe_exit() -> void:
	if toast_tween:
		toast_tween.kill()
	card.show()
	set_reveal(0.0)
	toast_tween = create_tween()
	toast_tween.tween_method(set_reveal, 0.0, 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	toast_tween.tween_interval(DISPLAY_SECONDS)
	toast_tween.tween_method(set_reveal, 1.0, 0.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	toast_tween.tween_callback(card.hide)
