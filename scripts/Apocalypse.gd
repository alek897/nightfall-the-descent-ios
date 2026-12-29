extends Node3D
@onready var player:Player=$Player
@onready var touch:TouchControls=$TouchControls
var nav:=AStarGrid2D.new()
var wave:=0
var kills:=0
var next:=2.8
var label:=Label.new()
var was_dead:=false
var cleared:=false
var beacon:=OmniLight3D.new()
const EXIT:=Vector3(19,.1,-39)
const START:=Vector3(-20,.1,34)
var spots:Array[Vector3]=[]
var outlines:Array[Rect2]=[]
var clock:=0.0

func _ready()->void:
	set_meta("quarantine",true)
	player.set_physics_process(false)
	nav.region=Rect2i(-44,-47,89,95)
	nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	var street:Node3D=preload("res://assets/quarantine/street.glb").instantiate()
	street.scale=Vector3.ONE*6.5
	street.position.y=.435
	add_child(street)
	add_child(preload("res://assets/quarantine/fringe.glb").instantiate())
	var world:=StaticBody3D.new()
	add_child(world)
	for row in JSON.parse_string(FileAccess.get_file_as_string("res://assets/quarantine/walls.json")):
		var box:=BoxShape3D.new()
		box.size=Vector3(row[3],row[4],row[5])
		var cs:=CollisionShape3D.new()
		cs.position=Vector3(row[0],row[1],row[2])
		cs.shape=box
		world.add_child(cs)
		if row[1]<0:continue
		if row[4]>2 and minf(row[3],row[5])>1:outlines.append(Rect2(row[0]-row[3]*.5,row[2]-row[5]*.5,row[3],row[5]))
		for x in range(ceili(row[0]-row[3]*.5-.75),floori(row[0]+row[3]*.5+.75)+1):
			for y in range(ceili(row[2]-row[5]*.5-.75),floori(row[2]+row[5]*.5+.75)+1):
				if nav.is_in_bounds(x,y):nav.set_point_solid(Vector2i(x,y))
	for x in range(-36,38,4):
		for z in range(-40,44,5):
			if not nav.is_point_solid(Vector2i(x,z)) and nav.get_id_path(Vector2i(-20,34),Vector2i(x,z)).size()>1:
				spots.append(Vector3(x,.1,z))
	var w:=WorldEnvironment.new()
	var e:=Environment.new()
	e.background_mode=Environment.BG_SKY
	e.sky=Sky.new()
	var sky:=PanoramaSkyMaterial.new()
	sky.panorama=preload("res://assets/quarantine/horizon.jpg")
	e.sky.sky_material=sky
	e.background_energy_multiplier=.57
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("92aab9")
	e.ambient_light_energy=.78
	e.fog_enabled=true
	e.fog_light_color=Color("687e83")
	e.fog_density=.027
	e.fog_sky_affect=.54
	w.environment=e
	add_child(w)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-24,-54,0)
	sun.light_energy=1.14
	sun.light_color=Color("ffd6a2")
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=28
	add_child(sun)
	var lamp:=SpotLight3D.new()
	lamp.position=Vector3(.68,.17,-.24)
	lamp.light_color=Color("e9f5ff")
	lamp.spot_range=23
	lamp.spot_angle=31
	lamp.light_energy=4.2
	get_viewport().get_camera_3d().add_child(lamp)
	add_child(beacon)
	beacon.position=EXIT+Vector3.UP*2
	beacon.light_color=Color("ff473b")
	beacon.omni_range=12
	var marker:=Label3D.new()
	marker.text="ЭВАКУАЦИЯ"
	marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test=true
	marker.fixed_size=true
	marker.pixel_size=.0012
	marker.font_size=36
	beacon.add_child(marker)
	beacon.hide()
	var hud:=CanvasLayer.new()
	add_child(hud)
	hud.layer=9
	hud.add_child(label)
	label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	label.position+=Vector2(-275,20)
	label.size=Vector2(550,50)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",23)
	label.add_theme_constant_override("outline_size",7)
	label.modulate=Color("ffe1c5")
	var audio:=AudioStreamPlayer.new()
	audio.stream=AudioManager.make_loop("wind")
	audio.bus="World"
	audio.volume_db=-8
	add_child(audio)
	audio.play()
	player.spawn_position=START
	player.position=START
	touch.setup(player,player.camera_rig)
	player.equip_weapon("ak74")
	player.set_physics_process(true)

func cell(p:Vector3)->Vector2i:
	var at:=Vector2i(roundi(p.x),roundi(p.z))
	for r in 5:
		for i in range(-r,r+1):
			for j in range(-r,r+1):
				var a:=at+Vector2i(i,j)
				if nav.is_in_boundsv(a) and not nav.is_point_solid(a):return a
	return Vector2i(-20,34)

func route(a:Vector3,b:Vector3)->PackedVector2Array:
	return nav.get_point_path(cell(a),cell(b))

func defeated()->void:
	kills+=1
	if kills%4==0:
		player.add_ammo("ak74",18)
		player.hp=minf(player.max_hp,player.hp+14)
		touch._show_toast("+18 патронов   •   +14 здоровья")

func _wave()->void:
	wave+=1
	next=5
	var available:=spots.filter(func(a):return a.distance_to(player.position)>10 and a.distance_to(player.position)<29)
	available.shuffle()
	for i in 3+wave:
		var unit=preload("res://scripts/Infected.gd").new()
		unit.player=player
		unit.brute=wave>=2 and i==0
		unit.runner=i%3==2
		unit.position=available.pop_back() if not available.is_empty() else spots.pick_random()
		add_child(unit)
	AudioManager.play_sfx("snarl",-6,.67)

func _process(dt:float)->void:
	if cleared:return
	clock+=dt
	if player.is_dead:
		was_dead=true
		return
	if was_dead:
		for z in get_tree().get_nodes_in_group("infected"):z.queue_free()
		wave=0
		next=3
		kills=0
		was_dead=false
		beacon.hide()
		player.equip_weapon("ak74")
		return
	var count:=get_tree().get_node_count_in_group("infected")
	if count>0:
		if count==1:
			var z:Node3D=get_tree().get_first_node_in_group("infected")
			if not z.has_meta("marked"):
				var mark:=Label3D.new()
				mark.text="◆"
				mark.modulate=Color("ff9872")
				mark.position.y=2.7
				mark.pixel_size=.001
				mark.fixed_size=true
				mark.no_depth_test=true
				mark.billboard=BaseMaterial3D.BILLBOARD_ENABLED
				z.add_child(mark)
				z.set_meta("marked",true)
		label.text="КАРАНТИН     /     ВОЛНА  %d из 3     •     ОСТАЛОСЬ  %d"%[wave,count]
	elif wave<3:
		next-=dt
		label.text="СИГНАЛ ТРЕВОГИ     /     ВОЛНА %d ЧЕРЕЗ %d"%[wave+1,ceili(next)]
		if next<=0:_wave()
	else:
		beacon.show()
		beacon.light_energy=5+sin(6*clock)*3
		label.text="К ВЫХОДУ     /     %d м"%roundi(player.position.distance_to(EXIT))
		if player.position.distance_to(EXIT)<3:
			cleared=true
			player.money+=5000
			label.text="ЭВАКУАЦИЯ   •   %d ИЗ 15    /    +5 000 ₽"%kills
			await get_tree().create_timer(3).timeout
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
