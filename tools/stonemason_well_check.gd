extends SceneTree

## T190: Plaene "Steinmetz" (Steintreppe, Steinbogen, Steinbruecke) und "Brunnenbauer" (Brunnen, Holzsteg, Zisterne). Kleine Welt, Seed 1337.
## - Lage: beide Plaene liegen nur in (2,0) (Ruine 0 und 1), Heimat und (1,0) unveraendert.
## - Freischaltung: jedes Bauteil nur mit seinem Fundstueck ("Fundstueck fehlt: ..."), Kosten genau wie im Ticket.
## - Kollision, Begehbarkeit (echte Schritte des Spielers), Regenabdichtung (Abdeckungskarte des Wetters), Wasserspender (Brunnen/Zisterne bieten das
##   Fuellen aus T191 an, der Schlauch wird voll). Render 152_steinmetz_brunnenbauer.
var fails := 0
var w: Node
var b: Builder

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

## Spieler geht `secs` Sekunden in Weltrichtung `dir` (echte Schritte). Gibt die Hoehen-Spur.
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

func covered(q: Vector3) -> bool:
	w.weather.refresh_cover(q, true)
	return w.weather.covered_at(q)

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
	return uid

var cost_ok := {}

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._autosave_t = -1e12
	b = w.builder
	# ---------------- Lage der Plaene
	var funds := {}
	for seg in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]:
		w.segments.force_switch(seg)
		await frames(2)
		var l := []
		for s in w.ruins.all_sites():
			if s["fund"] != &"":
				l.append("%s@%s" % [s["fund"], s["id"]])
		funds[w.segments.cur_key()] = l
	print("METRIC Fundstellen: %s" % str(funds))
	check("Steinmetz- und Brunnenbauer-Plan liegen nur in (2,0) (Ruine 0 und 1)", funds["2_0"] == ["steinmetzplan@ruin_0", "brunnenbauerplan@ruin_1"]
		and not str(funds["0_0"]).contains("steinmetz") and not str(funds["1_0"]).contains("brunnen") and funds["0_0"].size() == 4 and funds["1_0"].size() == 1, str(funds["2_0"]))
	w.segments.force_switch(Vector2i.ZERO)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	# ---------------- Freischaltung
	fill_inv()
	b.funde[&"zimmermannsplan"] = true
	var site := flat_site(sp, 8.0)
	var base := Vector3(site.x, w.terrain.height_at(site.x, site.y), site.y)
	var locked := []
	for id in COST:
		w.player.place_at(base.x + 3.0, base.z + 5.0)
		var u := b.place(id, base, 0)
		locked.append("%s: %s" % [id, b.message if u < 0 else "GESETZT"])
	print("METRIC ohne Plan: %s" % str(locked))
	var lock_ok := true
	for i in COST.size():
		var id: StringName = COST.keys()[i]
		lock_ok = lock_ok and locked[i] == "%s: Fundstueck fehlt: %s" % [id, Funde.name_of(PLAN[id])]
	check("Ohne Plan: alle sechs gesperrt ('Fundstueck fehlt: Steinmetz-Plan / Brunnenbauer-Plan'), nichts bezahlt", lock_ok and w.inventory.count(&"stone") == 100 and w.inventory.count(&"wood") == 100, "")
	b.funde[&"steinmetzplan"] = true
	var u_well_locked := b.place(&"well", base, 0)
	var msg_well := b.message
	check("Nur mit dem jeweiligen Fundstueck: mit Steinmetz-Plan bleibt der Brunnen gesperrt", u_well_locked < 0 and msg_well == "Fundstueck fehlt: Brunnenbauer-Plan", msg_well)
	b.funde[&"brunnenbauerplan"] = true
	# ---------------- Steintreppe: Kollision und Begehbarkeit
	var st_at := base + Vector3(0, 0, 0)
	var u_st := place_try(&"stonestair", st_at, 0)
	var stp: Vector3 = b.piece_by_uid(u_st)["pos"]
	var side_block := blocked_at(stp + Vector3(0.6, 0, 1.5))   # in der hoechsten Stufe auf Bodenhoehe
	w.player.position = stp + Vector3(0, 0, -2.6)
	w.player.velocity = Vector3.ZERO
	var ys := walk(Vector2(0, 1), 3.0)
	var top_y: float = ys.max() - stp.y
	print("METRIC Steintreppe: hoechste Hoehe ueber dem Fuss %.2f m (Soll 3,0), seitlich in der Stufe blockiert %s" % [top_y, str(side_block)])
	check("Steintreppe: begehbar bis 3,0 m (+-0,1), Stufen blockieren seitlich", u_st > 0 and absf(top_y - 3.0) <= 0.1 and side_block, "%.2f m" % top_y)
	# ---------------- Steinbogen: Durchgang frei, Pfeiler blockieren, Sturz deckt
	var ar_at := base + Vector3(12, 0, 0)
	ar_at.y = w.terrain.height_at(ar_at.x, ar_at.z)
	var u_ar := place_try(&"stonearch", ar_at, 0)
	var arp: Vector3 = b.piece_by_uid(u_ar)["pos"] if u_ar > 0 else ar_at
	var arot: int = int(b.piece_by_uid(u_ar).get("rot", 0)) if u_ar > 0 else 0
	var across := Basis(Vector3.UP, arot * PI * 0.5) * Vector3(0, 0, 1)
	var along := Basis(Vector3.UP, arot * PI * 0.5) * Vector3(1, 0, 0)
	w.player.position = arp - across * 2.0
	w.player.velocity = Vector3.ZERO
	walk(Vector2(across.x, across.z), 1.2)
	var passed: float = (w.player.position - arp).dot(across)
	var pillar := blocked_at(arp + along * 1.65)
	var under_lintel := covered(arp + Vector3(0, 1.0, 0))
	var beside := covered(arp + across * 3.0 + Vector3(0, 1.0, 0))
	print("METRIC Steinbogen: durch die Mitte gegangen bis %.2f m jenseits, Pfeiler blockiert %s, unter dem Sturz gedeckt %s (daneben %s)" % [passed, str(pillar), str(under_lintel), str(beside)])
	check("Steinbogen: Durchgang begehbar, Pfeiler blockieren, Sturz deckt gegen Regen", u_ar > 0 and passed > 1.0 and pillar and under_lintel and not beside, "%.2f m" % passed)
	# ---------------- Steinbruecke: ueber eine Senke, Fahrbahn begehbar, Gelaender blockiert, darunter trocken
	var br := find_bridge_site(sp)
	var u_br := -1
	var brp := Vector3.ZERO
	if not br.is_empty():
		u_br = place_try(&"stonebridge", br["at"], br["rot"])
		brp = b.piece_by_uid(u_br).get("pos", Vector3.ZERO)
	var bdir: Vector3 = Basis(Vector3.UP, int(br.get("rot", 0)) * PI * 0.5) * Vector3(0, 0, 1)
	var deck := brp.y + 0.3
	var dip: float = deck - w.terrain.height_at(brp.x, brp.z)
	w.player.position = brp - bdir * 2.8 + Vector3(0, 0.3, 0)
	w.player.velocity = Vector3.ZERO
	var p_: PlayerController = w.player
	p_.yaw = atan2(-bdir.x, -bdir.z)
	p_.rotation.y = p_.yaw
	var on_y := []   # Hoehen der Schritte auf der Bruecke (bis 2,5 m von der Mitte)
	for i in 90:
		p_.step(1.0 / 60.0, Vector2(0, 1), false, false)
		if absf((p_.position - brp).dot(bdir)) <= 2.5:
			on_y.append(p_.position.y)
	var y_lo: float = on_y.min() if not on_y.is_empty() else -INF
	var y_hi: float = on_y.max() if not on_y.is_empty() else INF
	var mid_y := y_lo
	var bside := Basis(Vector3.UP, int(br.get("rot", 0)) * PI * 0.5) * Vector3(1, 0, 0)
	w.player.position = brp + Vector3(0, 0.3, 0)
	w.player.velocity = Vector3.ZERO
	walk(Vector2(bside.x, bside.z), 1.5)
	var off_side: float = absf((w.player.position - brp).dot(bside))
	var dry_under := covered(Vector3(brp.x, w.terrain.height_at(brp.x, brp.z) + 0.5, brp.z))
	print("METRIC Steinbruecke: Senke %.2f m unter der Fahrbahn, %d Schritte auf der Bruecke in %.2f..%.2f m (Fahrbahn %.2f), seitlich bis %.2f m (Gelaender bei 0,95), darunter trocken %s" % [dip, on_y.size(), y_lo, y_hi, deck, off_side, str(dry_under)])
	check("Steinbruecke: ueber eine Senke (>= 1 m) begehbar, jeder Schritt auf der Fahrbahn (+-0,05 m)", u_br > 0 and dip >= 1.0 and on_y.size() > 20 and absf(y_lo - deck) <= 0.05 and absf(y_hi - deck) <= 0.05, "Senke %.2f m, %.2f..%.2f / %.2f" % [dip, y_lo, y_hi, deck])
	check("Steinbruecke: Gelaender blockiert seitlich, darunter regengeschuetzt", u_br > 0 and off_side < 0.95 and dry_under, "%.2f m" % off_side)
	var no_bank := b.place(&"stonebridge", Vector3(sp.x, w.terrain.water_level, sp.y + 3000.0), 0)
	check("Steinbruecke ohne Ufer an beiden Enden abgelehnt", no_bank < 0 and b.message.begins_with("Die Bruecke braucht an beiden Enden festes Ufer"), b.message)
	# ---------------- Brunnen und Zisterne: Kollision, Wasser, Dach
	var wl_at := base + Vector3(-12, 0, 0)
	wl_at.y = w.terrain.height_at(wl_at.x, wl_at.z)
	var u_wl := place_try(&"well", wl_at, 0)
	var wlp: Vector3 = b.piece_by_uid(u_wl).get("pos", wl_at)
	var ci_at := base + Vector3(-12, 0, 8)
	ci_at.y = w.terrain.height_at(ci_at.x, ci_at.z)
	var u_ci := place_try(&"cistern", ci_at, 0)
	var cip: Vector3 = b.piece_by_uid(u_ci).get("pos", ci_at)
	var well_block := blocked_at(wlp + Vector3(0.75, 0, 0))
	var cis_block := blocked_at(cip + Vector3(1.0, 0, 0.5))
	var well_roof := covered(wlp + Vector3(0, 1.2, 0))
	var res := {}
	for e in [[&"well", wlp, u_wl], [&"cistern", cip, u_ci]]:
		w.inventory.items[WaterSkin.WATER] = 0
		var at: Vector3 = e[1]
		w.player.place_at(at.x + 1.8, at.z)
		await frames(2)
		var offs: Array = w.water_skin.offers()
		var text: String = offs[0]["text"] if not offs.is_empty() else ""
		if not offs.is_empty():
			offs[0]["act"].call()
		res[e[0]] = [text, w.inventory.count(WaterSkin.WATER)]
	print("METRIC Wasser: %s; Brunnenring blockiert %s, Zisterne blockiert %s, unter dem Brunnendach gedeckt %s" % [str(res), str(well_block), str(cis_block), str(well_roof)])
	check("Brunnen: Ring blockiert, Dach deckt, bietet 'Wasser schoepfen am Brunnen' an, Schlauch voll (3)", u_wl > 0 and well_block and well_roof and str(res[&"well"][0]).begins_with("Wasser schoepfen am Brunnen") and res[&"well"][1] == WaterSkin.CAP, str(res[&"well"]))
	check("Zisterne: Becken blockiert, bietet 'Wasser schoepfen am Zisterne' an, Schlauch voll (3)", u_ci > 0 and cis_block and str(res[&"cistern"][0]).begins_with("Wasser schoepfen am Zisterne") and res[&"cistern"][1] == WaterSkin.CAP, str(res[&"cistern"]))
	# ---------------- Holzsteg: am Ufer, begehbar ueber dem Wasser, trocken darunter
	var js := find_jetty_site(sp)
	var u_j := -1
	var jp := Vector3.ZERO
	if not js.is_empty():
		u_j = place_try(&"jetty", js["at"], js["rot"])
		jp = b.piece_by_uid(u_j).get("pos", Vector3.ZERO)
	var jdir: Vector3 = js.get("out", Vector3.ZERO)   # Richtung vom Land aufs Wasser
	var jtop := jp.y + 0.1
	w.player.position = jp - jdir * 1.9 + Vector3(0, 0.1, 0)
	w.player.velocity = Vector3.ZERO
	walk(Vector2(jdir.x, jdir.z), 0.6)
	var on_deck: Vector3 = w.player.position
	var depth_below: float = w.terrain.water_surface_at(on_deck.x, on_deck.z) - w.terrain.height_at(on_deck.x, on_deck.z)
	var wet: bool = w.player.in_water or w.player.swimming
	var under_deck := covered(Vector3(on_deck.x, w.terrain.water_level - 0.1, on_deck.z))
	print("METRIC Holzsteg: Spieler bei %s auf %.2f m (Bohlen %.2f), Wassertiefe darunter %.2f m, nass %s, unter den Bohlen gedeckt %s" % [str(on_deck.snapped(Vector3.ONE * 0.1)), on_deck.y, jtop, depth_below, str(wet), str(under_deck)])
	check("Holzsteg: begehbar ueber dem Wasser, ohne nass zu werden (Bohlen +-0,05 m)", u_j > 0 and depth_below > 0.3 and not wet and absf(on_deck.y - jtop) <= 0.05, "%.2f / %.2f" % [on_deck.y, jtop])
	check("Holzsteg: Bohlen decken gegen Regen", u_j > 0 and under_deck, "")
	var j_land := b.place(&"jetty", base + Vector3(0, 0, -12), 0)
	check("Holzsteg mitten an Land abgelehnt", j_land < 0 and b.message == "Der Holzsteg braucht ein Ende am Ufer und eines ueber dem Wasser", b.message)
	# ---------------- Kosten
	print("METRIC Kosten genau wie im Ticket: %s" % str(cost_ok))
	check("Kosten genau wie im Ticket (sechs Bauteile, nichts anderes abgezogen)", cost_ok.size() == 6 and cost_ok.values().all(func(v): return v), str(cost_ok))
	# ---------------- Render
	await render(base)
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

func render(base: Vector3) -> void:
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = base + Vector3(-4, 9, 20)
	cam.look_at(base + Vector3(-2, 1, 2))
	cam.make_current()
	w._hud_layer.visible = false
	for i in 6:
		await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("res://renders/152_steinmetz_brunnenbauer.png")
	print("INFO Render renders/152_steinmetz_brunnenbauer.png")
