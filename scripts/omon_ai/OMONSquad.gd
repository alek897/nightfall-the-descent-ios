class_name OMONSquad
extends Node3D

signal squad_state_changed(new_state: OMONStateMachine.SquadState)

var squad_id: int = 0
var comms: OMONComms
var squad_state: OMONStateMachine.SquadState = OMONStateMachine.SquadState.SQUAD_MOVE
var members: Array[Node3D] = []
var initial_count: int = 0
var cover_points: Array[Vector3] = []

func setup(p_id: int, p_comms: OMONComms, p_covers: Array[Vector3]) -> void:
	squad_id = p_id
	comms = p_comms
	cover_points = p_covers

func register_member(unit: Node3D, role: OMONLoadout.Role, exp: OMONLoadout.Experience = OMONLoadout.Experience.EXPERIENCED) -> void:
	members.append(unit)
	initial_count = max(initial_count, members.size())
	var loadout := OMONLoadout.create_preset(role, exp)
	unit.set_meta("omon_role", role)
	unit.set_meta("omon_role_name", loadout.role_display_name)
	if unit.has_method("apply_tactical_loadout"):
		unit.call("apply_tactical_loadout", loadout, comms, self)

func evaluate_morale_and_orders() -> void:
	var alive: int = 0
	for m in members:
		if not is_instance_valid(m):
			continue
		var st = m.get("state")
		if st == null or int(st) != 5:
			alive += 1
	if initial_count >= 2 and float(alive) / float(initial_count) <= 0.5:
		if squad_state != OMONStateMachine.SquadState.SQUAD_RETREAT:
			squad_state = OMONStateMachine.SquadState.SQUAD_RETREAT
			squad_state_changed.emit(squad_state)
			if comms != null and not members.is_empty():
				comms.broadcast(members[0], OMONComms.MsgType.RETREAT, OMONComms.Priority.CRITICAL, global_position)
				comms.broadcast(members[0], OMONComms.MsgType.NEED_BACKUP, OMONComms.Priority.HIGH, global_position)
