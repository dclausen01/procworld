extends SceneTree

## T387: Honig in Fruehling und Sommer, Pilz in Sommer und Herbst. Welt "klein", Seed 1337, kopflos.
## Honig ueber den echten Spielweg: Uhr in die Mitte jeder Jahreszeit stellen und die Welt 8 Spielstunden laufen lassen (world._process ruft tick_hives).
## Pilz: bis zu 120 Buesche ernten (Gathering.harvest_id). Anzeige: season_note. Gegenprobe Stand 2941: Fruehling ohne Honig, Sommer ohne Pilz.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	var tod = w.time_of_day
	tod.hours_per_second = 0.0
	var b: Builder = w.builder
	var at: Vector3 = w.player.position + Vector3(4.0, 0.0, 0.0)
	b.pieces.append({"uid": 8870, "id": &"beehive", "pos": at, "rot": 0, "supported": true, "wax": 0.0})
	var names := ["Fruehling", "Sommer", "Herbst", "Winter"]
	var honey := []
	var avail_h := []
	var wax := []
	var hours := []
	for i in 4:
		var th := fposmod(Seasons.mid(i) - Seasons.START_OFFSET, Seasons.YEAR_DAYS) * 24.0 - 4.0
		th = fposmod(th, Seasons.YEAR_DAYS * 24.0)
		tod.day = int(th / 24.0)
		tod.hour = fmod(th, 24.0)
		b.piece_by_uid(8870)["honey"] = 0.0
		b.piece_by_uid(8870)["wax"] = 0.0
		var t0: float = tod.total_hours()
		tod.hours_per_second = 4.0
		while tod.total_hours() - t0 < 8.2:
			await process_frame
		tod.hours_per_second = 0.0
		hours.append(tod.total_hours() - t0)
		honey.append(float(b.piece_by_uid(8870).get("honey", 0.0)))
		wax.append(float(b.piece_by_uid(8870)["wax"]))
		avail_h.append(Seasons.available(&"honey", Seasons.mid(i)))
	check("Honig verfuegbar im Fruehling und Sommer, nicht im Herbst und Winter", avail_h == [true, true, false, false], str(avail_h))
	check("Korb sammelt je 8 Spielstunden: Fruehling >= 1, Sommer >= 1, Herbst 0, Winter 0", honey[0] >= 1.0 - 1e-3 and honey[1] >= 1.0 - 1e-3 and honey[2] == 0.0 and honey[3] == 0.0, str(honey.map(func(v): return snappedf(v, 0.01))))
	check("T539 Honig 0,25 je Spielstunde (+- 5 %) in Fruehling und Sommer", absf(honey[0] / hours[0] - 0.25) <= 0.0125 and absf(honey[1] / hours[1] - 0.25) <= 0.0125, "%.3f / %.3f" % [honey[0] / hours[0], honey[1] / hours[1]])
	check("Wachsraten unveraendert (Sommer doppelt, Winter 0)", wax[3] == 0.0 and wax[0] > 0.0 and absf(wax[1] / maxf(wax[0], 1e-6) - 2.0) < 0.15 and absf(wax[2] / maxf(wax[0], 1e-6) - 1.0) < 0.08, str(wax.map(func(v): return snappedf(v, 0.01))))
	var g: Gathering = w.gathering
	var bushes := []
	for i in g.kinds.size():
		if g.kinds[i] == &"fiber":
			bushes.append(i)
			if bushes.size() >= 120:
				break
	var got := []
	var resin_ice := []
	for i in 4:
		g.season_day = Seasons.mid(i)
		var n := 0
		for id in bushes:
			g.regrow_at[id] = 0.0
			w.inventory.items = {}
			g.harvest_id(id)
			n += w.inventory.count(&"mushroom")
		got.append(n)
		resin_ice.append([Seasons.available(&"resin", Seasons.mid(i)), Seasons.available(&"ice", Seasons.mid(i))])
	check("Pilz aus %d Bueschen: Sommer >= 1, Herbst >= 1, Fruehling 0, Winter 0" % bushes.size(), bushes.size() >= 60 and got[0] == 0 and got[1] >= 1 and got[2] >= 1 and got[3] == 0, "%s je %s" % [str(got), str(names)])
	check("Harz nur Fruehling, Eiskristall nur Winter", resin_ice == [[true, false], [false, false], [false, false], [false, true]], str(resin_ice))
	var notes := [Seasons.season_note(&"honey"), Seasons.season_note(&"mushroom"), Seasons.season_note(&"ice"), Seasons.season_note(&"resin")]
	check("Anzeige: alle Jahreszeiten genannt", notes == [" (Fruehling und Sommer)", " (Sommer und Herbst)", " (nur Winter)", " (nur Fruehling)"], str(notes))
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
