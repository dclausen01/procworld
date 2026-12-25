extends SceneTree

## T475: Gelaende-Zeichnung robust. `-- daten` (kopflos): 8 Welten x Stufe 0/1/2 (Kacheln samt Rock und Randschuerze, Seen, Fluesse),
## rebuild_cells und eingeschleuste Ausreisser. `-- bild` (mit Bild): Gipfel aus der Naehe, ein eingeschleuster Spiess darf kein Pixel aendern.
## Die Regeln werden hier selbst aus den Hoehendaten gerechnet, nicht aus der Heilung.

var fails := 0
## Abnahme (Ticket): kein Ausreisser ueber eine Gitterzelle Hoehe - so weit darf Gelaende ueber dem Grund der Hoehendaten liegen (f.cell).

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func field_of(preset: StringName, seed_v: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = seed_v
	var f := HeightField.new()
	f.generate(cfg)
	f.make_lakes([])
	return f

## Groesste Steigung des Gelaendes (Hoehe je Meter waagerecht) zwischen benachbarten Gitterpunkten, auch ueber die Diagonale.
func max_slope(f: HeightField) -> float:
	var n := f.config.resolution
	var m := 0.0
	for j in n - 1:
		for i in n - 1:
			var h := f.heights[j * n + i]
			m = maxf(m, absf(f.heights[j * n + i + 1] - h) / f.cell)
			m = maxf(m, absf(f.heights[(j + 1) * n + i] - h) / f.cell)
			m = maxf(m, absf(f.heights[(j + 1) * n + i + 1] - h) / (f.cell * sqrt(2.0)))
			m = maxf(m, absf(f.heights[(j + 1) * n + i] - f.heights[j * n + i + 1]) / (f.cell * sqrt(2.0)))
	return m

## Verstoesse eines Netzes. spacing = Gitterweite der Stufe; grid = Zahl der Gitterpunkt-Vertices (danach Rock), rock = Zahl der Rock-Vertices.
func scan(f: HeightField, mesh: ArrayMesh, spacing: float, slope: float, grid: int, rock: int, depth: float) -> Dictionary:
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := {"nicht_endlich": 0, "hoehe": 0, "index": 0, "normale": 0, "kante": 0, "steil": 0}
	for k in v.size():
		if not v[k].is_finite():
			out["nicht_endlich"] += 1
			continue
		if not (nr[k].is_finite() and nr[k].length_squared() > 0.25):
			out["normale"] += 1
		var base := f.base_height_at(v[k].x, v[k].z)
		var skirt := k >= grid and k < grid + rock
		# nie mehr als RAISE ueber dem Grund; nach unten nur, was Rinne (height_at) oder Rock erklaeren
		if v[k].y > base + f.cell + 0.05 or v[k].y < minf(base, f.height_at(v[k].x, v[k].z)) - 0.05 - (depth if skirt else 0.0):
			out["hoehe"] += 1
	for k in range(0, ix.size(), 3):
		var ids := [ix[k], ix[k + 1], ix[k + 2]]
		if ids.any(func(i): return i < 0 or i >= v.size()):
			out["index"] += 1
			continue
		var p := [v[ids[0]], v[ids[1]], v[ids[2]]]
		if not (p[0].is_finite() and p[1].is_finite() and p[2].is_finite()):
			continue
		var area := absf((p[1].x - p[0].x) * (p[2].z - p[0].z) - (p[2].x - p[0].x) * (p[1].z - p[0].z))
		for e in 3:
			var q: Vector3 = p[(e + 1) % 3] - p[e]
			var run := Vector2(q.x, q.z).length()
			if run > 2.0 * spacing + 0.01:
				out["kante"] += 1
			# senkrechte Wandstuecke (Rock) haben keine Grundflaeche; Einschnitte einer Rinne duerfen steil sein
			if area > 0.001 and absf(q.y) > slope * run + f.cell + 1.0 and not (carved(f, p[e]) or carved(f, p[(e + 1) % 3])):
				out["steil"] += 1
	return out

func carved(f: HeightField, p: Vector3) -> bool:
	return p.y < f.base_height_at(p.x, p.z) - 0.05

static func total(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += int(d[k])
	return n

static func add(into: Dictionary, d: Dictionary) -> void:
	for k in d:
		into[k] = int(into.get(k, 0)) + int(d[k])

func tile_scan(f: HeightField, k: int, lod: int, slope: float) -> Dictionary:
	var ch = f.chunks
	var t: Dictionary = ch.tiles[k]
	var step: int = TerrainChunks.LOD_STEPS[lod]
	var nx: int = TerrainChunks._samples(t["i0"], t["i1"], step).size()
	var nz: int = TerrainChunks._samples(t["j0"], t["j1"], step).size()
	return scan(f, ch.mesh_for(k, lod), step * f.cell, slope, nx * nz, 2 * (nx + nz), ch.skirt_depth(lod))

func water_scan(node: Node, out: Dictionary) -> int:
	var count := 0
	for c in node.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh:
			count += 1
			var a := ((c as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for p in v:
				if not p.is_finite():
					out["nicht_endlich"] = int(out.get("nicht_endlich", 0)) + 1
			for i in (PackedInt32Array() if a[Mesh.ARRAY_INDEX] == null else a[Mesh.ARRAY_INDEX] as PackedInt32Array):
				if i < 0 or i >= v.size():
					out["index"] = int(out.get("index", 0)) + 1
		count += water_scan(c, out)
	return count

func data() -> void:
	var sum := {}
	var water := {}
	var apron := {}
	var rebuild_bad := 0
	var rebuild_same := true
	var tiles := 0
	var waters := 0
	var build_us := 0
	var warn_clean := 0
	var raise := 0.0
	var over := 0.0
	var pools := 0
	var World = load("res://scripts/world.gd")
	for preset: StringName in [&"klein", &"archipel"]:
		for seed_v: int in [1337, 514372588, 42, 7]:
			var f := field_of(preset, seed_v)
			var ch = f.chunks
			var slope := max_slope(f)
			for k in ch.tiles.size():
				for lod in 3:
					(ch.tiles[k]["meshes"] as Dictionary).erase(lod)
					var t0 := Time.get_ticks_usec()
					ch.mesh_for(k, lod)
					build_us += Time.get_ticks_usec() - t0
					add(sum, tile_scan(f, k, lod, slope))
					tiles += 1
			var ap := f.get_node_or_null("EdgeApron") as MeshInstance3D
			if ap != null:
				var part := scan(f, ap.mesh, f.cell, slope, 0, ap.mesh.surface_get_array_len(0), 10000.0)
				add(apron, {"nicht_endlich": part["nicht_endlich"], "index": part["index"], "normale": part["normale"]})   # lange Randdreiecke sind gewollt
			# Becken: hoechste Aufschuettung ueber dem Grund
			if f.rivers != null:
				for pool: Dictionary in f.rivers.pools:
					var pc: Vector2 = pool["pos"]
					pools += 1
					for a in 37:
						for b in 37:
							var x := pc.x - 9.0 + a * 0.5
							var z := pc.y - 9.0 + b * 0.5
							raise = maxf(raise, f.plan_height_at(x, z) - f.base_height_at(x, z))
							over = maxf(over, f.plan_height_at(x, z) - f.base_height_at(x, z) - f.cell)
			var lakes: Node3D = World._lake_meshes(f)
			waters += water_scan(lakes, water)
			lakes.free()
			# rebuild_cells: "Graben" (Zellen fein unterteilt) und wieder weg
			if f.rivers != null:
				var n := f.config.resolution
				var cells := {}
				var mid := n / 2
				for dj in 4:
					for di in 4:
						var c := (mid + dj) * n + mid + di
						if not f.rivers.cells.has(c):
							cells[c] = true
				var k0 := -1
				for k in ch.tiles.size():
					var t: Dictionary = ch.tiles[k]
					if mid >= t["i0"] and mid < t["i1"] and mid >= t["j0"] and mid < t["j1"]:
						k0 = k
				var before: int = ch.mesh_for(k0, 0).surface_get_array_len(0)
				for c in cells:
					f.rivers.cells[c] = true
				ch.rebuild_cells(cells)
				rebuild_bad += total(tile_scan(f, k0, 0, slope * 1.5))
				for c in cells:
					f.rivers.cells.erase(c)
				ch.rebuild_cells(cells)
				rebuild_bad += total(tile_scan(f, k0, 0, slope))
				rebuild_same = rebuild_same and ch.mesh_for(k0, 0).surface_get_array_len(0) == before
			var h = ch.get("healed")
			if h != null:
				warn_clean += int(h["vertices"]) + int(h["normals"])
			f.free()
	print("METRIC kachelbau %.2f ms je Kachel und Stufe (%d Netze)" % [build_us / 1000.0 / tiles, tiles])
	check("1 Kacheln 8 Welten x Stufe 0/1/2: keine Verstoesse", total(sum) == 0 and tiles > 500, "%d Netze %s" % [tiles, str(sum)])
	check("2 Randschuerze und Wasser: endlich, Indizes gueltig", total(apron) == 0 and total(water) == 0 and waters > 0, "Schuerze %s, %d Wassernetze %s" % [str(apron), waters, str(water)])
	check("3 rebuild_cells (Graben und wieder weg): keine Verstoesse, Netz wie vorher", rebuild_bad == 0 and rebuild_same, "%d Verstoesse" % rebuild_bad)
	check("4 heile Welten: die Heilung greift nie (Aussehen unveraendert)", warn_clean == 0, "%d Eingriffe" % warn_clean)

	check("3 Becken: nie mehr als eine Gitterzelle Aufschuettung", over <= 0.01 and pools > 0, "%d Becken, hoechste Aufschuettung %.2f m" % [pools, raise])

	# Gegenprobe im Lauf: Ausreisser in die Vertexdaten einschleusen - das Netz muss trotzdem heil sein
	var f := field_of(&"klein", 1337)
	var ch = f.chunks
	var slope := max_slope(f)
	var n := f.config.resolution
	var t: Dictionary = ch.tiles[0]
	var g: int = (int(t["j0"]) + 8) * n + int(t["i0"]) + 8
	ch._verts[g] = ch._verts[g] + Vector3(0, 60.0, 0)                  # Spiess
	ch._verts[g + 4 * n] = Vector3(NAN, NAN, NAN)                      # nicht endlich
	ch._verts[g + 16] = ch._verts[g + 16] + Vector3(90.0, 0, 0)        # weit zur Seite gezogen
	ch._norms[g + 24] = Vector3.ZERO                                   # Normale Laenge 0
	var inj := {}
	for lod in 3:
		(t["meshes"] as Dictionary).clear()
		add(inj, tile_scan(f, 0, lod, slope))
	var h = ch.get("healed")
	check("5 eingeschleust (Spiess, NaN, seitlich, Normale 0): Netz heil in Stufe 0/1/2", total(inj) == 0, str(inj))
	check("5 und die Heilung meldet sich (GELAENDE-WARN)", h != null and int(h["vertices"]) >= 3 and int(h["normals"]) >= 1, str(h))
	f.free()

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.04:
				n += 1
	return n

func picture() -> void:
	var f := field_of(&"klein", 1337)
	root.add_child(f)
	var ch = f.chunks
	ch.force_lod = 0
	ch.set_process(false)
	var n := f.config.resolution
	var best := 0
	for i in f.heights.size():
		var gi := i % n
		var gj := i / n
		if gi > 20 and gj > 20 and gi < n - 20 and gj < n - 20 and f.heights[i] > f.heights[best]:
			best = i
	var bi := best % n
	var bj := best / n
	var top := Vector3((bi - n * 0.5) * f.cell, f.heights[best], (bj - n * 0.5) * f.cell)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.1, 0.15, 0.35)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = top + Vector3(45.0, 20.0, 45.0)
	cam.look_at(top + Vector3(0, 6.0, 0))
	cam.current = true
	var clean := await shot()
	var noise := diff(clean, await shot())
	var g := best + 3
	ch._verts[g] = ch._verts[g] + Vector3(0, 30.0, 0)   # ein Spiess neben dem Gipfel
	for k in ch.tiles.size():
		(ch.tiles[k]["meshes"] as Dictionary).clear()
		ch.set_tile_lod(k, 0)
	var after := await shot()
	var px := diff(clean, after)
	var dir := OS.get_environment("PW_SPIKE_SHOTS")
	if dir != "":
		clean.save_png(dir + "/gipfel_heil.png")
		after.save_png(dir + "/gipfel_mit_ausreisser.png")
	check("6 Gipfel aus der Naehe mit eingeschleustem 30-m-Spiess: 0 hochgezogene Pixel", px <= noise and noise < 50, "%d Pixel anders (Rauschen %d), Gipfel %.0f m" % [px, noise, top.y])

func _initialize() -> void:
	await process_frame
	if OS.get_cmdline_user_args().has("bild"):
		await picture()
	else:
		data()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
