extends SceneTree

## T209: Alte Spielstaende beim Laden heilen (Seed 1337, kleine Welt). Sauberes Haus (2 Platten, 6 Waende, Tuer, Kiste) wird gebaut und gespeichert.
## Verschmutzter Stand = sauber + 8 fremde Module (2 Platten, 6 Waende) tief im Hang vergraben (Schnittwand > 20 m wie in der T206-Gegenprobe)
## + 1 schwebende Platte (Schacht, 6 m ueber dem Gelaende) + 1 Modul mit unbekannter id + 1 doppelte uid (verdoppelte Wand).
## Gegenprobe: Hangterrasse (drei gleich hohe Platten, unten > 2 m Sockel nach T82, Wand darauf) bleibt unveraendert.
## Abnahme: verschmutzt laden -> 0 Fremdmodule, tiefste Schnittwand <= 2,0 m, Platte aufs Gelaende gesetzt, Meldung mit der Zahl, Haus/Gepaeck/Funde/Karte
## unveraendert; geheilt speichern und wieder laden -> keine Meldung, 0 Aenderungen (idempotent); sauberer Stand -> keine Meldung, 0 Aenderungen.
## Segmentwechsel-Pfad (segment_restore) heilt genauso.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func world_with(save: Dictionary) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		ww.pending_save = save
	root.add_child(ww)
	await ToolGuard.await_world(self, ww)
	ww.player.set_physics_process(false)
	ww.time_of_day.hours_per_second = 0.0
	ww.creatures.set_process(false)
	return ww

func drop(ww: Node) -> void:
	ww.queue_free()
	await frames(3)

## Module als vergleichbare Liste (uid, id, pos auf mm, rot), nach uid sortiert.
static func sig(pieces: Array) -> Array:
	var out := []
	for p in pieces:
		var v: Vector3 = p["pos"] if p["pos"] is Vector3 else Vector3(p["pos"][0], p["pos"][1], p["pos"][2])
		out.append([int(p["uid"]), str(p["id"]), v.snapped(Vector3.ONE * 0.001), int(p["rot"])])
	out.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else str(a) < str(b))
	return out

## Tiefste Schnittwand (m): hoechstes Gelaende am Plattenrand ueber der Plattenoberseite, ueber alle Bodenplatten.
static func deepest_cut(b: Builder, pieces: Array) -> float:
	var worst := 0.0
	for p in pieces:
		var r := Recipes.find(p["id"])
		if r.is_empty() or not Recipes.is_floor(r) or r.get("elevated", false):
			continue
		var fb: Dictionary = r["boxes"][0]
		var pos: Vector3 = p["pos"]
		var top: float = pos.y + float(fb["c"].y) + float(fb["s"].y) * 0.5
		var hx: float = fb["s"].x * 0.5
		var hz: float = fb["s"].z * 0.5
		for i in 17:
			var t := i / 16.0
			for e in [Vector2(lerpf(-hx, hx, t), -hz), Vector2(lerpf(-hx, hx, t), hz), Vector2(-hx, lerpf(-hz, hz, t)), Vector2(hx, lerpf(-hz, hz, t))]:
				worst = maxf(worst, b.terrain.height_at(pos.x + e.x, pos.z + e.y) - top)
	return worst

static func j(pieces: Array) -> Array:
	var out := []
	for p in pieces:
		var v: Vector3 = p["pos"]
		out.append({"uid": int(p["uid"]), "id": str(p["id"]), "pos": [v.x, v.y, v.z], "rot": int(p["rot"])})
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	# ---------------- Welt A: sauberes Haus bauen, speichern
	var wa := await world_with({})
	var b: Builder = wa.builder
	var f: HeightField = wa.terrain
	var sp: Vector2 = f.find_spawn()
	# ebener Platz und ein Hang, der >= 24 m hoeher liegt
	var site := Vector3.INF
	var hill := Vector3.INF
	var best := 1e9
	for dx in range(-200, 201, 8):
		for dz in range(-200, 201, 8):
			var c := sp + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for k in 9:
				var h := f.height_at(c.x - 4.0 + (k % 3) * 4.0, c.y - 4.0 + (k / 3) * 4.0)
				lo = minf(lo, h)
				hi = maxf(hi, h)
			if hi - lo < best:
				best = hi - lo
				site = Vector3(c.x, (lo + hi) * 0.5, c.y)
	var yb := snappedf(site.y, 0.25)
	var hb := 1e9
	for dx in range(-400, 401, 8):
		for dz in range(-400, 401, 8):
			var c := Vector2(site.x + dx, site.z + dz)
			var lo := 1e9
			for k in 9:
				lo = minf(lo, f.height_at(c.x - 5.0 + (k % 3) * 5.0, c.y - 5.0 + (k / 3) * 5.0))
			if lo >= yb + 24.0 and absf(lo - (yb + 26.0)) < hb:
				hb = absf(lo - (yb + 26.0))
				hill = Vector3(c.x, lo, c.y)
	# Gegenprobe Hangterrasse (T82-Sockel gewollt): steiler Hang, drei gleich hohe Platten in Fallrichtung (+x), unten > 2 m ueber dem Gelaende
	var slope := Vector3.INF
	var sbest := -1.0
	for dx in range(-300, 301, 6):
		for dz in range(-300, 301, 6):
			var c := Vector2(site.x + dx, site.z + dz)
			if f.above_water_at(c.x + 10.0, c.y) < 2.0:
				continue
			var drop := f.height_at(c.x - 2.0, c.y) - f.height_at(c.x + 10.0, c.y)
			var side := absf(f.height_at(c.x, c.y - 2.0) - f.height_at(c.x, c.y + 2.0)) + absf(f.height_at(c.x + 8.0, c.y - 2.0) - f.height_at(c.x + 8.0, c.y + 2.0))
			if drop - side * 2.0 > sbest and drop < 14.0:
				sbest = drop - side * 2.0
				slope = Vector3(c.x, 0.0, c.y)
	var trow := -1e9
	var tlow := -1e9
	for k in 25:
		var xx := slope.x - 2.0 + (k % 5) * 3.0
		trow = maxf(trow, f.height_at(xx, slope.z - 2.0 + (k / 5) * 1.0))
	for k in 25:
		tlow = maxf(tlow, f.height_at(slope.x + 6.0 + (k % 5) * 1.0, slope.z - 2.0 + (k / 5) * 1.0))
	var yt := snappedf(trow, 0.25)
	print("INFO Hangterrasse bei %s: Reihe auf %.2f m, unterste Platte %.2f m ueber ihrem hoechsten Gelaendepunkt" % [str(slope.snapped(Vector3.ONE)), yt, yt + 0.25 - tlow])
	var terrace_float: float = yt + 0.25 - tlow
	print("INFO Bauplatz %s (Hoehenunterschied %.2f m), Hang fuer Fremdmodule %s" % [str(site.snapped(Vector3.ONE)), best, str(hill.snapped(Vector3.ONE))])
	var x0 := Builder.snap_grid(site.x)   # T233: x/z im Bauraster (2 m), sonst setzt b.place an anderer Stelle als die Platte im Stand
	var z0 := Builder.snap_grid(site.z)
	# T233: teilweise vergrabene Platte: Gelaende reicht an ihrer Flaeche von knapp unter bis weit ueber die Oberkante (Ticket: top-1 .. top+5).
	# Gesucht wird eine solche Stelle im Gelaende (9 x 9 Proben, unabhaengig von den 5 x 5 des Heilens), weit weg von allen anderen Teilen.
	var part := Vector3.INF
	var part_range := 1e3
	for dx in range(-300, 301, 2):
		for dz in range(-300, 301, 2):
			var c := Vector2(x0 + dx, z0 + dz)
			if Vector2(dx, dz).length() < 40.0 or Vector2(c.x - slope.x, c.y - slope.z).length() < 40.0 or Vector2(c.x - hill.x, c.y - hill.z).length() < 40.0:
				continue
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for k in 81:
				var hh := f.height_at(c.x - 2.0 + (k % 9) * 0.5, c.y - 2.0 + (k / 9) * 0.5)
				lo = minf(lo, hh)
				hi = maxf(hi, hh)
			if hi - lo >= 5.0 and absf(hi - lo - 6.0) < absf(part_range - 6.0):   # Ticket: etwa top-1 .. top+5, also ca. 6 m Spanne
				part_range = hi - lo
				part = Vector3(c.x, lo, c.y)
	print("INFO teilweise vergrabene Platte bei %s: Gelaende ueber der Flaeche %.2f m hoch" % [str(part.snapped(Vector3.ONE)), part_range])
	var yh := yb + 0.25
	var P := func(uid: int, id: StringName, pos: Vector3, rot := 0) -> Dictionary:
		return {"uid": uid, "id": id, "pos": pos, "rot": rot, "supported": true}
	var house: Array[Dictionary] = [
		P.call(1, &"stonefloor", Vector3(x0, yb, z0)), P.call(2, &"stonefloor", Vector3(x0 + 4.0, yb, z0)),
		P.call(3, &"stonewall", Vector3(x0, yh, z0 - 2.0)), P.call(4, &"stonewall", Vector3(x0 + 4.0, yh, z0 - 2.0)),
		P.call(5, &"stonewall", Vector3(x0, yh, z0 + 2.0)), P.call(6, &"stonewall", Vector3(x0 + 4.0, yh, z0 + 2.0)),
		P.call(7, &"stonewall", Vector3(x0 - 2.0, yh, z0), 1), P.call(8, &"door", Vector3(x0 + 6.0, yh, z0), 1),
		P.call(9, &"chest", Vector3(x0 + 1.0, yh, z0 + 1.0)),
		P.call(20, &"stonefloor", Vector3(slope.x, yt, slope.z)), P.call(21, &"stonefloor", Vector3(slope.x + 4.0, yt, slope.z)),
		P.call(22, &"stonefloor", Vector3(slope.x + 8.0, yt, slope.z)), P.call(23, &"stonewall", Vector3(slope.x + 10.0, yt + 0.25, slope.z), 1),
	]
	b.restore(house, 100)
	await frames(2)
	# T233: Soll-Hoehe der schwebenden Platte UNABHAENGIG ueber den echten Bauweg: b.place an derselben Stelle (x/z im Raster) in der sauberen Welt.
	var flp := Vector2(x0 + 16.0, z0)
	wa.inventory.items = {&"stone": 500, &"wood": 100, &"fiber": 20}
	wa.player.place_at(flp.x + 6.0, flp.y + 6.0)
	var bench_uid := b.place(&"workbench", Vector3(flp.x + 6.0, f.height_at(flp.x + 6.0, flp.y + 4.0), flp.y + 4.0), 0)   # Platten brauchen eine Werkbank in der Naehe
	var probe_uid := b.place(&"stonefloor", Vector3(flp.x, f.height_at(flp.x, flp.y), flp.y), 0)
	var place_y := NAN
	print("INFO b.place-Probe bei (%.1f, %.1f): uid %d, Meldung '%s'" % [flp.x, flp.y, probe_uid, b.message])
	if probe_uid >= 0:
		place_y = b.piece_by_uid(probe_uid)["pos"].y
		b.remove(probe_uid)
	if bench_uid >= 0:
		b.remove(bench_uid)
	await frames(2)
	wa.inventory.items = {&"stone": 37, &"wood": 21, &"fiber": 9}
	wa.pois.funde[&"verwitterter_plan"] = true
	var clean: Dictionary = JSON.parse_string(JSON.stringify(wa.save_dict()))
	var clean_sig := sig(b.pieces)
	var cap0: int = wa.inventory.capacity()
	# ---------------- verschmutzter Stand
	var foreign: Array[Dictionary] = [
		P.call(201, &"stonefloor", Vector3(hill.x, yb, hill.z)), P.call(202, &"stonefloor", Vector3(hill.x + 4.0, yb, hill.z)),
		P.call(203, &"stonewall", Vector3(hill.x, yh, hill.z - 2.0)), P.call(204, &"stonewall", Vector3(hill.x + 4.0, yh, hill.z - 2.0)),
		P.call(205, &"stonewall", Vector3(hill.x, yh, hill.z + 2.0)), P.call(206, &"stonewall", Vector3(hill.x + 4.0, yh, hill.z + 2.0)),
		P.call(207, &"stonewall", Vector3(hill.x - 2.0, yh, hill.z), 1), P.call(208, &"stonewall", Vector3(hill.x + 6.0, yh, hill.z), 1),
	]
	var fl := Vector2(x0 + 16.0, z0)
	var g_fl := f.height_at(fl.x, fl.y)
	for o in [Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2)]:
		g_fl += f.height_at(fl.x + o.x, fl.y + o.y)
	var fl_formula := snappedf(g_fl / 5.0, 0.25)   # nur zum Vergleich ausgegeben; die Abnahme gilt gegen b.place
	var fl_want: float = place_y
	var floating: Dictionary = P.call(210, &"stonefloor", Vector3(fl.x, snappedf(fl_want + 6.0, 0.25), fl.y))
	var unknown: Dictionary = P.call(211, &"altes_teil", Vector3(x0 + 8.0, yh, z0))
	var dup: Dictionary = P.call(3, &"stonewall", Vector3(x0, yh, z0 - 2.0))   # verdoppelte Wand (gleiche uid)
	var part_y := snappedf(part.y + 1.0, 0.25) - 0.25   # Oberkante = y + 0,25: Gelaende-Minimum 1 m darunter
	var partial: Dictionary = P.call(230, &"stonefloor", Vector3(part.x, part_y, part.z))
	var part_top := part_y + 0.25
	var part_lo := 1e9
	var part_hi := -1e9
	for k in 81:
		var hh := f.height_at(part.x - 2.0 + (k % 9) * 0.5, part.z - 2.0 + (k / 9) * 0.5)
		part_lo = minf(part_lo, hh)
		part_hi = maxf(part_hi, hh)
	print("METRIC teilweise vergrabene Platte uid 230: Gelaende von top%+.2f bis top%+.2f m" % [part_lo - part_top, part_hi - part_top])
	var all_dirty: Array = house.duplicate() + foreign + [floating, unknown, dup, partial]
	var dirty: Dictionary = clean.duplicate(true)
	dirty["builder"]["pieces"] = j(all_dirty)
	var cut_dirty := deepest_cut(b, all_dirty)
	var cut_part_before := deepest_cut(b, [partial])
	# T233: "eine Meldung" - das Heilen einer Kopie des verschmutzten Standes (in Welt A, mit Gelaende) meldet genau EINMAL
	var heal_msgs: Array = []
	b.healed.connect(func(t: String): heal_msgs.append(t))
	var copy: Array[Dictionary] = []
	for q in all_dirty:
		copy.append(q.duplicate(true))
	b.heal(copy)
	var shaft: float = floating["pos"].y + 0.25 - g_fl / 5.0
	print("METRIC verschmutzt: %d Module (sauber %d + 8 fremd + Schacht + unbekannt + doppelt + teilweise vergraben); tiefste Schnittwand %.2f m; Schacht %.2f m ueber dem Gelaende" % [all_dirty.size(), house.size(), cut_dirty, shaft])
	var seg_stash := {"pieces": j(all_dirty)}
	await drop(wa)
	# ---------------- verschmutzt laden
	var w1 := await world_with(dirty)
	var b1: Builder = w1.builder
	var h1: Dictionary = b1.last_heal.duplicate()
	var p1 := b1.pieces.duplicate()
	var s1 := sig(p1)
	var lowered: Dictionary = b1.piece_by_uid(210)
	var foreign_left: int = p1.filter(func(p): return int(p["uid"]) >= 201 and int(p["uid"]) <= 211 and int(p["uid"]) != 210).size()
	var walls3: int = p1.filter(func(p): return int(p["uid"]) == 3).size()
	var part1: Dictionary = b1.piece_by_uid(230)
	var cut_part_after := deepest_cut(b1, [part1]) if not part1.is_empty() else 0.0
	var cut1 := deepest_cut(b1, p1)
	var house_same: bool = s1.filter(func(e): return e[0] < 100) == clean_sig
	var text: String = h1.get("text", "")
	print("METRIC nach dem Laden: %d Module, Fremdmodule %d, uid 3 %dx, tiefste Schnittwand %.2f m; Platte 210 y %.2f (Soll %.2f); Meldung '%s'; Zahlen %s" % [p1.size(), foreign_left, walls3, cut1, lowered.get("pos", Vector3.ZERO).y, fl_want, text, str(h1)])
	check("Verschmutzt geladen: 0 Fremdmodule, unbekannte id weg, doppelte uid nur einmal", foreign_left == 0 and walls3 == 1 and int(h1.get("unknown", 0)) == 1 and int(h1.get("dup", 0)) == 1 and int(h1.get("buried", 0)) == 8, str(h1))
	check("Tiefste Schnittwand <= 2,0 m (vorher %.2f m)" % cut_dirty, cut1 <= 2.0 and cut_dirty > 20.0, "%.2f m" % cut1)
	print("METRIC teilweise vergrabene Platte: Schnittwand vorher %.2f m, nachher %s; Meldungen beim Heilen: %d (%s)" % [cut_part_before, "entfernt" if part1.is_empty() else "%.2f m" % cut_part_after, heal_msgs.size(), str(heal_msgs)])
	check("Grenzfall kommt vor: Gelaende ueber der Platte von top-1 bis top+3 m oder mehr (nicht Regel 3, nicht Schacht)", part_top - part_lo > 0.5 and part_top - part_lo <= 2.0 and part_hi - part_top >= 3.0 and cut_part_before >= 3.0, "top%+.2f .. top%+.2f, Schnittwand %.2f m" % [part_lo - part_top, part_hi - part_top, cut_part_before])
	check("Teilweise vergrabene Platte: nach dem Heilen entfernt oder Schnittwand <= 0,05 m, genau EINE Meldung fuer den ganzen Stand", (part1.is_empty() or cut_part_after <= 0.05) and heal_msgs.size() == 1, "%s, %d Meldung(en)" % ["entfernt" if part1.is_empty() else "%.3f m" % cut_part_after, heal_msgs.size()])
	check("Schwebende Platte aufs Gelaende gesetzt (nicht geloescht), Hoehe = Ergebnis von b.place an derselben Stelle", not is_nan(fl_want) and not lowered.is_empty() and absf(lowered["pos"].y - fl_want) < 0.001 and int(h1.get("lowered", 0)) == 1, "%.2f (Heilen) / %.2f (b.place) / %.2f (Formel)" % [lowered.get("pos", Vector3.ZERO).y, fl_want, fl_formula])
	check("Eine Meldung mit der Zahl: '10 alte Bauteile entfernt'", text.contains("10 alte Bauteile entfernt") and text.contains("1 Bodenplatte aufs Gelaende") and text.contains("1 Bodenplatte angehoben"), text)
	var inv_same: bool = w1.inventory.items == {&"stone": 37, &"wood": 21, &"fiber": 9} or (int(w1.inventory.count(&"stone")) == 37 and int(w1.inventory.count(&"wood")) == 21 and int(w1.inventory.count(&"fiber")) == 9)
	check("Gegenprobe Hangterrasse: unterste Platte %.2f m ueber dem Gelaende (> 2 m), Reihe mit Wand bleibt unveraendert" % terrace_float, terrace_float > 2.0 and s1.filter(func(e): return e[0] >= 20 and e[0] <= 23) == clean_sig.filter(func(e): return e[0] >= 20 and e[0] <= 23) and s1.filter(func(e): return e[0] >= 20 and e[0] <= 23).size() == 4, "%.2f m" % terrace_float)
	check("Nichts anderes angefasst: Haus (uid, Ort, Drehung) gleich, Gepaeck und Lager gleich, Fund bleibt", house_same and inv_same and w1.inventory.capacity() == cap0 and w1.pois.funde.has(&"verwitterter_plan"), "Haus %s, Lager %d/%d" % [str(house_same), w1.inventory.capacity(), cap0])
	var healed_save: Dictionary = JSON.parse_string(JSON.stringify(w1.save_dict()))
	await drop(w1)
	# ---------------- zweiter Ladevorgang: idempotent
	var w2 := await world_with(healed_save)
	var h2: Dictionary = w2.builder.last_heal
	var s2 := sig(w2.builder.pieces)
	print("METRIC zweites Laden: %d Module, Zahlen %s" % [s2.size(), str(h2)])
	check("Zweites Laden: keine Meldung, 0 Aenderungen (idempotent)", not h2.has("text") and s2 == s1, str(h2))
	await drop(w2)
	# ---------------- sauberer Stand
	var w3 := await world_with(clean)
	var h3: Dictionary = w3.builder.last_heal
	var s3 := sig(w3.builder.pieces)
	print("METRIC sauberer Stand: %d Module, Zahlen %s" % [s3.size(), str(h3)])
	check("Sauberer Stand: keine Meldung, 0 Aenderungen", not h3.has("text") and s3 == clean_sig, str(h3))
	# ---------------- Segmentwechsel-Pfad
	w3.segment_restore(seg_stash)
	var h4: Dictionary = w3.builder.last_heal
	print("METRIC segment_restore mit verschmutzter Ablage: %d Module, Zahlen %s" % [w3.builder.pieces.size(), str(h4)])
	check("Segmentwechsel heilt ebenso (10 entfernt, 1 abgesenkt)", int(h4.get("unknown", 0)) + int(h4.get("dup", 0)) + int(h4.get("buried", 0)) == 10 and int(h4.get("lowered", 0)) == 1 and int(h4.get("raised", 0)) == 1, str(h4))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
