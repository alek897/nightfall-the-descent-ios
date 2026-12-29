extends Node3D
const P=preload("res://scripts/Props.gd")
const Pose=preload("res://scripts/police/Pose.gd")
const WALK=[Vector3(8,.09,58),Vector3(8,.09,53.7),Vector3(14.9,.09,53.7),Vector3(14.9,.09,53.1),Vector3(14.9,4.14,47.12),Vector3(14.9,4.14,46.1),Vector3(11.29,4.14,46.1),Vector3(11.29,4.14,50),Vector3(5.75,4.14,50),Vector3(5.75,4.14,53)]
var p:Player
var block:Node3D
var people:Array=[]
var lights:Array=[]
var t:=0.0
var fear:=0.0
var dialog:=1.0
var chat:=false
var last:=0
var paired:Array=[]
var escort_time:=0.0
var escort:Array=[]
var gear:Array=[]
var beat:=AudioStreamPlayer3D.new()
var venues:Array=[]
var doctor:Node3D
var host:Node3D
var public_ui:CanvasLayer
var bar_time:=0.0
var radio_cd:=0.0
var _phase:=0
var message:=0
var dispatch:=1.0
var low:=false

func _ready()->void:
	process_priority=8
	p=get_parent().player
	low=SettingsManager.video_quality<2 or (OS.has_feature("ios") and OS.get_model_name() in ["iPhone10,3","iPhone10,6","iPhone X"])
	block=get_parent().get_node("MoscowBlock")
	for id in ["pulse","hospital"]:
		var scene:Node3D=load("res://assets/moscow/"+id+".glb").instantiate()
		add_child(scene)
		venues.append(scene)
		for a in JSON.parse_string(FileAccess.get_file_as_string("res://assets/moscow/"+id+".json")):
			block._solid(Vector3(a[0],a[1],a[2]),Vector3(a[3],a[4],a[5]))
	for row in [[-50,48,"f22888"],[-45,51,"37caff"],[28,50,"fff9ec"],[22,47,"a8dbff"],[34,47,"a8dbff"]]:
		var l:=OmniLight3D.new()
		l.position=Vector3(row[0],3.2,row[1])
		l.light_color=Color(row[2])
		l.omni_range=8.5
		l.light_energy=2.6
		l.visible=false
		add_child(l)
		lights.append(l)
	beat.stream=AudioManager.make_loop("club")
	beat.bus="World"
	beat.position=Vector3(-48,2,47)
	beat.max_distance=20
	beat.unit_size=6.8
	add_child(beat)
	for a in [[2.97,.09,52.9],[10.97,.09,46.47],[3,4.14,46.2],[10.4,4.14,53.38],[6.35,1.16,48.1],[8.2,1.16,48.1],[23,.07,54],[34,.07,50.25]]:
		var obj=preload("res://scripts/Fragile.gd").new()
		obj.position=Vector3(a[0],a[1],a[2])
		obj.paper=a[1]==1.16
		add_child(obj)
	for i in (6 if low else 8):
		var a:=Vector3(-52+12*i,0,56.55+.76*(i%2))
		var actor:=person(a,i,"walk")
		actor.set_meta("sign",1 if i%2==0 else -1)
	for i in 2:
		var guy:=person(Vector3(-26.2+i*1.35,.025,56.22),i+2,"chat")
		guy.rotation.y=PI*.5 if i==0 else -PI*.5
		paired.append(guy)
	public_ui=preload("res://scripts/Pocket.gd").new()
	public_ui.life=self
	add_child(public_ui)

func person(pos:Vector3,i:int,job:String,uniform:=false)->Node3D:
	var pivot:=Node3D.new()
	add_child(pivot)
	pivot.position=pos
	var actor:Node3D=load("res://assets/models/police_officer.glb" if uniform else "res://characters/player.glb").instantiate()
	var bounds:=p._compute_mesh_aabb(actor)
	var k:float=(1.69+.041*(i%6))/maxf(.1,bounds.size.y)
	actor.scale=Vector3.ONE*k
	actor.position.y=-bounds.position.y*k
	pivot.add_child(actor)
	var mesh:MeshInstance3D=actor.find_children("*","MeshInstance3D",true,false)[0]
	if not uniform:
		var ref:MeshInstance3D=block._clerks[0].find_children("*","MeshInstance3D",true,false)[0]
		mesh.mesh=ref.mesh
		var mat:ShaderMaterial=ref.material_override.duplicate()
		mat.set_shader_parameter("top",Color(["a24739","223456","d9cec0","367777","b8955b","61324c","393c45","756c8a","eafafa"][i%9]))
		mat.set_shader_parameter("bottom",Color(["26304c","282529","5d5757","424344"][i%4]))
		mesh.material_override=mat
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var anim:=p._find_animation_player(actor)
	var sk:Skeleton3D=actor.find_children("*","Skeleton3D",true,false)[0]
	var record:={"pivot":pivot,"job":job,"i":i,"sk":sk,"anim":anim,"base":pos,"speed":1.05+.092*(i%5)}
	people.append(record)
	_play(record,"idle",.93)
	anim.advance(.213*i)
	return pivot

func _play(a:Dictionary,key:String,speed:float)->void:
	var anim:AnimationPlayer=a.anim
	if not anim.has_animation(key):
		for name in anim.get_animation_list():
			if name.begins_with(key):key=name;break
	if anim.has_animation(key):
		if anim.current_animation!=key:
			anim.get_animation(key).loop_mode=Animation.LOOP_LINEAR
			anim.play(key,.23)
		anim.speed_scale=speed

func _route(dist:float)->Vector3:
	if dist<0:return WALK[0]+Vector3.BACK*(-dist)
	for i in range(1,WALK.size()):
		var a:Vector3=WALK[i-1]
		var length:=a.distance_to(WALK[i])
		if dist<length:return a.lerp(WALK[i],dist/length)
		dist-=length
	return WALK.back()

func _interior()->void:
	if absf(p.position.x+48)<25 and not host:
		host=person(Vector3(-41.6,.07,47.94),6,"host")
		for i in (5 if low else 7):
			var stage:=i<2
			person(Vector3(-49.42+2.84*i if stage else -50.6+(i-2)*1.31,.53 if stage else .12,46.95 if stage else 50.2+1.7*(i%2)),i,"dance").rotation.y=0 if stage else PI
		person(Vector3(-54,.08,50),2,"club")
	if absf(p.position.x-28)<23 and not doctor:
		doctor=person(Vector3(28,.07,47.15),8,"clinic")
		person(Vector3(21,.07,48.29),3,"clinic").rotation.y=PI
	if absf(p.position.x-8)<28 and escort.is_empty():
		escort=[person(WALK[0],5,"detainee"),person(WALK[0],6,"guard",true)]

func _police()->void:
	for i in block._cops.size():
		var cop=block._cops[i]
		if not is_instance_valid(cop) or cop._skel==null:continue
		if not cop.has_meta("carrying"):
			var kind:String=["water","folder","food","folder","water","folder"][i%6]
			var f:=P.item(kind)
			add_child(f)
			cop.set_meta("carrying",true)
			gear.append([cop,f,kind,i])
	for row in gear:
		var cop=row[0]
		if not is_instance_valid(row[1]):continue
		var f:Node3D=row[1]
		if not is_instance_valid(cop):f.queue_free();continue
		if cop.is_aggro or cop.hp<=0 or (fear>0 and p.position.distance_to(cop.position)<11):
			if f.visible:
				if row[2]=="folder":
					var fallen:=RigidBody3D.new()
					fallen.position=f.global_position
					fallen.collision_mask=1
					fallen.collision_layer=0
					add_child(fallen)
					var c:=CollisionShape3D.new()
					c.shape=BoxShape3D.new()
					c.shape.size=Vector3(.26,.045,.33)
					fallen.add_child(c)
					fallen.add_child(P.item("folder"))
					fallen.linear_velocity=Vector3(.61,1.3,.54)
					fallen.angular_velocity=Vector3(3,4,1)
					fallen.create_tween().tween_callback(fallen.queue_free).set_delay(4)
				P.scatter(self,f.global_position,row[2]=="folder")
				if radio_cd<0:
					AudioManager.play_at("radio_in",cop.position,-3)
					radio_cd=8
			f.queue_free()
			continue
		f.visible=cop.visible and cop.position.distance_to(p.position)<16
		if not f.visible:continue
		var sk:Skeleton3D=cop._skel
		var ref:Node3D=cop._model_pivot
		var sip:=0.0 if row[2]=="folder" else smoothstep(.46,.91,sin(t*1.27+row[3]))
		Pose.aim(sk,"R_Upperarm","R_Forearm",Vector3(-.32,-.86,.36+sip*.5),ref)
		Pose.aim(sk,"R_Forearm","R_Hand",Vector3(.33,.03+sip,1.0-sip*1.31),ref)
		f.global_position=P.bone(sk,"R_Hand")+ref.global_basis.z*.053
		f.global_basis=ref.global_basis.orthonormalized()*Basis(Vector3.RIGHT,-sip*1.1)

func _process(dt:float)->void:
	t+=dt
	fear=maxf(0,fear-dt)
	radio_cd-=dt
	if last!=p._shot_count or (p._strike_t>0 and p._strike_t<.28):
		last=p._shot_count
		fear=5.8
	var pos:=p.position
	var club:=absf(pos.x+48)<9 and absf(pos.z-50)<5.4
	var hospital:=absf(pos.x-28)<9 and absf(pos.z-50)<5.4
	p.set_meta("venue",club or hospital)
	venues[0].visible=pos.distance_squared_to(Vector3(-48,0,50))<9500
	venues[1].visible=pos.distance_squared_to(Vector3(28,0,50))<10240
	if pos.distance_squared_to(beat.position)<360:
		if not beat.playing:beat.play()
		beat.volume_db=-6.0 if club else -19.0
	elif beat.playing:beat.stop()
	for j in lights.size():
		var l:OmniLight3D=lights[j]
		l.visible=l.position.distance_squared_to(pos)<130 and (j<3 or not low)
		if j<2:l.light_energy=3.4+.7*sin(t*TAU*2+j*PI)
	_phase=(_phase+1)%15
	if _phase==1 and absf(pos.z-50)<30:_interior()
	if not escort.is_empty() and fear<=0:
		escort_time=fmod(escort_time+dt,61)
		block.set_meta("escort",escort_time<6)
	dialog-=dt
	if paired[0].position.distance_squared_to(pos)<55 and dialog<0 and fear<=0:
		AudioManager.play_at("talk2" if chat else "talk1",paired[int(chat)].position+Vector3.UP*1.55,-3)
		dialog=26 if chat else 3.3
		chat=not chat
	if pos.distance_to(Vector3(7,1,49))<8.7 and p.wanted_stars==0 and fear<=0 and not p.is_dead:
		dispatch-=dt
		if dispatch<=0:
			match message:
				0:
					AudioManager.play_at("duty1",Vector3(6.5,1.68,47),0)
					dispatch=4.7
				1:
					AudioManager.play_at("radio_in",Vector3(7.5,1.54,48),-8)
					dispatch=.28
				2:
					AudioManager.play_at("duty2",Vector3(7.5,1.54,48),-3)
					dispatch=3.69
				3:
					AudioManager.play_at("radio_out",Vector3(7.5,1.54,48),-7)
					dispatch=51
			message=(message+1)%4
	bar_time=maxf(0,bar_time-dt)
	for a in people:
		var node:Node3D=a.pivot
		var job:String=a.job
		var i:int=a.i
		var close:=node.position.distance_squared_to(pos)<(412 if low else 1100)
		if job=="walk" or job=="chat":
			if job=="walk" or fear>0:
				var sg:int=node.get_meta("sign",1)
				if fear>0:sg=1 if node.position.x>pos.x else -1
				if absf(node.position.x)>54:sg=-1 if node.position.x>0 else 1
				node.set_meta("sign",sg)
				node.position.x=clampf(node.position.x+sg*dt*(4.6 if fear>0 else a.speed),-54.1,54.1)
				node.rotation.y=lerp_angle(node.rotation.y,sg*PI*.5,minf(dt*6,1))
				if close:_play(a,"run" if fear>0 else "walk",1.12 if fear>0 else a.speed*.71)
			elif job=="chat":
				node.position=node.position.move_toward(a.base,1.32*dt)
				if node.position.distance_to(a.base)>.04:
					node.rotation.y=signf(a.base.x-node.position.x)*PI*.5
					if close:_play(a,"walk",.9)
				else:
					node.rotation.y=PI*.5 if i==2 else -PI*.5
					if close:_play(a,"idle",.93)
		elif job in ["detainee","guard"]:
			var d:=escort_time-2.5-(1.04 if job=="guard" else 0.0)
			var along:=clampf(d,-1.04,32.25 if job=="guard" else 37.0)
			node.position=_route(along)
			var heading:=_route(along+.1)-node.position
			if heading.length()>.01:node.rotation.y=lerp_angle(node.rotation.y,atan2(heading.x,heading.z),minf(1,dt*8))
			close=close and escort_time<47 and (job!="guard" or escort_time<39)
			if close:
				_play(a,"walk" if d>0 and d<=along and heading.length()>.01 else "idle",.79)
				if job=="detainee":
					for side in ["L","R"]:
						var side_x:=1 if side=="L" else -1
						Pose.aim(a.sk,side+"_Upperarm",side+"_Forearm",Vector3(.16*side_x,.76,.25) if escort_time<1.4 else Vector3(.12*side_x,-.88,-.46),node)
						Pose.aim(a.sk,side+"_Forearm",side+"_Hand",Vector3(0,1,0) if escort_time<1.4 else Vector3(-.58*side_x,.4,-.54),node)
		elif job in ["host","dance","club"]:
			close=close and absf(pos.x+48)<13 and absf(pos.z-50)<13
			if close and job=="dance":
				var phase:=TAU*t+i*.81
				node.position=a.base+Vector3(.16*sin(phase),.055*absf(sin(phase)),.065*cos(phase))
				node.rotation.y=(0.0 if i<2 else PI)+.36*sin(phase*.5)
				node.rotation.z=.068*sin(phase)
				for s in ["R","L"]:
					var side:=1 if s=="L" else -1
					Pose.aim(a.sk,s+"_Upperarm",s+"_Forearm",Vector3(side*.52,.75*sin(phase*.5+i*side),.42),node)
					Pose.aim(a.sk,s+"_Forearm",s+"_Hand",Vector3(side*.21,.7,.42*cos(phase)),node)
			if close and job=="host" and bar_time>0:
				Pose.aim(a.sk,"R_Upperarm","R_Forearm",Vector3(-.22,-.5,.9),node)
				Pose.aim(a.sk,"R_Forearm","R_Hand",Vector3(.3,.24,1),node)
		elif job=="clinic":close=close and absf(pos.x-28)<13
		node.visible=close
		node.process_mode=Node.PROCESS_MODE_INHERIT if close else Node.PROCESS_MODE_DISABLED
	_police()
