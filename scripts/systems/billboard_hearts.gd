extends Node3D

@export var nearby_distance := 4.5
@export_range(0.0, 90.0) var facing_half_angle := 35.0
@export var floor_below_center := 2.77
@export var emission_interval := 0.28
const HEART = preload("res://assets/cat_home_ads/heart_bubble.svg")
const LIFETIME := 1.45
var bubbles: Array[Dictionary] = []
var emission_clock := 0.0
var watching := false

func is_watching(player: Node3D) -> bool:
	if player == null or not player.get("controls_enabled") or player.get("hiding") or player.get_meta("cat_portal_in_transit", false):
		return false
	var visual := player.get_node_or_null("CatVisual") as Node3D
	if visual == null:
		return false
	var local := to_local(player.global_position)
	# Only the screen's front side, on the cat-house floor.
	if local.z < 0.2 or absf(local.y + floor_below_center) > 1.0:
		return false
	var toward := global_position - player.global_position
	toward.y = 0.0
	if toward.length() > nearby_distance or toward.length_squared() < 0.01:
		return false
	var forward := -visual.global_basis.z
	forward.y = 0.0
	return forward.normalized().dot(toward.normalized()) >= cos(deg_to_rad(facing_half_angle))

func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var player := scene.get_node_or_null("Cat") as Node3D if scene != null else null
	watching = is_watching(player)
	if watching:
		emission_clock -= delta
		if emission_clock <= 0.0:
			_spawn_heart(player)
			emission_clock = emission_interval
	else:
		emission_clock = 0.0
	for index in range(bubbles.size() - 1, -1, -1):
		var bubble: Dictionary = bubbles[index]
		bubble.age += delta
		var sprite: Sprite3D = bubble.sprite
		var t: float = bubble.age / LIFETIME
		if t >= 1.0:
			sprite.queue_free()
			bubbles.remove_at(index)
			continue
		sprite.global_position = bubble.origin + Vector3(sin(t * 4.0 + bubble.phase) * 0.12, t * 0.95, cos(t * 3.0 + bubble.phase) * 0.08)
		sprite.scale = Vector3.ONE * lerpf(0.55, 1.15, minf(t * 3.0, 1.0))
		sprite.modulate.a = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.6, 1.0, t))

func _spawn_heart(player: Node3D) -> void:
	var sprite := Sprite3D.new()
	sprite.name = "HeartBubble"
	sprite.texture = HEART
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = randf_range(0.0017, 0.0024)
	sprite.shaded = false
	sprite.no_depth_test = false
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sprite)
	var head := player.get_node_or_null("CatVisual/Head") as Node3D
	var origin := head.global_position + Vector3.UP * 0.34 if head != null else player.global_position + Vector3.UP * 0.85
	origin.x += randf_range(-0.12, 0.12)
	origin.z += randf_range(-0.12, 0.12)
	sprite.global_position = origin
	sprite.modulate.a = 0.0
	bubbles.append({"sprite":sprite, "origin":origin, "age":0.0, "phase":randf() * TAU})
