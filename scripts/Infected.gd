extends CharacterBody3D

var hp:=60.0
var brute:=false
var runner:=false
var player:Player
var skin:Node3D
var height:=1.82
var cooldown:=0.0
var attack:=0.0
var hurt:=0.0
var recalc:=0.0
var path:=PackedVector2Array()
var voice:=1.0
var speed:=1.3
var anim:AnimationPlayer

func _ready()->void:
	add_to_group("infected")
	hp=165 if brute else (42 if runner else 70)
	height=2.38 if brute else (1.68 if runner else 1.85)
	speed=1.16 if brute else (3.95 if runner else randf_range(1.44,1.92))
	collision_layer=4
	collision_mask=7
	var shape:=CapsuleShape3D.new()
	shape.height=height
	shape.radius=.47 if brute else .33
	var cs:=CollisionShape3D.new()
	cs.shape=shape
	cs.position.y=height*.5
	add_child(cs)
	skin=load("res://assets/quarantine/"+("brute" if brute else "walker")+".glb").instantiate()
	add_child(skin)
	skin.scale=Vector3.ONE*height/(3.69 if brute else 2.82)
	skin.position.z=-.27
	skin.position.x=.105 if brute else 0.0
	anim=player._find_animation_player(skin)
	if anim:
		for key in anim.get_animation_list():
			if key=="RESET": continue
			anim.get_animation(key).loop_mode=Animation.LOOP_LINEAR
			anim.play(key)
			anim.advance(randf_range(.1,2.6))
			break
	voice=randf_range(.4,5.0)

func head_point()->Vector3: return global_position+Vector3.UP*height*.9
func chest_point()->Vector3: return global_position+Vector3.UP*height*.61
func is_head_hit(p:Vector3)->bool: return p.y-global_position.y>height*.77
func melee_hit(amount:float,heavy:bool,dir:Vector3,at:Vector3)->void:
	take_damage(amount*1.65,heavy,at,dir)

func take_damage(amount:float,head:bool,_at:Vector3,_dir:Vector3)->void:
	if hp<=0: return
	hp-=amount*(2.65 if head else 1.0)
	hurt=.18
	if hp>0: return
	remove_from_group("infected")
	for n in get_children():
		if n is Label3D:n.hide()
	collision_layer=0
	collision_mask=0
	set_physics_process(false)
	if anim: anim.pause()
	AudioManager.play_at("snarl",position,-6,.69)
	get_parent().defeated()
	var t:=create_tween()
	t.tween_property(skin,"rotation:x",-1.52,.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_interval(2)
	t.tween_property(self,"position:y",-1.5,.9)
	t.tween_callback(queue_free)

func _physics_process(dt:float)->void:
	if player.is_dead or hp<=0:return
	cooldown-=dt
	hurt-=dt
	voice-=dt
	var d:=player.global_position-position
	d.y=0
	var dist:=d.length()
	var reach:=2.1 if brute else 1.5
	if voice<0 and dist<20:
		AudioManager.play_at("snarl",position,-5,.76 if brute else (1.2 if runner else .98))
		voice=randf_range(5,12)
	recalc-=dt
	if recalc<=0:
		recalc=randf_range(.33,.58)
		path=get_parent().route(position,player.global_position)
	var dir:=d.normalized()
	while path.size()>0 and path[0].distance_to(Vector2(position.x,position.z))<1.1:path.remove_at(0)
	if path.size()>0 and dist>2.1:
		dir=Vector3(path[0].x-position.x,0,path[0].y-position.z).normalized()
	rotation.y=lerp_angle(rotation.y,atan2(dir.x,dir.z),minf(1,dt*7.8))
	if dist<reach and cooldown<=0 and hurt<=0:
		attack=.67
		cooldown=1.5
	var motion:=speed
	if attack>0:
		var previous:=attack
		attack=maxf(0,attack-dt)
		motion=0
		if previous>.28 and attack<=.28 and dist<reach+.29 and hurt<=0:
			var ray:=PhysicsRayQueryParameters3D.create(chest_point(),player.global_position+Vector3.UP,1)
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				player.take_damage(23.0 if brute else 11.0)
				AudioManager.play_at("punch_heavy",position,-1)
	elif dist<reach-.24: motion=0
	if hurt>0:motion=-.85
	var lunge:=sin(PI*attack/.67)
	skin.rotation.x=lunge*.29-maxf(0,hurt)*1.2
	skin.position.z=-.27+lunge*.31
	if anim:anim.speed_scale=.54 if motion==0 else (1.1 if brute else speed*.86)
	velocity=Vector3(dir.x*motion,-3,dir.z*motion)
	move_and_slide()
