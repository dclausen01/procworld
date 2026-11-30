extends SceneTree

## T218: Fallschaden. Welt "klein", Seed 1337, gerendert (Pixel des roten Schleiers). Stuerze ueber den echten Weg: W ueber Input.parse_input_event,
## Spielerschritt 1/60 s mit read_move, von einer frei liegenden Decke (Bauteil "ceiling") ueber die Kante (seit T220 ein echter Fall).
## Die Deckenhoehe wird nachgefuehrt, bis die gemessene Fallhoehe (hoechster Punkt - Landepunkt, aus der Bahn der Pruefung) die Sollhoehe +-0,03 m trifft.
## Regel (Rueckfrage 30.11.): ein Viertel je volle 10 m, hoechstens 8; Drachen-Absturz 1 Herz.
## Faelle: 9,9 m -> 0 (Flash 0 %); 10,2 m -> 1 Viertel, Flash wie ein Gegnertreffer (T183) im selben Bild, nach 200 ms 0 %, HUD-Herzen; 30 m -> 3;
## 95 m -> 8 (Deckel); Wasser aus 30 m -> 0; Gleiten bis zur Landung -> 0; Absturz mit dem Drachen -> 4 + Flash; Leiter, Stuhl, Treppe ueber 12 m,
## Heimstein (Shift+R) von 40 m hoch, Segmentwechsel schwimmend -> 0. Gegenprobe Stand 2917: 30 m -> 0.
var fails := 0
var w: Node
var b: Builder
var pl: PlayerController
var hf: HitFeedback
var cx := 0.0
var cz := 0.0
var gy := 0.0
var ceil_off := 0.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(k: Key, down: bool, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	ev.shift_pressed = shift
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Wasserflaechen (Meer, Seen) fuer die Pixelproben aus: ihr Schaum laeuft mit der Shader-Zeit und waere zwischen zwei Bildern "Rauschen"
## (gemessen 0,11-0,15 % ohne Schleier). Der Schleier (HitFeedback) bleibt unberuehrt.
func water_visible(on: bool) -> void:
	if w.lakes_node != null:
		w.lakes_node.visible = on
	var sea: Node3D = w.get_node_or_null("Water")
	if sea != null:
		sea.visible = on

## "0 %" heisst: hoechstens das Rauschen der Szene zwischen zwei Bildern (gemessen 2-4 von 230 400 Pixeln, auch ohne Wasser: Gras, Himmel).
## Der Schleier selbst faerbt 100 % - die Grenze liegt 10 000fach darunter.
const NOISE := 0.0001

## Anteil der Pixel, deren Rotueberhang (R - G) gegenueber `base` um mehr als 0,05 gestiegen ist (wie hit_feedback_check, T183).
func red_share(img: Image, base: Image) -> float:
	var n := 0
	var tot := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var a := img.get_pixel(x, y)
			var c := base.get_pixel(x, y)
			tot += 1
			if (a.r - a.g) - (c.r - c.g) > 0.05:
				n += 1
	return float(n) / tot

func fresh() -> void:
	w.vitals.restore()
	w.vitals.invuln = 0.0
	hf.t = INF
	hf.veil.visible = false

func q() -> int:
	return w.vitals.quarters

func flat_site(from: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3(from.x, f.height_at(from.x, from.y), from.y)
	var bs := 1e9
	for dx in range(-80, 81, 8):
		for dz in range(-80, 81, 8):
			var c := from + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 13:
				for k in 5:
					var h := f.height_at(c.x - 4.0 + i * 1.0, c.y - 4.0 + k * 2.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, f.height_at(c.x, c.y), c.y)
	return best

func stand(p: Vector3, yaw: float) -> void:
	pl.riding = -1
	pl.on_ladder = -1
	pl.gliding = false
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	pl.rotation.y = yaw
	pl.on_ground = true
	for i in 5:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)

## Freie Decke, Oberkante `top`, Mitte (x, z).
func deck(x: float, z: float, top: float) -> void:
	b.restore([{"uid": 1, "id": &"ceiling", "pos": Vector3(x, top - ceil_off, z), "rot": 0, "supported": true}], 10)

## Von der Decke (Oberkante top, Mitte x/z) nach Osten ueber die Kante gehen, bis man wieder steht (oder schwimmt). {h, quarters, landed_y, swim}
func walk_off(x: float, z: float, top: float) -> Dictionary:
	deck(x, z, top)
	stand(Vector3(x, top, z), -PI * 0.5)
	var q0 := q()
	var tr0 := hf.triggers
	var hi := pl.position.y
	key(KEY_W, true)
	var left := false
	for i in 1200:
		pl.step(1.0 / 60.0, pl.read_move(), false, false)
		hi = maxf(hi, pl.position.y)
		if not pl.on_ground:
			left = true
		if left and (pl.on_ground or pl.swimming):
			break
	key(KEY_W, false)
	return {"h": hi - pl.position.y, "lost": q0 - q(), "y": pl.position.y, "swim": pl.swimming or pl.in_water, "left": left, "flash": hf.triggers - tr0}

## Sturz mit Sollhoehe h: Decke so lange nachfuehren, bis die gemessene Hoehe +-0,03 m trifft. Gibt das Ergebnis des letzten Laufs.
func fall(h: float, x := INF, z := INF) -> Dictionary:
	if x == INF:
		x = cx
		z = cz
	var top: float = w.terrain.height_at(x + 5.0, z) + h
	var r := {}
	for it in 5:
		fresh()
		r = walk_off(x, z, top)
		if absf(float(r["h"]) - h) <= 0.03:
			break
		top += h - float(r["h"])
	return r

func _initialize() -> void:
	ToolGuard.watch(self, 880.0)
	Engine.max_physics_steps_per_frame = 1
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	b = w.builder
	pl = w.player
	hf = w.hit_fb
	pl.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.creatures.set_process(false)
	for pn in w.ponies.list:
		pn["pos"] = Vector3(1e5, 0, 1e5)
	var site := flat_site(w.terrain.find_spawn())
	cx = site.x
	cz = site.z
	gy = site.y
	b.restore([{"uid": 1, "id": &"ceiling", "pos": Vector3(cx, 0.0, cz), "rot": 0, "supported": true}], 10)
	ceil_off = b.surface_at(cx, cz, 50.0)
	print("INFO Bauplatz %s, Decke Oberkante = Lage + %.2f m" % [str(site.snapped(Vector3.ONE * 0.01)), ceil_off])

	# ---------------- 9,9 m und 10,2 m (mit Flash)
	# Vergleichsbild jeweils direkt danach (2 Bilder spaeter, Schleier aus): so misst die Probe den Schleier, nicht das Weiterlaufen der Szene.
	var r99 := fall(9.9)
	water_visible(false)
	var img99 := await shot()
	var ref99 := await shot()
	var red99 := red_share(img99, ref99)
	print("METRIC Fall %.2f m: Viertel weg %d, Flash ausgeloest %d, Rot %.4f %% (%d Pixel), Schleier sichtbar %s" % [r99["h"], r99["lost"], r99["flash"], red99 * 100.0, roundi(red99 * 640 * 360), str(hf.veil.visible)])
	check("Fall 9,9 m: 0 Viertel, Flash 0 % (nicht ausgeloest)", int(r99["lost"]) == 0 and int(r99["flash"]) == 0 and red99 <= NOISE and absf(float(r99["h"]) - 9.9) <= 0.03, "%.2f m, %d, %.2f %%" % [r99["h"], r99["lost"], red99 * 100.0])
	water_visible(true)
	var r102 := fall(10.2)
	water_visible(false)
	var hud_q: int = (w.ui._hearts as GameUi.HeartsBar).vitals.quarters if w.ui._hearts != null else -1   # was die Herzanzeige zeichnet
	var hud_fill: float = GameUi.HeartsBar.fill_of(2, hud_q)
	var during := await shot()   # sofort nach der Landung
	var trig_fall := int(r102["flash"])
	var tt := 0.0
	while tt < 0.2 - 1e-6:
		hf.advance(1.0 / 60.0)
		tt += 1.0 / 60.0
	var veil_after := hf.veil.visible
	var after := await shot()
	var ref := await shot()
	var red_fall := red_share(during, ref)
	var red_after := red_share(after, ref)
	# derselbe Standort, ein Gegnertreffer (T183) zum Vergleich
	var ci := -1
	for i in w.creatures.list.size():
		if w.creatures.list[i]["state"] != &"dead":
			ci = i
			break
	var red_hit := -1.0
	if ci >= 0:
		var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		w.creatures.list[ci]["pos"] = pl.global_position + fwd * 1.5
		w.creatures.shield_up = false
		w.creatures.player_yaw = pl.yaw
		w.vitals.invuln = 0.0
		var qh := q()
		w.creatures.on_hub_damage(ci, pl.global_position)
		var dh := await shot()
		hf.t = INF
		hf.veil.visible = false
		var ref_h := await shot()
		red_hit = red_share(dh, ref_h)
		w.creatures.list[ci]["pos"] = w.creatures.list[ci]["home"]
		print("INFO Gegnertreffer zum Vergleich: %d Viertel" % (qh - q()))
	water_visible(true)
	var hearts_ui: Variant = w.ui._hearts.vitals.quarters if w.ui._hearts != null else -1
	print("METRIC Fall %.2f m: Viertel weg %d, Flash ausgeloest %d, Rot waehrend %.1f %% (Gegnertreffer %.1f %%), nach 200 ms %.4f %% (%d Pixel); HUD zeigt %s Viertel (%s)" % [
		r102["h"], r102["lost"], trig_fall, red_fall * 100.0, red_hit * 100.0, red_after * 100.0, roundi(red_after * 640 * 360), str(hearts_ui), "%.2f %.2f %.2f" % [GameUi.HeartsBar.fill_of(0, 11), GameUi.HeartsBar.fill_of(1, 11), GameUi.HeartsBar.fill_of(2, 11)]])
	check("Fall 10,2 m: genau 1 Viertel", int(r102["lost"]) == 1 and absf(float(r102["h"]) - 10.2) <= 0.03, "%.2f m, %d" % [r102["h"], r102["lost"]])
	check("Flash wie beim Gegnertreffer (T183): einmal ausgeloest, Rot >= 15 % und +-1 Punkt vom Gegnertreffer, nach 200 ms Schleier aus, 0 %", trig_fall == 1 and red_fall >= 0.15 and absf(red_fall - red_hit) <= 0.01 and red_after <= NOISE and not veil_after, "%.1f / %.1f / %.2f %%" % [red_fall * 100.0, red_hit * 100.0, red_after * 100.0])
	print("METRIC HUD nach dem Sturz: %d Viertel, drittes Herz zu %.2f gefuellt" % [hud_q, hud_fill])
	check("Herzen im HUD stimmen: 11 von 12 Vierteln, drittes Herz zu 0,75", hud_q == 11 and absf(hud_fill - 0.75) < 0.001 and (w.ui._hearts as GameUi.HeartsBar).vitals == w.vitals, "%d / %.2f" % [hud_q, hud_fill])

	# ---------------- 30 m und 95 m
	var r30 := fall(30.0)
	print("METRIC Fall %.2f m: Viertel weg %d" % [r30["h"], r30["lost"]])
	check("Fall 30 m: 3 Viertel (je volle 10 m)", int(r30["lost"]) == 3 and absf(float(r30["h"]) - 30.0) <= 0.03, "%.2f m, %d" % [r30["h"], r30["lost"]])
	var r95 := fall(95.0)
	print("METRIC Fall %.2f m: Viertel weg %d" % [r95["h"], r95["lost"]])
	check("Fall 95 m: hoechstens 8 Viertel (Deckel)", int(r95["lost"]) == 8, "%.2f m, %d" % [r95["h"], r95["lost"]])

	# ---------------- Wasser aus 30 m
	var t: HeightField = w.terrain
	var sea := Vector2.INF
	for k in 32:
		var d := Vector2.from_angle(TAU * k / 32.0)
		var r := 0.0
		var last_land := 0.0
		while r < 1500.0:
			var p := d * r
			if t.height_at(p.x, p.y) > t.water_level - 0.5:
				last_land = r
			r += 5.0
		var s := d * (last_land + 80.0)
		if t.water_surface_at(s.x, s.y) - t.height_at(s.x + 6.0, s.y) > 4.0:
			sea = s
			break
	var rw := {}
	if sea != Vector2.INF:
		fresh()
		rw = walk_off(sea.x, sea.y, t.water_level + 30.0)
	print("METRIC Wasser bei %s: Fallhoehe bis zum Halt %.2f m, schwimmt %s, Viertel weg %s" % [str(sea), float(rw.get("h", -1.0)), str(rw.get("swim", "-")), str(rw.get("lost", "-"))])
	check("Sprung ins Wasser aus 30 m: 0 Schaden", not rw.is_empty() and bool(rw["swim"]) and int(rw["lost"]) == 0 and bool(rw["left"]), str(rw))
	b.restore([], 10)

	# ---------------- Gleiten bis zur Landung, Absturz
	fresh()
	stand(Vector3(cx, gy, cz), 0.0)
	pl.position = Vector3(cx, gy + 40.0, cz)
	pl.start_glide()
	var gl0 := pl.position.y
	var ended := []
	var cb := func(kind, _p): ended.append(kind)
	pl.glide_ended.connect(cb)
	var gsteps := 0
	while pl.gliding and gsteps < 3600:
		w.glider._process(1.0 / 60.0)
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
		gsteps += 1
	for i in 30:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	print("METRIC Gleiten: %.1f m Hoehe abgebaut in %.1f s, Ende %s, Viertel weg %d" % [gl0 - pl.position.y, gsteps / 60.0, str(ended), 12 - q()])
	check("Gleiten bis zur Landung: 0 Schaden", ended == [&"landed"] and q() == w.vitals.max_quarters(), str(ended))
	var steep := Vector3.INF
	for ix in range(-500, 500, 4):
		for iz in range(-500, 500, 4):
			if t.height_at(ix, iz) < t.water_level + 8.0:
				continue
			var gx := (t.height_at(ix + 2.0, iz) - t.height_at(ix - 2.0, iz)) / 4.0
			var gz := (t.height_at(ix, iz + 2.0) - t.height_at(ix, iz - 2.0)) / 4.0
			if Vector2(gx, gz).length() > 1.0:
				steep = Vector3(ix, t.height_at(ix, iz), iz)
				break
		if steep != Vector3.INF:
			break
	fresh()
	ended.clear()
	var trc := hf.triggers
	if steep != Vector3.INF:
		var ugx := (t.height_at(steep.x + 2.0, steep.z) - t.height_at(steep.x - 2.0, steep.z)) / 4.0
		var ugz := (t.height_at(steep.x, steep.z + 2.0) - t.height_at(steep.x, steep.z - 2.0)) / 4.0
		pl.position = steep + Vector3(0, 1.0, 0)
		pl.yaw = atan2(-ugx, -ugz)
		pl.rotation.y = pl.yaw
		pl.start_glide()
		gsteps = 0
		while pl.gliding and gsteps < 600:
			w.glider._process(1.0 / 60.0)
			pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
			gsteps += 1
	water_visible(false)
	var crash_img := await shot()
	hf.t = INF
	hf.veil.visible = false
	var crash_ref := await shot()
	var red_crash := red_share(crash_img, crash_ref)
	water_visible(true)
	print("METRIC Absturz an der Steilwand %s: Ende %s, Viertel weg %d, Flash %d, Rot %.1f %%, Ort danach %s" % [str(steep), str(ended), w.vitals.max_quarters() - q(), hf.triggers - trc, red_crash * 100.0, str(pl.position.snapped(Vector3.ONE))])
	check("Absturz mit dem Drachen: 1 Herz (4 Viertel), Flash wie oben", ended == [&"crashed"] and w.vitals.max_quarters() - q() == 4 and hf.triggers - trc == 1 and red_crash >= 0.15, "%s, %d" % [str(ended), w.vitals.max_quarters() - q()])
	pl.glide_ended.disconnect(cb)
	w.glider.respawn_drops()

	# ---------------- Leiter, Stuhl
	fresh()
	b.restore([{"uid": 5, "id": &"ladder", "pos": Vector3(cx, gy, cz), "rot": 0, "supported": true}], 10)
	stand(Vector3(cx, gy, cz + 0.9), 0.0)
	var lmax := gy
	key(KEY_W, true)
	for i in 240:
		pl.step(1.0 / 60.0, pl.read_move(), false, false)
		lmax = maxf(lmax, pl.position.y)
	key(KEY_W, false)
	var was_on := pl.on_ladder >= 0
	key(KEY_S, true)
	for i in 600:
		pl.step(1.0 / 60.0, pl.read_move(), false, false)
		if pl.on_ladder < 0 and pl.on_ground:
			break
	key(KEY_S, false)
	print("METRIC Leiter: an der Leiter %s, bis %.2f m ueber dem Boden, wieder unten %s, Viertel weg %d" % [str(was_on), lmax - gy, str(pl.on_ground), w.vitals.max_quarters() - q()])
	check("Leiter hinauf (>= 2,6 m) und hinab: 0 Schaden", was_on and lmax - gy >= 2.6 and q() == w.vitals.max_quarters(), "%.2f m" % (lmax - gy))
	fresh()
	b.restore([{"uid": 6, "id": &"chair", "pos": Vector3(cx + 3.0, gy, cz), "rot": 0, "supported": true}], 10)
	stand(Vector3(cx + 3.0, gy, cz + 1.2), 0.0)
	var sat: bool = w.seat.sit(6)
	key(KEY_W, true)
	for i in 30:
		pl.step(1.0 / 60.0, pl.read_move(), false, false)
		w.seat._process(0.0)
	key(KEY_W, false)
	for i in 30:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	print("METRIC Stuhl: gesessen %s, aufgestanden %s, Viertel weg %d" % [str(sat), str(pl.sitting_on < 0), w.vitals.max_quarters() - q()])
	check("Aufstehen vom Stuhl: 0 Schaden", sat and pl.sitting_on < 0 and q() == w.vitals.max_quarters(), "")

	# ---------------- Treppe ueber 12 m (vier Treppen hintereinander, oben eine Decke)
	fresh()
	var y_low := gy + 0.05
	var ps: Array[Dictionary] = []
	for k in 4:
		ps.append({"uid": 10 + k, "id": &"stairs", "pos": Vector3(cx, y_low + 3.0 * (3 - k), cz - 3.6 * (3 - k)), "rot": 0, "supported": true})
	var stop_y := y_low + 12.0
	ps.append({"uid": 20, "id": &"ceiling", "pos": Vector3(cx, stop_y - ceil_off, cz + 1.8 + 2.0), "rot": 0, "supported": true})
	b.restore(ps, 30)
	stand(Vector3(cx, stop_y, cz + 3.8), 0.0)   # Blick -z: die Treppen hinab
	var s_top := pl.position.y
	var s_air := 0
	key(KEY_W, true)
	for i in 1200:
		pl.step(1.0 / 60.0, pl.read_move(), false, false)
		if not pl.on_ground:
			s_air += 1
		if pl.position.z < cz - 3.6 * 3 - 2.5:
			break
	key(KEY_W, false)
	print("METRIC Treppe: von %.2f nach %.2f (%.2f m hinab), Bilder ohne Boden %d, Viertel weg %d" % [s_top, pl.position.y, s_top - pl.position.y, s_air, w.vitals.max_quarters() - q()])
	check("Treppe ueber >= 10 m hinab: 0 Schaden", s_top - pl.position.y >= 10.0 and q() == w.vitals.max_quarters(), "%.2f m" % (s_top - pl.position.y))

	# ---------------- Heimstein (Shift+R) von einer 40 m hohen Decke
	fresh()
	var ws: Waystone = w.waystone
	var stone_at := Vector3(cx, gy, cz)
	b.restore([{"uid": 40, "id": &"waystone", "pos": stone_at, "rot": 0, "supported": true}], 50)
	w.inventory.items[Waystone.SHARD] = 1
	stand(stone_at + Vector3(0, 0, 2.2), 0.0)
	var bres := ws.bind(40)
	w.inventory.items[Waystone.SHARD] = 1
	var hx := cx - 60.0
	var htop: float = maxf(w.terrain.height_at(hx, cz) + 5.0, gy + 40.0)   # 40 m ueber dem Stein
	var keep: Array[Dictionary] = [{"uid": 40, "id": &"waystone", "pos": stone_at, "rot": 0, "supported": true},
		{"uid": 41, "id": &"ceiling", "pos": Vector3(hx, htop - ceil_off, cz), "rot": 0, "supported": true}]
	b.restore(keep, 50)
	stand(Vector3(hx, htop, cz), 0.0)
	var y_from := pl.position.y
	ws.last_jump_s = 0.0
	key(KEY_R, true, true)
	key(KEY_R, false, true)
	var wf := 0
	while ws.whirl_t >= 0.0 and wf < 600:
		await process_frame
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
		wf += 1
	for i in 60:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	print("METRIC Heimstein: Bindung '%s', von %.2f nach %.2f (%.2f m tiefer, %.2f m vom Stein), Wirbel %.2f s, Viertel weg %d" % [bres, y_from, pl.position.y, y_from - pl.position.y, Vector2(pl.position.x - stone_at.x, pl.position.z - stone_at.z).length(), ws.last_jump_s, w.vitals.max_quarters() - q()])
	check("Heimsprung 40 m tiefer: 0 Schaden", y_from - pl.position.y >= 30.0 and q() == w.vitals.max_quarters(), "%.2f m" % (y_from - pl.position.y))
	b.restore([], 10)

	# ---------------- Segmentwechsel (schwimmend ueber die Grenze, die Welt wechselt selbst)
	fresh()
	var sg: Segments = w.segments
	var sw0 := sg.switches
	pl.position = Vector3(sg.spacing * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	pl.on_ground = false
	var t0 := Time.get_ticks_msec()
	while sg.switches == sw0 and Time.get_ticks_msec() - t0 < 150000:
		await process_frame
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	for i in 120:
		await process_frame
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	print("METRIC Segmentwechsel: %d -> %d Wechsel, Segment %s, schwimmt %s, Viertel weg %d" % [sw0, sg.switches, sg.cur_key(), str(pl.swimming), w.vitals.max_quarters() - q()])
	check("Segmentwechsel: 0 Schaden", sg.switches > sw0 and q() == w.vitals.max_quarters(), sg.cur_key())
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
