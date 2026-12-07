extends Node3D

const HOLD_SECONDS := 1.0
# The original center trigger lines were positioned for a 0.22 m capsule.
const ORIGINAL_BODY_REACH := 0.22
const ACTIVE_SECONDS := 3.0
const COOLDOWN_MS := 1500
const SPIRAL_PLAYBACK_SECONDS := 1.4
var ascent_duration := 1.0
var ascent: Dictionary = {}
var approach_distances: Dictionary = {}
var active_visuals := false
var charge := 0.0
var active_remaining := 0.0
var charging_body: CharacterBody3D
var must_release := false
var hud: CanvasLayer
var panel: PanelContainer
var prompt: Label
var progress: ProgressBar

func _ready() -> void:
	_build_hud()
	$SpiralAudio.stream = load("res://assets/audio/cat_spiral_oiia_twice.ogg")
	ascent_duration = $SpiralAudio.stream.get_length()
	$SpiralAudio.finished.connect(_on_spiral_audio_finished)
	active_visuals = true
	_set_active_visuals(false)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	panel = PanelContainer.new()
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -160
	panel.offset_right = 160
	panel.offset_top = -130
	panel.offset_bottom = -62
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	prompt = Label.new()
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(prompt)
	progress = ProgressBar.new()
	progress.custom_minimum_size = Vector2(300, 14)
	progress.max_value = HOLD_SECONDS
	progress.show_percentage = false
	rows.add_child(progress)
	panel.hide()

func _home_cat() -> CharacterBody3D:
	for body in $UpperTrigger.get_overlapping_bodies():
		if _is_cat(body):
			return body as CharacterBody3D
	return null

func _random_transport(body: CharacterBody3D) -> void:
	if not get_node("/root/GameState").match_active:
		return
	if not ascent.is_empty() or not _is_cat(body):
		return
	var now := Time.get_ticks_msec()
	if now < int(body.get_meta("cat_portal_ready_at", 0)):
		return
	var arrivals := [$LowerArrival, $Wall211/Arrival, $Wall116/Arrival]
	var arrival: Marker3D = arrivals[randi_range(0, arrivals.size() - 1)]
	body.set_meta("cat_portal_ready_at", now + COOLDOWN_MS)
	panel.hide()
	_transport.call_deferred(body, arrival)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		var cat := _home_cat()
		if cat != null:
			_random_transport(cat)
			get_viewport().set_input_as_handled()

func _is_cat(body: Node) -> bool:
	return body is CharacterBody3D and body.has_signal("noise_made") and body.get("controls_enabled") == true and not body.get("hiding") and not body.get_meta("cat_portal_in_transit", false)

func _entrance_areas() -> Array:
	return [$UpperTrigger, $LowerTrigger, $Wall116/Trigger, $Wall211/Trigger]

func _nearby_cat() -> CharacterBody3D:
	for area in _entrance_areas():
		for body in area.get_overlapping_bodies():
			if _is_cat(body):
				return body as CharacterBody3D
	return null

func _process(delta: float) -> void:
	if not ascent.is_empty():
		_advance_ascent(delta)
		if not ascent.is_empty():
			active_remaining = maxf(0.0, active_remaining - delta)
			if active_remaining <= 0.0:
				_set_active_visuals(false)
			panel.show()
			prompt.text = "旋转上升中…"
			progress.hide()
			return
	var home_cat := _home_cat()
	if home_cat != null:
		charge = 0.0
		charging_body = null
		active_remaining = maxf(0.0, active_remaining - delta)
		if active_remaining <= 0.0:
			_set_active_visuals(false)
		panel.show()
		prompt.text = "传送门已激活 · 按 E 或走入随机传送" if get_node("/root/GameState").match_active else "请先到对面灯牌按 E 开始游戏"
		progress.hide()
		return
	var cat := _nearby_cat()
	var held := Input.is_physical_key_pressed(KEY_E)
	if not held:
		must_release = false
	if active_remaining > 0.0:
		active_remaining = maxf(0.0, active_remaining - delta)
		panel.visible = cat != null
		prompt.text = "走入传送门 · %.1f 秒" % active_remaining
		progress.hide()
		if active_remaining <= 0.0:
			_set_active_visuals(false)
			must_release = held
		return
	panel.visible = cat != null
	progress.show()
	prompt.text = "长按 E 激活传送门"
	_update_charge(cat, held and not must_release, delta)
	progress.value = charge

func _update_charge(cat: CharacterBody3D, held: bool, delta: float) -> void:
	if cat == null or not held:
		charge = 0.0
		charging_body = null
		return
	if charging_body != cat:
		charge = 0.0
		charging_body = cat
	charge = minf(HOLD_SECONDS, charge + delta)
	if charge >= HOLD_SECONDS:
		_activate()

func _activate() -> void:
	charge = 0.0
	charging_body = null
	must_release = true
	active_remaining = ACTIVE_SECONDS
	_set_active_visuals(true)
	approach_distances.clear()

func _physics_process(_delta: float) -> void:
	if not ascent.is_empty():
		return
	var seen: Dictionary = {}
	for area in _entrance_areas():
		if area != $UpperTrigger and active_remaining <= 0.0:
			continue
		for body in area.get_overlapping_bodies():
			if not _is_cat(body):
				continue
			var distance: float
			var normal: Vector3
			if area == $LowerTrigger:
				distance = 4.36 - body.global_position.x
				normal = Vector3.LEFT
			elif area == $UpperTrigger:
				distance = body.global_position.z - 10.55
				normal = Vector3.BACK
			else:
				distance = area.get_parent().to_local(body.global_position).z - 0.44
				normal = area.get_parent().global_basis.z.normalized()
			var key := str(area.get_instance_id()) + ":" + str(body.get_instance_id())
			var previous: float = float(approach_distances.get(key, distance))
			seen[key] = distance
			if distance <= _contact_allowance(body, normal) and (distance < previous - 0.0005 or _walking_into(body, normal)):
				if area == $UpperTrigger:
					_random_transport(body)
				else:
					var arrival: Marker3D = $LowerArrival if area == $LowerTrigger else area.get_parent().get_node("Arrival")
					if Time.get_ticks_msec() >= int(body.get_meta("cat_portal_ready_at", 0)):
						body.set_meta("cat_home_return", arrival.get_path())
					_on_body_entered(body, $UpperArrival)
	approach_distances = seen

func _contact_allowance(body: CharacterBody3D, outward: Vector3) -> float:
	# Respect the actual front of the actor instead of demanding that its center
	# cross a wall. Rotation and head/body offsets are included in the projection.
	var reach := ORIGINAL_BODY_REACH
	for node in body.get_children():
		if not node is CollisionShape3D or node.disabled:
			continue
		var center: Vector3 = node.global_position - body.global_position
		if node.shape is BoxShape3D:
			var half: Vector3 = node.shape.size * 0.5
			var axes: Basis = node.global_basis
			var extent := absf(outward.dot(axes.x)) * half.x + absf(outward.dot(axes.y)) * half.y + absf(outward.dot(axes.z)) * half.z
			reach = maxf(reach, -outward.dot(center) + extent)
		elif node.shape is CapsuleShape3D:
			reach = maxf(reach, -outward.dot(center) + node.shape.radius)
	return maxf(0.0, reach - ORIGINAL_BODY_REACH) + 0.015

func _walking_into(body: CharacterBody3D, outward: Vector3) -> bool:
	if body.velocity.dot(outward) < -0.05:
		return true
	# Sliding against a wall may zero velocity; use the same movement intent as the cat.
	if body.get_script() == load("res://scripts/player/cat.gd") and body.controls_enabled:
		var direction := Vector3(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), 0, float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
		return (body.camera_pivot.global_basis * direction).dot(outward) < -0.1
	return false

func _set_active_visuals(enabled: bool) -> void:
	if active_visuals == enabled and is_node_ready():
		return
	active_visuals = enabled
	for entrance in [$Wall116, $Wall211]:
		entrance.get_node("Rainbow").visible = enabled
		entrance.get_node("IdleOutline").visible = not enabled
	$FlowingRainbow.visible = true
	$ChocolateCatOutline.visible = true
	$LowerPortalSurface.visible = enabled
	$PortalGlow.visible = true
	$UpperIdleOutline.visible = false
	$LowerIdleOutline.visible = not enabled
	for i in range(4):
		get_node("Whisker%d" % i).visible = true

func _on_body_entered(body: Node3D, destination: Marker3D) -> void:
	if active_remaining <= 0.0 or not _is_cat(body):
		return
	var now := Time.get_ticks_msec()
	if now < int(body.get_meta("cat_portal_ready_at", 0)):
		return
	body.set_meta("cat_portal_ready_at", now + COOLDOWN_MS)
	_transport.call_deferred(body, destination)

func _transport(body: CharacterBody3D, destination: Marker3D) -> void:
	if not is_instance_valid(body) or not _is_cat(body):
		return
	if destination == $UpperArrival:
		_start_ascent(body)
		return
	body.global_position = destination.global_position
	body.velocity = Vector3.ZERO

func _start_ascent(body: CharacterBody3D) -> void:
	if not ascent.is_empty():
		return
	set_process(true)
	var visual := body.get_node_or_null("CatVisual") as Node3D
	var previous_camera := get_viewport().get_camera_3d()
	var cinematic := Camera3D.new()
	cinematic.fov = 48.0
	cinematic.near = 0.04
	add_child(cinematic)
	var player_control := false
	for property in body.get_property_list():
		if property.name == "controls_enabled":
			player_control = true
	ascent = {
		"body": body, "elapsed": 0.0, "started_ms": Time.get_ticks_msec(), "visual": visual,
		"visual_rotation": visual.rotation if visual != null else Vector3.ZERO,
		"visual_scale": visual.scale if visual != null else Vector3.ONE,
		"physics": body.is_physics_processing(), "mask": body.collision_mask,
		"has_controls": player_control,
		"controls": body.get("controls_enabled") if player_control else false,
		"previous_camera": previous_camera, "camera": cinematic, "layers": [], "stage": null, "spots": [], "beams": []
	}
	body.set_meta("cat_portal_in_transit", true)
	if player_control:
		body.set("controls_enabled", false)
	body.set_physics_process(false)
	body.collision_mask = 0
	body.velocity = Vector3.ZERO
	body.global_position = $ShaftBottom.global_position
	_create_star_stage(cinematic, body)
	$SpiralAudio.pitch_scale = ascent_duration / SPIRAL_PLAYBACK_SECONDS
	$SpiralAudio.play()
	_update_star_stage(body, 0.0)
	_update_ascent_camera(cinematic, body)
	cinematic.make_current()

func _on_spiral_audio_finished() -> void:
	# The single clip contains both original-speed repetitions.
	_finish_ascent()

const STAGE_LAYER := 1 << 19

func _stage_cat_layers(node: Node) -> void:
	if node is VisualInstance3D:
		ascent["layers"].append([node, node.layers])
		node.layers = STAGE_LAYER
	for child in node.get_children():
		_stage_cat_layers(child)

func _create_star_stage(cinematic: Camera3D, body: CharacterBody3D) -> void:
	cinematic.cull_mask = STAGE_LAYER
	_stage_cat_layers(body)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.003, 0.005, 0.02)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.38, 0.42, 0.65)
	environment.ambient_light_energy = 1.5
	cinematic.environment = environment
	var backdrop := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(18, 12)
	backdrop.mesh = quad
	var stars := ShaderMaterial.new()
	stars.shader = load("res://assets/cat_ascent_stars.gdshader")
	backdrop.material_override = stars
	backdrop.layers = STAGE_LAYER
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cinematic.add_child(backdrop)
	backdrop.position = Vector3(0,0,-8)
	var stage := Node3D.new()
	add_child(stage)
	ascent["stage"] = stage
	for i in range(3):
		var beam := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.035
		cone.bottom_radius = 0.5
		cone.height = 2.9
		cone.radial_segments = 32
		cone.rings = 1
		beam.mesh = cone
		beam.layers = STAGE_LAYER
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = load("res://assets/cat_ascent_beam.gdshader")
		beam.material_override = material
		stage.add_child(beam)
		ascent["beams"].append(beam)

func _update_star_stage(body: CharacterBody3D, elapsed: float) -> void:
	ascent["stage"].global_position = body.global_position
	for i in range(3):
		var phase := elapsed * 1.8 + float(i) * TAU / 3.0
		var color := Color.from_hsv(fposmod(elapsed * 0.16 + float(i)/3.0,1.0),0.85,1.0)
		var source := body.global_position + Vector3(cos(phase)*1.0,3.1,sin(phase)*0.9)
		var target := body.global_position + Vector3(sin(phase*1.3)*0.25,0.2,cos(phase)*0.25)
		var beam: MeshInstance3D = ascent["beams"][i]
		beam.global_position = (source+target)*0.5
		beam.quaternion = Quaternion(Vector3.UP,(source-target).normalized())
		beam.scale.y = source.distance_to(target)/2.9
		beam.material_override.set_shader_parameter("beam_color", color)

func _update_ascent_camera(cinematic: Camera3D, body: CharacterBody3D) -> void:
	var fraction := clampf(float(ascent["elapsed"]) / ascent_duration, 0.0, 1.0)
	var framing_height := lerpf(0.85, -0.45, smoothstep(0.0, 1.0, fraction))
	var focus := body.global_position + Vector3(0, framing_height, 0)
	cinematic.global_position = focus + Vector3(-1.65, 0.57, 1.85)
	cinematic.look_at(focus, Vector3.UP)

func _advance_ascent(_delta: float) -> void:
	var body = ascent.get("body")
	if not is_instance_valid(body):
		_finish_ascent()
		return
	# Drive movement from audio playback rather than an independent timer.
	ascent["elapsed"] = clampf($SpiralAudio.get_playback_position(), 0.0, ascent_duration)
	var elapsed: float = ascent["elapsed"]
	var lift_t := clampf(elapsed / ascent_duration, 0.0, 1.0)
	var angle := TAU * 3.0 * elapsed
	var center: Vector3 = $ShaftBottom.global_position
	var top := Vector3(center.x, 4.65, center.z)
	var radius := 0.12 * sin(PI * lift_t)
	body.global_position = center.lerp(top, lift_t) + Vector3(cos(angle) * radius, 0, sin(angle) * radius)
	var visual = ascent["visual"]
	if is_instance_valid(visual):
		var spin_weight := sin(PI * lift_t)
		visual.rotation = ascent["visual_rotation"] + Vector3(0.10 * sin(angle), angle, 0.08 * cos(angle) * spin_weight)
		var original_scale: Vector3 = ascent["visual_scale"]
		visual.scale = original_scale * Vector3(1.0 + spin_weight * 0.06, 1.0 - spin_weight * 0.25, 1.0 + spin_weight * 0.06)
	_update_star_stage(body, elapsed)
	_update_ascent_camera(ascent["camera"], body)

func _finish_ascent() -> void:
	if ascent.is_empty():
		return
	var body = ascent.get("body")
	var visual = ascent.get("visual")
	if is_instance_valid(visual):
		visual.rotation = ascent["visual_rotation"]
		visual.scale = ascent["visual_scale"]
	if is_instance_valid(body):
		body.global_position = $UpperArrival.global_position
		body.velocity = Vector3.ZERO
		body.collision_mask = ascent["mask"]
		body.set_physics_process(ascent["physics"])
		if ascent["has_controls"]:
			body.set("controls_enabled", ascent["controls"])
		body.set_meta("cat_portal_in_transit", false)
		body.set_meta("cat_portal_ready_at", Time.get_ticks_msec() + COOLDOWN_MS)
	for item in ascent["layers"]:
		if is_instance_valid(item[0]):
			item[0].layers = item[1]
	$SpiralAudio.stop()
	if is_instance_valid(ascent["stage"]):
		ascent["stage"].queue_free()
	var previous_camera = ascent["previous_camera"]
	if is_instance_valid(previous_camera):
		previous_camera.make_current()
	var cinematic = ascent["camera"]
	if is_instance_valid(cinematic):
		cinematic.queue_free()
	ascent.clear()
	active_remaining = 0.0
	charge = 0.0
	charging_body = null
	_set_active_visuals(false)
	panel.hide()
