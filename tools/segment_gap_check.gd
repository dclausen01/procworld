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
	for y in range(0, a.get_height() / 2 - 3, 2):   # jede zweite Zeile und Spalte, Zaehlung x4
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr:
				n += 4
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
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
