extends SceneTree

## T154: Farbvarianten A..D je Gegnertyp. Lebensprobe (je Typ und Variante bis zum Tod geschlagen, 0,1er-Schritte), Schaden gemessen (Nachtkreatur, Wolf),
## Pixelprobe (je Typ vier Fassungen nebeneinander, Koerperfarbe und Augen als Pixelwert), Verteilung ueber die ganze Welt (Seeds 1337, 42, 7: unter 400 m
## keine C/D, D nur im aeussersten Ring). Render 106 (Ruinenwaechter A..D nebeneinander).
var fails := 0
var w: Node
const KINDS: Array[StringName] = [&"", &"runner", &"guard", &"wolf", &"giant"]
const KIND_NAME := {&"": "Nachtkreatur", &"runner": "Steinlaeufer", &"guard": "Ruinenwaechter", &"wolf": "Schattenwolf", &"giant": "Bergriese"}
const BODY_H := {&"": 0.95, &"runner": 0.62, &"guard": 1.3, &"wolf": 0.62, &"giant": 2.5}
const EYE_H := {&"": 1.76, &"runner": 0.78, &"guard": 2.47, &"wolf": 0.84, &"giant": 4.27}
const EYE_FWD := {&"": 0.27, &"runner": 0.94, &"guard": 0.35, &"wolf": 0.8, &"giant": 0.72}   ## Augen so weit vor der Mitte (Welt-m)
const SCALE := {&"": 1.0, &"runner": 1.0, &"guard": 1.3, &"wolf": 1.0, &"giant": 2.4}

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func world(seed_v: int) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", str(seed_v)])
	root.add_child(ww)
	await ToolGuard.await_world(self, ww)
	return ww

## Verteilung der Varianten nach Zone (Entfernung des Platzes zum Start).
func distribution(ww: Node) -> Dictionary:
	var cs: Creatures = ww.creatures
	var st: Vector2 = ww.terrain.find_spawn()
	var out := {&"near": {"A": 0, "B": 0, "C": 0, "D": 0}, &"mid": {"A": 0, "B": 0, "C": 0, "D": 0}, &"outer": {"A": 0, "B": 0, "C": 0, "D": 0}}
	var near_cd := 0
	for cr in cs.list:
		var d := Vector2(cr["home"].x - st.x, cr["home"].z - st.y).length()
		var z := cs.variant_zone(d)
		out[z][Creatures.variant_name(cr)] += 1
		if d < 400.0 and int(cr.get("var", 1)) >= 2:
			near_cd += 1
	out["near_cd"] = near_cd
	out["n"] = cs.list.size()
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	# --- Verteilung ueber drei Welten ---
	var total := {&"near": {"A": 0, "B": 0, "C": 0, "D": 0}, &"mid": {"A": 0, "B": 0, "C": 0, "D": 0}, &"outer": {"A": 0, "B": 0, "C": 0, "D": 0}}
	var near_cd := 0
	var d_outside := 0
	for sd in [42, 7, 1337]:
		var ww: Node = await world(sd)
		var dist := distribution(ww)
		print("METRIC verteilung seed %d (%d Kreaturen, Riesenring ab %.0f m): nah %s, mittig %s, aussen %s" % [sd, dist["n"], ww.creatures.bands["giant"][0], str(dist[&"near"]), str(dist[&"mid"]), str(dist[&"outer"])])
		near_cd += int(dist["near_cd"])
		d_outside += int(dist[&"near"]["D"]) + int(dist[&"mid"]["D"])
		for z in total:
			for v in total[z]:
				total[z][v] += dist[z][v]
		if sd != 1337:
			ww.queue_free()
			await process_frame
		else:
			w = ww
	print("METRIC verteilung summe: nah %s, mittig %s, aussen %s" % [str(total[&"near"]), str(total[&"mid"]), str(total[&"outer"])])
	check("T154 in den ersten 400 m keine Variante C oder D (drei ganze Welten)", near_cd == 0, "%d" % near_cd)
	check("T154 D nur im aeussersten Ring", d_outside == 0, "%d ausserhalb" % d_outside)
	check("T154 nah: A und B haeufig (beide vertreten)", total[&"near"]["A"] > 0 and total[&"near"]["B"] > 0, str(total[&"near"]))
	check("T154 mittig: C kommt vor", total[&"mid"]["C"] > 0, str(total[&"mid"]))
	# Haeufigkeit: in drei Welten liegen nur ~7 Kreaturen aussen, das sagt wenig. Dieselbe Auswahl ueber 5000 Ziehungen je Zone:
	var freq := {}
	for z in [&"near", &"mid", &"outer"]:
		var c4 := [0, 0, 0, 0]
		for i in 5000:
			c4[Creatures.pick_variant(4242, i, z)] += 1
		freq[z] = c4.map(func(n): return snappedf(n / 50.0, 0.1))
	print("METRIC verteilung 5000_ziehungen in %% (A, B, C, D): nah %s, mittig %s, aussen %s" % [str(freq[&"near"]), str(freq[&"mid"]), str(freq[&"outer"])])
	check("T154 nah: A und B haeufig, C/D nie (5000 Ziehungen)", freq[&"near"][2] == 0.0 and freq[&"near"][3] == 0.0 and freq[&"near"][0] > 35.0 and freq[&"near"][1] > 45.0, str(freq[&"near"]))
	check("T154 mittig: C kommt dazu, D nie", freq[&"mid"][2] > 25.0 and freq[&"mid"][3] == 0.0, str(freq[&"mid"]))
	check("T154 aussen: D selten (~20 %, die seltenste ausser A)", absf(freq[&"outer"][3] - 20.0) < 3.0 and freq[&"outer"][3] < freq[&"outer"][1] and freq[&"outer"][3] < freq[&"outer"][2], str(freq[&"outer"]))

	# --- Lebensprobe: je Typ und Variante bis zum Tod geschlagen ---
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.hand.set_process(false)
	var cs: Creatures = w.creatures
	cs.set_process(false)
	cs.night = 1.0
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	var idx := {}
	for i in cs.list.size():
		var k: StringName = Creatures.kind_of(cs.list[i])
		if not idx.has(k):
			idx[k] = i
	var table := []
	var hp_ok := true
	for k in KINDS:
		var row := []
		for v in 4:
			var cr: Dictionary = cs.list[idx[k]]
			cr["var"] = v
			cr["hp"] = Creatures.max_hp(cr)
			cr["state"] = &"stun"   # benommen: der Steinlaeufer weicht nicht aus, der Wolf ist nicht verborgen
			cr["t"] = 99.0
			var n := 0
			while cr["state"] != &"dead" and n < 2000:
				cs.hit(idx[k], 0.1, Vector3(INF, 0, INF), false)
				if cr["state"] != &"dead":
					cr["state"] = &"stun"
				n += 1
			var measured := n * 0.1
			var expect := float(Creatures.base_hp(k)) * float(Creatures.VARIANTS[v]["hp"])
			row.append("%s %.1f" % [Creatures.VARIANTS[v]["name"], measured])
			hp_ok = hp_ok and absf(measured - expect) < 0.11
			cr["state"] = &"dead"
			cr["respawn"] = 1e9
		table.append("%s: %s" % [KIND_NAME[k], ", ".join(row)])
	print("METRIC leben_gemessen " + " | ".join(table))
	check("T154 Leben je Variante gemessen = Grundleben x 0,7 / 1,0 / 1,4 / 2,0 (alle fuenf Typen)", hp_ok, "")
	check("T154 Nachtkreatur D = 12 statt 6", absf(Creatures.max_hp({"kind": &"", "var": 3}) - 12.0) < 1e-6, "%.1f" % Creatures.max_hp({"kind": &"", "var": 3}))

	# --- Schaden gemessen: Nachtkreatur (1) und Wolf (2) ---
	var dmg_rows := []
	var dmg_ok := true
	for k in [&"", &"wolf"]:
		var i: int = idx[k]
		var cr: Dictionary = cs.list[i]
		var row := []
		for v in 4:
			cr["var"] = v
			cr["hp"] = Creatures.max_hp(cr)
			cr["state"] = &"chase"
			cr["pos"] = Vector3(0, w.terrain.height_at(0, 0), 0)
			cr["yaw"] = 0.0
			cr["atk"] = &"windup"
			cr["at"] = 10.0
			w.vitals.hearts = 3
			w.vitals.invuln = 0.0
			var pp := Vector3(1.0, cr["pos"].y, 0.0)   # 1 m vor ihm (Blick +x)
			if k == &"wolf":
				cs._wolf_step(i, cr, 1.0 / 60.0, pp, 1.0, Vector2(1, 0), false)
			else:
				cs._attack_step(i, cr, 1.0 / 60.0, pp)
			var got: int = w.vitals.max_quarters() - w.vitals.quarters   # T158: Viertel
			var want := mini(Creatures.dmg_of(cr, 1 if k == &"" else Creatures.W_DAMAGE), 12)
			row.append("%s %d" % [Creatures.VARIANTS[v]["name"], got])
			dmg_ok = dmg_ok and got == want
		cr["state"] = &"dead"
		dmg_rows.append("%s: %s" % [KIND_NAME[k], ", ".join(row)])
	var calc := []
	for k in KINDS:
		var base := {&"": 1, &"runner": Creatures.R_DAMAGE, &"guard": Creatures.G_DAMAGE, &"wolf": Creatures.W_DAMAGE, &"giant": Creatures.GI_DAMAGE}[k] as int
		calc.append("%s %s" % [KIND_NAME[k], str(range(4).map(func(v): return Creatures.dmg_of({"var": v}, base)))])
	print("METRIC schaden_gemessen in Vierteln %s; Tabelle (Viertel, gerundet, mind. 1) %s" % [" | ".join(dmg_rows), ", ".join(calc)])
	check("T154/T158 Schaden je Variante gemessen in Vierteln (Nachtkreatur 3/4/5/6, Wolf 6/8/10/12 - D 13 auf die vorhandenen 12 begrenzt)", dmg_ok, "")

	# --- Pixelprobe: je Typ vier Fassungen nebeneinander ---
	cs.visible = false
	w.wildlife.visible = false
	w.ponies.visible = false
	w.flowers.visible = false
	w._hud_layer.visible = false
	w.time_of_day.hour = 13.0
	w.weather.set_process(false)
	var f: HeightField = w.terrain
	var spot := Vector2.ZERO   # ebene Flaeche
	var best := 1e9
	for oz in range(-300, 301, 15):
		for ox in range(-300, 301, 15):
			if f.above_water_at(ox, oz) < 3.0:
				continue
			var mx := 0.0
			for qx in range(-14, 15, 4):
				for qz in range(-16, 5, 4):
					mx = maxf(mx, absf(f.height_at(ox + qx, oz + qz) - f.height_at(ox, oz)))
			if mx < best:
				best = mx
				spot = Vector2(ox, oz)
	print("INFO Pixelprobe auf ebener Flaeche %s (Hoehenunterschied %.2f m)" % [str(spot), best])
	var cam: Camera3D = w.player.camera
	var all_ok := true
	for k in KINDS:
		var sc: float = SCALE[k]
		var gap := 1.6 * sc
		var dist := 5.5 * sc
		var cv := Creatures.new()
		w.add_child(cv)
		cv.set_process(false)   # nur zeichnen, keine KI (nach add_child: Godot schaltet _process beim Eintritt sonst wieder ein)
		cv.setup(f)
		cv.night = 1.0
		for v in 4:
			var x := spot.x + (float(v) - 1.5) * gap
			var p := Vector3(x, f.height_at(x, spot.y), spot.y)
			cv.list.append({"kind": k, "var": v, "pos": p, "home": p, "yaw": PI * 0.5, "state": &"rest", "atk": &"", "at": 0.0, "flash": 0.0, "hp": 1.0, "site": &"x"})
		cv._rebuild()
		cv._sync()
		var eye := Vector3(spot.x, f.height_at(spot.x, spot.y + dist) + 1.6, spot.y + dist)
		w.player.place_at(spot.x, spot.y + dist)
		w.player.yaw = 0.0
		w.player.rotation.y = 0.0
		w.player.pitch = atan2(f.height_at(spot.x, spot.y) + BODY_H[k] * 0.9 - eye.y, dist)
		cam.rotation.x = w.player.pitch
		await frames(6)
		var img: Image = root.get_viewport().get_texture().get_image()
		var cols := []
		var eyes := []
		for v in 4:
			var p: Vector3 = cv.list[v]["pos"]
			var body := cam.unproject_position(p + Vector3(0, BODY_H[k], 0))
			var acc := Color(0, 0, 0)
			var n := 0
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					acc += img.get_pixelv(Vector2i(body) + Vector2i(dx, dy))
					n += 1
			cols.append(Color(acc.r / n, acc.g / n, acc.b / n))
			var ep := cam.unproject_position(p + Vector3(0, EYE_H[k], EYE_FWD[k]))   # Kopf vorn (zur Kamera)
			var red := -1.0
			for dy in range(-6, 7):
				for dx in range(-8, 9):
					var q := Vector2i(ep) + Vector2i(dx, dy)
					if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
						continue
					var c := img.get_pixelv(q)
					red = maxf(red, c.r - maxf(c.g, c.b))
			eyes.append(red)
		var lum := cols.map(func(c): return 0.3 * c.r + 0.59 * c.g + 0.11 * c.b)
		var desc := []
		for v in 4:
			desc.append("%s rgb(%d,%d,%d) Auge rot %.2f" % [Creatures.VARIANTS[v]["name"], int(cols[v].r * 255), int(cols[v].g * 255), int(cols[v].b * 255), eyes[v]])
		print("METRIC pixel %s: %s" % [KIND_NAME[k], "; ".join(desc)])
		var a_green: bool = cols[0].g > cols[0].r and cols[0].g >= cols[0].b and lum[0] > lum[1] + 0.03
		var c_red: bool = cols[2].r > cols[2].g * 1.4 and cols[2].r > cols[2].b * 1.4
		var d_dark: bool = lum[3] <= lum[1] + 0.01 and lum[3] < lum[0] and lum[3] <= lum[2] + 0.01
		var d_eyes: bool = eyes[3] > 0.4 and eyes[3] > eyes[1] + 0.25
		var ok := a_green and c_red and d_dark and d_eyes
		all_ok = all_ok and ok
		check("T154 %s: vier Varianten im Bild unterscheidbar (A blass/gruen, C rot, D am dunkelsten mit gluehenden Augen)" % KIND_NAME[k], ok, "A gruen %s, C rot %s, D dunkel %s, D Augen %s" % [str(a_green), str(c_red), str(d_dark), str(d_eyes)])
		if k == &"guard":
			img.save_png(ProjectSettings.globalize_path("res://renders/106_varianten.png"))
			print("INFO Render renders/106_varianten.png (Ruinenwaechter A, B, C, D von links)")
		cv.queue_free()
		await process_frame
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
