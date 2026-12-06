extends Node3D
## One reusable rescue round. No per-match capture limit.
signal escaped
signal escape_taunt_requested
signal failed(reason: String)

const TIME_LIMIT := 60.0
const MAX_QUESTIONS := 5
const REQUIRED_CORRECT := 3
const QUESTION_PATH := "res://data/graphics_quiz.json"

var active := false
var escaping := false
var awaiting_next := false
var correct_count := 0
var answered_count := 0
var time_left := TIME_LIMIT
var deadline_msec := 0
var escape_delay := 0.0
var escape_taunt_started := false
var cage_camera_transform := Transform3D.IDENTITY
var cage_camera_offset := 0.0
var question_bank: Array = []
var round_questions: Array = []
var choices: Array = []
var current_answer_index := -1
var door_tween: Tween
var overlay: Control
var ui_layer: CanvasLayer
var question_panel: PanelContainer
var question_scroll: ScrollContainer
var topic_label: Label
var ui_resize_queued := false
var applied_ui_scale := -1.0
var ui_metrics: Array[Dictionary] = []
var ui_styles: Array[Dictionary] = []
var caption_label: Label
var subtitle_label: Label
var timer_label: Label
var progress_label: Label
var question_label: Label
var feedback_label: Label
var next_button: Button
var answer_buttons: Array[Button] = []
var lock_labels: Array[Label] = []
var lock_materials: Array[StandardMaterial3D] = []

func _ready() -> void:
	var loaded: Variant = JSON.parse_string(FileAccess.get_file_as_string(QUESTION_PATH))
	if loaded is Array:
		question_bank = loaded
	for lock in $Gate.get_children():
		if lock.name.begins_with("Lock"):
			var material := lock.material_override.duplicate() as StandardMaterial3D
			lock.material_override = material
			lock_materials.append(material)
	$CageCamera.look_at($Prisoner.global_position + Vector3.UP * 0.6)
	cage_camera_transform = $CageCamera.transform
	cage_camera_offset = $CageCamera.h_offset
	build_ui()
	visible = false

func make_label(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "QuizHUD"
	ui_layer.layer = 5
	add_child(ui_layer)
	overlay = Control.new()
	overlay.name = "CageQuizOverlay"
	ui_layer.add_child(overlay)
	# Render at native pixels; scale layout metrics and font sizes, never the canvas.
	caption_label = make_label("助教的小考", 32, Color("#f5cc77"))
	overlay.add_child(caption_label)
	caption_label.position = Vector2(32, 30)
	caption_label.size = Vector2(340, 48)
	subtitle_label = make_label("答对一道，解开一把锁。\n三把锁全部打开，就自由了。", 18)
	overlay.add_child(subtitle_label)
	subtitle_label.position = Vector2(32, 82)
	subtitle_label.size = Vector2(340, 68)
	question_panel = PanelContainer.new()
	question_panel.name = "QuestionPanel"
	overlay.add_child(question_panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#14212f")
	style.border_color = Color("#b88a45")
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	question_panel.add_theme_stylebox_override("panel", style)
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 12)
	question_panel.add_child(card)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	card.add_child(header)
	timer_label = make_label("", 26, Color("#f5cc77"))
	header.add_child(timer_label)
	header.add_child(make_label("60 秒内 · 最多 5 题 · 累计答对 3 题逃脱", 17))
	var locks := HBoxContainer.new()
	locks.add_theme_constant_override("separation", 16)
	header.add_child(locks)
	for i in range(REQUIRED_CORRECT):
		var label := make_label("", 17)
		label.custom_minimum_size.x = 90
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		locks.add_child(label)
		lock_labels.append(label)
	progress_label = make_label("", 16, Color("#aebed0"))
	header.add_child(progress_label)
	card.add_child(HSeparator.new())
	question_scroll = ScrollContainer.new()
	question_scroll.name = "QuestionScroll"
	question_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	question_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(question_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	question_scroll.add_child(body)
	topic_label = make_label("", 16, Color("#f5cc77"))
	body.add_child(topic_label)
	question_label = make_label("", 24)
	question_label.custom_minimum_size.y = 60
	body.add_child(question_label)
	for i in range(4):
		var button := Button.new()
		button.name = "Answer%d" % (i + 1)
		button.custom_minimum_size.y = 50
		button.add_theme_font_size_override("font_size", 18)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var button_style := StyleBoxFlat.new()
		button_style.bg_color = Color("#202f40")
		button_style.set_corner_radius_all(6)
		button_style.content_margin_left = 14
		button_style.content_margin_right = 14
		button_style.content_margin_top = 10
		button_style.content_margin_bottom = 10
		button.add_theme_stylebox_override("normal", button_style)
		var hover_style := button_style.duplicate() as StyleBoxFlat
		hover_style.bg_color = Color("#30475e")
		button.add_theme_stylebox_override("hover", hover_style)
		var disabled_style := button_style.duplicate() as StyleBoxFlat
		disabled_style.bg_color = Color("#1b2735")
		button.add_theme_stylebox_override("disabled", disabled_style)
		button.pressed.connect(submit_answer.bind(i))
		body.add_child(button)
		answer_buttons.append(button)
	feedback_label = make_label("", 17)
	feedback_label.custom_minimum_size.y = 52
	body.add_child(feedback_label)
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	card.add_child(footer)
	next_button = Button.new()
	next_button.text = "选择答案后继续  →"
	next_button.disabled = true
	next_button.custom_minimum_size.y = 44
	next_button.add_theme_font_size_override("font_size", 18)
	next_button.pressed.connect(next_question)
	footer.add_child(next_button)
	footer.add_child(make_label("鼠标或数字键 1–4 作答；Enter 进入下一题。", 15, Color("#aebed0")))
	cache_ui_metrics(overlay)
	get_viewport().size_changed.connect(queue_ui_resize)
	question_panel.minimum_size_changed.connect(queue_ui_resize)
	queue_ui_resize()
	overlay.hide()

func queue_ui_resize() -> void:
	if ui_resize_queued:
		return
	ui_resize_queued = true
	resize_ui.call_deferred()

func cache_ui_metrics(node: Node) -> void:
	if node is Control:
		var metrics := {"control": node, "minimum_size": node.custom_minimum_size}
		if node is Label or node is Button:
			metrics["font_size"] = node.get_theme_font_size("font_size")
		if node is BoxContainer:
			metrics["separation"] = node.get_theme_constant("separation")
		ui_metrics.append(metrics)
		for slot in ["panel", "normal", "hover", "disabled"]:
			if not node.has_theme_stylebox_override(slot):
				continue
			var style := node.get_theme_stylebox(slot) as StyleBoxFlat
			if style == null:
				continue
			var values := {}
			for property in ["content_margin_left", "content_margin_right", "content_margin_top", "content_margin_bottom", "border_width_left", "border_width_right", "border_width_top", "border_width_bottom", "corner_radius_top_left", "corner_radius_top_right", "corner_radius_bottom_left", "corner_radius_bottom_right"]:
				values[property] = style.get(property)
			ui_styles.append({"style": style, "values": values})
	for child in node.get_children():
		cache_ui_metrics(child)

func resize_ui() -> void:
	ui_resize_queued = false
	var viewport_size := get_viewport().get_visible_rect().size
	var ui_scale := maxf(0.75, minf(viewport_size.x / 1280.0, viewport_size.y / 720.0))
	ui_layer.scale = Vector2.ONE
	overlay.size = viewport_size
	if not is_equal_approx(ui_scale, applied_ui_scale):
		applied_ui_scale = ui_scale
		for metrics in ui_metrics:
			var control: Control = metrics.control
			var minimum_size: Vector2 = metrics.minimum_size
			control.custom_minimum_size = (minimum_size * ui_scale).round()
			if metrics.has("font_size"):
				control.add_theme_font_size_override("font_size", maxi(1, roundi(metrics.font_size * ui_scale)))
			if metrics.has("separation"):
				control.add_theme_constant_override("separation", roundi(metrics.separation * ui_scale))
		for entry in ui_styles:
			for property in entry.values:
				var scaled: float = roundf(float(entry.values[property]) * ui_scale)
				if property.begins_with("border_width") or property.begins_with("corner_radius"):
					entry.style.set(property, int(scaled))
				else:
					entry.style.set(property, scaled)
		caption_label.position = (Vector2(32, 30) * ui_scale).round()
		caption_label.size = (Vector2(340, 48) * ui_scale).round()
		subtitle_label.position = (Vector2(32, 82) * ui_scale).round()
		subtitle_label.size = (Vector2(340, 68) * ui_scale).round()
	var card_width := roundf(minf(660.0 * ui_scale, viewport_size.x * 0.52))
	var card_height := roundf(minf(700.0 * ui_scale, viewport_size.y - 48.0 * ui_scale))
	question_panel.size = Vector2(card_width, card_height)
	question_panel.position = Vector2(viewport_size.x - card_width - roundf(28.0 * ui_scale), roundf((viewport_size.y - card_height) * 0.5))

func start() -> void:
	if active:
		return
	if question_bank.size() < MAX_QUESTIONS:
		failed.emit("题库不足，无法开始答题")
		return
	if door_tween:
		door_tween.kill()
	$Gate.rotation.y = 0.0
	escape_taunt_started = false
	$CageCamera.transform = cage_camera_transform
	$CageCamera.h_offset = cage_camera_offset
	question_panel.show()
	caption_label.text = "助教的小考"
	subtitle_label.text = "答对一道，解开一把锁。\n三把锁全部打开，就自由了。"
	active = true
	escaping = false
	awaiting_next = false
	correct_count = 0
	answered_count = 0
	time_left = TIME_LIMIT
	deadline_msec = Time.get_ticks_msec() + int(TIME_LIMIT * 1000)
	round_questions = question_bank.duplicate(true)
	round_questions.shuffle()
	round_questions.resize(MAX_QUESTIONS)
	visible = true
	overlay.show()
	$CageCamera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	update_locks()
	show_question()

func update_time() -> void:
	time_left = maxf(0.0, (deadline_msec - Time.get_ticks_msec()) / 1000.0)
	timer_label.text = "剩余 %02d 秒" % ceili(time_left)
	timer_label.add_theme_color_override("font_color", Color("#ff8888") if time_left <= 10 else Color("#f5cc77"))

func _process(delta: float) -> void:
	if not active:
		return
	if escaping:
		if not escape_taunt_started:
			escape_delay -= delta
			if escape_delay <= 0:
				begin_escape_taunt()
		return
	update_time()
	if time_left <= 0:
		fail_round("答题超时：未能在 60 秒内解开三把锁")

func begin_escape_taunt() -> void:
	escape_taunt_started = true
	question_panel.hide()
	caption_label.text = "逃脱成功！"
	subtitle_label.text = "喵～这也想困住我？"
	$CageCamera.h_offset = 0.0
	$CageCamera.position = Vector3(2.4, 1.8, 5.2)
	$CageCamera.look_at(global_position + Vector3(0.15, 0.6, 1.5))
	escape_taunt_requested.emit()

func finish_escape_taunt() -> void:
	if not active or not escaping or not escape_taunt_started:
		return
	active = false
	overlay.hide()
	escaped.emit()

func show_question() -> void:
	var question: Dictionary = round_questions[answered_count]
	topic_label.text = str(question.topic)
	question_label.text = str(question.question)
	question_scroll.scroll_vertical = 0
	choices.clear()
	for i in range(question.options.size()):
		choices.append({"text": question.options[i], "correct": i == int(question.answer)})
	choices.shuffle()
	for i in range(answer_buttons.size()):
		answer_buttons[i].text = "%d.  %s" % [i + 1, choices[i].text]
		answer_buttons[i].disabled = false
		if choices[i].correct:
			current_answer_index = i
	awaiting_next = false
	feedback_label.text = "答错不会清空已解开的锁。倒计时持续进行。"
	feedback_label.add_theme_color_override("font_color", Color("#aebed0"))
	next_button.disabled = true
	next_button.text = "选择答案后继续  →"
	progress_label.text = "第 %d / %d 题    已答对 %d / %d" % [answered_count + 1, MAX_QUESTIONS, correct_count, REQUIRED_CORRECT]
	update_time()
	answer_buttons[0].grab_focus()

func submit_answer(index: int) -> void:
	if not active or escaping or awaiting_next or index < 0 or index >= choices.size():
		return
	update_time()
	if time_left <= 0:
		fail_round("答题超时：未能在 60 秒内解开三把锁")
		return
	awaiting_next = true
	var correct: bool = choices[index].correct
	var question: Dictionary = round_questions[answered_count]
	answered_count += 1
	if correct:
		correct_count += 1
	for button in answer_buttons:
		button.disabled = true
	update_locks()
	progress_label.text = "已回答 %d / %d 题    已答对 %d / %d" % [answered_count, MAX_QUESTIONS, correct_count, REQUIRED_CORRECT]
	feedback_label.text = ("答对了！" if correct else "答错了。正确答案：%s。\n" % choices[current_answer_index].text) + str(question.explanation)
	feedback_label.add_theme_color_override("font_color", Color("#8ce6ba") if correct else Color("#ffb19d"))
	if correct_count >= REQUIRED_CORRECT:
		escaping = true
		escape_delay = 0.85
		timer_label.text = "三把锁已解开 · 逃脱成功"
		door_tween = create_tween()
		door_tween.tween_property($Gate, "rotation:y", -PI * 0.6, 0.8)
	elif answered_count >= MAX_QUESTIONS:
		fail_round("5 题已答完，累计答对 %d 题；需要答对 3 题" % correct_count)
	else:
		next_button.disabled = false
		next_button.text = "下一题  →"
		next_button.grab_focus()

func next_question() -> void:
	if not active or escaping or not awaiting_next:
		return
	update_time()
	if time_left <= 0:
		fail_round("答题超时：未能在 60 秒内解开三把锁")
		return
	show_question()

func update_locks() -> void:
	for i in range(REQUIRED_CORRECT):
		var unlocked := i < correct_count
		var color := Color("#8ce6ba") if unlocked else Color("#f5cc77")
		lock_labels[i].text = "锁 %d · %s" % [i + 1, "已开" if unlocked else "未开"]
		lock_labels[i].add_theme_color_override("font_color", color)
		lock_materials[i].albedo_color = color
		lock_materials[i].emission = color * 0.3

func fail_round(reason: String) -> void:
	if not active:
		return
	active = false
	escaping = false
	overlay.hide()
	failed.emit(reason)

func _unhandled_key_input(event: InputEvent) -> void:
	if not active or escaping or not event is InputEventKey or not event.pressed or event.echo:
		return
	if awaiting_next and event.keycode == KEY_ENTER:
		next_question()
	elif not awaiting_next and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
		submit_answer(event.physical_keycode - KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()
