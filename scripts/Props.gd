extends RefCounted

static func piece(parent:Node3D,pos:Vector3,size:Vector3,hex:String,kind:=0,shine:=.0)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	var mesh:PrimitiveMesh
	if kind==1:
		var c:=CylinderMesh.new()
		c.top_radius=size.x*.5
		c.bottom_radius=size.z*.5
		c.height=size.y
		c.radial_segments=14
		c.rings=1
		mesh=c
	elif kind==2:
		var s:=SphereMesh.new()
		s.radial_segments=12
		s.rings=6
		s.height=size.y
		s.radius=size.x*.5
		mesh=s
	else:
		var b:=BoxMesh.new()
		b.size=size
		mesh=b
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(hex)
	mat.metallic=shine
	mat.roughness=.32
	mesh.material=mat
	n.mesh=mesh
	n.position=pos
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

static func bone(sk:Skeleton3D,key:String)->Vector3:
	var i:=sk.find_bone(key)
	if i<0 and key=="R_Hand":i=sk.find_bone("mixamorigRightHand")
	if i<0:return sk.global_position+Vector3.UP
	return sk.to_global(sk.get_bone_global_pose(i).origin)

static func item(kind:String)->Node3D:
	var root:=Node3D.new()
	match kind:
		"phone":
			piece(root,Vector3.ZERO,Vector3(.075,.153,.009),"59616e",0,.68)
			piece(root,Vector3(0,0,-.005),Vector3(.071,.147,.002),"2878af")
			piece(root,Vector3(-.016,.054,.006),Vector3(.038,.038,.004),"757984",0,.42)
			for xy in [Vector2(-.026,.063),Vector2(-.008,.046)]:
				piece(root,Vector3(xy.x,xy.y,.012),Vector3(.017,.008,.017),"101624",1,.53).rotation.x=PI/2
				piece(root,Vector3(xy.x,xy.y,.016),Vector3(.009,.002,.009),"4c7096",1,.48).rotation.x=PI/2
		"chain":
			for i in 17:
				var a:=i*TAU/17
				piece(root,Vector3(.131*sin(a),-.12*maxf(0,cos(a)),.17*cos(a)),Vector3(.021,.013,.021),"e2b653",2,.78)
			piece(root,Vector3(0,-.126,.18),Vector3(.043,.012,.043),"f0cb69",1,.68).rotation.x=PI/2
		"clock","smart":
			piece(root,Vector3.ZERO,Vector3(.104,.038,.104),"27272f",1,.39)
			if kind=="smart":
				piece(root,Vector3(.046,0,0),Vector3(.021,.05,.05),"55708c",0,.56)
				piece(root,Vector3(.059,0,0),Vector3(.005,.036,.04),"39babb")
			else:
				piece(root,Vector3(.048,0,0),Vector3(.059,.019,.059),"edce94",1,.89).rotation.z=PI/2
				piece(root,Vector3(.059,0,0),Vector3(.047,.005,.047),"3c4052",1).rotation.z=PI/2
				piece(root,Vector3(.063,.008,0),Vector3(.002,.021,.004),"ffffff")
				piece(root,Vector3(.063,0,.006),Vector3(.002,.004,.015),"ffffff")
		"phones":
			for side in [-1,1]:
				piece(root,Vector3(.109*side,0,0),Vector3(.102,.05,.102),"233049",1,.48).rotation.z=PI/2
				piece(root,Vector3(.138*side,0,0),Vector3(.078,.016,.078),"a5aeb9",1,.65).rotation.z=PI/2
			for i in 11:
				var a:=i*PI/10
				piece(root,Vector3(.116*cos(a),.14*sin(a),0),Vector3(.017,.057,.036),"262933").rotation.z=a
		"folder":
			piece(root,Vector3.ZERO,Vector3(.26,.035,.335),"b97847")
			piece(root,Vector3(.004,.021,.005),Vector3(.236,.012,.312),"faf9ee")
			piece(root,Vector3(0,.03,0),Vector3(.26,.005,.337),"26618b")
			piece(root,Vector3(0,.034,.065),Vector3(.132,.003,.047),"ffffff")
		"food":
			piece(root,Vector3.ZERO,Vector3(.116,.115,.11),"c64224",2)
			piece(root,Vector3(0,.059,0),Vector3(.008,.034,.008),"553d25")
			piece(root,Vector3(.017,.06,0),Vector3(.04,.011,.04),"519533",2)
		"bread":
			piece(root,Vector3.ZERO,Vector3(.139,.08,.14),"bb6226",2)
			for u in [-.04,0,.04]:piece(root,Vector3(u,.032,0),Vector3(.012,.008,.06),"efd195")
		_:
			piece(root,Vector3.ZERO,Vector3(.071,.143,.068),"ed9330" if kind=="juice" else "8dbecb",1)
			piece(root,Vector3(0,.087,0),Vector3(.033,.038,.071),"cee4de",1)
			piece(root,Vector3(0,.117,0),Vector3(.034,.026,.034),"408187",1)
			piece(root,Vector3(0,.005,0),Vector3(.074,.062,.074),"ffebba" if kind=="juice" else "2776aa",1)
			piece(root,Vector3(0,-.015,0),Vector3(.075,.008,.075),"e6fcff",1)
	return root

static func scatter(parent:Node3D,pos:Vector3,paper:bool)->void:
	AudioManager.play_at("paper" if paper else "smash",pos,-2)
	for i in (8 if paper else 11):
		var n:=piece(parent,pos,Vector3(.18,.004,.24) if paper else Vector3(.041,.017,.069),"fff9e5" if paper else "8dc5d7")
		var body:=RigidBody3D.new()
		body.collision_layer=0
		body.collision_mask=1
		body.position=pos
		parent.add_child(body)
		n.reparent(body)
		var c:=CollisionShape3D.new()
		c.shape=BoxShape3D.new()
		c.shape.size=Vector3(.15,.024,.21) if paper else Vector3(.04,.03,.05)
		body.add_child(c)
		body.gravity_scale=.41 if paper else 1
		body.linear_velocity=Vector3(randf_range(-2.2,2.2),randf_range(.42,2.55),randf_range(-1.5,1.5))
		body.angular_velocity=Vector3(randf_range(-8,8),randf_range(-6,6),randf_range(-6,6))
		body.create_tween().tween_callback(body.queue_free).set_delay(3.4)
