extends Node
class_name PhoneNotificationManager

## Manages incoming/history notifications for the in-game iPhone OS.
## Emits signals wired to Notification Center and Dynamic Island.

signal notification_added(item: Dictionary)
signal notifications_cleared()

var history: Array[Dictionary] = []
var max_history: int = 24

func push(sender: String, body: String, app_id: String = "telegram", chat_id: String = "shirley") -> void:
	var item := {
		"id": Time.get_unix_time_from_system(),
		"sender": sender,
		"body": body,
		"app_id": app_id,
		"chat_id": chat_id,
		"time": GameSettings.get_time_string(),
		"read": false,
	}
	history.push_front(item)
	if history.size() > max_history:
		history.pop_back()
	emit_signal("notification_added", item)

func remove_at(idx: int) -> void:
	if idx >= 0 and idx < history.size():
		history.remove_at(idx)

func clear_all() -> void:
	history.clear()
	emit_signal("notifications_cleared")

func unread_count() -> int:
	var n: int = 0
	for it in history:
		if not bool(it.get("read", false)):
			n += 1
	return n
