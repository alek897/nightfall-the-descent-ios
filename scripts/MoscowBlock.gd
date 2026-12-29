extends Node3D
## Игровой квартал. Координаты заданы в метрах относительно старой сцены города.
const BASE := "res://assets/moscow/"
const DOORS := [-33.0,-24.0,-15.0,8.0]
const SHOP := [["Продукты",80,12.0],["Выпечка",120,20.0],["Аптечка",250,35.0]]
const CROSSINGS := [Vector2(-91.95,-143.37),Vector2(-95.03,-20.22),Vector2(87.2,-104.02),Vector2(82.93,23.02)]
var player: Player
var touch: TouchControls
var _phase := 0.0
var _gate := []
var _lamps := []
var _cops := []
var _lights := []
var _night := []
var _near := false
var _sections: Array[Node3D] = []
var _extra_lamps: Array[OmniLight3D] = []
var _detail_distance := 24.0
var _last_floor := -1
var _budget := 1

func _stairs() -> void:
	var ramp := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var plank := BoxShape3D.new()
	var angle := atan2(4.05,5.98)
	plank.size = Vector3(3.47,0.14,Vector2(4.05,5.98).length()+0.04)
	shape.shape = plank
	ramp.rotation.x = angle
	ramp.position = Vector3(14.93,2.165,50.11)-ramp.basis.y*0.07
	ramp.add_child(shape)
	add_child(ramp)
	for edge in [13.25,16.62]:
		var rail := CollisionShape3D.new()
		var wall := BoxShape3D.new()
		wall.size = Vector3(.1,1.55,plank.size.z-1.42)
		rail.shape = wall
		rail.position = Vector3(edge-14.93,.74,-.27)
		ramp.add_child(rail)
	# Ограждение проёма от узкой верхней площадки.
	_solid(Vector3(14.84,4.65,54.2),Vector3(3.47,1.01,.09))
	for t in 3: _box(self,Vector3(14.84,4.43+t*.35,54.2),Vector3(3.47,.046,.055),"64707e")
	for x in [13.19,14.84,16.49]: _box(self,Vector3(x,4.65,54.2),Vector3(.05,1.02,.05),"64707e")

func _quality() -> void:
	var q := clampi(SettingsManager.video_quality,0,3)
	if OS.has_feature("ios") and OS.get_model_name() in ["iPhone10,3","iPhone10,6","iPhone X"]: q=mini(q,1)
	_detail_distance = [17.0,22.0,28.0,36.0][q]
	_budget = [1,2,3,4][q]

func _additional_lights(pos: Vector3, indoor: bool) -> void:
	# Меняем видимость только при переходе из одной зоны в другую.
	var near: Array[OmniLight3D] = []
	if indoor:
		for lamp in _extra_lamps:
			var d := pos.distance_squared_to(lamp.position)
			if d>31.0: continue
			if (lamp.position.y>6.3)!=(pos.y>2.68) and lamp.position.x<13: continue
			var i := 0
			while i<near.size() and pos.distance_squared_to(near[i].position)<d: i+=1
			if i<_budget:
				near.insert(i,lamp)
				if near.size()>_budget: near.pop_back()
	for lamp in _extra_lamps:
		lamp.visible = lamp in near

var _clerks: Array[Node3D] = []

func _make_clerks() -> void:
	var shop_body: Mesh
	var material: ShaderMaterial
	for i in 3:
		var actor: Node3D = load("res://characters/player.glb").instantiate()
		var bounds := player._compute_mesh_aabb(actor)
		var k: float = [1.88,1.80,1.85][i]/maxf(.1,bounds.size.y)
		actor.position = Vector3(DOORS[i]+.99,.093-bounds.position.y*k,48.15)
		actor.scale=Vector3.ONE*k
		add_child(actor)
		var mesh: MeshInstance3D = actor.find_children("*","MeshInstance3D",true,false)[0]
		if i==0:
			preload("res://scripts/police/PlayerSkins.gd").apply(actor,"night")
			shop_body=mesh.mesh
			material=mesh.material_override
		mesh.mesh=shop_body
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cloth := material.duplicate() as ShaderMaterial
		cloth.set_shader_parameter("top",[Color("286044"),Color("ab6842"),Color("d7ebe8")][i])
		mesh.material_override=cloth
		var anim := player._find_animation_player(actor)
		if anim:
			anim.play("idle",0.0,.83+.08*i)
			anim.advance(.36*i)
		_clerks.append(actor)

func _service(pos: Vector3) -> void:
	for actor in _clerks:
		var to := pos-actor.position
		actor.visible=to.length_squared()<136.0 and absf(to.x)<6.8
		if actor.visible:
			actor.process_mode=Node.PROCESS_MODE_INHERIT if to.length_squared()<51 else Node.PROCESS_MODE_DISABLED
			actor.rotation.y=lerp_angle(actor.rotation.y,clampf(atan2(to.x,maxf(to.z,.9)),-.58,.58),.29)
		else:
			actor.process_mode=Node.PROCESS_MODE_DISABLED

var _timer := 0.0

var _opened := [false,false,false,false]
var _active := -1
var _colliders := {}
var _materials := {}
var _cube := BoxMesh.new()
var _lens := CylinderMesh.new()
var _shop_label: String:
	get:
		if _active < 0: return ""
		if _active == 3: return "СПРАВКА"
		return "%s • %d ₽" % [SHOP[_active][0],SHOP[_active][1]]

func setup(p: Player, controls: TouchControls) -> void:
	player = p
	touch = controls
	add_to_group("district")
	_lens.radial_segments = 12
	_lens.rings = 1
	_lens.top_radius = 0.145
	_lens.bottom_radius = 0.145
	_lens.height = 0.055
	add_child(load(BASE+"street.glb").instantiate())
	_quality()
	SettingsManager.settings_changed.connect(_quality)
	for key in ["market","bakery","pharmacy","reception","upper","avenue"]:
		var sector: Node3D = load(BASE+key+".glb").instantiate()
		add_child(sector)
		_sections.append(sector)
		for surface in sector.find_children("*","MeshInstance3D",true,false):
			surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stairs()
	for point in [Vector3(14.8,5.33,50.6),Vector3(11.03,7.36,46.46),Vector3(6.12,7.36,50.03),Vector3(1.25,7.36,53.3),Vector3(5.75,7.36,53.3),Vector3(10.25,7.36,53.25),Vector3(1.22,7.36,46.52),Vector3(5.74,7.36,46.5),Vector3(1.51,3.37,48.45),Vector3(6.45,3.34,46.36),Vector3(-24,2.49,49.3),Vector3(-33,3.31,48.95),Vector3(-15,3.28,49.16)]:
		var lamp := OmniLight3D.new()
		lamp.position = point
		lamp.omni_range = 5.72
		lamp.omni_attenuation = 1.27
		lamp.light_energy = 1.04
		lamp.light_color = Color("ffd596") if point.x==-24 else Color("eff6ff")
		lamp.visible = false
		add_child(lamp)
		_extra_lamps.append(lamp)
	for a in JSON.parse_string(FileAccess.get_file_as_string(BASE+"block.json")):
		_solid(Vector3(a[0],a[1],a[2]),Vector3(a[3],a[4],a[5]))
	_forest()
	_signals()
	for i in DOORS.size():
		var panels := []
		for side in [-1,1]:
			var door := Node3D.new()
			add_child(door)
			door.position = Vector3(DOORS[i]+0.59*side,1.55,55.17)
			for edge in [-1,1]:
				_box(door,Vector3(edge*0.565,0,0),Vector3(0.05,2.92,0.06),"303f4a")
				_box(door,Vector3(0,edge*1.43,0),Vector3(1.15,0.06,0.06),"303f4a")
			_box(door,Vector3(0,0,0),Vector3(1.1,2.81,0.02),"84acbe",false,true)
			_box(door,Vector3(0,-0.19,0),Vector3(1.14,0.085,0.08),"e1e4d8")
			panels.append(door)
		_gate.append(panels)
		var light := OmniLight3D.new()
		light.position = Vector3(DOORS[i],3.45,50.6)
		light.omni_range = 9.2 if i==3 else 7.0
		light.light_color = [Color("ffeed6"),Color("ffd59f"),Color("e7fcff"),Color("deeafe")][i]
		light.light_energy = 1.25
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lights.append(light)
	for x in [-44.0,-39.0,-10.0,-2.55,18.34,32.0]:
		var street := SpotLight3D.new()
		street.position = Vector3(x,4.94,57.85)
		street.rotation.x = -PI/2
		street.light_color = Color("ffdcad")
		street.spot_range = 10.0
		street.spot_angle = 56
		street.light_energy = 2.0
		street.shadow_enabled = false
		street.visible = false
		add_child(street)
		_night.append(street)
	touch.district = self
	_make_clerks()

func _solid(at: Vector3, size: Vector3, tree := false) -> void:
	var cell := Vector3i(floori(at.x/28),int(tree),floori(at.z/28))
	if not _colliders.has(cell):
		var body := StaticBody3D.new()
		body.position = Vector3(cell.x*28,0,cell.z*28)
		body.set_meta("surf","wood" if tree else "concrete")
		add_child(body)
		_colliders[cell]=body
	var holder: StaticBody3D = _colliders[cell]
	var cs := CollisionShape3D.new()
	if tree:
		var trunk := CylinderShape3D.new()
		trunk.height = size.y
		trunk.radius = size.x*0.5
		cs.shape = trunk
	else:
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
	cs.position = at-holder.position
	holder.add_child(cs)
	if size.y < 0.14 or at.y-size.y*0.5>2.1: return
	var half := size*0.5
	for x in range(floori(at.x-half.x),ceili(at.x+half.x)):
		for z in range(floori(at.z-half.z),ceili(at.z+half.z)):
			var key := Vector2i(x,z)
			if CityNav.grid.is_in_boundsv(key): CityNav.grid.set_point_solid(key)

func _forest() -> void:
	var trees: Array = JSON.parse_string(FileAccess.get_file_as_string(BASE+"trees.json"))
	var groups := {}
	var meshes: Array[Mesh] = []
	for kind in ["birch","lime"]:
		var scene: Node = load(BASE+kind+".glb").instantiate()
		var mi: MeshInstance3D = scene.find_children("*","MeshInstance3D",true,false)[0]
		meshes.append(mi.mesh)
		scene.free()
	for t in trees:
		var key := Vector3i(floori(t[0]/48.0),int(t[2]),floori(t[1]/48.0))
		if not groups.has(key): groups[key]=[]
		var pos := Vector3(t[0],0,t[1])
		groups[key].append(Transform3D(Basis(Vector3.UP,t[4]).scaled(Vector3.ONE*t[3]),pos))
		_solid(pos+Vector3.UP*1.7,Vector3(0.35*t[3],3.4,0.35*t[3]),true)
	for key in groups:
		var node := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.y]
		mm.instance_count = groups[key].size()
		for i in mm.instance_count: mm.set_instance_transform(i,groups[key][i])
		node.multimesh = mm
		node.visibility_range_end = 48.0 + clampf(SettingsManager.draw_distance,30,100)*0.69
		node.visibility_range_end_margin = 7.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if SettingsManager.video_quality<2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(node)

func _mat(hex: String, lit := false, glass := false) -> StandardMaterial3D:
	var key := hex+str(lit)+str(glass)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(hex)
		if lit:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.emission_enabled = true
			mat.emission = Color(hex)
			mat.emission_energy_multiplier = 1.25
		if glass:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a = 0.24
		_materials[key] = mat
	return _materials[key]

func _box(parent: Node3D, at: Vector3, size: Vector3, hex: String, lit := false, glass := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _cube
	node.position = at
	node.scale = size
	node.material_override = _mat(hex,lit,glass)
	node.visibility_range_end = 78.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func _signals() -> void:
	for j in CROSSINGS.size()+1:
		var local := j==CROSSINGS.size()
		var pos: Vector2 = Vector2(5.9,59.77) if local else CROSSINGS[j]
		var yaw := PI*0.5 if local else (-0.0247 if pos.x<0 else -0.0337)
		var rot := Basis(Vector3.UP,yaw)
		var mid := Vector3(pos.x,0,pos.y)
		for way in [-1,1]:
			var post := Node3D.new()
			add_child(post)
			post.position = mid+rot*Vector3((2.68 if local else 4.45)*way,0,-2.12*way)
			post.rotation.y = yaw + (PI if way==1 else 0.0)
			_box(post,Vector3(0,1.58,0),Vector3(0.105,3.14,0.11),"59616a")
			_solid(post.position+Vector3.UP*1.52,Vector3(.17,3.04,.17))
			_box(post,Vector3(0,3.16,0),Vector3(.47,1.33,.31),"1a2127")
			var bulbs := []
			for k in 3:
				var y := 3.57-0.41*k
				_box(post,Vector3(0,y+0.177,0.21),Vector3(.4,.041,.24),"273039")
				var lens := MeshInstance3D.new()
				lens.mesh = _lens
				lens.rotation.x = PI/2
				lens.position = Vector3(0,y,.163)
				lens.visibility_range_end = 77
				lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				post.add_child(lens)
				bulbs.append(lens)
			_lamps.append([j,bulbs,-1])
		if local:
			for i in 7:
				_box(self,mid+Vector3(0,.083,(i-3)*.68),Vector3(3.5,.012,.37),"e8e2ca")
	_refresh()

func state(index: int) -> int:
	var t := fmod(_phase+index*4.7,26.0)
	if t<13.0: return 2
	if t<15.5: return 1
	if t<25.0: return 0
	return 3

func _refresh() -> void:
	for item in _lamps:
		var mode := state(item[0])
		if mode == item[2]: continue
		item[2] = mode
		for i in 3:
			var on := i==mode or (mode==3 and i<2)
			item[1][i].material_override = _mat(["fa2722","ffad11","28ed72"][i] if on else "182424",on)

func stop_for_signal(at: Vector3, dir: Vector3, speed: float) -> bool:
	for i in CROSSINGS.size():
		if state(i)==2: continue
		var offset: Vector2 = CROSSINGS[i]-Vector2(at.x,at.z)
		var along := offset.dot(Vector2(dir.x,dir.z))
		if absf(offset.x)>5.6 or along<3.3 or along>8.6+speed*speed/14.0: continue
		if state(i)==1 and along<5.0+speed*speed/20.0: continue
		return true
	return false

func _staff() -> void:
	if not _cops.is_empty(): return
	for points in [[Vector3(6.5,0.15,46.96)],[Vector3(9.1,0.15,51.7),Vector3(4.72,0.15,51.7)],
		[Vector3(7.9,.14,46.95)],[Vector3(11.1,.15,53.49),Vector3(5.5,.15,53.49)],
		[Vector3(10.32,4.21,50),Vector3(4.9,4.21,50)],[Vector3(11.3,4.2,46.3),Vector3(11.3,4.2,49.6)]]:
		var cop: Node3D = get_parent()._spawn_cop(points[0],points)
		if cop!=null:
			cop.set_meta("station",true)
			_cops.append(cop)

func _counter() -> int:
	if player.is_dead or player.vehicle!=null or player.global_position.y>2.0: return -1
	var pos := player.global_position
	for i in 3:
		if absf(pos.x-DOORS[i])<2.9 and pos.z>49.1 and pos.z<51.6: return i
	if absf(pos.x-6.6)<3.38 and pos.z>48.5 and pos.z<50.36: return 3
	return -1

func buy() -> void:
	var i := _counter()
	if i<0: return
	if i==3:
		touch._show_toast("Приём слева. Лестница на второй этаж справа.",2.5)
		return
	if player.hp>=player.max_hp:
		touch._show_toast("Здоровье уже восстановлено")
		return
	if player.money<SHOP[i][1]:
		touch._show_toast("Недостаточно денег")
		return
	player.money -= int(SHOP[i][1])
	if i<2 and get_parent().has_node("DistrictLife"):
		get_parent().get_node("DistrictLife").public_ui.consume("food" if i==0 else "bread",Vector3(DOORS[i],1.21,49.71))
	player.hp = minf(player.max_hp,player.hp+SHOP[i][2])
	
	AudioManager.play_ui_apply()
	touch._show_toast("Покупка • "+str(SHOP[i][0]))

func _physics_process(delta: float) -> void:
	_phase += delta
	_timer -= delta
	if _timer>0.0: return
	_timer = 0.1
	_refresh()
	var pos := player.global_position
	_service(pos)
	_active = _counter()
	var inside := false
	var street_dist := absf(pos.z-50.0)
	for i in 3:
		_sections[i].visible = street_dist<_detail_distance and absf(pos.x-DOORS[i])<_detail_distance and pos.y<9
	var station := absf(pos.x-8.0)<_detail_distance+4 and street_dist<_detail_distance
	_sections[3].visible = station and (pos.y<4.1 or pos.x>10.0)
	_sections[4].visible = station and (pos.y>1.1 or pos.x>10.0 or pos.z>55.0)
	_sections[5].visible = street_dist<48.0 and absf(pos.x-8)<65.0
	for i in DOORS.size():
		var dx := absf(pos.x-DOORS[i])
		var dz := absf(pos.z-55.22)
		var open := dx<1.72 and dz<2.85 and pos.y<2.7 and player.vehicle==null
		if i==3 and get_meta("escort",false):open=true
		if open!=_opened[i]:
			_opened[i] = open
			for n in 2:
				var leaf: Node3D = _gate[i][n]
				leaf.create_tween().tween_property(leaf,"position:x",DOORS[i]+(-1.0 if n==0 else 1.0)*(1.76 if open else .59),.24).set_trans(Tween.TRANS_SINE)
		var room := dx<(9.0 if i==3 else 4.5) and pos.z<55.4 and pos.z>(44.6 if i==3 else 46.6) and pos.y<(8.0 if i==3 else 4.0)
		_lights[i].visible = (room and pos.y<3.0) or open
		inside = inside or room
	player.set_meta("under_roof",inside or player.get_meta("venue",false))
	_additional_lights(pos,inside)
	var level := (2 if pos.y>3.83 else 1) if inside and pos.x>-1.0 else 0
	if level!=_last_floor:
		if level==2: touch._show_toast("Этаж 2   •   Архив, кабинеты и камеры",1.95)
		if level==1 and _last_floor==0: touch._show_toast("Этаж 1   •   Приём слева, лестница справа",1.95)
		_last_floor = level
	var night: bool = (get_parent()._world != null and get_parent()._world._windows.visible)
	for street in _night:
		street.visible = night and street.global_position.distance_squared_to(pos)<169.0
	var d := pos.distance_to(Vector3(8,0,50))
	if d<47.0: _staff()
	if (d<47.0)!=_near:
		_near = d<47.0
		for cop in _cops:
			if is_instance_valid(cop) and not cop.is_aggro and cop.hp>0:
				cop.process_mode = Node.PROCESS_MODE_INHERIT if _near else Node.PROCESS_MODE_DISABLED
				cop.visible = _near
