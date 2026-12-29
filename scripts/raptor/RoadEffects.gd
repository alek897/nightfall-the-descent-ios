extends Node3D
## Один буфер на автомобиль, максимум 96 участков на каждую заднюю шину.
const CAP := 192
var marks: MultiMesh
var last := {}
var cursor := 0
var smoke := {}
var driver: Node3D
var head: Skeleton3D
var neck := -1
var rest := Quaternion.IDENTITY
var horn: AudioStreamPlayer3D

func seat() -> void:
	var car := get_parent() as RaptorVehicle
	if is_instance_valid(driver):
		return
	driver = load("res://characters/player.glb").instantiate()
	car._body_pivot.add_child(driver)
	driver.process_mode = Node.PROCESS_MODE_DISABLED
	var rig := driver.find_children("*","Skeleton3D",true,false)
	if rig.is_empty():
		unseat()
		return
	head = rig[0]
	var hip := head.find_bone("Hip")
	if hip<0: hip = head.find_bone("Pelvis")
	if hip<0:
		unseat()
		return
	preload("res://scripts/police/PlayerSkins.gd").apply(driver,SettingsManager.skin)
	driver.scale = Vector3.ONE*car._driver_node._model_scale*0.85
	head.reset_bone_poses()
	preload("res://scripts/police/Pose.gd").limbs(head,driver,Vector3(0,-0.18,1),Vector3(0,-1,0.38),Vector3(0,-0.83,0.55),Vector3(0,0.27,1),0.12)
	var height := 0.68 if car is DodgeVehicle else (0.84 if car is ExplorerVehicle else 0.99)
	driver.position = Vector3(0.43,height,0.23) - car._body_pivot.to_local(head.to_global(head.get_bone_global_pose(hip).origin))
	neck = head.find_bone("NeckTwist01")
	if neck>=0: rest = head.get_bone_pose_rotation(neck)

func unseat() -> void:
	if is_instance_valid(driver): driver.queue_free()
	driver = null
	head = null
	stop()

func stop() -> void:
	last.clear()
	for emitter in smoke.values(): emitter.emitting = false

func _make_marks() -> void:
	var node := MultiMeshInstance3D.new()
	add_child(node)
	node.top_level = true
	node.global_transform = Transform3D.IDENTITY
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks = MultiMesh.new()
	marks.transform_format = MultiMesh.TRANSFORM_3D
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.04,0.036,0.035,0.41)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var plane := PlaneMesh.new()
	plane.material = mat
	plane.size = Vector2.ONE
	marks.mesh = plane
	marks.instance_count = CAP
	marks.visible_instance_count = 0
	node.multimesh = marks

func update(car: RaptorVehicle, slip: float) -> void:
	if is_instance_valid(head) and neck>=0:
		head.set_bone_pose_rotation(neck,rest*Quaternion(Vector3.UP,clampf(car.steering*0.68,-0.26,0.26)))
	if slip<0.38 or car.speed_kmh<13.0 or car._contacts<2:
		if not last.is_empty() or not smoke.is_empty(): stop()
		return
	if marks==null: _make_marks()
	for item in car._wheels:
		if item.front: continue
		var wheel: VehicleWheel3D = item.phys
		if not wheel.is_in_contact():
			last.erase(wheel)
			if smoke.has(wheel): smoke[wheel].emitting = false
			continue
		var start_ray := wheel.global_position+Vector3.UP*0.2
		var ray := PhysicsRayQueryParameters3D.create(start_ray,start_ray-Vector3.UP*(wheel.wheel_radius+0.55),1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			last.erase(wheel)
			if smoke.has(wheel): smoke[wheel].emitting = false
			continue
		var up: Vector3 = hit.normal
		var point: Vector3 = hit.position + up*0.018
		if not smoke.has(wheel):
			var puff := CPUParticles3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(0.54,0.54)
			quad.material = Prewarm.smoke_mat
			puff.mesh = quad
			puff.local_coords = false
			puff.amount = 9
			puff.lifetime = 0.53
			puff.gravity = Vector3.UP*0.75
			puff.initial_velocity_min = 0.12
			puff.initial_velocity_max = 0.6
			puff.color = Color(0.68,0.68,0.7,0.19)
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(puff)
			smoke[wheel] = puff
		smoke[wheel].global_position = point
		smoke[wheel].emitting = slip>0.58
		var start: Vector3 = last.get(wheel,point)
		var path := point-start
		if last.has(wheel) and path.length()<0.34: continue
		last[wheel] = point
		if path.length()<0.1 or path.length()>2.4 or up.y<0.6: continue
		var side := up.cross(path).normalized()
		var basis := Basis(side*0.23,up,path*1.06)
		marks.set_instance_transform(cursor,Transform3D(basis,(point+start)*0.5))
		cursor = (cursor+1)%CAP
		marks.visible_instance_count = mini(CAP,marks.visible_instance_count+1)

func honk() -> void:
	if horn==null:
		horn = AudioStreamPlayer3D.new()
		add_child(horn)
		horn.unit_size = 12.0
		horn.max_distance = 70.0
		var data := PackedByteArray()
		var rate := 22050
		var hz := 425.0 if get_parent() is DodgeVehicle else 373.0
		data.resize(17640)
		for i in 8820:
			var t := float(i)/rate
			var env := smoothstep(0.0,0.012,t)*(1.0-smoothstep(0.26,0.4,t))
			var a := TAU*hz*t
			var tone := sin(a)+0.81*sin(a*1.195)+0.33*sin(2.0*a)+0.19*sin(3.585*a)
			data.encode_s16(i*2,int(11300.0*env*tone))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = rate
		stream.data = data
		horn.stream = stream
	horn.play()
