class_name OMONComms
extends Node

enum Priority { LOW = 0, NORMAL = 1, HIGH = 2, CRITICAL = 3 }

enum MsgType {
	CONTACT_VISUAL, CONTACT_BUILDING, CONTACT_VEHICLE, ARMED_SUSPECT,
	COVER_ME, ENTERING, CLEAR, CLEARING, RETREAT, REGROUP, GRENADE, SMOKE,
	RELOADING, DOWNED, NEED_MEDIC, DRAGGING_ALLY,
	ARREST_ORDER, ARREST_FORCE, ARRESTED, ESCORTING,
	PURSUIT_VEHICLE, BLOCK_STREET, ROADBLOCK, NEED_BACKUP,
}

signal radio_message_sent(sender_name: String, text: String, msg_type: MsgType, priority: Priority, world_pos: Vector3)
signal tactical_picture_updated()

class TargetIntel:
	var target_id: int = -1
	var target_ref: WeakRef = null
	var last_known_pos: Vector3 = Vector3.ZERO
	var last_known_vel: Vector3 = Vector3.ZERO
	var last_seen_time: float = -999.0
	var is_armed: bool = false
	var is_in_vehicle: bool = false
	var has_hostage: bool = false
	var reported_by_id: int = -1

const PHRASES: Dictionary = {
	MsgType.CONTACT_VISUAL: ["Вижу цель!", "Контакт!"],
	MsgType.CONTACT_BUILDING: ["Цель в здании!", "Ушёл в помещение!"],
	MsgType.CONTACT_VEHICLE: ["Он в машине, уходит!", "Цель в транспорте!"],
	MsgType.ARMED_SUSPECT: ["Подозреваемый вооружён!", "Оружие в руках!"],
	MsgType.COVER_ME: ["Прикрой!", "Перемещаюсь, прикрой!"],
	MsgType.ENTERING: ["Вхожу!", "Заходим!"],
	MsgType.CLEAR: ["Чисто!", "Сектор чист!"],
	MsgType.CLEARING: ["Зачищаю!", "Проверяю угол!"],
	MsgType.RETREAT: ["Отходим! Слишком много огня!", "Тактический отход!"],
	MsgType.REGROUP: ["Перестраиваемся!", "Сбор в точке!"],
	MsgType.GRENADE: ["Граната!", "В укрытие, граната!"],
	MsgType.SMOKE: ["Дымовая!", "Ставлю дым!"],
	MsgType.RELOADING: ["Перезаряжаюсь!", "Пустой, прикрой!"],
	MsgType.DOWNED: ["Ранен!", "Нужна помощь!"],
	MsgType.NEED_MEDIC: ["Нужен медик!", "Медика на позицию!"],
	MsgType.DRAGGING_ALLY: ["Прикройте, тащу его!", "Вытаскиваю раненого!"],
	MsgType.ARREST_ORDER: ["На колени! Руки за голову!", "Бросить оружие!"],
	MsgType.ARREST_FORCE: ["Сопротивление — применяю силу!", "Фиксирую цель!"],
	MsgType.ARRESTED: ["Задержан!", "Цель под контролем!"],
	MsgType.ESCORTING: ["Конвоируем!", "Веду задержанного!"],
	MsgType.PURSUIT_VEHICLE: ["Он в машине, преследуем!", "Погоня!"],
	MsgType.BLOCK_STREET: ["Перекрыть улицу!", "Закрыть отход!"],
	MsgType.ROADBLOCK: ["Блокпост на перекрёстке!", "Выставляем заслон!"],
	MsgType.NEED_BACKUP: ["Нужна поддержка!", "Вызываю подкрепление!"],
}

var intel_by_target_id: Dictionary = {}
var reserved_covers: Dictionary = {}
var danger_zones: Array[Dictionary] = []
var _last_phrase_time: Dictionary = {}

@export var min_radio_cooldown: float = 2.6
@export var intel_stale_time: float = 18.0

func report_target(reporter: Node3D, target: Node3D, is_armed: bool, in_vehicle: bool, has_hostage: bool) -> void:
	if not is_instance_valid(target):
		return
	var tid: int = target.get_instance_id()
	var now: float = Time.get_ticks_msec() * 0.001
	var intel: TargetIntel = intel_by_target_id.get(tid, null)
	var is_new_contact: bool = intel == null or (now - intel.last_seen_time) > 7.5
	if intel == null:
		intel = TargetIntel.new()
		intel.target_id = tid
		intel_by_target_id[tid] = intel
	intel.target_ref = weakref(target)
	intel.last_known_pos = target.global_position
	if target is CharacterBody3D:
		intel.last_known_vel = (target as CharacterBody3D).velocity
	elif target is RigidBody3D:
		intel.last_known_vel = (target as RigidBody3D).linear_velocity
	intel.last_seen_time = now
	intel.is_armed = is_armed
	intel.is_in_vehicle = in_vehicle
	intel.has_hostage = has_hostage
	intel.reported_by_id = reporter.get_instance_id() if is_instance_valid(reporter) else -1
	tactical_picture_updated.emit()
	if is_new_contact:
		if in_vehicle:
			broadcast(reporter, MsgType.CONTACT_VEHICLE, Priority.HIGH, intel.last_known_pos)
		elif is_armed:
			broadcast(reporter, MsgType.ARMED_SUSPECT, Priority.HIGH, intel.last_known_pos)
		else:
			broadcast(reporter, MsgType.CONTACT_VISUAL, Priority.NORMAL, intel.last_known_pos)

func get_primary_intel(max_age: float = 14.0) -> TargetIntel:
	var now: float = Time.get_ticks_msec() * 0.001
	var best: TargetIntel = null
	var best_score: float = -1.0
	for tid in intel_by_target_id.keys():
		var intel: TargetIntel = intel_by_target_id[tid]
		var age: float = now - intel.last_seen_time
		if age > max_age:
			continue
		var score: float = (10.0 if intel.is_armed else 4.0) - age * 0.35
		if score > best_score:
			best_score = score
			best = intel
	return best

func report_danger_zone(pos: Vector3, radius: float, duration: float, sender: Node3D = null) -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	danger_zones.append({"pos": pos, "radius": radius, "expires_at": now + duration})
	if is_instance_valid(sender):
		broadcast(sender, MsgType.GRENADE, Priority.CRITICAL, pos)

func is_in_danger_zone(pos: Vector3) -> bool:
	var now: float = Time.get_ticks_msec() * 0.001
	for i in range(danger_zones.size() - 1, -1, -1):
		if now > float(danger_zones[i]["expires_at"]):
			danger_zones.remove_at(i)
			continue
		if pos.distance_to(danger_zones[i]["pos"]) <= float(danger_zones[i]["radius"]):
			return true
	return false

func broadcast(sender: Node3D, msg_type: MsgType, priority: Priority, world_pos: Vector3) -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	var last_t: float = float(_last_phrase_time.get(msg_type, -99.0))
	if priority < Priority.CRITICAL and (now - last_t) < min_radio_cooldown:
		return
	_last_phrase_time[msg_type] = now
	var variants: Array = PHRASES.get(msg_type, ["Принял!"])
	var phrase: String = variants[randi() % variants.size()]
	var sender_name: String = sender.name if is_instance_valid(sender) else "ШТАБ"
	radio_message_sent.emit(sender_name, phrase, msg_type, priority, world_pos)

func reserve_cover(cover_id: int, unit_id: int) -> bool:
	var owner_id: int = int(reserved_covers.get(cover_id, -1))
	if owner_id == -1 or owner_id == unit_id:
		reserved_covers[cover_id] = unit_id
		return true
	return false

func release_cover(cover_id: int, unit_id: int) -> void:
	if int(reserved_covers.get(cover_id, -1)) == unit_id:
		reserved_covers.erase(cover_id)

func cleanup_stale_intel() -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	var to_remove: Array = []
	for tid in intel_by_target_id.keys():
		if now - (intel_by_target_id[tid] as TargetIntel).last_seen_time > intel_stale_time:
			to_remove.append(tid)
	for tid in to_remove:
		intel_by_target_id.erase(tid)
