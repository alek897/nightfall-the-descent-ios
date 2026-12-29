extends RefCounted
# id: [название, цена, верх, низ, обувь, металл]
const LIST := {
	"street":["Графит",1850,Color("41454b"),Color("151820"),Color("cbc8bb"),0.02],
	"fog":["Дымка",1640,Color("707880"),Color("42424d"),Color("cbc8bb"),0.02],
	"sand":["Песочный",1430,Color("bf995c"),Color("49453a"),Color("cbc8bb"),0.02],
	"ocean":["Волна",1220,Color("206770"),Color("182139"),Color("cbc8bb"),0.02],
	"clay":["Терракота",1010,Color("ad5634"),Color("302a28"),Color("cbc8bb"),0.02],
	"snow":["Снег",800,Color("dedfe4"),Color("3b4656"),Color("cbc8bb"),0.02],
	"pulse":["Пульс",590,Color("87385d"),Color("242538"),Color("cbc8bb"),0.02],
	"denim":["Индиго",380,Color("42597e"),Color("313746"),Color("cbc8bb"),0.02],
	"": ["Обычный", 0],
	"night": ["Ночной костюм", 60000, Color("15161c"), Color("101116"), Color("050505"), 0.2],
	"sport": ["Красный спорт", 45000, Color("c81e2b"), Color("17171a"), Color("f2f2f2"), 0.0],
	"tactic": ["Тактик", 80000, Color("4a5535"), Color("3a3f2c"), Color("2a2018"), 0.0],
	"gold": ["Золотой босс", 250000, Color("d9a521"), Color("181818"), Color("d9a521"), 0.7],
}
const CODE := """shader_type spatial;
uniform sampler2D tex : source_color;
uniform vec4 top : source_color;
uniform vec4 bottom : source_color;
uniform vec4 shoes : source_color;
uniform float metal;
uniform int fabric;

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float l = clamp(dot(c, vec3(0.33)) * 1.6 + 0.45, 0.5, 1.4);
	float z = COLOR.r;
	ALBEDO = c;
 if (z > 0.9) { ALBEDO = top.rgb * l;
  if(fabric==1){vec2 v=fract(UV*34.0); ALBEDO*=0.68+0.34*step(.17,v.x)*step(.17,v.y);}
  if(fabric==2){ALBEDO*=.78+.22*step(.23,fract(UV.y*24.0));}
  if(fabric==3){ALBEDO*=.85+.21*step(.44,fract(UV.x*61.0+UV.y*47.0));} }
 else if (z > 0.6) { ALBEDO = bottom.rgb * l; }
 else if (z > 0.3) { ALBEDO = shoes.rgb * l; }
	METALLIC = z > 0.3 ? metal : 0.0;
	ROUGHNESS = z > 0.3 ? 0.55 - metal * 0.3 : 0.8;
}"""

static func _zone(bone: String) -> float:
	for k in ["Foot", "Toe"]:
		if k in bone: return 0.5
	for k in ["Thigh", "Calf", "Knee", "Pelvis", "Hip"]:
		if k in bone: return 0.75
	for k in ["Waist", "Spine", "Clavicle", "Upperarm", "Forearm", "Elbow"]:
		if k in bone: return 1.0
	return 0.0

static func apply(root: Node, id: String) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null:
			continue
		if not mi.has_meta("base"):
			mi.set_meta("base", mi.mesh)
		mi.mesh = mi.get_meta("base")
		mi.material_override = null
		if id == "" or not LIST.has(id):
			continue
		var sk: Skeleton3D = mi.get_node(mi.skeleton)
		var out := ArrayMesh.new()
		var src: Mesh = mi.mesh
		var old: Material = mi.get_active_material(0)
		for s in src.get_surface_count():
			var a := src.surface_get_arrays(s)
			var n: int = a[Mesh.ARRAY_VERTEX].size()
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / n
			var cols := PackedColorArray()
			cols.resize(n)
			for v in n:
				var best := 0
				for j in per:
					if w[v * per + j] > w[v * per + best]: best = j
				var bind := bones[v * per + best]
				var bn := String(mi.skin.get_bind_name(bind))
				if bn == "": bn = sk.get_bone_name(mi.skin.get_bind_bone(bind))
				cols[v] = Color(_zone(bn), 0, 0)
			a[Mesh.ARRAY_COLOR] = cols
			var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
		mi.mesh = out
		var sh := Shader.new()
		sh.code = CODE
		var m := ShaderMaterial.new()
		m.shader = sh
		if old is BaseMaterial3D:
			m.set_shader_parameter("tex", old.albedo_texture)
		var d: Array = LIST[id]
		m.set_shader_parameter("fabric", (LIST.keys().find(id)%3)+1 if LIST.keys().find(id)<8 else 0)
		for p in [["top", d[2]], ["bottom", d[3]], ["shoes", d[4]], ["metal", d[5]]]:
			m.set_shader_parameter(p[0], p[1])
		mi.material_override = m

static func shop_panel(shop: Control) -> void:
	var box := GridContainer.new()
	box.columns=2
	box.position = Vector2(20, 110)
	box.hide()
	var open := Button.new()
	open.text = "ОДЕЖДА"
	open.position = Vector2(20, 60)
	open.custom_minimum_size = Vector2(180, 44)
	open.pressed.connect(func(): box.visible = not box.visible)
	shop.add_child(open)
	shop.add_child(box)
	for id in LIST:
		var b := Button.new()
		b.custom_minimum_size = Vector2(300, 54)
		b.name = "s_" + id
		box.add_child(b)
		b.pressed.connect(func():
			if id != "" and not id in SettingsManager.owned_skins:
				if SettingsManager.player_money < LIST[id][1]:
					return
				SettingsManager.player_money -= LIST[id][1]
				SettingsManager.owned_skins.append(id)
			SettingsManager.skin = id
			SettingsManager.save_settings()
			apply(shop.get("_preview_player"), id)
			_labels(box))
	_labels(box)
	if shop.get("_preview_player") != null:
		apply(shop.get("_preview_player"), SettingsManager.skin)

static func _labels(box: Node) -> void:
	var i := 0
	for id in LIST:
		var b: Button = box.get_child(i)
		var have: bool = id == "" or id in SettingsManager.owned_skins
		b.text = LIST[id][0] + ("  ✓" if SettingsManager.skin == id else "  надеть" if have else "  ₽ %d" % LIST[id][1])
		i += 1
