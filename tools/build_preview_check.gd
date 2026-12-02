extends SceneTree

## T219: Vorschau und gesetztes Bauteil stimmen ueberein (Seed 1337, kleine Welt). Gemessen am echten Weg: Blickstrahl -> ghost_target -> Geist (Builder._process)
## -> primary_click (derselbe Aufruf wie der Mausklick).
## - Stufe auf Stufe, Pfeiler auf Pfeiler, Zinne auf Steinwand: Geist in der Farbe der Normalvorschau (Abstand <= 2 %), Setzen erlaubt, das GESETZTE Teil hat seine
##   Rezeptfarbe (nicht die rote Statik-Toenung "ohne Auflage"). Stufe auf Stufe: 2 Module, begehbar bis 0,50 m ohne Sprung.
## - Echte Kollision (Wand mitten in der Wand, halb ueberlappende Stufe): Geist ROT (Abstand zur Normalvorschau > 50 %) UND Setzen abgelehnt mit Meldung.
## Je Fall werden ok, Meldung, pos, rot, kollidierende uids, die Ueberdeckung der Weltboxen und die Geistfarbe ausgegeben.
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

func flat_site(near: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3(near.x, 0, near.y)
	var bs := 1e9
	for dx in range(-160, 161, 8):
		for dz in range(-160, 161, 8):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 7:
				for k in 7:
					var h := f.height_at(c.x - 6.0 + i * 2.0, c.y - 6.0 + k * 2.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, (lo + hi) * 0.5, c.y)
	return best

func mat_color(n: Node) -> Color:
	if n == null:
		return Color(0, 0, 0, 0)
	var mi := n.find_children("*", "MeshInstance3D", true, false)
	if mi.is_empty():
		return Color(0, 0, 0, 0)
	return ((mi[0] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color

func dist(a: Color, c: Color) -> float:
	return maxf(absf(a.r - c.r), maxf(absf(a.g - c.g), absf(a.b - c.b)))

## Zielpunkt per echtem Blickstrahl aus der Spielerkamera auf `look`.
func aim_at(look: Vector3, from: Vector3) -> Dictionary:
	var cam: Camera3D = w.player.camera
	cam.global_position = from
	cam.look_at(look)
	return b.raycast(cam.global_position, -cam.global_transform.basis.z)

## Plan, Boxen und Geistfarbe fuer `id` am Zielpunkt des Treffers. {plan, ghost: Color, coll: Array}
func probe(label: String, id: StringName, hit: Dictionary) -> Dictionary:
	b.selected = id
	b.active = true
	var t := b.ghost_target(hit["point"])
	var plan: Dictionary = t["plan"]
	var r := Recipes.find(id)
	var coll := []
	for p in b.pieces:
		if Builder._boxes_overlap(r, plan["pos"], plan["rot"], Recipes.find(p["id"]), p["pos"], p["rot"]):
			coll.append(int(p["uid"]))
	b._clear_ghost()
	b._process(0.0)
	var gc := mat_color(b._ghost)
	print("INFO ", label, ": Zielpunkt ", hit["point"], " (uid ", hit["uid"], ") -> ok=", plan["ok"], " Meldung='", plan["message"], "' pos=", plan["pos"], " rot=", plan["rot"], " kollidierend ", coll, " Geistfarbe ", gc)
	for p in b.pieces:
		var pr := Recipes.find(p["id"])
		for a in Builder._world_boxes(r, plan["pos"], plan["rot"]):
			for q in Builder._world_boxes(pr, p["pos"], p["rot"]):
				var ox := minf(a[1].x, q[1].x) - maxf(a[0].x, q[0].x)
				var oy := minf(a[1].y, q[1].y) - maxf(a[0].y, q[0].y)
				var oz := minf(a[1].z, q[1].z) - maxf(a[0].z, q[0].z)
				if ox > -0.001 and oy > -0.001 and oz > -0.001 and (oy > 0.001 or oy < 0.001):
					print("INFO   Box neu y %.4f..%.4f gegen uid %d (%s) y %.4f..%.4f: Ueberdeckung x %.3f y %.4f z %.3f" % [a[0].y, a[1].y, p["uid"], p["id"], q[0].y, q[1].y, ox, oy, oz])
	return {"plan": plan, "ghost": gc, "coll": coll}

## Geht von `at` nach vorn (-z, ohne Sprungtaste) und misst die groesste Hoehe ueber dem Start, solange der Spieler im Grundriss der Stufen (|z - zc| <= 0,45) steht.
func walk_up(at: Vector3, zc: float, secs: float, ground: float) -> Array:
	var pl: PlayerController = w.player
	pl.position = at
	pl.velocity = Vector3.ZERO
	pl.yaw = 0.0
	pl.rotation.y = 0.0
	var y0 := at.y
	var best := -1e9
	var maxrise := 0.0
	var prev := pl.position.y
	for i in int(secs * 60.0):
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)   # nach vorn, keine Sprungtaste
		maxrise = maxf(maxrise, pl.position.y - prev)
		prev = pl.position.y
		if absf(pl.position.z - zc) <= 0.45 and pl.on_ground:
			best = maxf(best, pl.position.y - ground)
	return [best, maxrise, pl.position.z]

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
	w.creatures.set_process(false)
	b = w.builder
	w.pois.funde[&"verwitterter_plan"] = true
	w.inventory.base_cap = 1000
	w.inventory.items = {&"stone": 400, &"wood": 100, &"fiber": 20}
	var o := flat_site(w.terrain.find_spawn())
	w.player.place_at(o.x, o.z + 6.0)
	await frames(3)
	var f: HeightField = w.terrain
	var step_r := Recipes.find(&"stonestep")
	var step_col: Color = step_r["color"]
	# Normalvorschau: leere ebene Stelle, Geist gruen
	var h0 := aim_at(Vector3(o.x, f.height_at(o.x, o.z), o.z), Vector3(o.x + 0.3, f.height_at(o.x, o.z) + 1.6, o.z + 2.2))
	var normal := probe("Normalvorschau Stufe auf leerem Boden", &"stonestep", h0)
	var green: Color = normal["ghost"]
	check("Normalvorschau ist gruen (Plan ok)", normal["plan"]["ok"] and green.g > green.r + 0.3, str(green))
	# ---------------- Stufe auf Stufe
	var u1: int = b.primary_click(h0["point"])
	var s1: Dictionary = b.piece_by_uid(u1)
	var top := Vector3(s1["pos"].x, s1["pos"].y + 0.25, s1["pos"].z)
	var hit := aim_at(top, top + Vector3(0.3, 1.6, 2.2))
	var st := probe("Stufe auf Stufe", &"stonestep", hit)
	var n_before := b.pieces.size()
	var u2: int = b.primary_click(hit["point"])
	var s2: Dictionary = b.piece_by_uid(u2)
	var col2 := mat_color(b._nodes.get(u2))
	print("INFO gesetzte Stufe 2: uid ", u2, " pos ", s2.get("pos"), " supported ", s2.get("supported"), " Farbe ", col2, " (Rezeptfarbe ", step_col, "), Meldung '", b.message, "'")
	check("Stufe auf Stufe: Vorschau nicht rot (Farbabstand zur Normalvorschau <= 2 %)", st["plan"]["ok"] and dist(st["ghost"], green) <= 0.02, "%.3f" % dist(st["ghost"], green))
	check("Stufe auf Stufe: Setzen erlaubt, danach 2 Module", u2 >= 0 and b.pieces.size() == n_before + 1 and b.pieces.size() == 2, "%d Module" % b.pieces.size())
	check("Stufe auf Stufe: das gesetzte Teil ist NICHT rot (Rezeptfarbe, Auflage vorhanden)", not s2.is_empty() and s2.get("supported") == true and dist(col2, step_col) <= 0.02, "%s supported=%s" % [str(col2), str(s2.get("supported"))])
	var gy: float = f.height_at(o.x, o.z)
	var wk := walk_up(Vector3(o.x, gy + 0.05, o.z + 2.6), o.z, 3.0, gy)
	print("INFO Gang auf die zwei Stufen: groesste Hoehe auf den Stufen %.3f m ueber dem Gelaende, groesster Anstieg je Bild %.3f m, z-Ende %.2f" % [wk[0], wk[1], wk[2]])
	check("Stufe auf Stufe: begehbar bis 0,50 m ohne Sprung (auf den Stufen >= 0,49 m ueber dem Gelaende, keine Sprungtaste)", wk[0] >= 0.49, "%.3f m" % wk[0])
	# ---------------- halb ueberlappende Stufe = echte Kollision
	var bad_aim := aim_at(Vector3(o.x + 1.5, gy, o.z), Vector3(o.x + 3.5, gy + 1.6, o.z + 1.0))
	var bad := probe("Stufe halb in der Stufe (echte Kollision)", &"stonestep", bad_aim)
	var n_b := b.pieces.size()
	var ub: int = b.primary_click(bad_aim["point"])
	print("INFO Setzen: uid ", ub, " Meldung '", b.message, "'")
	check("Echte Kollision (Stufe): Vorschau ROT (Abstand zur Normalvorschau > 50 %) und Setzen abgelehnt mit Meldung", not bad["plan"]["ok"] and dist(bad["ghost"], green) > 0.5 and ub < 0 and b.pieces.size() == n_b and b.message.length() > 0 and bad["coll"].size() >= 1, "%.2f '%s' kollidierend %s" % [dist(bad["ghost"], green), b.message, str(bad["coll"])])
	# ---------------- Pfeiler auf Pfeiler
	var po := Vector3(o.x + 8.0, 0, o.z)
	po.y = f.height_at(po.x, po.z)
	var hp := aim_at(po, po + Vector3(0.3, 1.6, 2.2))
	b.selected = &"stonepost"
	var p1: int = b.primary_click(hp["point"])
	print("INFO Pfeiler 1: Zielpunkt ", hp["point"], " uid ", p1, " Meldung '", b.message, "'")
	var post_r := Recipes.find(&"stonepost")
	var p1p: Dictionary = b.piece_by_uid(p1)
	var ptop := Vector3(p1p["pos"].x, p1p["pos"].y + 2.6, p1p["pos"].z)   # Oberkante der Kappe: 0,3 + 2,1 + 0,2 m
	var hpt := aim_at(ptop, ptop + Vector3(0.3, 1.6, 2.2))
	var pp := probe("Pfeiler auf Pfeiler", &"stonepost", hpt)
	var n_p := b.pieces.size()
	var p2: int = b.primary_click(hpt["point"])
	var p2p: Dictionary = b.piece_by_uid(p2)
	var pc2 := mat_color(b._nodes.get(p2))
	print("INFO gesetzter Pfeiler 2: uid ", p2, " pos ", p2p.get("pos"), " supported ", p2p.get("supported"), " Farbe ", pc2, " Meldung '", b.message, "'")
	check("Pfeiler auf Pfeiler: Vorschau normal, Setzen erlaubt, Teil nicht rot, Fuss auf der Kappe (+-1 mm)", pp["plan"]["ok"] and dist(pp["ghost"], green) <= 0.02 and p2 >= 0 and b.pieces.size() == n_p + 1 and p2p.get("supported") == true and dist(pc2, post_r["color"]) <= 0.02 and absf(p2p.get("pos", Vector3.ZERO).y - (p1p["pos"].y + 2.6)) <= 0.001, "%.3f / %s / dy %.4f" % [dist(pp["ghost"], green), str(pc2), p2p.get("pos", Vector3.ZERO).y - p1p["pos"].y])
	# ---------------- Zinne auf Steinwand
	var wo := Vector3(o.x - 8.0, 0, o.z)
	wo.y = f.height_at(wo.x, wo.z)
	w.player.place_at(wo.x + 3.0, wo.z + 5.0)
	b.place(&"workbench", Vector3(wo.x + 3.0, f.height_at(wo.x + 3.0, wo.z + 3.0), wo.z + 3.0), 0)
	var wu: int = b.place(&"stonewall", wo, 0)
	var wp: Dictionary = b.piece_by_uid(wu)
	var wtop := Vector3(wo.x, wp["pos"].y + 3.0, wo.z)
	var hw := aim_at(wtop, wtop + Vector3(0.3, 1.6, 2.2))
	var cz := probe("Zinne auf Steinwand", &"crenel", hw)
	var n_c := b.pieces.size()
	var cu: int = b.primary_click(hw["point"])
	var cp: Dictionary = b.piece_by_uid(cu)
	var cc := mat_color(b._nodes.get(cu))
	print("INFO gesetzte Zinne: uid ", cu, " supported ", cp.get("supported"), " Farbe ", cc, " Meldung '", b.message, "'")
	check("Zinne auf Steinwand: Vorschau normal, Setzen erlaubt, Teil nicht rot", cz["plan"]["ok"] and dist(cz["ghost"], green) <= 0.02 and cu >= 0 and b.pieces.size() == n_c + 1 and cp.get("supported") == true and dist(cc, Recipes.find(&"crenel")["color"]) <= 0.02, "%.3f / %s" % [dist(cz["ghost"], green), str(cc)])
	# ---------------- Wand mitten in der Wand = echte Kollision
	var mid := Vector3(wo.x, wp["pos"].y + 1.5, wo.z)
	var hm := aim_at(mid, mid + Vector3(0.0, 0.5, 3.0))
	var wb := probe("Wand mitten in der Wand (echte Kollision)", &"stonewall", hm)
	var n_w := b.pieces.size()
	var wid: int = b.primary_click(hm["point"])
	print("INFO Setzen: uid ", wid, " Meldung '", b.message, "'")
	check("Echte Kollision (Wand in Wand): Vorschau ROT (> 50 %) UND Setzen abgelehnt mit Meldung 'Platz belegt'", not wb["plan"]["ok"] and dist(wb["ghost"], green) > 0.5 and wid < 0 and b.pieces.size() == n_w and b.message == "Platz belegt" and wb["coll"].has(wu), "%.2f '%s' kollidierend %s" % [dist(wb["ghost"], green), b.message, str(wb["coll"])])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
