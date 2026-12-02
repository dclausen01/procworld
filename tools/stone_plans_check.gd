extends SceneTree

## T210: Plaene "Steinmetz" (MAUERWERK: Steintreppe, Tor-Bogen, Bruecke) und "Brunnenbauer" (WASSER: Brunnen, Holzsteg, Zisterne). Kleine Welt, Seed 1337.
## Ersetzt tools/stonemason_well_check (T190) mit den Massen und Fundorten aus T210.
## - Lage: Steinmetz in einer zweiten Truhe der Werkstatt-Ruine in (1,0) (<= 3 m neben dem Zimmermannsplan), Brunnenbauer in einer kleinen Ruine in (0,0)
##   350 m (+-45) vom Start, mit Kartenmarker nach dem Entdecken; je Plan genau einmal ueber (0,0), (1,0), (2,0).
## - Baumenue (T195): ohne Plan nicht sichtbar, mit Plan sichtbar; ohne Plan/Material abgelehnt mit Meldung; Kosten exakt.
## - Begehbarkeit mit echten Schritten des Spielers, Kollision (Punkt- und Wandproben), Regen (Abdeckung des Wetters), Wasser (WaterSkin),
##   Zisterne (Regenzeit von Hand), Schnee auf Bruecke und Steg (Builder.update_snow), Basis im Gelaende. Renders 158_steinmetz, 159_brunnenbauer.
var fails := 0
var w: Node
var b: Builder
var saved_world := {}
var saved_uid := -1
var saved_pos := Vector3.ZERO

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

const COST := {
	&"stonestair": {&"stone": 8}, &"stonearch": {&"stone": 10}, &"stonebridge": {&"stone": 12, &"wood": 4},
	&"well": {&"stone": 10, &"wood": 2}, &"jetty": {&"wood": 6, &"fiber": 2}, &"cistern": {&"stone": 8, &"wood": 2},
}
const PLAN := {&"stonestair": &"steinmetzplan", &"stonearch": &"steinmetzplan", &"stonebridge": &"steinmetzplan",
	&"well": &"brunnenbauerplan", &"jetty": &"brunnenbauerplan", &"cistern": &"brunnenbauerplan"}

func fill_inv() -> void:
	w.inventory.base_cap = 400
	w.inventory.items = {&"wood": 100, &"stone": 100, &"fiber": 50}

func flat_site(from: Vector2, span := 6.0) -> Vector2:
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var h: float = w.terrain.height_at(p.x, p.y)
			var ok: bool = h > w.terrain.water_level + 1.5
			for gx in [-span, 0.0, span]:
				for gz in [-span, 0.0, span]:
					if absf(w.terrain.height_at(p.x + gx, p.y + gz) - h) > 0.5:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 1.0), snappedf(p.y, 1.0))
		r += 6.0
	return from

func walk(dir: Vector2, secs: float) -> Array:
	var p: PlayerController = w.player
	p.yaw = atan2(-dir.x, -dir.y)
	p.rotation.y = p.yaw
	var ys := []
	for i in int(secs * 60.0):
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		ys.append(p.position.y)
	return ys

func blocked_at(q: Vector3) -> bool:
	var o: Vector2 = b.push_out(Vector2(q.x, q.z), q.y + 0.1, 0.35, 1.5, 0.4)
	return o.distance_to(Vector2(q.x, q.z)) > 0.05

## Liegt der Weltpunkt q in einer Kollisionsbox des Moduls uid?
func inside(uid: int, q: Vector3) -> bool:
	var pc := b.piece_by_uid(uid)
	var inv := Basis(Vector3.UP, pc["rot"] * PI * 0.5).inverse()
	var l: Vector3 = inv * (q - pc["pos"])
	for bx: Dictionary in b.boxes_of(pc):
		var d: Vector3 = (l - bx["c"]).abs()
		var hs: Vector3 = bx["s"] * 0.5
		if d.x <= hs.x and d.y <= hs.y and d.z <= hs.z:
			return true
	return false

func covered(q: Vector3) -> bool:
	w.weather.refresh_cover(q, true)
	return w.weather.covered_at(q)

## Abstand der Basis zum Gelaende: Fusspunkt minus hoechster Gelaendepunkt unter der Grundflaeche (> 0 = schwebt).
func base_gap(uid: int) -> float:
	var pc := b.piece_by_uid(uid)
	var hi := -1e9
	for bx in Builder._world_boxes(Recipes.find(pc["id"]), pc["pos"], pc["rot"]):
		for t in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0.5)]:
			hi = maxf(hi, w.terrain.height_at(lerpf(bx[0].x, bx[1].x, t.x), lerpf(bx[0].z, bx[1].z, t.y)))
	return pc["pos"].y - hi

var cost_ok := {}
func place_try(id: StringName, at: Vector3, rot := 0) -> int:
	w.player.place_at(at.x + 3.0, at.z + 5.0)
	var inv0: Dictionary = w.inventory.items.duplicate()
	var uid := b.place(id, at, rot)
	if uid > 0:
		var paid := true
		for m in COST[id]:
			paid = paid and int(inv0.get(m, 0)) - w.inventory.count(m) == int(COST[id][m])
		var others := 0
		for m in inv0:
			if not COST[id].has(m) and int(inv0[m]) != w.inventory.count(m):
				others += 1
		print("INFO %s gesetzt uid %d bei %s rot %d, bezahlt %s" % [id, uid, str(b.piece_by_uid(uid)["pos"].snapped(Vector3.ONE * 0.01)), rot, str(paid and others == 0)])
		cost_ok[id] = paid and others == 0
	else:
		print("INFO %s nicht gesetzt: %s" % [id, b.message])
	return uid

## T233: Das Angebot wird NACH QUELLE gefiltert (target "water<uid>" = Brunnen/Zisterne; "lake" = See), nicht blind offs[0]: ein See in der Naehe darf
## weder ein fehlendes Brunnenangebot vortaeuschen noch den Schlauch fuellen. [Text, Wasser nach dem Schoepfen, Abstand, Zahl der Brunnenangebote, alle Ziele]
func water_fill_at(at: Vector3, dist: float, uid := -1) -> Array:
	w.inventory.items[WaterSkin.WATER] = 0
	w.player.place_at(at.x + dist, at.z)
	await frames(2)
	var offs: Array = w.water_skin.offers()
	var src: Array = offs.filter(func(o): return str(o.get("target", "")).begins_with("water") and (uid < 0 or str(o["target"]) == "water%d" % uid))
	var text: String = src[0]["text"] if not src.is_empty() else ""
	if not src.is_empty():
		src[0]["act"].call()
	var real := Vector2(w.player.position.x - at.x, w.player.position.z - at.z).length()
	return [text, w.inventory.count(WaterSkin.WATER), real, src.size(), offs.map(func(o): return str(o.get("target", "")))]

func shot_to(path: String, eye: Vector3, at: Vector3) -> void:
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = eye
	cam.look_at(at)
	cam.make_current()
	w._hud_layer.visible = false
	for i in 6:
		await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("INFO Render %s" % path)
	cam.queue_free()
	w.player.camera.make_current()
	w._hud_layer.visible = true

func _initialize() -> void:
	ToolGuard.watch(self, 1200.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.clock_running = false
	w.water_skin.set_process(false)
	w._autosave_t = -1e12
	w.finds.visible = false   # Fund-Banner nicht in den Renders
	b = w.builder
	# ---------------- Lage der Plaene
	var funds := {}
	var info := {}
	for seg in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]:
		w.segments.force_switch(seg)
		await frames(2)
		var l := []
		for s in w.ruins.all_sites():
			if s["fund"] != &"":
				l.append("%s@%s" % [s["fund"], s["id"]])
				info["%s/%s" % [w.segments.cur_key(), s["id"]]] = s
		funds[w.segments.cur_key()] = l
	print("METRIC Fundstellen: %s" % str(funds))
	var all_l: Array = funds["0_0"] + funds["1_0"] + funds["2_0"]
	var once := all_l.filter(func(e): return str(e).begins_with("steinmetzplan@")).size() == 1 and all_l.filter(func(e): return str(e).begins_with("brunnenbauerplan@")).size() == 1
	var ws: Dictionary = info.get("1_0/workshop_0", {})
	var ch: Dictionary = info.get("1_0/workshop_chest_0", {})
	var chest_d: float = (ch["relic"] as Vector3).distance_to(ws["relic"]) if not ws.is_empty() and not ch.is_empty() else INF
	check("Steinmetz-Plan: zweite Truhe in der Werkstatt-Ruine in (1,0), <= 3 m neben dem Zimmermannsplan", funds["1_0"].has("steinmetzplan@workshop_chest_0") and funds["1_0"].has("zimmermannsplan@workshop_0") and chest_d <= 3.0, "%.2f m" % chest_d)
	w.segments.force_switch(Vector2i.ZERO)
	await frames(2)
	var sp: Vector2 = w.terrain.find_spawn()
	var wr: Dictionary = {}
	for s in w.ruins.all_sites():
		if s["id"] == &"well_ruin_0":
			wr = s
	var wr_d: float = Vector2(wr["pos"].x, wr["pos"].z).distance_to(sp) if not wr.is_empty() else INF
	w.pois.poll_discovery(wr.get("pos", Vector3.INF))
	var marks := ExploreMap.markers(w.ruins, w.pois.discovered_ids, [], Vector3.ZERO, null)
	var marked := marks.any(func(m): return m.get("id", &"") == &"well_ruin_0")
	print("METRIC Brunnen-Ruine in (0,0): %.1f m vom Start, Fund %s, Kartenmarker nach dem Entdecken %s; je Plan genau einmal %s" % [wr_d, str(wr.get("fund", &"")), str(marked), str(once)])
	check("Brunnenbauer-Plan: kleine Ruine in (0,0) 350 m (+-45) vom Start, Kartenmarker", wr.get("fund", &"") == &"brunnenbauerplan" and absf(wr_d - 350.0) <= 45.0 and marked, "%.1f m" % wr_d)
	check("Je Plan genau eine Fundstelle (ueber (0,0), (1,0), (2,0)); (2,0) traegt keinen der beiden", once and funds["2_0"].is_empty(), str(funds["2_0"]))
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	# ---------------- Baumenue (T195) und Freischaltung
	fill_inv()
	b.funde[&"zimmermannsplan"] = true
	var hidden0 := COST.keys().filter(func(id): return GameUi.plan_hidden(Recipes.find(id), b.unlock_ctx()))
	var site := flat_site(sp, 8.0)
	var base := Vector3(site.x, w.terrain.height_at(site.x, site.y), site.y)
	var locked := []
	for id in COST:
		w.player.place_at(base.x + 3.0, base.z + 5.0)
		var u := b.place(id, base, 0)
		locked.append("%s: %s" % [id, b.message if u < 0 else "GESETZT"])
	var lock_ok := true
	for i in COST.size():
		var id: StringName = COST.keys()[i]
		lock_ok = lock_ok and locked[i] == "%s: Fundstueck fehlt: %s" % [id, Funde.name_of(PLAN[id])]
	b.funde[&"steinmetzplan"] = true
	b.funde[&"brunnenbauerplan"] = true
	var hidden1 := COST.keys().filter(func(id): return GameUi.plan_hidden(Recipes.find(id), b.unlock_ctx()))
	print("METRIC Baumenue: ohne Plaene verborgen %s, mit Plaenen verborgen %s; ohne Plan: %s" % [str(hidden0), str(hidden1), str(locked)])
	check("Ohne Plan im Baumenue nicht sichtbar und gesperrt ('Fundstueck fehlt: ...'), mit Plan sichtbar", hidden0.size() == 6 and hidden1.is_empty() and lock_ok and w.inventory.count(&"stone") == 100, str(hidden1))
	w.inventory.items = {&"wood": 1, &"stone": 1, &"fiber": 0}
	w.player.place_at(base.x + 3.0, base.z + 5.0)
	var u_poor := b.place(&"well", base, 0)
	var msg_poor := b.message
	check("Ohne Material abgelehnt mit Meldung", u_poor < 0 and msg_poor.begins_with("Fehlt"), msg_poor)
	fill_inv()
	# ---------------- Steintreppe
	var u_st := place_try(&"stonestair", base, 0)
	var stp: Vector3 = b.piece_by_uid(u_st)["pos"]
	var side_block := blocked_at(stp + Vector3(0.6, 0, 1.5))
	w.player.position = stp + Vector3(0, 0, -2.6)
	w.player.velocity = Vector3.ZERO
	var ys := walk(Vector2(0, 1), 3.0)
	var top_y: float = ys.max() - stp.y
	print("METRIC Steintreppe: hoechste Hoehe ueber dem Fuss %.3f m (Soll 3,00, ohne Sprung), seitlich in der Stufe blockiert %s, Stufen %d" % [top_y, str(side_block), Recipes.find(&"stonestair")["boxes"].size()])
	check("Steintreppe: hinauf +3,00 m (+-0,05) ohne Sprung, 6 Stufen, traegt und blockiert seitlich", u_st > 0 and absf(top_y - 3.0) <= 0.05 and side_block and Recipes.find(&"stonestair")["boxes"].size() == 6, "%.3f m" % top_y)
	# ---------------- Tor-Bogen
	var ar_at := base + Vector3(12, 0, 0)
	ar_at.y = w.terrain.height_at(ar_at.x, ar_at.z)
	var u_ar := place_try(&"stonearch", ar_at, 0)
	var arp: Vector3 = b.piece_by_uid(u_ar)["pos"] if u_ar > 0 else ar_at
	var arot: int = int(b.piece_by_uid(u_ar).get("rot", 0)) if u_ar > 0 else 0
	var across := Basis(Vector3.UP, arot * PI * 0.5) * Vector3(0, 0, 1)
	var along := Basis(Vector3.UP, arot * PI * 0.5) * Vector3(1, 0, 0)
	var hits := 0
	var probes := 0
	for xi in range(-7, 8):
		for yi in range(0, 7):
			probes += 1
			if inside(u_ar, arp + along * (xi * 0.11) + Vector3(0, 0.1 + yi * 0.3, 0)):
				hits += 1
	var pillar_in := inside(u_ar, arp + along * 1.0 + Vector3(0, 1.0, 0)) and inside(u_ar, arp - along * 1.0 + Vector3(0, 1.0, 0))
	var lintel_in := inside(u_ar, arp + Vector3(0, 2.1, 0))
	w.player.position = arp - across * 2.0
	w.player.velocity = Vector3.ZERO
	walk(Vector2(across.x, across.z), 1.2)
	var passed: float = (w.player.position - arp).dot(across)
	w.player.position = arp - across * 2.0 + along * 1.3
	w.player.velocity = Vector3.ZERO
	walk(Vector2(across.x, across.z), 1.2)
	var blocked_side: float = (w.player.position - arp).dot(across)
	var wet := 0
	var cells := 0
	for xi in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		for zi in [-0.2, 0.0, 0.2]:
			cells += 1
			if not covered(arp + along * xi + across * zi + Vector3(0, 1.0, 0)):
				wet += 1
	var beside := covered(arp + across * 3.0 + Vector3(0, 1.0, 0))
	print("METRIC Tor-Bogen: %d Kollisionstreffer in %d Punkten der Oeffnung (1,6 x 2,0 m), Pfeiler %s, Sturz ab 2,0 m %s; mittig durchgegangen bis %.2f m, 1,3 m daneben bis %.2f m; unter dem Bogen %d/%d nass (daneben gedeckt %s)" % [hits, probes, str(pillar_in), str(lintel_in), passed, blocked_side, wet, cells, str(beside)])
	check("Tor-Bogen: 1,6 m breit und 2,0 m hoch frei (0 Kollisionstreffer), mittig durchgehbar", u_ar > 0 and hits == 0 and passed > 1.0, "%d Treffer, %.2f m" % [hits, passed])
	check("Tor-Bogen blockt sonst: Pfeiler, Sturz, 1,3 m neben der Mitte kein Durchkommen", pillar_in and lintel_in and blocked_side < -0.2, "%.2f m" % blocked_side)
	check("Unter dem Bogen 0 nasse Zellen (Gegenprobe daneben nass)", wet == 0 and not beside, "%d/%d" % [wet, cells])
	# ---------------- Bruecke
	var br := find_bridge_site(sp)
	var u_br := -1
	var brp := Vector3.ZERO
	if not br.is_empty():
		u_br = place_try(&"stonebridge", br["at"], br["rot"])
		brp = b.piece_by_uid(u_br).get("pos", Vector3.ZERO)
	var bdir: Vector3 = Basis(Vector3.UP, int(br.get("rot", 0)) * PI * 0.5) * Vector3(0, 0, 1)
	var bside := Basis(Vector3.UP, int(br.get("rot", 0)) * PI * 0.5) * Vector3(1, 0, 0)
	var deck := brp.y + 0.3
	var dip: float = deck - w.terrain.height_at(brp.x, brp.z)
	var p_: PlayerController = w.player
	p_.position = brp - bdir * 3.6 + Vector3(0, 0.3, 0)
	p_.velocity = Vector3.ZERO
	p_.yaw = atan2(-bdir.x, -bdir.z)
	p_.rotation.y = p_.yaw
	var on_y := []
	var wet_on := false
	for i in 140:
		p_.step(1.0 / 60.0, Vector2(0, 1), false, false)
		if absf((p_.position - brp).dot(bdir)) <= 2.8:
			on_y.append(p_.position.y)
			wet_on = wet_on or p_.in_water or p_.swimming
	var crossed: float = (p_.position - brp).dot(bdir)
	var y_lo: float = on_y.min() if not on_y.is_empty() else -INF
	var y_hi: float = on_y.max() if not on_y.is_empty() else INF
	var side_res := []
	for sgn in [1.0, -1.0]:
		p_.position = brp + Vector3(0, 0.3, 0)
		p_.velocity = Vector3.ZERO
		walk(Vector2(bside.x, bside.z) * sgn, 1.5)
		side_res.append([absf((p_.position - brp).dot(bside)), p_.position.y - deck])
	var rail_block := inside(u_br, brp + bside * 0.75 + Vector3(0, 0.6, 0)) and inside(u_br, brp - bside * 0.75 + Vector3(0, 0.6, 0)) if u_br > 0 else false
	print("METRIC Bruecke: Senke %.2f m, %d Schritte auf der Bruecke y %.3f..%.3f (Schwankung %.3f m, Fahrbahn %.2f), ueberquert bis %.2f m jenseits der Mitte, nass %s; seitlich %s (Gelaender innen 0,70), Gelaender blockt %s" % [dip, on_y.size(), y_lo, y_hi, y_hi - y_lo, deck, crossed, str(wet_on), str(side_res), str(rail_block)])
	check("Bruecke 6 m: ueberquert ohne Fall (y-Schwankung <= 0,05 m), trocken", u_br > 0 and dip >= 1.0 and on_y.size() > 30 and y_hi - y_lo <= 0.05 and absf(y_lo - deck) <= 0.05 and crossed > 2.9 and not wet_on, "%.3f m" % (y_hi - y_lo))
	check("Bruecke: seitlich ueber das Gelaender nicht durchfallen (beide Seiten), Gelaender blockt", rail_block and side_res.all(func(e): return e[0] < 0.75 and absf(e[1]) <= 0.05), str(side_res))
	var no_bank := b.place(&"stonebridge", Vector3(sp.x, w.terrain.water_level, sp.y + 3000.0), 0)
	check("Bruecke ohne Ufer an beiden Enden abgelehnt", no_bank < 0 and b.message.begins_with("Die Bruecke braucht an beiden Enden festes Ufer"), b.message)
	# ---------------- Brunnen und Zisterne
	var wl_at := base + Vector3(-12, 0, 0)
	wl_at.y = w.terrain.height_at(wl_at.x, wl_at.z)
	var u_wl := place_try(&"well", wl_at, 0)
	var wlp: Vector3 = b.piece_by_uid(u_wl).get("pos", wl_at)
	var ci_at := wlp + Vector3(0, 0, 7.0)
	ci_at.y = w.terrain.height_at(ci_at.x, ci_at.z)
	var u_ci := place_try(&"cistern", ci_at, 0)
	var cip: Vector3 = b.piece_by_uid(u_ci).get("pos", ci_at)
	var far_at := cip + Vector3(0, 0, 12.0)
	far_at.y = w.terrain.height_at(far_at.x, far_at.z)
	var u_far := place_try(&"well", far_at, 0)
	var farp: Vector3 = b.piece_by_uid(u_far).get("pos", far_at)
	var well_block := blocked_at(wlp + Vector3(0.75, 0, 0))
	var cis_block := blocked_at(cip + Vector3(1.0, 0, 0.5))
	var f1 := await water_fill_at(wlp, 2.5, u_wl)
	w.weather.force_season(10.5)   # Winter: das Wetter haelt die Seen zugefroren
	w.apply_ice(true)
	var f2 := await water_fill_at(wlp, 2.5, u_wl)
	var frozen: bool = w.terrain.lakes_frozen
	w.weather.force_season(4.5)
	w.apply_ice(false)
	# T233: Gegenproben. (a) aus 3,0 m (Reichweite 2,6 m): kein Brunnenangebot, Schlauch bleibt leer. (b) ohne Brunnen: ein zweiter Brunnen wird gebaut
	# (Angebot aus 2,0 m da), neben ihm liegt eine Werkbank (ein Bauteil, das KEINE Quelle ist, innerhalb von 2,6 m), dann wird er abgerissen:
	# am selben Punkt kein Brunnenangebot, Schlauch bleibt leer.
	var f3 := await water_fill_at(wlp, 3.0, u_wl)
	var nw_at := base + Vector3(-12, 0, -12)
	nw_at.y = w.terrain.height_at(nw_at.x, nw_at.z)
	var u_nw := place_try(&"well", nw_at, 0)
	var nwp: Vector3 = b.piece_by_uid(u_nw).get("pos", nw_at)
	var fl_at := nwp + Vector3(3.2, 0, 0.8)   # Werkbank neben dem Standpunkt (2 m vom Brunnen): ein Bauteil, das KEINE Quelle ist
	fl_at.y = w.terrain.height_at(fl_at.x, fl_at.z)
	w.player.place_at(fl_at.x + 3.0, fl_at.z + 5.0)
	var u_nfl: int = b.place(&"workbench", fl_at, 0)
	print("INFO Werkbank neben dem zweiten Brunnen: uid %d bei %s, Meldung '%s'" % [u_nfl, str(b.piece_by_uid(u_nfl).get("pos", Vector3.ZERO)), b.message])
	var with_well := await water_fill_at(nwp, 2.0, u_nw)
	var near_other := 0
	for pc: Dictionary in b.pieces:
		if int(pc["uid"]) != u_nw and pc["id"] not in WaterSkin.SOURCES and Vector2(pc["pos"].x - (nwp.x + 2.0), pc["pos"].z - nwp.z).length() <= WaterSkin.SOURCE_R:
			near_other += 1
	b.remove(u_nw)
	await frames(2)
	var no_well := await water_fill_at(nwp, 2.0, -1)
	print("METRIC Brunnen-Gegenproben: aus 3,0 m %s; mit Brunnen aus 2,0 m %s; ohne Brunnen aus 2,0 m %s (andere Bauteile in der Naehe: %d)" % [str(f3), str(with_well), str(no_well), near_other])
	check("Gegenprobe aus 3,0 m: kein Brunnenangebot, Schlauch bleibt leer (Reichweite 2,6 m)", u_wl > 0 and absf(f3[2] - 3.0) <= 0.05 and f3[3] == 0 and f3[1] == 0, str(f3))
	check("Gegenprobe ohne Brunnen: mit Brunnen 1 Angebot (3/3), nach dem Abriss 0 Brunnenangebote und Schlauch leer; Werkbank als Nicht-Quelle in der Naehe", u_nw > 0 and u_nfl > 0 and with_well[3] == 1 and with_well[1] == 3 and no_well[3] == 0 and no_well[1] == 0 and near_other >= 1, "%s / %s" % [str(with_well), str(no_well)])
	print("METRIC Brunnen: Sommer %s; Winter (Seen zugefroren %s) %s; Ring blockiert %s, Zisterne blockiert %s" % [str(f1), str(frozen), str(f2), str(well_block), str(cis_block)])
	check("Brunnen: Schlauch fuellen in 2,5 m (3/3), auch bei zugefrorenem See", u_wl > 0 and f1[1] == 3 and absf(f1[2] - 2.5) <= 0.05 and f2[1] == 3 and frozen and well_block and cis_block, "%s / %s" % [str(f1), str(f2)])
	var wl_pc := b.piece_by_uid(u_wl)
	var far_pc := b.piece_by_uid(u_far)
	var d_ci: float = Vector2(cip.x - wlp.x, cip.z - wlp.z).length()
	var d_far: float = Vector2(cip.x - farp.x, cip.z - farp.z).length()
	w.water_skin.rain_t = 0.0
	w.weather.force(&"clear")
	w.water_skin.advance(600.0)
	var dry := [WaterSkin.well_stock(wl_pc), WaterSkin.well_stock(far_pc)]
	w.weather.force(&"rain")
	var rain_v: float = w.weather.rain
	w.water_skin.advance(119.0)
	var s119 := WaterSkin.well_stock(wl_pc)
	w.water_skin.advance(1.0)
	var s120 := [WaterSkin.well_stock(wl_pc), WaterSkin.well_stock(far_pc)]
	w.water_skin.advance(240.0)   # T233: Zwischenstand 3 zum Speichern (nicht 0, nicht der Deckel 6)
	var stock3 := WaterSkin.well_stock(wl_pc)
	saved_world = JSON.parse_string(JSON.stringify(w.save_dict()))
	saved_uid = u_wl
	saved_pos = wlp
	w.water_skin.advance(120.0 * 9)
	var s_cap := [WaterSkin.well_stock(wl_pc), WaterSkin.well_stock(far_pc)]
	w.weather.force(&"clear")
	print("METRIC Zisterne (%.1f m vom Brunnen, Gegenprobe-Brunnen %.1f m): ohne Regen 10 min -> %s; Regen (%.2f) 119 s -> %d, 120 s -> %s, 20 min -> %s" % [d_ci, d_far, str(dry), rain_v, s119, str(s120), str(s_cap)])
	check("Zisterne: ohne Regen 0; im Regen nach 2 min +1, Deckel 6; Brunnen 12 m entfernt wird nicht gefuellt", u_ci > 0 and u_far > 0 and dry == [0, 0] and s119 == 0 and s120 == [1, 0] and s_cap == [6, 0] and d_ci <= 8.0 and d_far >= 11.9, "%s" % str(s_cap))
	# ---------------- Holzsteg
	var js := find_jetty_site(sp)
	var u_j := -1
	var jp := Vector3.ZERO
	if not js.is_empty():
		u_j = place_try(&"jetty", js["at"], js["rot"])
		jp = b.piece_by_uid(u_j).get("pos", Vector3.ZERO)
	var jdir: Vector3 = js.get("out", Vector3.ZERO)
	var jtop := jp.y + 0.1
	var lvl: float = w.terrain.water_surface_at(jp.x + jdir.x * 1.5, jp.z + jdir.z * 1.5)
	w.player.position = jp - jdir * 1.9 + Vector3(0, 0.1, 0)
	w.player.velocity = Vector3.ZERO
	walk(Vector2(jdir.x, jdir.z), 0.6)
	var on_deck: Vector3 = w.player.position
	var depth_below: float = w.terrain.water_surface_at(on_deck.x, on_deck.z) - w.terrain.height_at(on_deck.x, on_deck.z)
	var wetj: bool = w.player.in_water or w.player.swimming
	var end_wet: bool = w.terrain.water_surface_at(jp.x + jdir.x * 2.0, jp.z + jdir.z * 2.0) > w.terrain.height_at(jp.x + jdir.x * 2.0, jp.z + jdir.z * 2.0) + 0.3
	print("METRIC Holzsteg: Laenge %.1f m, Bohlen-Oberkante %.3f m ueber dem Wasserspiegel, Spieler auf %.2f m (Bohlen %.2f), Wassertiefe darunter %.2f m, nass %s, Ende im Wasser %s" % [Recipes.find(&"jetty")["boxes"][0]["s"].z, jtop - lvl, on_deck.y, jtop, depth_below, str(wetj), str(end_wet)])
	check("Holzsteg 4 m: begehbar, Oberkante 0,35 m (+-0,02) ueber dem Wasserspiegel, endet im Wasser", u_j > 0 and absf(jtop - lvl - 0.35) <= 0.02 and depth_below > 0.3 and not wetj and absf(on_deck.y - jtop) <= 0.05 and end_wet, "%.3f m" % (jtop - lvl))
	# ---------------- Kosten
	print("METRIC Kosten genau wie im Ticket: %s" % str(cost_ok))
	check("Kosten exakt abgezogen (sechs Bauteile, nichts anderes)", cost_ok.size() == 6 and cost_ok.values().all(func(v): return v), str(cost_ok))
	# ---------------- Basis im Gelaende (kein Schweben)
	var gaps := {}
	for e in [[&"stonestair", u_st], [&"stonearch", u_ar], [&"well", u_wl], [&"cistern", u_ci]]:
		gaps[e[0]] = snappedf(base_gap(e[1]), 0.001)
	print("METRIC Basis ueber dem hoechsten Gelaendepunkt der Grundflaeche (> 0 = schwebt): %s; Bruecke und Steg liegen auf den Ufern" % str(gaps))
	check("Kein Schweben: Basis <= 0,05 m ueber dem Gelaende (Treppe, Bogen, Brunnen, Zisterne)", gaps.values().all(func(v): return v <= 0.05), str(gaps))
	# ---------------- Schnee auf Bruecke und Steg (T200)
	w.weather.force_season(4.5)   # Sommer
	w.weather.snow_cover = 0.0
	var snow_summer := b.update_snow()
	w.weather.force_season(10.5)   # Winter
	w.weather.snow_cover = 1.0
	var snow_winter := b.update_snow()
	var br_node: Node = b._nodes.get(u_br)
	var j_node: Node = b._nodes.get(u_j)
	var on_br: bool = br_node != null and (br_node.get_node_or_null("Snow") as Node3D) != null and (br_node.get_node("Snow") as Node3D).visible
	var on_j: bool = j_node != null and (j_node.get_node_or_null("Snow") as Node3D) != null and (j_node.get_node("Snow") as Node3D).visible
	# Pixel des Schneebelags auf der Bruecke (Bild mit gegen ohne Belag)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = brp + Vector3(0, 6, 0) - bdir * 6.0
	cam.look_at(brp)
	cam.make_current()
	w._hud_layer.visible = false
	for i in 4:
		await RenderingServer.frame_post_draw
	var img_on := root.get_viewport().get_texture().get_image()
	if on_br:
		(br_node.get_node("Snow") as Node3D).visible = false
	for i in 4:
		await RenderingServer.frame_post_draw
	var img_off := root.get_viewport().get_texture().get_image()
	if on_br:
		(br_node.get_node("Snow") as Node3D).visible = true
	var snow_px := 0
	for y in range(0, img_on.get_height(), 2):
		for x in range(0, img_on.get_width(), 2):
			var a := img_on.get_pixel(x, y)
			var c := img_off.get_pixel(x, y)
			if absf(a.r - c.r) + absf(a.g - c.g) + absf(a.b - c.b) > 0.1:
				snow_px += 4
	img_on.save_png("res://renders/158b_bruecke_winter.png")
	cam.queue_free()
	w.player.camera.make_current()
	w._hud_layer.visible = true
	print("METRIC Schnee: Sommer %d verschneite Decks, Winter %d (Bruecke %s, Steg %s); Schneebelag auf der Bruecke im Bild %d Pixel" % [snow_summer, snow_winter, str(on_br), str(on_j), snow_px])
	check("Schnee liegt im Winter auf Bruecke und Steg (im Sommer nicht)", snow_summer == 0 and snow_winter == 2 and on_br and on_j and snow_px >= 200, "%d Decks, %d px" % [snow_winter, snow_px])
	w.weather.force_season(4.5)
	w.weather.snow_cover = 0.0
	b.update_snow()
	# ---------------- Renders
	await shot_to("res://renders/158_steinmetz.png", base + Vector3(6, 8, 16), base + Vector3(6, 1, 0))
	await shot_to("res://renders/159_brunnenbauer.png", wlp + Vector3(9, 6, 4), wlp + Vector3(0, 0.8, 5))
	await shot_to("res://renders/158c_bruecke.png", brp + Vector3(0, 9, 0) - bdir * 9.0 + bside * 6.0, brp)
	await shot_to("res://renders/159b_steg.png", jp - jdir * 5.0 + Vector3(0, 3, 0) + Vector3(jdir.z, 0, -jdir.x) * 3.0, jp + jdir * 1.0)
	# T233: Brunnenstand speichern und laden: Welt neu laden aus dem Spielstand mit Zwischenstand 3 (Zisterne 3 x 120 s Regen)
	w.queue_free()
	await frames(4)
	var w2 = load("res://scenes/world.tscn").instantiate()
	w2.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	w2.pending_save = saved_world
	root.add_child(w2)
	if not await ToolGuard.await_world(self, w2):
		return
	var well2 := {}
	var far2 := {}
	for pc: Dictionary in w2.builder.pieces:
		if pc["id"] == &"well" and (pc["pos"] as Vector3).distance_to(saved_pos) < 0.05:
			well2 = pc
		elif pc["id"] == &"well" and (pc["pos"] as Vector3).distance_to(saved_pos + Vector3(0, 0, 19.0)) < 1.0:
			far2 = pc
	print("METRIC Brunnenstand speichern/laden: vor dem Speichern %d, nach dem Laden %s (Brunnen 12 m weiter: %s)" % [stock3, str(WaterSkin.well_stock(well2)) if not well2.is_empty() else "Brunnen fehlt", str(WaterSkin.well_stock(far2)) if not far2.is_empty() else "-"])
	check("Brunnenstand wird gespeichert und geladen: Zwischenstand 3 bleibt 3 (Gegenstand: nicht 0, nicht Deckel 6)", stock3 == 3 and not well2.is_empty() and WaterSkin.well_stock(well2) == 3, "%d -> %s" % [stock3, str(WaterSkin.well_stock(well2)) if not well2.is_empty() else "fehlt"])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

## Bruecke: Mittelpunkt mit Senke (Mitte >= 1 m unter dem hoeheren Ende), beide Enden trocken, Hoehenunterschied <= 0,6 m. {at, rot} oder {}.
func find_bridge_site(from: Vector2) -> Dictionary:
	var best := {}
	var best_dip := 0.0
	for r in range(10, 400, 4):
		for k in 32:
			var c := from + Vector2.from_angle(TAU * k / 32.0) * r
			c = Vector2(snappedf(c.x, 0.5), snappedf(c.y, 0.5))
			for rot in [0, 1]:
				var ax := Vector2(0, 3) if rot == 0 else Vector2(3, 0)
				var h1: float = w.terrain.height_at(c.x + ax.x, c.y + ax.y)
				var h2: float = w.terrain.height_at(c.x - ax.x, c.y - ax.y)
				if minf(h1, h2) < w.terrain.water_level + 0.5 or absf(h1 - h2) > 0.5:
					continue
				var hm: float = w.terrain.height_at(c.x, c.y)
				var dip := maxf(h1, h2) - hm
				if dip > best_dip and dip < 4.0 and hm > w.terrain.water_level:
					best_dip = dip
					best = {"at": Vector3(c.x, hm, c.y), "rot": rot}
		if best_dip >= 1.5:
			break
	return best

## Steg: Uferpunkt mit Wasser (>= 0,5 m tief) 2 m weiter und flachem Land 2 m zurueck. {at, rot, out} oder {}.
func find_jetty_site(from: Vector2) -> Dictionary:
	for r in range(20, 900, 4):
		for k in 64:
			var c := from + Vector2.from_angle(TAU * k / 64.0) * r
			c = Vector2(snappedf(c.x, 0.5), snappedf(c.y, 0.5))
			for rot in 4:
				var d3: Vector3 = Basis(Vector3.UP, rot * PI * 0.5) * Vector3(0, 0, 1)
				var d := Vector2(d3.x, d3.z)
				var wet_p := c + d * 2.0
				var land_p := c - d * 2.0
				var lvl: float = w.terrain.water_level
				if w.terrain.height_at(wet_p.x, wet_p.y) > lvl - 0.6 or w.terrain.height_at(c.x + d.x * 1.0, c.y + d.y * 1.0) > lvl - 0.2:
					continue
				var hl: float = w.terrain.height_at(land_p.x, land_p.y)
				if hl < lvl + 0.05 or hl > lvl + 0.4:
					continue
				return {"at": Vector3(c.x, lvl, c.y), "rot": rot, "out": d3}
	return {}

