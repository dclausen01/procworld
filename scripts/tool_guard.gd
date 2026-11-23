class_name ToolGuard
extends RefCounted

## Schutz fuer Pruefskripte (tools/*.gd): ein Pruefskript darf nie haengen. `watch` beendet den Lauf nach `seconds` Sekunden mit Exit 1 und einer FAIL-Zeile
## (statt eines stillen Timeouts der Shell); `world_problem` meldet, wenn die Welt nicht wie im Spiel aufgebaut wurde (z. B. ein Skriptfehler im Aufbau: dann fehlt
## das Kompassband und jedes _process der Welt wuerfe Fehler).

static func watch(tree: SceneTree, seconds: float) -> void:
	var t := tree.create_timer(seconds, true, false, true)
	t.timeout.connect(func():
		print("CHECK Watchdog: Lauf nach ", seconds, " s nicht beendet FAIL (haengt: Skriptfehler im Test oder in der Welt)")
		tree.quit(1))

## "" = Welt vollstaendig aufgebaut, sonst der Grund.
static func world_problem(w: Node) -> String:
	if w == null:
		return "keine Welt"
	for key in ["player", "terrain", "builder", "inventory", "pois", "ui", "compass", "weather", "creatures"]:
		if w.get(key) == null:
			return "Welt unvollstaendig aufgebaut: '%s' fehlt (Skriptfehler im Aufbau?)" % key
	return ""

## Wartet bis zu `max_frames` Bilder auf player und prueft danach die Welt. true = in Ordnung; sonst FAIL-Zeile, quit(1) und false.
static func await_world(tree: SceneTree, w: Node, max_frames := 6000) -> bool:
	var t := 0
	while w.get("player") == null and t < max_frames:
		await tree.process_frame
		t += 1
	for i in 5:
		await tree.process_frame
	var why := world_problem(w)
	if why != "":
		print("CHECK Welt wie im Spiel aufgebaut FAIL ", why)
		tree.quit(1)
		return false
	return true
