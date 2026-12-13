extends SceneTree

## T351: Abnahme Wasserfaelle (Aufruf ueber tools/waterfall_check.sh).
## Modi: "welt" (Synthetik + echte Welten 1337/42/9001 + alte Welt ohne islands, Begehbarkeit) und "zeit" (Bildzeit-Median, nur unter xvfb;
## das .sh vergleicht den Referenzstand WATERFALL_REF mit dem jetzigen Stand).
##
## Was gemessen wird (alles ueber das, was es heute gibt):
##   - Gelaende-Orakel aus LakeMap (filled/lake_id/heights, unabhaengig von der Umsetzung): je See die Ueberlaufzellen (flache Fuellflaeche des Sees
##     mit tieferem Nachbarn), Absturz innerhalb von 3 Zellen und steilster Winkel. Wird als METRIC ausgegeben, damit man sieht, wo das Ticket
##     Wasserfaelle erwartet (Wasser- statt Gelaendehoehe am Fuss, wenn dort ein See oder das Meer liegt).
##   - Wasserfaelle in der Welt: alle GeometryInstance3D unter Knoten in der Gruppe "waterfall" oder mit "waterfall"/"wasserfall" im Namen
##     (Gross/klein egal). Ihre Dreiecke (MeshInstance3D und MultiMeshInstance3D, Weltkoordinaten) werden waagerecht zu Teilen gebuendelt
##     (2-m-Raster): ein Teil = ein Wasserfall (Band + Gischt + Tuempel). Oberkante = hoechster Punkt, Sohle = tiefster Punkt.
##   - Anschluss: |Oberkante - Seespiegel des naechsten Sees (3 Zellen Umkreis)| <= 0,3 m. Absturzhoehe = Seespiegel - Sohle im Gelaende
##     (max(Gelaende, Wasserflaeche) unter den tiefsten Punkten); Bandlaenge (Oberkante - tiefster Punkt) muss auf +-5 % passen.
##   - Begehbarkeit (Seed 1337): keine CollisionObject3D unter den Wasserfall-Knoten, und ein echter Lauf (Taste D ueber Input.parse_input_event,
##     Spielerphysik an, 2 s) quer durch die Bandebene endet an derselben Stelle wie derselbe Lauf, nachdem die Wasserfall-Knoten entfernt wurden
##     (Gegenprobe: mit Kollision bleibt der Spieler am Band haengen). Schwimmen im Tuempel: Spieler im tiefsten Wasser an der Sohle,
##     1 s Physik, player.swimming.
##   - Determinismus: das .sh startet "welt" zweimal und vergleicht die Zeilen "METRIC lage" (Positionen auf 0,001 m).
##
## Schnittstelle (seit dem Bau von T351, Doku docs/architektur.md "Wasserfaelle"): LakeMap.falls; Knoten "Waterfalls" (Gruppe "waterfall").
## Die Pruefung findet beides weiter per Namenssuche (Eigenschaft/Methode mit "fall"; Gruppe oder Knotenname), damit sie auch am alten Stand
## laeuft (Gegenprobe rot). Synthetik: 48 x 48 Zellen a 2 m, See (Spiegel 20 m) mit Rinne zu einer Kante; Absturz 2,4 / 2,6 m (1 Zelle, 50 Grad),
## 3,5 m ueber 3 Zellen (30 Grad, unter 4 m: keiner), 4,2 m ueber 3 Zellen (35 Grad, hoher Fall: einer).
## Regel nach Ticket-Korrektur 07.12.: (>= 2,5 m und >= 40 Grad) oder (>= 4 m und >= 25 Grad). Modus "tabelle": fuenf steilste Ueberlaeufe je Seed.
## Nicht gemessen: Optik (Streifen, Scroll in +Y) und "Sturz ins Becken wie ins Wasser" (Bestand der Spielerphysik).

const SEEDS := ["1337", "42", "9001"]
const MIN_DROP := 2.5
const MAX_GAP := 0.3
const LEN_TOL := 0.05
const MIN_ANGLE := 40.0
const HIGH_DROP := 4.0
const HIGH_ANGLE := 25.0

var fails := 0
var w: Node
var dummy := ""   ## Selbsttest: "attrappe" / "attrappe_kollision" setzt ein Wasserband an die Orakel-Kandidaten (beweist, dass die Pruefung eins sieht)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "welt"
	await process_frame
	if mode.begins_with("attrappe"):
		dummy = mode
	if mode == "zeit":
		await time_mode()
	elif mode == "tabelle":
		for sd in SEEDS:
			await table(sd)
	else:
		synthetic()
		var only := OS.get_environment("PW_WF_SEEDS")   # nur zum Eingrenzen von Hand, z. B. "42"
		for sd in SEEDS:
			if only == "" or only == sd:
				await world_part(sd, false)
		if only == "" or only == "1337":
			await world_part("1337", true)
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

# ------------------------------------------------------------------ Orakel aus dem Gelaende

## Ueberlaufkandidaten je See: [{lake, level, cell, drop, angle}] (drop/angle innerhalb von 3 Zellen hinter der Ueberlaufkante).
static func oracle(lm: LakeMap, hs: PackedFloat32Array, cell: float, region := PackedInt32Array(), sea := -INF) -> Array:
	var out := []
	var n := lm.n
	region.resize(n * n)
	region.fill(-1)
	for id in lm.lakes.size():
		var level: float = lm.lakes[id]["level"]
		var seen := {}
		var stack: Array = Array(lm.lakes[id]["cells"])
		for c in stack:
			seen[c] = true
			region[c] = id
		while not stack.is_empty():
			var c: int = stack.pop_back()
			var i := c % n
			var j := c / n
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ni := i + d.x
				var nj := j + d.y
				if ni < 0 or nj < 0 or ni >= n or nj >= n:
					continue
				var q := nj * n + ni
				if seen.has(q):
					continue
				if absf(lm.filled[q] - level) < 0.001:
					seen[q] = true
					region[q] = id
					stack.append(q)
					continue
				if lm.filled[q] > level:
					continue
				var drop := 0.0
				var ang := 0.0
				var kmax := 1
				for k in range(1, 4):
					var qi := i + d.x * k
					var qj := j + d.y * k
					if qi < 0 or qj < 0 or qi >= n or qj >= n:
						break
					var qq := qj * n + qi
					var surf := float(lm.lakes[lm.lake_id[qq]]["level"]) if lm.lake_id[qq] >= 0 else maxf(hs[qq], sea)   # Wasser oder Gelaende
					var dd := level - surf
					if dd > drop:
						drop = dd
						kmax = k
					ang = maxf(ang, rad_to_deg(atan2(dd, k * cell)))
				out.append({"lake": id, "level": level, "cell": c, "dir": d, "k": kmax, "drop": drop, "angle": ang})
	return out

## Regel nach der Ticket-Korrektur 07.12.: (>= 2,5 m und >= 40 Grad) oder (>= 4,0 m und >= 25 Grad).
static func qualifies(c: Dictionary) -> bool:
	return (c["drop"] >= MIN_DROP and c["angle"] >= MIN_ANGLE) or (c["drop"] >= HIGH_DROP and c["angle"] >= HIGH_ANGLE)

static func oracle_count(cands: Array) -> int:
	var per := {}
	for c: Dictionary in cands:
		if qualifies(c):
			per[c["lake"]] = mini(int(per.get(c["lake"], 0)) + 1, 2)
	var n := 0
	for k in per:
		n += int(per[k])
	return n

# ------------------------------------------------------------------ Synthetik

func synth_heights(n: int, drop: float, ramp_cells: int) -> PackedFloat32Array:
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			var h := 21.0                                  # Hochflaeche
			if Vector2(i, j).distance_to(Vector2(14, 24)) < 7.0:
				h = 17.0                                   # Seebecken (3 m tief unter dem Spiegel 20)
			elif j == 24 and i >= 20 and i <= 30:
				h = 20.0                                   # Rinne: einziger Ueberlauf, Spiegel = 20
			if i > 30:
				var k := i - 30
				h = 20.0 - drop * minf(float(k) / ramp_cells, 1.0) - 0.05 * maxf(k - 3, 0)   # Kante, nach 3 Zellen sanft zum Rand
				if j != 24:
					h = minf(h, 21.0)
			hs[j * n + i] = h
	return hs

func synthetic() -> void:
	# Absturz m, Zellen fuer den Absturz, erwartete Wasserfaelle: 2,4/2,6 m steil (50 Grad); 3,5 m ueber 3 Zellen (30 Grad, unter 4 m: keiner);
	# 4,2 m ueber 3 Zellen (35 Grad, hoher Fall ab 25 Grad: einer)
	var cases := [[2.4, 1, 0], [2.6, 1, 1], [3.5, 3, 0], [4.2, 3, 1]]
	for cs in cases:
		var n := 48
		var hs := synth_heights(n, cs[0], cs[1])
		var lm := LakeMap.new()
		lm.compute(hs, n, 2.0, -100.0)
		var orc := oracle(lm, hs, 2.0)
		var exp_n := oracle_count(orc)
		check("Synthetik %.1f m ueber %d Zelle(n): Gelaende gueltig (1 See, Orakel %d erwartet)" % [cs[0], cs[1], cs[2]], lm.lakes.size() == 1 and exp_n == cs[2], "Seen %d, Orakel %d" % [lm.lakes.size(), exp_n])
		var got: Variant = falls_of(lm, hs)
		if got == null:
			check("Synthetik %.1f m: %d Wasserfall" % [cs[0], cs[2]], false, "Schnittstelle fehlt: LakeMap ohne Eigenschaft/Methode mit 'fall' im Namen")
			continue
		check("Synthetik %.1f m ueber %d Zelle(n): %d Wasserfall" % [cs[0], cs[1], cs[2]], (got as Array).size() == cs[2], "%d" % (got as Array).size())
	# T417 (Entscheidung Dennis): KASKADE 1,2 bis unter 2,5 m bei >= 20 Grad (oder >= 2,5 m, zu flach fuer einen Fall) - eigene Liste, kein Wasserfall.
	# Faelle aendern sich dadurch nicht (die Zeilen oben bleiben); Absturz m, Zellen, erwartete Kaskaden, erwartete Faelle
	for cs in [[2.4, 1, 1, 0], [2.6, 1, 0, 1], [3.5, 3, 1, 0], [4.2, 3, 0, 1], [1.5, 1, 1, 0], [1.0, 1, 0, 0], [1.5, 3, 0, 0]]:
		var n2 := 48
		var lm2 := LakeMap.new()
		lm2.compute(synth_heights(n2, cs[0], cs[1]), n2, 2.0, -100.0)
		check("Synthetik %.1f m ueber %d Zelle(n): %d Kaskade(n), %d Wasserfall" % [cs[0], cs[1], cs[2], cs[3]], lm2.cascades.size() == cs[2] and lm2.falls.size() == cs[3], "Kaskaden %d, Faelle %d" % [lm2.cascades.size(), lm2.falls.size()])

## Wasserfall-Liste an LakeMap (Erwartung siehe Kopf); null = keine Schnittstelle.
func falls_of(lm: LakeMap, hs: PackedFloat32Array) -> Variant:
	for p: Dictionary in lm.get_property_list():
		var nm: String = p["name"]
		if nm.to_lower().contains("fall") and lm.get(nm) is Array:
			return lm.get(nm)
	for m: Dictionary in lm.get_method_list():
		var nm: String = m["name"]
		if not nm.to_lower().contains("fall"):
			continue
		var argc := (m["args"] as Array).size()
		var r: Variant = lm.call(nm) if argc == 0 else (lm.call(nm, hs) if argc == 1 else null)
		if r is Array:
			return r
	return null

# ------------------------------------------------------------------ Welt

func make_world(sd: String, old: bool) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", sd])
	if old:
		ww.config = WorldConfig.new()
		ww.config.islands = ""
	root.add_child(ww)
	if not await ToolGuard.await_world(self, ww):
		return null
	ww._autosave_t = -1e12
	ww.time_of_day.hours_per_second = 0.0
	ww.time_of_day.hour = 12.0
	ww.creatures.set_process(false)
	ww.weather.force(&"clear")
	return ww

func is_fall_node(n: Node) -> bool:
	var nm := String(n.name).to_lower()
	return n.is_in_group("waterfall") or nm.contains("waterfall") or nm.contains("wasserfall")

func fall_roots(n: Node, out: Array) -> void:
	if is_fall_node(n):
		out.append(n)
		return
	for c in n.get_children():
		fall_roots(c, out)

func geoms(n: Node, out: Array) -> void:
	if n is MeshInstance3D or n is MultiMeshInstance3D:
		out.append(n)
	for c in n.get_children():
		geoms(c, out)

func has_collision(n: Node) -> bool:
	if n is CollisionObject3D or n is CollisionShape3D:
		return true
	for c in n.get_children():
		if has_collision(c):
			return true
	return false

func mesh_points(m: Mesh, xf: Transform3D, out: PackedVector3Array) -> void:
	if m == null:
		return
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		for v: Vector3 in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			out.append(xf * v)

## Weltpunkte aller Wasserfall-Geometrie.
func fall_points(roots: Array) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var gs := []
	for r in roots:
		geoms(r, gs)
	for g in gs:
		if g is MeshInstance3D:
			mesh_points((g as MeshInstance3D).mesh, (g as MeshInstance3D).global_transform, pts)
		elif g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			for k in mm.instance_count:
				mesh_points(mm.mesh, (g as MultiMeshInstance3D).global_transform * mm.get_instance_transform(k), pts)
	return pts

## Punkte waagerecht buendeln (2-m-Raster, Nachbarzellen verbunden): je Teil {top, bottom, top_xz, low_xz}.
func clusters(pts: PackedVector3Array) -> Array:
	var cells := {}
	for p in pts:
		var k := Vector2i(floori(p.x / 2.0), floori(p.z / 2.0))
		if not cells.has(k):
			cells[k] = []
		(cells[k] as Array).append(p)
	var done := {}
	var out := []
	for k0: Vector2i in cells:
		if done.has(k0):
			continue
		var stack := [k0]
		done[k0] = true
		var all := PackedVector3Array()
		while not stack.is_empty():
			var k: Vector2i = stack.pop_back()
			all.append_array(cells[k])
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var q := k + Vector2i(dx, dz)
					if cells.has(q) and not done.has(q):
						done[q] = true
						stack.append(q)
		var top := -INF
		var bot := INF
		for p in all:
			top = maxf(top, p.y)
			bot = minf(bot, p.y)
		var tx := Vector2.ZERO
		var tn := 0
		var lx := Vector2.ZERO
		var ln := 0
		for p in all:
			if p.y > top - 0.3:
				tx += Vector2(p.x, p.z)
				tn += 1
			if p.y < bot + 0.3:
				lx += Vector2(p.x, p.z)
				ln += 1
		out.append({"top": top, "bottom": bot, "top_xz": tx / maxi(tn, 1), "low_xz": lx / maxi(ln, 1)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["top_xz"].x < b["top_xz"].x or (a["top_xz"].x == b["top_xz"].x and a["top_xz"].y < b["top_xz"].y))
	return out

## See zu einem Wasserfall: unter den Seen, deren Fuellflaeche (See + flacher Uferrand bis zum Ueberlauf, aus dem Orakel) im Umkreis von 3 Zellen
## um die Oberkante liegt (Ticket: Absturz innerhalb von 3 Zellen hinter dem Ueberlauf), der mit dem Spiegel am naechsten an der Oberkante: [id, level] oder [-1, 0].
func lake_near(f: HeightField, region: PackedInt32Array, p: Vector2, top: float) -> Array:
	var best := [-1, 0.0]
	var bd := INF
	var n := f.lake_map.n
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var q := p + Vector2(dx, dz) * f.cell
			var i := clampi(roundi(q.x / f.cell + n * 0.5), 0, n - 1)
			var j := clampi(roundi(q.y / f.cell + n * 0.5), 0, n - 1)
			var id := region[j * n + i]
			if id < 0:
				continue
			var lv := float(f.lake_map.lakes[id]["level"])
			if absf(lv - top) < bd:
				bd = absf(lv - top)
				best = [id, lv]
	return best

func world_part(sd: String, old: bool) -> void:
	var tag := "Seed %s%s" % [sd, " alte Welt (ohne islands)" if old else ""]
	w = await make_world(sd, old)
	if w == null:
		check("%s: Welt gebaut" % tag, false)
		return
	var f: HeightField = w.terrain
	print("INFO %s: islands '%s', %d Seen" % [tag, str(w.config.islands), f.lake_map.lakes.size()])
	var region := PackedInt32Array()
	var orc := oracle(f.lake_map, f.heights, f.cell, region, f.water_level)
	var shown := []
	for c: Dictionary in orc:
		if c["drop"] >= 2.0:
			shown.append("See %d %.1f m %.0f Grad" % [c["lake"], c["drop"], c["angle"]])
	print("METRIC orakel %s: %d Kandidaten (>= 2,5 m und >= 40 Grad oder >= 4 m und >= 25 Grad, hoechstens 2 je See); Ueberlaeufe >= 2 m: %s" % [tag, oracle_count(orc), ", ".join(shown)])
	if dummy != "":
		add_dummies(f, orc)
	var roots := []
	fall_roots(w, roots)
	var fp := fall_points(roots)
	var parts := clusters(fp)
	var lage := []
	for c: Dictionary in parts:
		lage.append("(%.3f, %.3f, %.3f)" % [c["top_xz"].x, c["top"], c["top_xz"].y])
	print("METRIC lage %s: %d Wasserfaelle %s" % [tag, parts.size(), " ".join(lage)])
	check("%s: mindestens 1 Wasserfall" % tag, parts.size() >= 1, "%d (Knoten %d)" % [parts.size(), roots.size()])
	if parts.is_empty():
		await drop_world()
		return
	var per_lake := {}
	var low := []
	var sea := []
	var gaps := []
	var lens := []
	var springs := []
	for c: Dictionary in parts:
		var spring := false
		for sf: Dictionary in f.lake_map.falls:
			if sf.has("spring") and (sf["edge"] as Vector2).distance_to(c["top_xz"]) < 4.0:
				spring = true
		if spring:   # T417: Quelle (kein See, hoch im Gebirge): eigene Zeilen unten
			var sl: Vector2 = c["low_xz"]
			var s_sohle := maxf(f.height_at(sl.x, sl.y), f.water_surface_at(sl.x, sl.y))
			springs.append({"band": float(c["top"]) - float(c["bottom"]), "drop": float(c["top"]) - s_sohle, "top": float(c["top"])})
			continue
		var ln := lake_near(f, region, c["top_xz"], c["top"])
		var lx: Vector2 = c["low_xz"]
		var sohle := maxf(f.height_at(lx.x, lx.y), f.water_surface_at(lx.x, lx.y))
		var band: float = c["top"] - c["bottom"]
		if int(ln[0]) < 0:
			sea.append("%.0f/%.0f" % [c["top_xz"].x, c["top_xz"].y])
			continue
		per_lake[ln[0]] = int(per_lake.get(ln[0], 0)) + 1
		var drop: float = float(ln[1]) - sohle
		if band < MIN_DROP:
			low.append("%.2f" % band)
		gaps.append(absf(float(c["top"]) - float(ln[1])))
		lens.append(absf(band - drop) / maxf(drop, 0.01))
		print("METRIC fall %s: See %d Spiegel %.2f, Oberkante %.2f, Band %.2f m, Absturz (Spiegel - Sohle) %.2f m" % [tag, ln[0], ln[1], c["top"], band, drop])
	check("%s: keiner mit Absturz < %.1f m" % [tag, MIN_DROP], low.is_empty(), str(low))
	check("%s: keiner im Meer (See im Umkreis von 3 Zellen)" % tag, sea.is_empty(), str(sea))
	check("%s: hoechstens 2 je See" % tag, per_lake.values().all(func(v: int) -> bool: return v <= 2), str(per_lake))
	check("%s: Anschluss Spiegel/Oberkante <= %.1f m" % [tag, MAX_GAP], not gaps.is_empty() and gaps.max() <= MAX_GAP, "max %.2f" % (gaps.max() if not gaps.is_empty() else -1.0))
	check("%s: Bandlaenge = Absturzhoehe +-5 %%" % tag, not lens.is_empty() and lens.max() <= LEN_TOL, "max %.1f %%" % (100.0 * (lens.max() if not lens.is_empty() else 1.0)))
	for q: Dictionary in springs:
		print("METRIC quelle %s: Oberkante %.2f, Band %.2f m, Absturz %.2f m" % [tag, q["top"], q["band"], q["drop"]])
	check("%s: Quellen (%d, kein See) ab 150 m, Absturz 3-8 m, Bandlaenge = Absturzhoehe +-5 %%" % [tag, springs.size()], springs.all(func(q: Dictionary) -> bool: return q["top"] >= 150.0 and q["drop"] >= 3.0 and q["drop"] <= 8.0 and absf(q["band"] - q["drop"]) / q["drop"] <= LEN_TOL), str(springs.map(func(q: Dictionary) -> String: return "%.2f/%.2f" % [q["band"], q["drop"]])))
	# Kaskaden: eigener Knoten (nicht unter den Wasserfaellen), Band ohne Gischtring (kein Eckpunkt mit r = 1), kein Saum, kein Becken
	var casc_node := f.lake_map.cascades
	var cn: Node = null
	for lk in w.get_children():
		cn = lk.get_node_or_null(Waterfalls.CASCADE_NODE) if cn == null else cn
	var casc_nodes: Array = []
	if cn != null:
		casc_nodes = cn.get_children()
	var casc_bad := []
	for k in casc_nodes.size():
		var mi := casc_nodes[k] as MeshInstance3D
		var arr := mi.mesh.surface_get_arrays(0)
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var foam := false
		for cc in cols:
			if cc.r > 0.5:
				foam = true
		var cf: Dictionary = casc_node[k]
		var ok: bool = not foam and not mi.has_node("Lip") and float(cf["drop"]) >= 1.2 and float(cf["drop"]) < 2.5 + 100.0 and float(cf["angle"]) >= 20.0 and not LakeMap.is_fall(cf["drop"], cf["angle"])
		var pooled := false
		if f.rivers != null:
			for pl: Dictionary in f.rivers.pools:
				if (pl["pos"] as Vector2).distance_to(cf["foot"]) < 3.0:
					pooled = true
		if not ok or pooled:
			casc_bad.append("%d: Gischt %s Lip %s Becken %s Absturz %.2f Winkel %.0f" % [k, str(foam), str(mi.has_node("Lip")), str(pooled), cf["drop"], cf["angle"]])
	check("%s: %d Kaskaden (1,2-2,5 m, >= 20 Grad, kein Fall): eigener Knoten, ohne Gischtring, ohne Saum, ohne Becken" % [tag, casc_node.size()], casc_nodes.size() == casc_node.size() and casc_bad.is_empty(), str(casc_bad))
	var coll := roots.any(func(r: Node) -> bool: return has_collision(r))
	check("%s: keine Kollisionskoerper am Wasserfall" % tag, not coll)
	if sd == "1337" and not old:
		await walk_part(parts, roots, region)
	await drop_world()

func drop_world() -> void:
	w.queue_free()
	w = null
	for i in 4:
		await process_frame

## Selbsttest: senkrechtes Band (2 m breit) an jedem Orakel-Kandidaten vom Seespiegel bis zur Sohle, Name "WaterfallAttrappe".
func add_dummies(f: HeightField, orc: Array) -> void:
	var n := f.lake_map.n
	var used := {}
	orc.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["drop"] > b["drop"])
	for c: Dictionary in orc:
		if not qualifies(c) or int(used.get(c["lake"], 0)) >= 2:
			continue
		used[c["lake"]] = int(used.get(c["lake"], 0)) + 1
		var d: Vector2i = c["dir"]
		var cc: int = c["cell"]
		var k: int = c["k"]   # Band am Fuss des Absturzes (Zelle mit dem groessten Hoehenunterschied)
		var p := Vector2((cc % n - n * 0.5 + d.x * k) * f.cell, (cc / n - n * 0.5 + d.y * k) * f.cell)
		var lvl: float = c["level"]
		var sohle := maxf(f.height_at(p.x, p.y), f.water_surface_at(p.x, p.y))
		var t := Vector3(-d.y, 0, d.x)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var a := Vector3(p.x, lvl, p.y) - t
		var b := Vector3(p.x, lvl, p.y) + t
		var a2 := Vector3(p.x, sohle, p.y) - t
		var b2 := Vector3(p.x, sohle, p.y) + t
		for v in [a, b, b2, a, b2, a2]:
			st.add_vertex(v)
		var holder := Node3D.new()
		holder.name = "WaterfallAttrappe%d" % cc
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		holder.add_child(mi)
		if dummy == "attrappe_kollision":
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(absf(t.x) * 2.0 + 0.3, lvl - sohle, absf(t.z) * 2.0 + 0.3)
			cs.shape = bs
			body.position = Vector3(p.x, (lvl + sohle) * 0.5, p.y)
			body.add_child(cs)
			holder.add_child(body)
		w.add_child(holder)
	print("INFO Selbsttest %s: %d Baender gesetzt" % [dummy, used.values().reduce(func(x: int, y: int) -> int: return x + y, 0)])

# ------------------------------------------------------------------ Begehbarkeit (echte Physik)

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func wait_s(s: float) -> void:
	var t := 0.0
	while t < s - 1e-6:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second

## Lauf seitlich (Taste D) durch die Bandebene: Start 3 m links vom Band, Blick zur Wand. Gibt die Endposition.
func strafe(start: Vector3, yaw: float) -> Vector3:
	var pl: PlayerController = w.player
	pl.place_at(start.x, start.z)
	pl.yaw = yaw
	await wait_s(0.3)
	key(KEY_D, true)
	await wait_s(2.0)
	key(KEY_D, false)
	await wait_s(0.3)
	return pl.global_position

func walk_part(parts: Array, roots: Array, region: PackedInt32Array) -> void:
	var c: Dictionary = parts[0]
	var f: HeightField = w.terrain
	var ln := lake_near(f, region, c["top_xz"], c["top"])
	# Bandnormale: vom See weg (Oberkante -> tiefste Punkte, sonst vom naechsten Seepunkt weg)
	var nrm: Vector2 = (c["low_xz"] - c["top_xz"])
	if nrm.length() < 0.3:
		var lc := Vector2.ZERO
		var k := 0
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				var q: Vector2 = c["top_xz"] + Vector2(dx, dz) * f.cell
				var qi := clampi(roundi(q.x / f.cell + f.lake_map.n * 0.5), 0, f.lake_map.n - 1)
				var qj := clampi(roundi(q.y / f.cell + f.lake_map.n * 0.5), 0, f.lake_map.n - 1)
				if region[qj * f.lake_map.n + qi] == int(ln[0]):
					lc += q
					k += 1
		nrm = c["top_xz"] - lc / maxi(k, 1)
	nrm = nrm.normalized() if nrm.length() > 0.01 else Vector2(1, 0)
	var tng := Vector2(nrm.y, -nrm.x)   # rechts vom Spieler, der zur Wand blickt (vorwaerts = (-sin yaw, -cos yaw))
	var pl: PlayerController = w.player
	pl.set_physics_process(true)
	var yaw := atan2(nrm.x, nrm.y)   # Blick zur Wand: -Z des Spielers zeigt gegen nrm
	var with := []
	var offs := [0.0, 0.5, 1.0]
	for o: float in offs:
		var s: Vector2 = c["low_xz"] + nrm * o - tng * 3.0
		with.append(await strafe(Vector3(s.x, 0, s.y), yaw))
	for r in roots:
		r.get_parent().remove_child(r)
		r.free()
	await wait_s(0.2)
	var best := -1
	var res := []
	for i in offs.size():
		var s: Vector2 = c["low_xz"] + nrm * offs[i] - tng * 3.0
		var e: Vector3 = await strafe(Vector3(s.x, 0, s.y), yaw)
		var along: float = (Vector2(e.x, e.z) - (c["low_xz"] as Vector2)).dot(tng)
		res.append("Versatz %.1f: mit %.2f / ohne %.2f m quer, Abstand %.3f m" % [offs[i], (Vector2(with[i].x, with[i].z) - c["low_xz"]).dot(tng), along, (with[i] as Vector3).distance_to(e)])
		if best < 0 and along > 0.5:
			best = i
	print("METRIC lauf durchs Band: %s" % "; ".join(res))
	if best < 0:
		check("Durchlaufen: Gegenlauf ohne Wasserfall kommt ueber die Bandebene", false, "Gelaende versperrt alle drei Bahnen")
	else:
		var s: Vector2 = c["low_xz"] + nrm * offs[best] - tng * 3.0
		var e: Vector3 = await strafe(Vector3(s.x, 0, s.y), yaw)
		check("Durchlaufen: gleiche Endstelle mit und ohne Wasserfall (keine Kollision)", (with[best] as Vector3).distance_to(e) < 0.05, "%.3f m" % (with[best] as Vector3).distance_to(e))
	# Tuempel: tiefste Wasserstelle im Umkreis von 4 m um die Sohle
	var deep := -1.0
	var dp := Vector2.ZERO
	for dx in range(-8, 9):
		for dz in range(-8, 9):
			var q: Vector2 = c["low_xz"] + Vector2(dx, dz) * 0.5
			var d := f.water_surface_at(q.x, q.y) - f.height_at(q.x, q.y)
			if d > deep:
				deep = d
				dp = q
	if deep > PlayerController.SWIM_DEPTH + 0.1:
		pl.place_at(dp.x, dp.y)
		await wait_s(1.0)
		check("Tuempel: Spieler schwimmt an der Sohle", pl.swimming, "Tiefe %.2f m" % deep)
	else:
		print("INFO Tuempel: an diesem Wasserfall kein Wasser tiefer als %.1f m (Sohle ueber dem Wasserstand, Tuempel nicht verlangt)" % PlayerController.SWIM_DEPTH)
	pl.set_physics_process(false)

## Tabelle der fuenf steilsten Ueberlaeufe je Seed (je See und Richtung nur der steilste Ueberlauf), Markdown.
func table(sd: String) -> void:
	w = await make_world(sd, false)
	if w == null:
		return
	var f: HeightField = w.terrain
	var orc := oracle(f.lake_map, f.heights, f.cell, PackedInt32Array(), f.water_level)
	orc.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["angle"] > b["angle"] or (a["angle"] == b["angle"] and a["drop"] > b["drop"]))
	var seen := {}
	var rows := 0
	print("TABELLE Seed %s" % sd)
	print("TABELLE | See | Spiegel m | Absturz m | Neigung Grad | Regel 2,5 m/40 Grad | Regel 4 m/25 Grad |")
	for c: Dictionary in orc:
		var key := "%d" % c["lake"]
		if seen.has(key) or rows >= 5:
			continue
		seen[key] = true
		rows += 1
		var a: bool = c["drop"] >= MIN_DROP and c["angle"] >= MIN_ANGLE
		var b2: bool = c["drop"] >= HIGH_DROP and c["angle"] >= HIGH_ANGLE
		print("TABELLE | %d | %.1f | %.2f | %.1f | %s | %s |" % [c["lake"], c["level"], c["drop"], c["angle"], "ja" if a else "nein", "ja" if b2 else "nein"])
	await drop_world()

# ------------------------------------------------------------------ Bildzeit

## Blick auf den steilsten Ueberlauf (Orakel, gibt es in jedem Stand) aus 25 m, Median ueber 60 Bilder.
func time_mode() -> void:
	w = await make_world("1337", false)
	if w == null:
		check("Bildzeit: Welt gebaut", false)
		return
	var f: HeightField = w.terrain
	var orc := oracle(f.lake_map, f.heights, f.cell, PackedInt32Array(), f.water_level)
	orc.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["drop"] > b["drop"])
	var n := f.lake_map.n
	var c: int = orc[0]["cell"]
	var p := Vector3((c % n - n * 0.5) * f.cell, orc[0]["level"], (c / n - n * 0.5) * f.cell)
	w.player.set_physics_process(false)
	w.player.place_at(p.x + 20.0, p.z + 15.0)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = Vector3(p.x + 20.0, p.y + 6.0, p.z + 15.0)
	cam.look_at(p, Vector3.UP)
	cam.make_current()
	for i in 20:
		await RenderingServer.frame_post_draw
	var ts: Array[float] = []
	var t0 := Time.get_ticks_usec()
	for i in 60:
		await RenderingServer.frame_post_draw
		var t1 := Time.get_ticks_usec()
		ts.append((t1 - t0) / 1000.0)
		t0 = t1
	ts.sort()
	print("METRIC zeit Wasserfall-Blick Median %.1f ms" % ts[30])
