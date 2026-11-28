extends SceneTree

## T202: Kamin durch Decke und Dach (kleine Welt, Seed 1337). Steinhaus 4 x 4 m: Steinboden, vier Steinwaende, Decke, Schieferschraege darueber.
## - Kamin innen: vor T202 abgelehnt ("Platz belegt", Builder.flue_through = false), jetzt erlaubt; Schachtspitze 0,6 .. 1,2 m ueber der hoechsten Flaeche.
## - Regen bleibt draussen: Abdeckungskarte des Wetters, 0 nasse Zellen im Hausinneren (auch ueber dem Kamin).
## - Rauch ueber dem Dach: Fahne beginnt ueber der Muendung; Pixelprobe von aussen (Bild mit/ohne Fahne, Szene eingefroren).
## - Statik unveraendert (keine Auflage verloren), Abriss des Kamins laesst Decke und Dach stehen (kein Loch).
## - Umgekehrt: erst Kamin, dann Decke und Dach - erlaubt, Schacht waechst mit. Render 150_kamin_dach.
var fails := 0
var w: Node
var b: Builder

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func flat_site(from: Vector2) -> Vector2:
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var h: float = w.terrain.height_at(p.x, p.y)
			var ok: bool = h > w.terrain.water_level + 1.5
			for gx in [-5.0, 0.0, 5.0]:
				for gz in [-5.0, 0.0, 5.0]:
					if absf(w.terrain.height_at(p.x + gx, p.y + gz) - h) > 0.4:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
		r += 6.0
	return from

## Haus an c: Boden, vier Waende, Decke, Schieferschraege. {floor_top, uids, ceiling, roof}
func build_house(c: Vector2) -> Dictionary:
	var y: float = w.terrain.height_at(c.x, c.y)
	var uf := b.place(&"stonefloor", Vector3(c.x, y, c.y), 0)
	var fp: Dictionary = b.piece_by_uid(uf)
	var ft: float = fp["pos"].y + Recipes.height(Recipes.find(&"stonefloor"))
	var walls := []
	for spec in [[Vector3(0, 0, -2), 0], [Vector3(0, 0, 2), 0], [Vector3(-2, 0, 0), 1], [Vector3(2, 0, 0), 1]]:
		walls.append(b.place(&"stonewall", Vector3(c.x, ft, c.y) + spec[0], spec[1]))
	var wt: float = (b.piece_by_uid(walls[0]).get("pos", Vector3(0, ft, 0)) as Vector3).y + Recipes.height(Recipes.find(&"stonewall"))
	print("INFO Hausteile: Boden %s, Waende %s, Wandoberkante %.2f" % [str(fp.get("pos")), str(walls.map(func(u): return b.piece_by_uid(u).get("pos"))), wt])
	var uc := b.place(&"ceiling", Vector3(c.x, wt, c.y - 1.8), 0)   # Zielpunkt ueber der Rueckwand: die Decke rastet auf den Waenden ein
	if uc < 0:
		print("INFO Decke: '%s', Plan %s" % [b.message, str(b._plan(&"ceiling", Vector3(c.x, wt, c.y), 0))])
	var ct: float = (b.piece_by_uid(uc).get("pos", Vector3(0, wt, 0)) as Vector3).y + Recipes.height(Recipes.find(&"ceiling"))
	var ur := b.place(&"slateroof", Vector3(c.x, ct, c.y), 0)
	print("INFO Haus bei %s: Boden %d, Waende %s, Decke %d, Dach %d (%s)" % [str(c), uf, str(walls), uc, ur, b.message])
	return {"floor_top": ft, "ceiling": uc, "roof": ur, "ok": uf > 0 and walls.all(func(u): return u > 0) and uc > 0 and ur > 0, "c": c}

func wet_cells(c: Vector2, ft: float) -> int:
	w.weather.refresh_cover(Vector3(c.x, ft, c.y), true)
	var n := 0
	var x := c.x - 1.6
	while x <= c.x + 1.6:
		var z := c.y - 1.6
		while z <= c.y + 1.6:
			if not w.weather.covered_at(Vector3(x, ft + 1.0, z)):
				n += 1
			z += 0.4
		x += 0.4
	return n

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
	w.weather.force(&"clear")
	w.weather.clock_running = false
	b = w.builder
	b.funde[&"zimmermannsplan"] = true
	b.funde[&"verwitterter_plan"] = true
	w.inventory.base_cap = 500
	w.inventory.items = {&"wood": 200, &"stone": 200, &"fiber": 50}
	var sp: Vector2 = w.terrain.find_spawn()
	var c := flat_site(sp)
	w.player.place_at(c.x + 6.0, c.y + 6.0)
	b.place(&"workbench", Vector3(c.x + 6.0, w.terrain.height_at(c.x + 6.0, c.y + 4.0), c.y + 4.0), 0)
	var h := build_house(c)
	check("Ausgangslage: Steinhaus mit Decke und Schieferschraege steht", h["ok"], b.message)
	var ft: float = h["floor_top"]
	var unsup0 := b.unsupported_count()
	var wet0 := wet_cells(c, ft)
	var fpos := Vector3(c.x, ft, c.y - 0.9)   # an der Rueckwand (Schacht 0,35 m hinter der Mitte)
	w.player.place_at(c.x + 0.8, c.y + 0.8)
	# ---------------- vorher (Verhalten vor T202)
	Builder.flue_through = false
	var u_old := b.place(&"fireplace", fpos, 0)
	var msg_old := b.message
	Builder.flue_through = true
	# ---------------- jetzt
	var u_f := b.place(&"fireplace", fpos, 0)
	var fpc: Dictionary = b.piece_by_uid(u_f)
	var flue: float = float(fpc.get("flue", Builder.FLUE_TOP))
	var mouth: float = float(fpc.get("pos", Vector3.ZERO).y) + flue
	var top: float = b.cover_top_over(Vector2(fpos.x - 0.35, fpos.z - 0.6), Vector2(fpos.x + 0.35, fpos.z - 0.1), fpc.get("pos", Vector3.ZERO).y + 1.0, u_f)
	print("METRIC Kamin unter Decke und Dach: vorher '%s' (uid %d), jetzt uid %d; Muendung %.2f m, hoechste Flaeche ueber dem Schacht %.2f m -> %.2f m darueber" % [msg_old, u_old, u_f, mouth, top, mouth - top])
	check("Vorher abgelehnt (Platz belegt), jetzt erlaubt", u_old < 0 and msg_old == "Platz belegt" and u_f > 0, "%s / %d" % [msg_old, u_f])
	check("Schachtspitze 0,6 .. 1,2 m ueber der hoechsten Flaeche (Dach)", u_f > 0 and mouth - top >= 0.6 and mouth - top <= 1.2, "%.2f m" % (mouth - top))
	var wet1 := wet_cells(c, ft)
	print("METRIC Regen: nasse Zellen innen vor dem Kamin %d, mit Kamin %d (Raster 0,4 m, 81 Zellen)" % [wet0, wet1])
	check("Regen bleibt draussen: 0 nasse Zellen im Hausinneren", wet0 == 0 and wet1 == 0, "%d" % wet1)
	check("Statik unveraendert (keine Auflage verloren, Kamin traegt nichts)", b.unsupported_count() == unsup0 and not Recipes.find(&"fireplace")["stack"], "%d / %d" % [b.unsupported_count(), unsup0])
	# ---------------- Rauch ueber dem Dach
	var smoke: SmokePlume = (b._nodes[u_f] as Node3D).get_node_or_null("Smoke") if u_f > 0 else null
	var smoke_y: float = smoke.global_position.y if smoke != null else -INF
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = Vector3(c.x - 9.0, ft + 4.5, c.y + 9.0)   # von der niedrigen Traufseite (das Pultdach steigt nach +x)
	cam.look_at(Vector3(c.x, mouth + 1.5, c.y - 0.9), Vector3.UP)
	cam.make_current()
	w._hud_layer.visible = false
	w.finds.visible = false   # Fund-Band ("Neue Stufe: Werkbank") laege sonst ueber dem Schacht
	for m in [w.vegetation.grass_material, w.vegetation.tree_material]:
		(m as ShaderMaterial).set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	for n in [w.ponies, w.wildlife, w.creatures]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	var px := 0
	if smoke != null:
		smoke.t = 2.0
		smoke._process(0.0)
		smoke.set_process(false)
		await frames(6)
		var on := root.get_viewport().get_texture().get_image()
		on.save_png("res://renders/150_kamin_dach.png")
		smoke.visible = false
		await frames(4)
		var off := root.get_viewport().get_texture().get_image()
		smoke.visible = true
		for y in on.get_height():
			for x in on.get_width():
				var a := on.get_pixel(x, y)
				var o := off.get_pixel(x, y)
				if absf(a.r - o.r) + absf(a.g - o.g) + absf(a.b - o.b) > 0.03:
					px += 1
	print("METRIC Rauch: Fahne beginnt bei %.2f m (Muendung %.2f, Dach %.2f), Pixel mit/ohne Fahne von aussen %d" % [smoke_y, mouth, top, px])
	check("Rauch steigt ueber dem Dach aus (Fahne ueber der Muendung, von aussen sichtbar)", smoke != null and smoke_y >= mouth and smoke_y > top + 0.6 and px > 0, "%d px" % px)
	# ---------------- Abriss
	var n0 := b.pieces.size()
	var removed := b.remove(u_f)
	var ceil_ok := not b.piece_by_uid(h["ceiling"]).is_empty() and not b.piece_by_uid(h["roof"]).is_empty()
	var wet2 := wet_cells(c, ft)
	print("METRIC Abriss: entfernt %s, Module %d -> %d, Decke und Dach da %s, nasse Zellen %d" % [str(removed), n0, b.pieces.size(), str(ceil_ok), wet2])
	check("Abriss laesst Decke und Dach stehen (kein Loch)", removed and ceil_ok and b.pieces.size() == n0 - 1 and wet2 == 0 and b.unsupported_count() == unsup0, "")
	# ---------------- umgekehrt: erst Kamin, dann Decke und Dach
	var c2 := flat_site(c + Vector2(30, 0))
	w.player.place_at(c2.x + 6.0, c2.y + 6.0)
	b.place(&"workbench", Vector3(c2.x + 6.0, w.terrain.height_at(c2.x + 6.0, c2.y + 4.0), c2.y + 4.0), 0)
	var y2: float = w.terrain.height_at(c2.x, c2.y)
	var uf2 := b.place(&"stonefloor", Vector3(c2.x, y2, c2.y), 0)
	var ft2: float = b.piece_by_uid(uf2)["pos"].y + Recipes.height(Recipes.find(&"stonefloor"))
	for spec in [[Vector3(0, 0, -2), 0], [Vector3(0, 0, 2), 0], [Vector3(-2, 0, 0), 1], [Vector3(2, 0, 0), 1]]:
		b.place(&"stonewall", Vector3(c2.x, ft2, c2.y) + spec[0], spec[1])
	w.player.place_at(c2.x + 0.8, c2.y + 0.8)
	var u_f2 := b.place(&"fireplace", Vector3(c2.x, ft2, c2.y - 0.9), 0)
	var flue_open: float = float(b.piece_by_uid(u_f2).get("flue", Builder.FLUE_TOP))
	var wt2: float = ft2 + Recipes.height(Recipes.find(&"stonewall"))
	var uc2 := b.place(&"ceiling", Vector3(c2.x, wt2, c2.y - 1.8), 0)
	var ct2: float = (b.piece_by_uid(uc2).get("pos", Vector3(0, wt2, 0)) as Vector3).y + Recipes.height(Recipes.find(&"ceiling"))
	var ur2 := b.place(&"slateroof", Vector3(c2.x, ct2, c2.y), 0)
	var fp2: Dictionary = b.piece_by_uid(u_f2)
	var mouth2: float = fp2["pos"].y + float(fp2.get("flue", Builder.FLUE_TOP))
	var top2: float = b.cover_top_over(Vector2(c2.x - 0.35, c2.y - 1.5), Vector2(c2.x + 0.35, c2.y - 1.0), fp2["pos"].y + 1.0, u_f2)
	print("INFO zweites Haus bei %s (erstes %s)" % [str(c2), str(c)])
	print("METRIC umgekehrt: Kamin %d (Schacht offen %.2f m), Decke %d, Dach %d; Muendung %.2f m, %.2f m ueber dem Dach" % [u_f2, flue_open, uc2, ur2, mouth2, mouth2 - top2])
	check("Umgekehrt (erst Kamin, dann Decke und Dach): erlaubt, Schacht waechst mit (0,6 .. 1,2 m ueber dem Dach)", u_f2 > 0 and uc2 > 0 and ur2 > 0 and is_equal_approx(flue_open, Builder.FLUE_TOP) and mouth2 - top2 >= 0.6 and mouth2 - top2 <= 1.2, "%.2f m" % (mouth2 - top2))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
