extends SceneTree

## T243: Beim Ueberfahren darf die Insel nie ganz verschwinden. Fahrt von der Heimatinsel nach Osten zum Nachbarn (1, 0) in der echten Welt (Seed 1337,
## Welt aus SEG_WORLD, Vorgabe archipel_gross) in 50-m-Schritten von 3200 m bis 100 m Abstand zum Nachbarland. Die Welt laeuft (Vorbau-Thread, Kachel-Budget,
## Wechsel ueber Segments.poll wie im Spiel); der Spieler sitzt nicht im Boot, er wird auf der Fahrlinie gesetzt (wie crossing_check).
## An jedem Punkt drei Bilder bei angehaltener Segmentlogik: so wie das Spiel es zeigt / ohne die Silhouette des Ziels / ohne die echte Kueste des Ziels
## (vor dem Wechsel: Vorbau-Anker, danach: Gelaende und Seen des aktuellen Segments). Gezaehlt werden Pixel, die sich um mehr als THR (Summe RGB) unterscheiden.
## Abnahme: an jedem Punkt Silhouette >= 200 ODER echte Kueste >= 200 Pixel; 0 Luecken. Nach dem Wechsel: Spieler auf dem neuen Gelaende (+-0,05 m),
## Kueste >= 500 Pixel. Hin, zurueck, hin: dreimal gewechselt, jedes Mal Kueste sichtbar.
## Verweigerter Wechsel (Koop, Kreatur jagt): Teil GAP_MODE=deny (lokal nachgestellt ueber die Hub-Antwort seg_denied, Hub-Teil in procworld-server/tools/hub_segment_gap_check.py).
var fails := 0
var w: Node
var sg: Segments
const STEP := 50.0
var THR := 0.10              ## Summe RGB: sichtbar, nicht nur messbar (gleiche Kontrastschwelle wie silhouette_check bei 3,5 km)
const MIN_PX := 200
const FRAMES := 4            ## Bilder je Schritt (llvmpipe ~0,5 s je Bild: der Vorbau-Thread bekommt etwa die Zeit eines Ruderboots, 50 m / 5 m/s = 10 s, nicht ganz)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Pixel ueber dem Horizont (Blick waagerecht: halbe Bildhoehe, 3 Zeilen Rand), die sich um mehr als thr unterscheiden. Unter dem Horizont bewegt sich das
## Wasser von Bild zu Bild (gemessen: > 100 000 Pixel Rauschen) - eine Insel ragt immer ueber den Horizont.
static func diff(a: Image, b: Image, thr: float) -> int:
	var n := 0
	var st := 2 if a.get_width() >= 1280 else 1   # 1280x720: jede zweite Zeile und Spalte; kleinere Fenster (Bootsfahrt 640x360): jedes Pixel
	var wgt := int(round(pow(1280.0 / a.get_width(), 2.0) * st * st))   # gezaehlt wird immer in Pixeln eines 1280x720-Bilds
	for y in range(0, a.get_height() / 2 - 3, st):
		for x in range(0, a.get_width(), st):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr:
				n += wgt
	return n

func at(x: float, z: float, yaw: float) -> void:
	var p: PlayerController = w.player
	p.position = Vector3(x, maxf(w.terrain.height_at(x, z), w.terrain.water_level) + 0.2, z)
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = 0.0
	p.rotation.y = yaw
	p.camera.rotation.x = 0.0

## Knoten, die die Insel `ij` gerade zeichnen: [Silhouetten, echte Kueste].
func island_nodes(ij: Vector2i) -> Array:
	var sils: Array = []
	var key := Segments.key_of(ij)
	if sg.sil.has(key) and sg.sil[key]["node"] != null:
		sils.append(sg.sil[key]["node"])
	var real: Array = []
	if ij == sg.cur:
		real.append(w.terrain)
		if w.get("lakes_node") != null:
			real.append(w.lakes_node)
	elif not sg.pre.is_empty() and sg.pre["ij"] == ij and sg.pre.has("anchor"):
		real.append(sg.pre["anchor"])
	return [sils, real]

## Pixel von Silhouette und echter Kueste der Insel ij im Bild, wie das Spiel es gerade zeigt.
func measure(ij: Vector2i) -> Dictionary:
	sg.enabled = false
	var nodes := island_nodes(ij)
	var full := await shot()
	var out := {"sil": 0, "real": 0, "sil_vis": false, "noise": diff(full, await shot(), THR)}
	for k in 2:
		var hide: Array = nodes[k].filter(func(n): return (n as Node3D).visible)
		if hide.is_empty():
			continue
		if k == 0:
			out["sil_vis"] = true
		for n in hide:
			(n as Node3D).visible = false
		var without := await shot()
		for n in hide:
			(n as Node3D).visible = true
		out["sil" if k == 0 else "real"] = diff(full, without, THR)
	sg.enabled = true
	out["img"] = full
	return out

## Fahrlinie z mit offenem Wasser zwischen eigener Kueste und Nachbarland (wie crossing_check).
func find_line(nb_edge: float, land_half: float, dir := 1.0) -> float:
	for k in 60:
		var z := (k / 2 + 1) * 80.0 * (1 if k % 2 == 0 else -1) * (sg.land_m / 10000.0 if sg.land_m < 10000.0 else 1.0)
		var open := true
		var x0 := minf(nb_edge - dir * 3600.0, dir * land_half)
		var x1 := maxf(nb_edge - dir * 3600.0, dir * land_half)
		var x := x0
		while x <= x1:
			if w.terrain.height_at(x, z) > w.terrain.water_level - 1.0:
				open = false
				break
			x += 20.0
		if open:
			return z
	return 0.0

## Eine Fahrt zum Nachbarn `to` (dx = +1 Osten, -1 Westen) von 3200 m bis 100 m Abstand. Gibt {gaps, min, worst, switched, coast_after}.
func ride(to: Vector2i, zline: float, tag: String, d_from := 3200.0, d_to := 100.0, deny := false) -> Dictionary:
	var dir := float(to.x - sg.cur.x)
	var yaw := -PI * 0.5 if dir > 0.0 else PI * 0.5
	var c := Vector2(to - sg.cur) * sg.spacing   # Mitte des Ziels (lokal, vor dem Wechsel)
	var edge := c.x - dir * sg.land_m * 0.5      # zugewandte Kueste des Ziels
	var res := {"gaps": 0, "min": 1 << 30, "worst": "", "switched": false, "coast_after": -1, "rows": []}
	var sw0 := sg.switches
	# Vorlauf ab 4400 m (ungemessen): die Silhouette wird ab 4300 m im Thread gerechnet, im Spiel hat sie dafuer ~4 Minuten Ruderzeit
	var t0 := Time.get_ticks_msec()
	for dv in [4400.0, 4000.0, 3600.0, 3250.0]:
		at(edge - dir * dv, zline, yaw)
		for f in 3:
			await process_frame
	var k := Segments.key_of(to)
	while (not sg.sil.has(k) or sg.sil[k]["node"] == null) and to != sg.cur and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var d := d_from
	var line_d := sg.spacing - sg.land_m * 0.5 - (sg.spacing * 0.5 + Segments.HYST_M)   # Abstand zum Ziel-Land am Wechselpunkt
	while d >= d_to - 0.1:
		if deny and d < line_d and not res.has("deny"):
			res["deny"] = await deny_probe(to, edge, dir, line_d, zline, yaw)
		var x := edge - dir * d
		at(x, zline, yaw)
		for f in FRAMES:
			await process_frame
			if sg.switches != sw0 and not res["switched"]:
				res["switched"] = true
				edge -= dir * sg.spacing   # Welt ist um einen Abstand gerueckt
				x = edge - dir * d
				at(x, zline, yaw)
				if per_frame_s > 0.0:
					var pf := await after_switch(to, edge, dir, d, zline, yaw, tag)
					res["pf"] = pf
					d = pf["d"]
					x = edge - dir * d
					break
		if to != sg.cur and w.terrain.height_at(x, zline) > w.terrain.water_level - 1.0:
			print("ROW %s %5.0f m: an Land der Abfahrtsinsel, uebersprungen" % [tag, d])
			d -= STEP
			continue
		var m := await measure(to)
		var best: int = maxi(int(m["sil"]), int(m["real"]))
		var row := "%s %5.0f m: Silhouette %s %6d px, Kueste %6d px, Rauschen %d px, Segment %s, Vorbau %s" % [tag, d, "an " if m["sil_vis"] else "aus", m["sil"], m["real"], m["noise"], sg.cur_key(), sg.prebuild_state()]
		print("ROW ", row)
		if best < MIN_PX:
			res["gaps"] += 1
			res["gap_list"] = res.get("gap_list", []) + ["%.0f" % d]
		if best < res["min"]:
			res["min"] = best
			res["worst"] = "%.0f m (%d / %d)" % [d, m["sil"], m["real"]]
		d -= STEP
	res["switched"] = sg.switches != sw0
	return res

## T243 (Karos Fahrt): nach einem Wechsel JEDES Bild der ersten per_frame_s Sekunden Spielzeit auswerten. Je Bild drei Aufnahmen bei angehaltenem Baum
## (paused: Spiel, Kachelbau und Segmentlogik stehen, nur der Renderer zeichnet): wie gezeigt / ohne alle Silhouetten / ohne echte Kueste (Gelaende,
## Seen, Pflanzen des aktuellen Segments und eingehaengter Vorbau). Der Spieler faehrt mit Rudertempo (5 m/s Spielzeit) weiter.
## Je Bild auch: Abstand zu jedem Nachbarn, ob dessen Silhouette schon gerechnet ist (Knoten da) und gezeigt wird.
var per_frame_s := 0.0
const ROW_SPEED := 5.0
func coast_nodes() -> Array:
	var out: Array = []
	for n in [w.terrain, w.get("lakes_node"), w.vegetation, w.get("flowers")]:
		if n != null and (n as Node3D).visible:
			out.append(n)
	if not sg.pre.is_empty() and sg.pre.has("anchor") and (sg.pre["anchor"] as Node3D).visible:
		out.append(sg.pre["anchor"])
	return out

func sil_nodes() -> Array:
	var out: Array = []
	for k in sg.sil:
		var n: Node3D = sg.sil[k]["node"]
		if n != null and n.visible:
			out.append(n)
	return out

func shot_now() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func after_switch(to: Vector2i, edge: float, dir: float, d: float, zline: float, yaw: float, tag: String) -> Dictionary:
	var game_t := 0.0
	var wall0 := Time.get_ticks_msec()
	var n := 0
	var gaps := 0
	var worst := 1 << 30
	var worst_row := ""
	while game_t < per_frame_s:
		# ein Spielbild
		paused = false
		await process_frame
		var dt := minf(w.get_process_delta_time(), 0.1)   # Spielzeit dieses Bilds, hoechstens 0,1 s (llvmpipe: >= 10 Bilder je Spielsekunde)
		game_t += dt
		d = maxf(d - ROW_SPEED * dt, 0.0)
		var full := await shot_now()
		paused = true
		var sils := sil_nodes()
		for k in sils:
			(k as Node3D).visible = false
		var no_sil := await shot_now()
		for k in sils:
			(k as Node3D).visible = true
		var coast := coast_nodes()
		for k in coast:
			(k as Node3D).visible = false
		var no_coast := await shot_now()
		for k in coast:
			(k as Node3D).visible = true
		var sp := diff(full, no_sil, THR) if not sils.is_empty() else 0
		var cp := diff(full, no_coast, THR) if not coast.is_empty() else 0
		var nb := []
		for di in [-1, 0, 1]:
			for dj in [-1, 0, 1]:
				var ij: Vector2i = sg.cur + Vector2i(di, dj)
				if ij == sg.cur or absi(ij.x) > Segments.MAX_IJ or absi(ij.y) > Segments.MAX_IJ:
					continue
				var dist := sg.land_dist(Vector2(w.player.position.x, w.player.position.z), ij)
				if dist > Segments.SIL_PREP_R:
					continue
				var key := Segments.key_of(ij)
				var st := "kein Auftrag" if not sg.sil.has(key) else ("Thread laeuft" if sg.sil[key]["node"] == null else ("gezeigt" if (sg.sil[key]["node"] as Node3D).visible else "gerechnet, aus"))
				nb.append("%s %.0f m %s" % [key, dist, st])
		var row := "%s Wechsel+%5.2f s (Wand %5.1f s) Bild %3d: Silhouette %6d px, Kueste %6d px, Segment %s, Vorbau %s, Nachbarn <= 4300 m: %s" % [
			tag, game_t, (Time.get_ticks_msec() - wall0) / 1000.0, n, sp, cp, sg.cur_key(), sg.prebuild_state(), ", ".join(nb) if not nb.is_empty() else "-"]
		print("FRAME ", row)
		if maxi(sp, cp) < MIN_PX:
			gaps += 1
		if maxi(sp, cp) < worst:
			worst = maxi(sp, cp)
			worst_row = row
		n += 1
		paused = false
		at(edge - dir * d, zline, yaw)
	print("METRIC %s nach dem Wechsel: %d Bilder in %.1f s Spielzeit, %d Bilder unter %d px, schlechtestes: %s" % [tag, n, game_t, gaps, MIN_PX, worst_row])
	return {"frames": n, "gaps": gaps, "worst": worst, "d": d}

## Kreatur 0 des gerade betretenen Segments liegt vor dem Wechselpunkt Richtung `back` (am Spielweg: der Client meldet sie dem Hub mit creature_init,
## sobald dessen Stand fuer das Segment kommt). Lage: 1 m jenseits der Wechsellinie, 2 m neben der Fahrlinie.
var stage := {}
func _stage_creature(_from: Vector2i, _to: Vector2i) -> void:
	if stage.is_empty() or stage.has("done"):
		return
	var cr: Dictionary = w.creatures.list[0]
	var pos := Vector3(stage["x"], w.terrain.water_level, stage["z"])
	cr["home"] = pos
	cr["pos"] = pos
	stage["done"] = true
	print("INFO Kampf gestellt: Kreatur 0 (%s) bei (%.0f, %.0f) im Segment %s" % [str(Creatures.kind_of(cr)), pos.x, pos.z, sg.cur_key()])

## Verweigerter Wechsel: am Punkt S (3 m vor der Wechsellinie, 4,5 m von der Kreatur) sieht sie den Spieler und jagt; am Punkt P (20 m jenseits der Linie,
## 19 m von ihr) fragt der Client den Hub - der lehnt ab (im Kampf). Gemessen: Meldung (Text, sichtbar), Insel-Pixel, Segment unveraendert.
func deny_probe(to: Vector2i, edge: float, dir: float, line_d: float, zline: float, yaw: float) -> Dictionary:
	var out := {"chase": false, "denied": false, "msg": "", "msg_vis": false, "px": 0, "seg_kept": false}
	at(edge - dir * (line_d + 3.0), zline, yaw)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000 and not out["chase"]:
		await process_frame
		out["chase"] = w.creatures.hub_mode and str(w.creatures.list[0]["state"]) == "chase"
	var n0: int = w.seg_denied_log.size()
	var cur0 := sg.cur
	at(edge - dir * (line_d - 20.0), zline, yaw)
	var msg_seen := ""
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 10000 and w.seg_denied_log.size() == n0:
		await process_frame
	for f in 3:
		await process_frame
	out["denied"] = w.seg_denied_log.size() > n0
	w.save_game(false)   # T243: Autosave direkt nach der Ablehnung (im Lauf ueberschrieb "Gespeichert" die Meldung nach < 4 s)
	w._hud_layer.visible = true
	await process_frame
	var st: Label = w.ui._status
	out["msg"] = st.text
	out["msg_vis"] = st.is_visible_in_tree() and st.text.strip_edges() != ""
	w._hud_layer.visible = false
	var m := await measure(to)
	out["px"] = maxi(int(m["sil"]), int(m["real"]))
	out["sil"] = m["sil"]
	out["real"] = m["real"]
	out["seg_kept"] = sg.cur == cur0
	print("METRIC verweigert: Kreatur jagt %s, abgelehnt %s (%s), Meldung im Bild %s: \"%s\", Insel %d px (Silhouette %d, Kueste %d), Segment %s, Vorbau %s" % [
		str(out["chase"]), str(out["denied"]), w.seg_denied_log[-1] if out["denied"] else "-", str(out["msg_vis"]), out["msg"], out["px"], m["sil"], m["real"], sg.cur_key(), sg.prebuild_state()])
	return out

## Uebergabe Bild fuer Bild: vor REAL_R warten, bis der Vorbau fertig ist, Bezugsbild ohne Insel (Silhouette und Vorbau aus), dann ueber REAL_R und jedes
## Bild einzeln zaehlen (kein Abwarten wie an den 50-m-Punkten). Gibt [[Bild, Silhouette an, Kueste eingehaengt, Pixel], ...].
func handoff_frames(to: Vector2i, zline: float) -> Array:
	var dir := float(to.x - sg.cur.x)
	var yaw := -PI * 0.5 if dir > 0.0 else PI * 0.5
	var edge := float(to.x - sg.cur.x) * sg.spacing - dir * sg.land_m * 0.5
	for dv in [4400.0, 3600.0, 2800.0, 2000.0, 1700.0, 1400.0, Segments.REAL_R + 40.0]:
		at(edge - dir * dv, zline, yaw)
		for f in 3:
			await process_frame
	var t0 := Time.get_ticks_msec()
	while not (not sg.pre.is_empty() and sg.pre.has("done")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	for f in 3:
		await process_frame
	sg.enabled = false
	var nodes := island_nodes(to)
	var hidden: Array = []
	for n in nodes[0] + nodes[1]:
		if (n as Node3D).visible:
			(n as Node3D).visible = false
			hidden.append(n)
	var ref := await shot()
	for n in hidden:
		(n as Node3D).visible = true
	sg.enabled = true
	await process_frame
	at(edge - dir * (Segments.REAL_R - 10.0), zline, yaw)
	var rows: Array = []
	for i in 16:
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		var key := Segments.key_of(to)
		var sv: bool = sg.sil.has(key) and sg.sil[key]["node"] != null and (sg.sil[key]["node"] as Node3D).visible
		rows.append([i, sv, bool(sg.pre.get("attached", false)), diff(img, ref, THR)])
	return rows

# ---------------------------------------------------------------- Bootsfahrt mit Zeitraffer / Autopilot
## T243 (Karos Fahrt, Zeitraffer X und Autopilot T): echte Bootsfahrt statt gesetzter Punkte. Engine.max_physics_steps_per_frame = 1 (ein Physikschritt
## je Bild wie bei 60 fps; der Zeitraffer gibt die zwei Zusatzschritte selbst). Ruderboot (5 m/s, GAP_SAIL=1: Segel 9 m/s), W gehalten oder Autopilot (T), dann X -
## beides ueber Input.parse_input_event. JEDES Bild: Zustand (Abstand, Silhouette gezeigt, Kueste eingehaengt, Kacheln, Faktor); Pixel (wie after_switch:
## wie gezeigt / ohne Silhouetten / ohne Kueste, bei angehaltenem Baum) in jedem Bild ab BOAT_PX_R vor dem Ziel-Land und nach dem Wechsel, davor jedes
## BOAT_SPARSE-te Bild. Ende: per_frame_s Spielsekunden nach dem Wechsel.
const BOAT_UID := 9243
var BOAT_PX_R := 1400.0
const BOAT_SPARSE := 15

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key) -> void:
	key(k, true)
	key(k, false)

func boat_leg(to: Vector2i, auto: bool, lapse: bool, d0: float, tag: String) -> Dictionary:
	var p: PlayerController = w.player
	var dir := float(to.x - sg.cur.x)
	var yaw := -PI * 0.5 if dir > 0.0 else PI * 0.5
	var half: float = sg.land_m * 0.5
	var edge: float = float(to.x - sg.cur.x) * sg.spacing - dir * half   # zugewandte Kueste des Ziels (lokal)
	var zl := find_line(edge, half, dir)
	var res := {"frames": 0, "px_frames": 0, "gaps": 0, "state_gaps": 0, "worst": 1 << 30, "worst_row": "", "switched": false, "lapse_on": false, "auto_on": false, "steps": 0}
	# Silhouette des Ziels vorher rechnen lassen (im Spiel: Minuten Fahrt ab 4300 m)
	var t0 := Time.get_ticks_msec()
	for dv in [4400.0, 4000.0, 3600.0, d0]:
		at(edge - dir * dv, zl, yaw)
		for f in 3:
			await process_frame
	var k := Segments.key_of(to)
	while (not sg.sil.has(k) or sg.sil[k]["node"] == null) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	# Boot auf der Fahrlinie, einsteigen, Blick nach vorn
	var q := Vector2(edge - dir * d0, zl)
	if p.riding >= 0:
		p.riding = -1
	w.boats.remove(BOAT_UID)
	w.boats.add(BOAT_UID, Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y), 0.0)
	if OS.get_environment("GAP_SAIL") == "1":   # Vorgabe Ruderboot (wie Karo); Segel nur auf Wunsch (Rigg erst nach dem Wechsel gebaut: Mast verdeckt dann die Bildmitte)
		w.boats.sails[BOAT_UID] = true
	p.position = Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y)
	p.yaw = yaw
	p.rotation.y = yaw
	p.pitch = 0.0
	p.camera.rotation.x = 0.0
	p.set_physics_process(true)
	var boarded := p.board_boat(BOAT_UID)
	await process_frame
	if auto:
		sg.visited[k] = true   # Karo war schon einmal dort (sonst bietet T das Ziel nicht an)
		tap(KEY_T)
		res["auto_on"] = w.boats.auto_active() and w.boats.auto["ij"] == to
	else:
		key(KEY_W, true)
	await process_frame
	if lapse:
		tap(KEY_X)
		res["lapse_on"] = w.time_lapse.active()
	print("INFO %s: Boot bei %.0f m vor %s (z %.0f), eingestiegen %s, Autopilot %s, Zeitraffer %s (Meldung \"%s\")" % [
		tag, d0, k, zl, str(boarded), str(res["auto_on"]), str(res["lapse_on"]), w.ui._flash])
	var sw0 := sg.switches
	var game_t := 0.0
	var after_t := -1.0
	var wall0 := Time.get_ticks_msec()
	var lapse_off := ""
	var last_pos := Vector2(p.position.x, p.position.z)
	while (after_t < 0.0 or after_t < per_frame_s or (per_frame_s <= 0.0 and after_t < 0.0)) and Time.get_ticks_msec() - wall0 < 900000:
		paused = false
		var f0: int = w.time_lapse.factor
		await process_frame
		var steps := f0   # ein Physikschritt je Bild, mit Zeitraffer zwei zusaetzliche
		res["steps"] += steps
		game_t += steps / 60.0
		if after_t >= 0.0:
			after_t += steps / 60.0
		if sg.switches != sw0 and not res["switched"]:
			res["switched"] = true
			after_t = 0.0
			res["switch_t"] = game_t
		if lapse and not w.time_lapse.active() and lapse_off == "":
			lapse_off = "%s nach %.1f s Spielzeit" % [w.time_lapse.last_reason, game_t]
		var pos := Vector2(p.position.x, p.position.z)
		var tgt: Vector2i = to
		var dist := sg.land_dist(pos, tgt)
		var spd := pos.distance_to(last_pos) * 60.0 / float(steps)
		last_pos = pos
		var sk := Segments.key_of(tgt)
		var sil_vis: bool = tgt != sg.cur and sg.sil.has(sk) and sg.sil[sk]["node"] != null and (sg.sil[sk]["node"] as Node3D).visible
		var attached: bool = tgt == sg.cur or (not sg.pre.is_empty() and sg.pre["ij"] == tgt and bool(sg.pre.get("attached", false)))
		var tiles := 0
		var tt: HeightField = w.terrain if tgt == sg.cur else (sg.pre["parts"].get("terrain") if not sg.pre.is_empty() and sg.pre.has("done") else null)
		if tt != null and tt.chunks != null:
			tiles = tt.chunks._lazy_tiles.size() if tt.chunks.lazy else tt.chunks.tiles.size()
		# Zustandsluecke: weder Silhouette gezeigt noch Kueste eingehaengt mit Kacheln
		if not sil_vis and not (attached and tiles > 0):
			res["state_gaps"] += 1
		var px: bool = dist <= BOAT_PX_R or bool(res["switched"]) or int(res["frames"]) % BOAT_SPARSE == 0
		var row := "%s Bild %4d t %6.2f s%s: Abstand %6.0f m, %4.1f m/s, Faktor %d, Autopilot %s, Silhouette %s, Kueste %s, Kacheln %3d, Segment %s, Vorbau %s" % [
			tag, res["frames"], game_t, (" (Wechsel+%.2f s)" % after_t) if after_t >= 0.0 else "", dist, spd, w.time_lapse.factor, "an " if w.boats.auto_active() else "aus",
			"an " if sil_vis else "aus", "ein" if attached else "aus", tiles, sg.cur_key(), sg.prebuild_state()]
		if px:
			var full := await shot_now()
			paused = true
			var sils := sil_nodes()
			var sp := 0
			if not sils.is_empty():
				for n in sils:
					(n as Node3D).visible = false
				var no_sil := await shot_now()
				for n in sils:
					(n as Node3D).visible = true
				sp = diff(full, no_sil, THR)
			var coast := coast_nodes()
			var cp := 0
			if not coast.is_empty():
				for n in coast:
					(n as Node3D).visible = false
				var no_coast := await shot_now()
				for n in coast:
					(n as Node3D).visible = true
				cp = diff(full, no_coast, THR)
			row += ", Pixel: Silhouette %6d, Kueste %6d" % [sp, cp]
			if OS.get_environment("GAP_SAVE") != "" and ((after_t >= 0.0 and after_t < 0.2) or (after_t < 0.0 and dist < 1102.0)):   # Bilder rund um den Wechsel
				full.save_png(OS.get_environment("GAP_SAVE").path_join("boat_%04d.png" % res["frames"]))
			res["px_frames"] += 1
			if maxi(sp, cp) < MIN_PX:
				res["gaps"] += 1
				res["gap_list"] = res.get("gap_list", []) + ["Bild %d (%.0f m)" % [res["frames"], dist]]
			if maxi(sp, cp) < res["worst"]:
				res["worst"] = maxi(sp, cp)
				res["worst_row"] = row
			print("FRAME ", row)
		elif not sil_vis and not (attached and tiles > 0):
			print("FRAME ", row, " (Zustandsluecke, ohne Pixel)")
		res["frames"] += 1
	paused = false
	key(KEY_W, false)
	res["lapse_off"] = lapse_off
	res["wall_s"] = (Time.get_ticks_msec() - wall0) / 1000.0
	res["game_t"] = game_t
	res["prep_ms"] = sg.prep_ms
	print("METRIC %s: %d Bilder (%d mit Pixeln) in %.1f s Spielzeit, %.0f s Wand; Wechsel %s bei %.1f s; Zeitraffer aus: %s; Vorbau-Thread %.0f ms; Luecken (Pixel) %d %s; Zustandsluecken %d; schlechtestes Bild: %s" % [
		tag, res["frames"], res["px_frames"], game_t, res["wall_s"], str(res["switched"]), res.get("switch_t", -1.0), lapse_off if lapse_off != "" else "-", sg.prep_ms,
		res["gaps"], str(res.get("gap_list", [])), res["state_gaps"], res["worst_row"]])
	return res

## T243: am Weltrand (MAX_IJ) gibt es keinen Wechsel mehr. Blick zurueck auf die eigene Insel, waehrend man nach aussen faehrt: Pixel von Kueste
## (Gelaende des aktuellen Segments) und allen Silhouetten in 100-m-Schritten. Gibt [[Abstand, Silhouette px, Kueste px, Kacheln], ...].
func edge_probe(d_from: float, d_to: float, step: float) -> Array:
	var half: float = sg.land_m * 0.5
	var zl := find_line(-half - 3600.0, half, -1.0)   # offenes Wasser westlich der eigenen Kueste
	var rows := []
	var d := d_from
	while d <= d_to + 0.1:
		at(-half - d, zl, -PI * 0.5)   # Blick nach Osten, zur eigenen Insel
		for f in 6:
			await process_frame
		paused = true
		var full := await shot_now()
		var sils := sil_nodes()
		var sp := 0
		if not sils.is_empty():
			for n in sils:
				(n as Node3D).visible = false
			sp = diff(full, await shot_now(), THR)
			for n in sils:
				(n as Node3D).visible = true
		var coast := coast_nodes()
		var cp := 0
		if not coast.is_empty():
			for n in coast:
				(n as Node3D).visible = false
			cp = diff(full, await shot_now(), THR)
			for n in coast:
				(n as Node3D).visible = true
		paused = false
		var tiles: int = w.terrain.chunks._lazy_tiles.size() if w.terrain.chunks != null and w.terrain.chunks.lazy else -1
		var land := sg.land_dist(Vector2(w.player.position.x, w.player.position.z), sg.cur)
		rows.append([d, sp, cp, tiles])
		print("ROW Rand %s: %5.0f m vor der Westkueste (Landquadrat %.0f m), Silhouette %6d px, Kueste %6d px, Kacheln %d, Diagnose %s" % [
			sg.cur_key(), d, land, sp, cp, tiles, sg.diag_lines[-1] if sg.get("diag_lines") != null and not sg.diag_lines.is_empty() else "-"])
		d += step
	return rows

func _initialize() -> void:
	ToolGuard.watch(self, 3000.0)
	if OS.get_environment("GAP_THR") != "":
		THR = float(OS.get_environment("GAP_THR"))
	await process_frame
	var preset := OS.get_environment("SEG_WORLD") if OS.get_environment("SEG_WORLD") != "" else "archipel_gross"
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", preset]) + OS.get_cmdline_user_args()   # Koop: --hub ... vom Pruefstand
	var koop := OS.get_cmdline_user_args().has("--hub")
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(StringName(OS.get_environment("GAP_WEATHER")) if OS.get_environment("GAP_WEATHER") != "" else &"clear")
	w.weather.clock_running = false
	w.hand.visible = false
	w._hud_layer.visible = false
	sg = w.segments
	if koop:
		var t_on := Time.get_ticks_msec()
		while not w.segment_group_online() and Time.get_ticks_msec() - t_on < 10000:
			await process_frame
		print("INFO Koop: Hub verbunden %s" % str(w.segment_group_online()))
		check("Koop: mit dem Hub verbunden", w.segment_group_online(), "")
	var land_half: float = sg.land_m * 0.5
	var zline := find_line(sg.spacing - land_half, land_half)
	print("INFO Wetter %s, Preset gfx_low=%s, Nebelende %.0f m" % [OS.get_environment("GAP_WEATHER"), str(Graphics.low()), w.env.fog_depth_end])
	print("INFO Welt %s: Land %.0f m, Abstand %.0f m, Wechsel %.0f m vor dem Nachbarland, Fahrlinie z = %.0f, Schwelle %.2f" % [
		preset, sg.land_m, sg.spacing, sg.spacing - land_half - (sg.spacing * 0.5 + Segments.HYST_M), zline, THR])
	if OS.get_environment("GAP_MODE") == "handoff":
		var rows := await handoff_frames(Vector2i(1, 0), zline)
		var worst := 1 << 30
		for r in rows:
			print("ROW Uebergabe Bild %2d: Silhouette %s, Kueste eingehaengt %s, Insel %d px" % [r[0], "an " if r[1] else "aus", str(r[2]), r[3]])
			worst = mini(worst, int(r[3]))
		print("METRIC uebergabe bild fuer bild: schlechtestes Bild %d px" % worst)
		check("Uebergabe Silhouette -> Kueste: in jedem Bild Insel >= %d px" % MIN_PX, worst >= MIN_PX, "%d px" % worst)
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1 if fails > 0 else 0)
		return
	if OS.get_environment("GAP_MODE") == "diag":
		# Dauer-Diagnose: am Weltrand der 10-km-Welt verschwindet die eigene Insel ab ~2800 m (Kacheln entladen, keine Silhouette) - ein echter Fall.
		# Die Diagnose muss ihn melden (Zeile mit Segment, Position, Zustand), und solange die Insel >= 200 px zeigt, darf sie nichts melden.
		for ij in [Vector2i(-1, 0), Vector2i(-2, 0)]:
			sg.force_switch(ij)
			for f in 5:
				await process_frame
		var has_diag := sg.get("diag_lines") != null
		var n0: int = sg.diag_lines.size() if has_diag else 0
		var rows := await edge_probe(2400.0, 3300.0, 100.0)
		var lines: Array = sg.diag_lines.slice(n0) if has_diag else []
		var zero := rows.filter(func(r): return maxi(int(r[1]), int(r[2])) < MIN_PX)
		var first_zero: float = float(zero[0][0]) if not zero.is_empty() else INF
		var alarm := lines.filter(func(l): return "keine Insel gezeichnet" in str(l))
		print("METRIC Diagnose: %d Punkte ohne Insel ab %.0f m, %d Meldungen: %s" % [zero.size(), first_zero, lines.size(), str(lines)])
		check("Diagnose: echter Fall (eigene Insel 0 px am Weltrand) nachgestellt", zero.size() >= 2, "%d Punkte" % zero.size())
		check("Diagnose: Logzeile \"INSELDIAG ... keine Insel gezeichnet\" mit Segment, Position und Zustand", alarm.size() >= 1 and "Segment -2_0" in str(alarm[0]) and "Position" in str(alarm[0]) and "ohne Kacheln" in str(alarm[0]),
			str(alarm[0]) if not alarm.is_empty() else "keine")
		check("Diagnose: genau eine Meldung je Luecke (nicht jedes Bild)", alarm.size() == 1, "%d" % alarm.size())
		# kein Fehlalarm: Fahrt ueber die Wechselstelle (Silhouette -> Kueste -> Wechsel) ohne Meldung
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1 if fails > 0 else 0)
		return
	if OS.get_environment("GAP_MODE") == "edge":
		for ij in [Vector2i(-1, 0), Vector2i(-2, 0)]:
			sg.force_switch(ij)
			for f in 5:
				await process_frame
		var rows := await edge_probe(float(OS.get_environment("GAP_FROM")) if OS.get_environment("GAP_FROM") != "" else 1000.0, 4000.0, 100.0)
		var g := rows.filter(func(r): return maxi(int(r[1]), int(r[2])) < MIN_PX and float(r[0]) <= Segments.SIL_R)
		print("METRIC Rand: %d von %d Punkten bis %.0f m ohne Insel (%s)" % [g.size(), rows.filter(func(r): return float(r[0]) <= Segments.SIL_R).size(), Segments.SIL_R, str(g.map(func(r): return int(r[0])))])
		check("Rand: eigene Insel bis SIL_R sichtbar (Silhouette oder Kueste >= %d px)" % MIN_PX, g.is_empty(), "%d Luecken" % g.size())
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1 if fails > 0 else 0)
		return
	if OS.get_environment("GAP_MODE") == "boat":
		per_frame_s = float(OS.get_environment("GAP_PF_S")) if OS.get_environment("GAP_PF_S") != "" else 10.0
		if OS.get_environment("GAP_PX_R") != "":
			BOAT_PX_R = float(OS.get_environment("GAP_PX_R"))
		Engine.max_physics_steps_per_frame = 1
		w.weather.force_wind(0.0)
		var auto := OS.get_environment("GAP_AUTO") == "1"
		var lapse := OS.get_environment("GAP_LAPSE") != "0"
		var d0 := float(OS.get_environment("GAP_D0")) if OS.get_environment("GAP_D0") != "" else 1700.0
		var legs_b: Array = [Vector2i(-1, 0), Vector2i(-2, 0)]
		if OS.get_environment("GAP_LEG") == "2":   # zweite Etappe allein: erst nach -1_0 (Aufbau ohne Messung)
			sg.force_switch(Vector2i(-1, 0))
			for f in 5:
				await process_frame
			legs_b = [Vector2i(-2, 0)]
		elif OS.get_environment("GAP_LEG") == "1":
			legs_b = [Vector2i(-1, 0)]
		for to in legs_b:
			var tag := "Boot%s%s->%s" % [" Autopilot" if auto else " W", " Zeitraffer" if lapse else "", Segments.key_of(to)]
			var r := await boat_leg(to, auto, lapse, d0, tag)
			if lapse:
				check("%s: Zeitraffer laeuft (X)" % tag, r["lapse_on"], "")
			if auto:
				check("%s: Autopilot faehrt (T)" % tag, r["auto_on"], "")
			check("%s: gewechselt, 0 Bilder ohne Insel (Pixel, jedes Bild ab %.0f m und %.0f s nach dem Wechsel)" % [tag, BOAT_PX_R, per_frame_s],
				r["switched"] and sg.cur == to and int(r["gaps"]) == 0, "%d Luecken in %d Bildern, Minimum %d px" % [r["gaps"], r["px_frames"], r["worst"]])
			check("%s: 0 Bilder mit Zustandsluecke (Silhouette aus und keine Kueste mit Kacheln)" % tag, int(r["state_gaps"]) == 0, "%d von %d" % [r["state_gaps"], r["frames"]])
			if sg.get("diag_lines") != null:
				check("%s: Dauer-Diagnose ohne Fehlalarm (keine INSELDIAG-Zeile)" % tag, sg.diag_lines.is_empty(), str(sg.diag_lines))
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1 if fails > 0 else 0)
		return
	if OS.get_environment("GAP_MODE") == "west2":
		per_frame_s = float(OS.get_environment("GAP_PF_S")) if OS.get_environment("GAP_PF_S") != "" else 10.0
		var tot := 0
		for to in [Vector2i(-1, 0), Vector2i(-2, 0)]:
			var tgt_edge: float = float(to.x - sg.cur.x) * sg.spacing + sg.land_m * 0.5
			var zl := find_line(tgt_edge, sg.land_m * 0.5, -1.0)
			print("INFO Fahrt nach %s: Fahrlinie z = %.0f im Segment %s" % [Segments.key_of(to), zl, sg.cur_key()])
			var r := await ride(to, zl, "Karo->%s" % Segments.key_of(to), float(OS.get_environment("GAP_FROM")) if OS.get_environment("GAP_FROM") != "" else 3200.0, 100.0)
			var pf: Dictionary = r.get("pf", {})
			tot += int(r["gaps"]) + int(pf.get("gaps", 0))
			print("METRIC karo nach %s: 50-m-Punkte %d Luecken %s, Bilder nach dem Wechsel %d Luecken von %d, gewechselt %s" % [
				Segments.key_of(to), r["gaps"], str(r.get("gap_list", [])), pf.get("gaps", -1), pf.get("frames", -1), str(r["switched"])])
			check("Karo nach %s: gewechselt, 0 Luecken (50-m-Punkte und jedes Bild der ersten %.0f s nach dem Wechsel)" % [Segments.key_of(to), per_frame_s],
				r["switched"] and sg.cur == to and int(r["gaps"]) == 0 and int(pf.get("gaps", 1)) == 0, "%d + %d" % [r["gaps"], pf.get("gaps", -1)])
		print("METRIC karo gesamt: %d Luecken, %d Wechsel" % [tot, sg.switches])
		if sg.get("diag_lines") != null:
			check("Karo: Dauer-Diagnose ohne Fehlalarm (keine INSELDIAG-Zeile)", sg.diag_lines.is_empty(), str(sg.diag_lines))
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1 if fails > 0 else 0)
		return
	var total_gaps := 0
	var legs := [Vector2i(1, 0), Vector2i(0, 0), Vector2i(1, 0)]
	var deny := OS.get_environment("GAP_MODE") == "deny"
	if deny:
		check("Verweigerung nur im Koop", koop, "")
		legs = [Vector2i(1, 0), Vector2i(0, 0)]
		# Wechsellinie zurueck nach (0, 0) liegt in (1, 0) bei x = -(spacing/2 + HYST_M)
		stage = {"x": -(sg.spacing * 0.5 + Segments.HYST_M) - 1.0, "z": zline + 2.0}
		sg.switched.connect(_stage_creature)
	if OS.get_environment("GAP_LEGS") != "":
		legs = legs.slice(0, int(OS.get_environment("GAP_LEGS")))
	var d_from := float(OS.get_environment("GAP_FROM")) if OS.get_environment("GAP_FROM") != "" else 3200.0   # Teilstrecke (Erkundung, Koop-Laufzeit)
	var d_to := float(OS.get_environment("GAP_TO")) if OS.get_environment("GAP_TO") != "" else 100.0
	for li in legs.size():
		var to: Vector2i = legs[li]
		var dn := deny and li == 1
		var r := await ride(to, zline, "Fahrt%d->%s" % [li + 1, Segments.key_of(to)], d_from, d_to, dn)
		if dn:
			var dr: Dictionary = r.get("deny", {})
			check("Verweigert (Kreatur jagt in 19 m): Hub lehnt ab, Segment bleibt", dr.get("chase", false) and dr.get("denied", false) and dr.get("seg_kept", false), str(dr))
			check("Verweigert: Meldung im Bild mit \"nicht moeglich\", auch nach einem Autosave", dr.get("msg_vis", false) and ("nicht möglich" in str(dr.get("msg", "")) or "nicht moeglich" in str(dr.get("msg", ""))), "\"%s\"" % dr.get("msg", ""))
			check("Verweigert: Insel bleibt sichtbar (Silhouette oder Kueste >= %d px)" % MIN_PX, int(dr.get("px", 0)) >= MIN_PX, "%d px" % dr.get("px", 0))
		total_gaps += int(r["gaps"])
		# nach der Fahrt: Spieler steht auf dem Ziel-Land? (100 m vor der Kueste, im Wasser: Hoehe = Wasser)
		var p: PlayerController = w.player
		var h := maxf(w.terrain.height_at(p.position.x, p.position.z), w.terrain.water_level) + 0.2
		var m := await measure(to)
		print("METRIC fahrt %d nach %s: %d Luecken (< %d px) %s, schlechtester Punkt %s, gewechselt %s, Segment jetzt %s, Kueste nach dem Wechsel %d px, Spielerhoehe %.3f / Feld %.3f" % [
			li + 1, Segments.key_of(to), r["gaps"], MIN_PX, str(r.get("gap_list", [])), r["worst"], str(r["switched"]), sg.cur_key(), m["real"], p.position.y, h])
		check("Fahrt %d nach %s: 0 Luecken von 3200 bis 100 m (Silhouette oder Kueste >= %d px)" % [li + 1, Segments.key_of(to), MIN_PX], int(r["gaps"]) == 0, "%d Luecken, Minimum %s" % [r["gaps"], r["worst"]])
		check("Fahrt %d: gewechselt nach %s, Kueste sichtbar (>= 500 px), Spieler auf dem neuen Feld (+-0,05 m)" % [li + 1, Segments.key_of(to)],
			r["switched"] and sg.cur == to and int(m["real"]) >= 500 and absf(p.position.y - h) <= 0.05, "%s, %d px, dy %.3f" % [sg.cur_key(), m["real"], p.position.y - h])
	print("METRIC segmentzaehler: %d Wechsel, Luecken gesamt %d" % [sg.switches, total_gaps])
	check("Wechsel gezaehlt = Fahrten", sg.switches == legs.size(), "%d" % sg.switches)
	if sg.get("diag_lines") != null:
		check("Dauer-Diagnose ohne Fehlalarm auf allen Fahrten (keine INSELDIAG-Zeile)", sg.diag_lines.filter(func(l): return "keine Insel gezeichnet" in str(l)).is_empty(), str(sg.diag_lines))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
