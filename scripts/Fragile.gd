extends StaticBody3D
const Props=preload("res://scripts/Props.gd")
var paper:=false
var broken:=false
func _ready()->void:
	var box:=BoxShape3D.new()
	box.size=Vector3(.28,.32,.28) if paper else Vector3(.36,1.43,.36)
	var c:=CollisionShape3D.new()
	c.shape=box
	c.position.y=box.size.y*.5
	add_child(c)
	if paper:
		for i in 4:
			var f=Props.item("folder")
			add_child(f)
			f.position=Vector3(0,.048*i,0)
			f.rotation.y=randf_range(-.2,.2)
	else:
		Props.piece(self,Vector3(0,.45,0),Vector3(.36,.9,.36),"e0dedd")
		Props.piece(self,Vector3(0,.73,.176),Vector3(.28,.24,.033),"374458")
		Props.piece(self,Vector3(0,1.14,0),Vector3(.34,.47,.31),"468bb9",1)
		Props.piece(self,Vector3(0,1.37,0),Vector3(.24,.08,.34),"629cc3",1)
func on_shot(point:Vector3,_dir:Vector3)->void:
	if broken:return
	broken=true
	Props.scatter(get_parent(),point,paper)
	queue_free()
