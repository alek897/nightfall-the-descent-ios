extends CanvasLayer
const P=preload("res://scripts/Props.gd")
const GOODS={"chain":["Цепь",850],"clock":["Часы",1200],"smart":["Смарт-часы",1900],"phones":["Наушники",760]}
var life:Node3D
var p:Player
var phone:Node3D
var gear:Dictionary={}
var buttons:Array=[]
var panel:=Panel.new()
var action:=Button.new()
var title:=Label.new()
var held:Node3D
var elapsed:=0.0
var kind:=""
var origin:=Vector3.ZERO
var sip:=false
var tab:=""
var mode:=""
var actions:Array=[]

var active_finger:=-11

func _ready()->void:
	p=life.p
	layer=14
	process_priority=14
	phone=P.item("phone")
	life.add_child(phone)
	for id in GOODS:
		gear[id]=P.item(id)
		life.add_child(gear[id])
	var style:=StyleBoxFlat.new()
	style.set_corner_radius_all(39)
	style.set_border_width_all(6)
	style.bg_color=Color("111927")
	style.border_color=Color("58606a")
	panel.add_theme_stylebox_override("panel",style)
	panel.size=Vector2(314,562)
	add_child(panel)
	panel.hide()
	title.position=Vector2(14,47)
	title.size=Vector2(286,67)
	title.add_theme_font_size_override("font_size",22)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)
	var island:=Panel.new()
	var black:=StyleBoxFlat.new()
	black.bg_color=Color.BLACK
	black.set_corner_radius_all(16)
	island.add_theme_stylebox_override("panel",black)
	island.position=Vector2(111,15)
	island.size=Vector2(92,26)
	panel.add_child(island)
	for i in 7:
		var b:=Button.new()
		b.position=Vector2(21,123+i*59)
		b.size=Vector2(272,51)
		b.add_theme_font_size_override("font_size",19)
		var sty:=StyleBoxFlat.new()
		sty.bg_color=Color("215665" if i%2==0 else "28384c")
		sty.set_corner_radius_all(14)
		b.add_theme_stylebox_override("normal",sty)
		panel.add_child(b)
		buttons.append(b)
	action.size=Vector2(364,63)
	action.add_theme_font_size_override("font_size",23)
	action.hide()
	add_child(action)

func _menu(name:String)->void:
	tab=name
	actions=[]
	title.text="Москва     •     "+str(p.money)+" ₽\n"
	if tab=="home":
		title.text+="Городские сервисы"
		actions=[["Карта района","map"],["Аксессуары","gear"],["Клуб «Пульс»","pulse"],["Больница № 12","clinic"],["Служба времени","time"]]
	elif tab=="gear":
		title.text+="Аксессуары"
		for id in GOODS:
			var label:String=GOODS[id][0]
			label+="  •  снять" if id in SettingsManager.worn else ("  •  надеть" if id in SettingsManager.items else "   "+str(GOODS[id][1])+" ₽")
			actions.append([label,id])
		actions.append(["Назад","home"])
	else:
		title.text+="Пульс   /   У стойки"
		actions=[["Вода   •   бесплатно","water"],["Апельсиновый сок   •   90 ₽","juice"],["Яблоко   •   40 ₽","food"]]
	actions.append(["Закрыть","close"])
	for i in buttons.size():
		buttons[i].visible=i<actions.size()
		if i<actions.size():buttons[i].text=actions[i][0]
	panel.show()

func _input(event:InputEvent)->void:
	var touch:=event is InputEventScreenTouch
	if not touch and not (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):return
	var finger:int=event.index if touch else -3
	if not event.pressed:
		if active_finger==finger:
			active_finger=-11
			get_viewport().set_input_as_handled()
		return
	var point:Vector2=event.position
	var id:=""
	if panel.visible and panel.get_global_rect().has_point(point):
		for i in actions.size():
			if buttons[i].get_global_rect().has_point(point):id=actions[i][1]
	elif action.visible and action.get_global_rect().has_point(point):id=mode
	else:return
	active_finger=finger
	get_viewport().set_input_as_handled()
	select(id)

func select(id:String)->void:
	if id=="":return
	AudioManager.play_ui_apply()
	if id in ["home","gear","bar"]:_menu(id);return
	if id in GOODS:
		if id not in SettingsManager.items:
			if p.money<GOODS[id][1]:
				title.text="Недостаточно денег"
				return
			p.money-=int(GOODS[id][1])
			SettingsManager.items.append(id)
		if id in SettingsManager.worn:SettingsManager.worn.erase(id)
		else:
			if id=="clock":SettingsManager.worn.erase("smart")
			if id=="smart":SettingsManager.worn.erase("clock")
			SettingsManager.worn.append(id)
		SettingsManager.save_settings()
		_menu("gear")
		return
	if id=="clinic" or id=="pulse":
		var goal:=Vector3(28,0,55) if id=="clinic" else Vector3(-48,0,55)
		title.text=("Больница" if id=="clinic" else "Клуб")+"   •   %d м\n"%int(p.position.distance_to(goal))+("Восточнее, у полиции" if id=="clinic" else "Западнее магазина")
		return
	if id=="time":
		title.text=Time.get_time_string_from_system(false)
		return
	if id=="heal":
		p.hp=p.max_hp
		life.get_parent().touch_controls._show_toast("Здоровье восстановлено")
	if id=="map":
		life.get_parent().get_node("CityMap")._open=true
		p.is_fire_held=false
		p.stick_input=Vector2.ZERO
	if id in ["water","juice","food"]:
		var cost:=90 if id=="juice" else (40 if id=="food" else 0)
		if p.money<cost:
			title.text="Недостаточно денег"
			return
		if mode!="bar":return
		p.money-=cost
		p.hp=minf(p.max_hp,p.hp+(9 if cost==0 else 24))
		life.bar_time=1.1
		consume(id,Vector3(-41.62,1.37,49.48))
	if p.is_on_phone:p.toggle_phone()
	panel.hide()

func consume(id:String,at:Vector3)->void:
	if held:return
	p.equip_weapon("fist")
	p.is_on_phone=false
	kind=id
	origin=at
	held=P.item(kind)
	life.add_child(held)
	held.position=at
	elapsed=0
	sip=false

func _drop(node:Node3D,dir:Vector3)->void:
	var body:=RigidBody3D.new()
	body.collision_layer=0
	body.collision_mask=1
	body.position=node.global_position
	life.add_child(body)
	node.reparent(body)
	var c:=CollisionShape3D.new()
	var shape:=CapsuleShape3D.new()
	shape.height=.225
	shape.radius=.042
	c.shape=shape
	body.add_child(c)
	body.linear_velocity=dir*2.8+Vector3.UP*1.88
	body.angular_velocity=Vector3(6,4,2)
	body.contact_monitor=true
	body.max_contacts_reported=1
	var start:=body.position.y+.18
	body.body_entered.connect(func(_other):
		if start-body.position.y>1.1:
			P.scatter(life,body.position,false)
			body.queue_free()
		else:AudioManager.play_at("land",body.position,-12,1.4)
	,CONNECT_ONE_SHOT)
	body.create_tween().tween_callback(body.queue_free).set_delay(4)

func _process(dt:float)->void:
	var pos:=p.position
	var view:=get_viewport().get_visible_rect().size
	panel.position=Vector2(view.x-420,(view.y-562)*.5)
	action.position=Vector2(view.x*.5-182,view.y-145)
	if p.is_dead or p.vehicle!=null or life.get_parent().touch_controls._pause_open:
		panel.hide()
		action.hide()
		phone.hide()
		if held:
			held.queue_free()
			held=null
		for n in gear.values():n.hide()
		return
	var ref:=p.model_pivot.global_basis.orthonormalized()
	var sk:=p._skel
	var head:=P.bone(sk,"Head")
	var wrist:=P.bone(sk,"L_Hand")
	phone.visible=p.is_on_phone and not p.is_dead
	if phone.visible:
		phone.global_transform=Transform3D(ref*Basis(Vector3.UP,PI/2),P.bone(sk,"R_Hand")+ref.z*.035)
		if not panel.visible:_menu("home")
	elif panel.visible and tab!="bar":panel.hide()
	for key in gear:
		var n:Node3D=gear[key]
		n.visible=key in SettingsManager.worn and p.vehicle==null
		if not n.visible:continue
		n.global_basis=ref
		if key=="chain":n.global_position=head-Vector3.UP*.101
		elif key=="phones":n.global_position=head+Vector3.UP*.049
		else:
			var arm:Vector3=(P.bone(sk,"L_Forearm")-wrist).normalized()
			n.global_position=wrist+arm*.052
			n.global_basis=Basis(Quaternion(ref.y,arm))*ref
	mode=""
	if not p.is_dead and p.vehicle==null and not held and not life.get_parent().touch_controls._pause_open:
		if pos.distance_to(Vector3(-41.65,.08,50))<2.15 and pos.z>=49.4:mode="bar"
		if pos.distance_to(Vector3(28,.08,49))<2.86 and p.hp<p.max_hp:mode="heal"
	if panel.visible and tab=="bar" and mode!="bar":panel.hide()
	action.visible=mode!="" and not panel.visible
	action.text="МЕНЮ  •  ПУЛЬС" if mode=="bar" else "ПОЛУЧИТЬ ПОМОЩЬ"
	if not held:return
	if p.is_dead or p.vehicle!=null or p.equipped_weapon!="fist":
		held.queue_free()
		held=null
		return
	elapsed+=dt
	var lift:=smoothstep(.66,1.36,elapsed)-smoothstep(2.12,2.64,elapsed)
	var take:=smoothstep(.14,.63,elapsed)
	var f:=ref.z
	var goal:=pos+f*.36-ref.x*.19+Vector3.UP*1.16
	goal=goal.lerp(origin,1.0-smoothstep(.54,.95,elapsed))
	goal=goal.lerp(head+f*.228-ref.x*.067+Vector3.UP*.003,lift)
	p.gun_pose.arm("R",goal,pos-ref.x*.55+Vector3.UP*.88,f,ref.x,.88)
	held.global_position=origin.lerp(P.bone(sk,"R_Hand")+f*.061+ref.x*.052,take)
	held.global_basis=ref*Basis(Vector3.RIGHT,-lift*(1.15 if kind in ["water","juice"] else .21))
	if elapsed>1.4 and not sip:
		sip=true
		AudioManager.play_sfx("sip" if kind in ["water","juice"] else "paper",-8)
	if elapsed>=2.63:
		if kind in ["water","juice"]:_drop(held,f-ref.x*.38)
		else:held.queue_free()
		held=null
