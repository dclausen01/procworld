extends SceneTree

## T159 Koop: zwei Spiel-Clients (Anna, Ben) an einem echten Hub. Anna nimmt das Bernsteinherz: Anna vier Herzen, Ben drei (persoenlicher Fund).
## Anna speichert und verbindet neu (neue Welt, gleiche Kennung): weiter vier Herzen. Kein Waechter-Wecken fuer das Plateau. Aufruf ueber tools/amber_hub_check.sh.
var fails := 0
var base_args: PackedStringArray

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func new_world(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return w
	w.player.set_physics_process(false)
	return w

func _initialize() -> void:
	ToolGuard.watch(self, 170.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	check("beide verbunden, je drei Herzen (12 Viertel)", a.hub != null and b.hub != null and a.vitals.max_hearts == 3 and b.vitals.quarters == 12, "")
	var site: Dictionary = {}
	for s in a.ruins.all_sites():
		if s.get("kind", &"") == &"plateau":
			site = s
	var relic: Vector3 = site["relic"]
	a.player.place_at(relic.x, relic.z)
	a.player.position.y = relic.y
	b.player.place_at(relic.x + 3.0, relic.z)   # Ben steht daneben
	var got: StringName = a.pois.try_loot(a.player.position)
	await create_timer(1.5).timeout
	print("METRIC koop anna %d Viertel / %d Herzen, ben %d Viertel / %d Herzen" % [a.vitals.quarters, a.vitals.max_hearts, b.vitals.quarters, b.vitals.max_hearts])
	check("Anna nimmt das Bernsteinherz: vier Herzen (16 Viertel)", got == site["id"] and a.vitals.max_hearts == 4 and a.vitals.quarters == 16, str(got))
	check("Ben sieht kein viertes Herz (persoenlicher Fund), sein Plateau-Fund liegt noch", b.vitals.max_hearts == 3 and b.vitals.quarters == 12 and not b.pois.is_looted(site["id"]), "")
	a.save_game(false)
	a.queue_free()
	await create_timer(1.0).timeout
	var a2 = await new_world("Anna", "aaaa1111")
	print("METRIC anna nach erneutem Verbinden %d Viertel / %d Herzen" % [a2.vitals.quarters, a2.vitals.max_hearts])
	check("Anna behaelt das vierte Herz nach erneutem Verbinden", a2.hub != null and a2.vitals.max_hearts == 4 and a2.vitals.quarters == 16 and a2.pois.is_looted(site["id"]), "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
