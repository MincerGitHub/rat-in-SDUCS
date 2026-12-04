extends Node3D
## Faces the central lobby; a separate full-height collision seals the passage.
const BLOCK_X := 14.5
const MIN_Z := -4.25
const MAX_Z := 5.50
var officer:Node3D
var visual:Node3D
var skeleton:Skeleton3D
var player:CharacterBody3D
var phase:=0.0
var reacting:=false
var blend:=0.0
var walk_blend:=0.0
var gesture_phase:=0.0
var previous_player_position:=Vector3.ZERO
var tracking_player:=false
const FRONT_LIMIT:=13.27
var bone_ids:Dictionary={}
var rest_basis:Dictionary={}
func _ready():
	officer=$Officer
	visual=$Officer/PoliceModel
	skeleton=visual.find_child("Skeleton3D",true,false)
	for i in range(skeleton.get_bone_count()):
		var title=skeleton.get_bone_name(i)
		bone_ids[title]=i
		rest_basis[title]=skeleton.get_bone_global_rest(i).basis.orthonormalized()
	player=get_parent().get_parent().get_node_or_null("Cat")
	var hands=load("res://scripts/systems/college_police_hands.gd").new()
	add_child(hands)
	hands.build(skeleton,visual)
func _physics_process(delta):
	if not is_instance_valid(player):
		player=get_parent().get_parent().get_node_or_null("Cat")
		if not player:return
	var p=player.global_position
	# Backstop for unusually large movement steps: test the swept crossing, not only the final position.
	if tracking_player and previous_player_position.x<=FRONT_LIMIT+0.001 and p.x>FRONT_LIMIT:
		var fraction=(FRONT_LIMIT-previous_player_position.x)/(p.x-previous_player_position.x)
		var crossing_z=lerpf(previous_player_position.z,p.z,fraction)
		if crossing_z>=MIN_Z-0.28 and crossing_z<=MAX_Z+0.28:
			p.x=FRONT_LIMIT
			player.global_position=p
			player.velocity.x=minf(player.velocity.x,0.0)
	previous_player_position=p
	tracking_player=true
	reacting=player.controls_enabled and absf(p.x-13.65)<5.5 and p.z>MIN_Z-0.5 and p.z<MAX_Z+0.5
	blend=move_toward(blend,1.0 if reacting else 0.0,delta*4)
	phase+=delta*7.5
	gesture_phase+=delta*10.0
	var target_z=clampf(p.z+player.velocity.z*0.06,MIN_Z+0.45,MAX_Z-0.45) if reacting else 0.6
	var remaining=target_z-officer.position.z
	var walking=absf(remaining)>0.035
	var direction=Vector3(p.x-officer.global_position.x,0,p.z-officer.global_position.z) if reacting else Vector3(0,0,signf(remaining))
	if not reacting and not walking:direction=Vector3(-1,0,0)
	var target_yaw=atan2(-direction.x,-direction.z)
	officer.rotation.y=rotate_toward(officer.rotation.y,target_yaw,delta*10.0)
	var alignment=maxf(0.0,cos(angle_difference(officer.rotation.y,target_yaw)))
	var speed=(14.0 if reacting else 2.5)*minf(1.0,absf(remaining)*14.0) if walking else 0.0
	var old_z=officer.position.z
	if walking:officer.position.z=move_toward(old_z,target_z,delta*speed)
	var actual_speed=absf(officer.position.z-old_z)/maxf(delta,0.0001)
	walk_blend=move_toward(walk_blend,clampf(actual_speed/4.0,0,1),delta*6)
	visual.position.y=-0.006+absf(sin(phase))*0.012*walk_blend
	skeleton.reset_bone_poses()
	var stride=sin(phase)*0.20*walk_blend
	direct("thigh.L",Vector3(0,-1,stride))
	direct("thigh.R",Vector3(0,-1,-stride))
	direct("shin.L",Vector3(0,-1,-maxf(0,-sin(phase))*0.28*walk_blend))
	direct("shin.R",Vector3(0,-1,-maxf(0,sin(phase))*0.28*walk_blend))
	# Left hand rests behind the lower back, with elbow directed back and out.
	direct("upper_arm.L",Vector3(0.22,-0.9,-0.42))
	direct("forearm.L",Vector3(-0.75,0.05,-0.65))
	direct("hand.L",Vector3(-0.85,0.05,-0.3))
	# Right elbow has a clear bend: upper arm down, forearm forward/up, never folded onto itself.
	direct("upper_arm.R",Vector3(-0.38,-0.80,0.35))
	direct("forearm.R",Vector3(-0.05,0.4,0.9))
	direct("hand.R",Vector3(sin(gesture_phase*1.6)*0.22*blend,0.9,0.3))
	for title in ["f_pinky.01.R","f_pinky.02.R","f_pinky.03.R","thumb.01.R"]:
		var id:int=bone_ids[title]
		skeleton.set_bone_pose_rotation(id,skeleton.get_bone_rest(id).basis.get_rotation_quaternion()*Quaternion(Vector3.RIGHT,1.1))
	var head_id:int=bone_ids["head"]
	skeleton.set_bone_pose_rotation(head_id,skeleton.get_bone_rest(head_id).basis.get_rotation_quaternion()*Quaternion(Vector3.UP,sin(gesture_phase)*0.20*blend))
func direct(title:String,direction:Vector3):
	var id:int=bone_ids[title]
	var base:Basis=rest_basis[title]
	var desired=Basis(Quaternion(base.y.normalized(),direction.normalized()))*base
	var parent=skeleton.get_bone_parent(id)
	var parent_basis=skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent>=0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(id,(parent_basis.inverse()*desired).get_rotation_quaternion())
	skeleton.force_update_all_bone_transforms()