class_name OMONStateMachine
extends Node

enum State {
	IDLE, PATROL, ADVANCE, SUPPRESS, PEEK_SHOOT, COVER,
	BREACH, CLEAR_ROOM, THROW_GRENADE, RELOAD, ARREST,
	PURSUE, VEHICLE_CHASE, TAKE_COVER_FROM_GRENADE,
	DOWNED, DEAD, HOLD, EVACUATE_CIVILIANS, NEGOTIATE, REGROUP,
}

enum SquadState {
	SQUAD_MOVE, SQUAD_BREACH, SQUAD_CLEAR, SQUAD_ARREST,
	SQUAD_RETREAT, SQUAD_HOLD_PERIMETER, SQUAD_SEARCH,
}

signal state_changed(old_state: State, new_state: State)

const PRIORITY: Dictionary = {
	State.DEAD: 100,
	State.DOWNED: 95,
	State.TAKE_COVER_FROM_GRENADE: 90,
	State.RELOAD: 75,
	State.ARREST: 65,
	State.PEEK_SHOOT: 60,
	State.SUPPRESS: 58,
	State.THROW_GRENADE: 55,
	State.BREACH: 52,
	State.CLEAR_ROOM: 50,
	State.COVER: 45,
	State.ADVANCE: 40,
	State.PURSUE: 38,
	State.VEHICLE_CHASE: 37,
	State.NEGOTIATE: 35,
	State.EVACUATE_CIVILIANS: 30,
	State.REGROUP: 28,
	State.HOLD: 20,
	State.PATROL: 15,
	State.IDLE: 10,
}

var current_state: State = State.IDLE
var state_time: float = 0.0

func tick(delta: float) -> void:
	state_time += delta

func request_state(next_state: State, force: bool = false) -> bool:
	if current_state == State.DEAD:
		return false
	if next_state == current_state:
		return true
	var cur_p: int = int(PRIORITY.get(current_state, 0))
	var next_p: int = int(PRIORITY.get(next_state, 0))
	if not force and next_p < cur_p and state_time < 0.45:
		return false
	var prev: State = current_state
	current_state = next_state
	state_time = 0.0
	state_changed.emit(prev, next_state)
	return true
