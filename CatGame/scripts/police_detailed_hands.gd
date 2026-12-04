extends Node3D
## Replaces the coarse skinned hands with articulated, rounded geometry.
func build(skeleton:Skeleton3D,model:Node3D):
	var hand_bones:Dictionary={}
	for side in ["L","R"]:
		var hand=skeleton.find_bone("hand."+side)
		for i in range(skeleton.get_bone_count()):
			var ancestor=i
			while ancestor>=0:
				if ancestor==hand:
					hand_bones[i]=true
					break
				ancestor=skeleton.get_bone_parent(ancestor)
	for instance in model.find_children("*","MeshInstance3D",true,false):
		if not instance.mesh is ArrayMesh or instance.skin==null:continue
		var replacement=ArrayMesh.new()
		for surface in range(instance.mesh.get_surface_count()):
			var arrays=instance.mesh.surface_get_arrays(surface)
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var bones=arrays[Mesh.ARRAY_BONES]
			var weights=arrays[Mesh.ARRAY_WEIGHTS]
			var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				for v in range(vertices.size()):indices.append(v)
			var influences=int(bones.size()/vertices.size())
			var keep=PackedInt32Array()
			for triangle in range(0,indices.size(),3):
				var hand_weight=0.0
				for corner in range(3):
					var vertex=indices[triangle+corner]
					for j in range(influences):
						var bind=int(bones[vertex*influences+j])
						var bone=instance.skin.get_bind_bone(bind)
						if bone<0:bone=skeleton.find_bone(instance.skin.get_bind_name(bind))
						if hand_bones.has(bone):hand_weight+=weights[vertex*influences+j]/3.0
				if hand_weight<0.45:
					for corner in range(3):keep.append(indices[triangle+corner])
			arrays[Mesh.ARRAY_INDEX]=keep
			replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			replacement.surface_set_material(replacement.get_surface_count()-1,instance.mesh.surface_get_material(surface))
		instance.mesh=replacement
	var skin=StandardMaterial3D.new()
	skin.albedo_color=Color(0.46,0.22,0.085)
	skin.roughness=0.65
	var nail=StandardMaterial3D.new()
	nail.albedo_color=Color(0.60,0.36,0.22)
	nail.roughness=0.48
	for side in ["L","R"]:
		var attachment=BoneAttachment3D.new()
		attachment.name="DetailedHand"+side
		attachment.bone_name="hand."+side
		skeleton.add_child(attachment)
		ellipsoid(attachment,Vector3(0,0.032,0),Vector3(0.030,0.040,0.013),skin)
		segment(attachment,Vector3.ZERO,Vector3(0,0.022,0),0.014,skin)
		for finger in range(4):
			var x=(float(finger)-1.5)*0.014
			var length=[0.060,0.065,0.059,0.047][finger]
			var curled=side=="R" and finger>0
			var start=Vector3(x,0.062,0)
			var a=start+Vector3(0,length*0.43,0)
			var b=a+Vector3(0,length*0.32*(0.1 if curled else 1.0),length*0.32 if curled else -0.002)
			var c=b+Vector3(0,-length*0.25 if curled else length*0.25,length*0.13 if curled else 0)
			segment(attachment,start,a,0.0065,skin)
			segment(attachment,a,b,0.0058,skin)
			segment(attachment,b,c,0.005,skin)
			ellipsoid(attachment,c+Vector3(0,-0.004,-0.004),Vector3(0.0036,0.005,0.001),nail)
		var sign_x=-1.0 if side=="R" else 1.0
		segment(attachment,Vector3(sign_x*0.023,0.025,0),Vector3(sign_x*0.042,0.042,0.005),0.008,skin)
		segment(attachment,Vector3(sign_x*0.042,0.042,0.005),Vector3(sign_x*0.038,0.062,0.01),0.0065,skin)
func ellipsoid(parent:Node3D,pos:Vector3,size:Vector3,mat:Material):
	var mesh=MeshInstance3D.new()
	var sphere=SphereMesh.new()
	sphere.radius=1
	sphere.height=2
	sphere.radial_segments=16
	sphere.rings=8
	mesh.mesh=sphere
	mesh.material_override=mat
	mesh.position=pos
	mesh.scale=size
	parent.add_child(mesh)
func segment(parent:Node3D,a:Vector3,b:Vector3,radius:float,mat:Material):
	var mesh=MeshInstance3D.new()
	var capsule=CapsuleMesh.new()
	capsule.radius=radius
	capsule.height=a.distance_to(b)+radius*2
	capsule.radial_segments=12
	capsule.rings=4
	mesh.mesh=capsule
	mesh.material_override=mat
	mesh.position=(a+b)/2
	mesh.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	parent.add_child(mesh)