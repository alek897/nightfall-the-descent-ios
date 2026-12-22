extends Node
class_name PoliceBootstrap

## One-line installer that attaches PoliceSpawner, PoliceHUDOverlay, and PoliceDebugPanel
## to any playable scene (e.g. TestPolygon.tscn or NpcPolygon.tscn) without modifying scene files.

static func install(scene_root: Node) -> PoliceSpawner:
	if scene_root == null:
		return null
	var existing := scene_root.find_child("PoliceSpawner", false, false)
	if existing is PoliceSpawner:
		return existing as PoliceSpawner

	var cfg := PoliceConfig.new()

	var spawner := PoliceSpawner.new()
	spawner.name = "PoliceSpawner"
	spawner.config = cfg
	scene_root.add_child(spawner)

	var hud_overlay := PoliceHUDOverlay.new()
	hud_overlay.name = "PoliceHUDOverlay"
	scene_root.add_child(hud_overlay)

	var debug_panel := PoliceDebugPanel.new()
	debug_panel.name = "PoliceDebugPanel"
	scene_root.add_child(debug_panel)

	spawner.attach_debug_panel(debug_panel)
	return spawner
