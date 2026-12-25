class_name OMONSquadManager
extends Node

signal radio_event(sender: String, phrase: String)

var comms: OMONComms
var active_squads: Array[OMONSquad] = []
var cover_points: Array[Vector3] = []
var _eval_timer: float = 0.0
var _next_squad_id: int = 1

func _ready() -> void:
	comms = OMONComms.new()
	comms.name = "OMONComms"
	add_child(comms)
	comms.radio_message_sent.connect(_on_radio_message)

func _on_radio_message(sender_name: String, text: String, _msg_type: OMONComms.MsgType, _priority: OMONComms.Priority, _pos: Vector3) -> void:
	radio_event.emit(sender_name, text)

func register_cover_points(points: Array[Vector3]) -> void:
	cover_points = points

func create_squad(owner_parent: Node3D, members: Array[Node3D]) -> OMONSquad:
	var sq := OMONSquad.new()
	sq.name = "OMONSquad_%d" % _next_squad_id
	owner_parent.add_child(sq)
	sq.setup(_next_squad_id, comms, cover_points)
	_next_squad_id += 1

	var roles: Array[OMONLoadout.Role] = [
		OMONLoadout.Role.SQUAD_LEADER,
		OMONLoadout.Role.SHIELD,
		OMONLoadout.Role.ASSAULTER,
		OMONLoadout.Role.GRENADIER,
		OMONLoadout.Role.MEDIC,
		OMONLoadout.Role.MARKSMAN,
		OMONLoadout.Role.BREACHER,
		OMONLoadout.Role.NEGOTIATOR,
	]
	for i in members.size():
		var r: OMONLoadout.Role = roles[i % roles.size()]
		var exp: OMONLoadout.Experience = OMONLoadout.Experience.VETERAN if i == 0 else OMONLoadout.Experience.EXPERIENCED
		sq.register_member(members[i], r, exp)

	active_squads.append(sq)
	return sq

func _process(delta: float) -> void:
	_eval_timer += delta
	if _eval_timer >= 0.75:
		_eval_timer = 0.0
		if comms != null:
			comms.cleanup_stale_intel()
		for sq in active_squads:
			if is_instance_valid(sq):
				sq.evaluate_morale_and_orders()

func on_wanted_level_changed(stars: int) -> void:
	if stars == 4 and comms != null:
		comms.broadcast(null, OMONComms.MsgType.ROADBLOCK, OMONComms.Priority.HIGH, Vector3.ZERO)
	elif stars >= 5 and comms != null:
		comms.broadcast(null, OMONComms.MsgType.BLOCK_STREET, OMONComms.Priority.CRITICAL, Vector3.ZERO)
