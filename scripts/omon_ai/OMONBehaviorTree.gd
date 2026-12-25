class_name OMONBehaviorTree
extends Node

## Компактное тактическое дерево решений (поддерживает подмену на LimboAI BTPlayer при установке аддона).
func decide_state(ctx: Dictionary) -> OMONStateMachine.State:
	if bool(ctx.get("is_dead", false)):
		return OMONStateMachine.State.DEAD
	if bool(ctx.get("is_downed", false)):
		return OMONStateMachine.State.DOWNED
	if bool(ctx.get("grenade_threat", false)):
		return OMONStateMachine.State.TAKE_COVER_FROM_GRENADE
	if bool(ctx.get("needs_reload", false)):
		return OMONStateMachine.State.RELOAD
	if bool(ctx.get("can_arrest", false)):
		return OMONStateMachine.State.ARREST
	if bool(ctx.get("has_visual", false)):
		var dist: float = float(ctx.get("target_dist", 20.0))
		if bool(ctx.get("should_suppress", false)):
			return OMONStateMachine.State.SUPPRESS
		if bool(ctx.get("can_peek", false)):
			return OMONStateMachine.State.PEEK_SHOOT
		if dist > 26.0:
			return OMONStateMachine.State.ADVANCE
		return OMONStateMachine.State.COVER
	if bool(ctx.get("has_lkp", false)):
		if bool(ctx.get("target_in_vehicle", false)):
			return OMONStateMachine.State.VEHICLE_CHASE
		return OMONStateMachine.State.PURSUE
	return OMONStateMachine.State.HOLD
