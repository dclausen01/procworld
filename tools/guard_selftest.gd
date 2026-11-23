extends SceneTree

## Selbsttest des Schutzes: ein absichtlich haengendes Skript muss mit Exit 1 und einer FAIL-Zeile enden (Watchdog), eine unvollstaendige Welt ebenfalls.
func _initialize() -> void:
	ToolGuard.watch(self, 4.0)
	var mode := OS.get_environment("GUARD_MODE")
	if mode == "broken_world":
		var fake := Node.new()   # keine Welt: player/compass fehlen
		root.add_child(fake)
		if not await ToolGuard.await_world(self, fake, 30):
			return
	print("haengt absichtlich ...")
	while true:
		await process_frame
