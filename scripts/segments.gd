class_name Segments
extends Node

## T174 Etappe 1: Archipel-Segmente. Segmente liegen im Gitter (i, j), Mittelpunktabstand `spacing` = Landbreite + 2 x SEA_M (10 km Land -> 13 km).
## Dieser Knoten haelt genau EIN geladenes Segment: das aktuelle (`cur`). Es liegt immer um den Ursprung (die Welt rueckt beim Wechsel, nicht die Zahlen):
## lokale Koordinate = global - cur * spacing. Seeds werden nur berechnet (segment_seed), nie gespeichert; (0, 0) ist der Grund-Seed selbst, damit die
## Heimatwelt und alle Spielstaende unveraendert bleiben.
## Wechsel: steht der Spieler mehr als HYST_M jenseits der Mitte zwischen zwei Segmenten (im Meer), wird das alte entladen und das neue aufgebaut.
## Zurueck geht es erst wieder HYST_M jenseits derselben Mitte von der anderen Seite: 2 x HYST_M Band, kein Hin und Her an der Grenze.
## Zustand je Segment (Module, Fundstellen, Aufdeckung, Ernte, Boote, liegende Drachen, entdeckte Ruinen) liegt in `store` unter dem Segmentschluessel
## "i_j". Den Auf- und Abbau macht die Welt (World.segment_stash / segment_unload / segment_load / segment_restore); dieser Knoten entscheidet und zaehlt.
## Etappe 2 (Uebergang): Nachbarn naeher als SIL_R (Abstand zu ihrem Landquadrat) zeigen eine grobe Silhouette (Silhouette.gd, Daten im Thread). Ab PREP_R baut ein
## Hintergrund-Thread das ganze Nachbarsegment ausserhalb des Szenenbaums vor (Hoehenfeld, Seen, Ruinen, Vegetation, Kreaturen, Gipfelfunde). Ab REAL_R haengt
## dessen Gelaende verschoben in der Welt (Kacheln mit 8 ms Bau-Budget je Bild, grob zuerst) und ersetzt die Silhouette. Der Wechsel 400 m jenseits der Mitte
## haengt das Vorgebaute nur noch um (kurze Pause statt Neuaufbau); bis dahin bleibt der alte Strand stehen, danach ist er weg. Ist der Vorbau noch nicht
## fertig, wartet der Wechsel (der Spieler faehrt einfach weiter, die Silhouette bleibt).
## Etappe 3: Gruppe und Spielstand-Anteil.

const SEA_M := 1500.0
const HYST_M := 400.0
const MAX_IJ := 2               ## -2 .. +2 reichen fuer den Anfang

signal switched(from: Vector2i, to: Vector2i)

## Shader der Segmentinhalte bleiben ueber den Wechsel geladen: sonst gibt das Entladen die letzte Referenz frei, das naechste load() legt einen neuen Shader an und der
## Treiber uebersetzt ihn erneut (gemessen: RSS wuchs je Wechsel um 100-500 MB, Godots eigene Zaehler blieben flach).
const _KEEP := [preload("res://shaders/terrain.gdshader"), preload("res://shaders/grass.gdshader"), preload("res://shaders/tree.gdshader"),
	preload("res://shaders/flower.gdshader"), preload("res://shaders/water.gdshader"), preload("res://shaders/ice.gdshader")]

var base_seed := 0
var islands := ""               ## T300: Versionsschluessel der Inseltypen ("" = alte Welt, ueberall Heimat-Typ)
var spacing := 13000.0
var cur := Vector2i.ZERO
var store := {}                 ## "i_j" -> {pieces, regrow, taken, discovered, map, boats, gliders}
var world: Node                 ## World (segment_stash/unload/load/restore)
var enabled := true
var switches := 0               ## Zahl der Wechsel (Pruefstand)
var last_switch_ms := 0         ## Dauer des letzten Wechsels (ms)
var blocked_reason := ""        ## warum gerade nicht gewechselt wird (Hub, Pony) - fuer Hinweis und Pruefstand
var visited := {"0_0": true}    ## T229: betretene Archipele ("i_j" -> true; Heimat immer) - Ziele des Boot-Autopiloten, im Spielstand "segments"[k]["betreten"]

const SIL_R := 3500.0           ## Silhouette sichtbar ab diesem Abstand zum Nachbarland
const SIL_PREP_R := 4300.0      ## ... ihre Daten werden ab hier im Thread gerechnet (rechtzeitig fuer SIL_R)
const REAL_R := 1200.0          ## echte Kueste statt Silhouette
const REAL_HYST := 150.0
const PREP_R := 1800.0          ## Vorbau des ganzen Segments ab hier (300 m vor der Mitte)
const PREP_DROP_R := 2400.0     ## Vorbau verwerfen, wenn der Spieler wieder weiter weg ist
const BUILD_MS := 8.0           ## Bau-Budget der Kacheln je Bild waehrend der Ueberfahrt
const HAZE_NEAR := 0.85         ## Silhouette bei REAL_R fast im Nebelton (Uebergabe an die ~95 % vernebelte echte Kueste)
const HAZE_FAR := 0.15

var land_m := 10000.0
var sil := {}                   ## "i_j" -> {task, arr, node, tris}
var pre := {}                   ## {ij, task, parts, anchor, attached, t0}
var _trash: Array = []          ## verworfene Vorbauten, deren Thread noch laeuft
var prep_ms := 0.0              ## Dauer des letzten Vorbaus im Thread (ms)
var outlines := {}              ## T174 Etappe 3: "i_j" -> {task, mask: PackedByteArray} - Landmasken der Nachbarn fuer die Karte

func setup(seed_v: int, land: float) -> void:
	base_seed = seed_v
	visited = {"0_0": true}
	land_m = land
	spacing = land + 2.0 * SEA_M

# ---------------------------------------------------------------- Seeds (rein rechnerisch)

## splitmix64 (Steele/Lea/Flood), ein Schritt: x + Goldener Schnitt, dann zweimal xor-shift-multiply. 64-Bit-Ganzzahlen laufen in GDScript modulo 2^64 um;
## die Konstanten stehen als vorzeichenbehaftete Werte da (0x9E3779B97F4A7C15, 0xBF58476D1CE4E5B9, 0x94D049BB133111EB).
static func splitmix64(x: int) -> int:
	var z := x + -7046029254386353131
	z = (z ^ _lsr(z, 30)) * -4658895280553007687
	z = (z ^ _lsr(z, 27)) * -7723592293110705685
	return z ^ _lsr(z, 31)

## Logischer Rechtsshift (>> ist in GDScript arithmetisch).
static func _lsr(x: int, n: int) -> int:
	return (x >> n) & ((1 << (64 - n)) - 1)

## Seed des Segments (i, j) aus dem Grund-Seed: splitmix64 ueber (base, i, j), auf 31 Bit wie alle Welt-Seeds. (0, 0) = Grund-Seed.
static func segment_seed(base: int, i: int, j: int) -> int:
	if i == 0 and j == 0:
		return base
	var h := splitmix64(base)
	h = splitmix64(h + i)
	h = splitmix64(h + j)
	return h & 0x7fffffff

## T300: Inseltyp des Segments ij (rein rechnerisch aus dem Grund-Seed).
var type_test := {}   ## Pruefstand (T548): Segment -> Inseltyp statt des gerechneten
func island_type(ij: Vector2i) -> StringName:
	return type_test[ij] if type_test.has(ij) else IslandTypes.type_of(base_seed, ij.x, ij.y, islands)

## T548: Konfiguration des Segments ij mit Seed und Inseltyp - jede Rechnung ueber einen Nachbarn (Umriss, Karte, Vorbau, Fundorte) geht hierueber, sonst hat sie
## ein anderes Gelaende als die Insel selbst. Kopie im Hauptthread: der Thread liest nichts von der laufenden Welt.
func config_of(ij: Vector2i) -> WorldConfig:
	var cfg: WorldConfig = world.config.duplicate()
	cfg.world_seed = segment_seed(base_seed, ij.x, ij.y)
	cfg.island_type = island_type(ij)
	return cfg

## T185: Grenze des Segmentgitters (MAX_IJ) in lokalen Koordinaten des aktuellen Segments: jenseits davon ist wirklich "Rand der Welt".
func local_limits() -> Rect2:
	var lo := Vector2(-float(MAX_IJ) - 0.5 - cur.x, -float(MAX_IJ) - 0.5 - cur.y) * spacing
	return Rect2(lo, Vector2.ONE * (2.0 * MAX_IJ + 1.0) * spacing)

static func key_of(ij: Vector2i) -> String:
	return "%d_%d" % [ij.x, ij.y]

func cur_key() -> String:
	return key_of(cur)

func cur_seed() -> int:
	return segment_seed(base_seed, cur.x, cur.y)

## Globale Lage einer lokalen Position (Bericht, Etappe 3).
func to_global(local: Vector2) -> Vector2:
	return local + Vector2(cur) * spacing

# ---------------------------------------------------------------- Wechsel

## Schritt in das Nachbarsegment fuer die lokale Position `p` (x, z), oder (0, 0): nur jenseits Mitte + HYST_M, nur bis MAX_IJ.
func step_for(p: Vector2) -> Vector2i:
	var lim := spacing * 0.5 + HYST_M
	var d := Vector2i(1 if p.x > lim else (-1 if p.x < -lim else 0), 1 if p.y > lim else (-1 if p.y < -lim else 0))
	if absi(cur.x + d.x) > MAX_IJ:
		d.x = 0
	if absi(cur.y + d.y) > MAX_IJ:
		d.y = 0
	return d

## Abstand der lokalen Position p zum Landquadrat des Segments `ij` (0 auf dessen Land).
func land_dist(p: Vector2, ij: Vector2i) -> float:
	var c := Vector2(ij - cur) * spacing
	var dx := maxf(absf(p.x - c.x) - land_m * 0.5, 0.0)
	var dz := maxf(absf(p.y - c.y) - land_m * 0.5, 0.0)
	return sqrt(dx * dx + dz * dz)

func _in_grid(ij: Vector2i) -> bool:
	return absi(ij.x) <= MAX_IJ and absi(ij.y) <= MAX_IJ

## Jedes Bild von der Welt: Silhouetten, Vorbau, echte Kueste, Wechsel. Gibt true bei einem Wechsel.
func poll(p: Vector2) -> bool:
	if not enabled or world == null:
		return false
	_update_silhouettes(p)
	_update_prebuild(p)
	_diag_tick(p, get_process_delta_time() if is_inside_tree() else 0.0)
	var d := step_for(p)
	if d == Vector2i.ZERO:
		blocked_reason = ""
		return false
	blocked_reason = world.segment_block_reason()
	if blocked_reason != "":
		return false
	var to := cur + d
	if pre.is_empty() or pre["ij"] != to:
		_start_prebuild(to)
	if not _pre_ready():
		return false   # der Vorbau laeuft noch: weiterfahren, der alte Strand bleibt
	if _just_attached():
		return false
	if world.segment_group_online():   # T174 Etappe 3 / T193: im Koop entscheidet der Hub (allein, nicht im Kampf); der Wechsel kommt als seg_switch
		world.segment_group_request(to)
		return false
	switch_to(to)
	return true

## T452: Boot-Autopilot: die Ueberfahrt vorab anfordern, sobald der Punkt `ahead` (lokal, 30 m voraus) jenseits der Wechselgrenze liegt.
## Rueckgabe: "" = keine Ueberfahrt noetig, "switched" = gewechselt, "loading" = Vorbau laeuft / Hub antwortet noch, "blocked: <Grund>" = nicht moeglich.
## cross_hold: nur fuer den Pruefstand - solange wahr, bleibt es bei "loading" (verzoegertes Segment).
var cross_hold := false
func cross_ahead(ahead: Vector2) -> String:
	if not enabled or world == null:
		return ""
	var d := step_for(ahead)
	if d == Vector2i.ZERO:
		return ""
	var why: String = world.segment_block_reason()
	if why != "":
		return "blocked: " + why
	var to := cur + d
	if pre.is_empty() or pre["ij"] != to:
		_start_prebuild(to)
	if cross_hold or not _pre_ready():
		return "loading"
	if world.segment_group_online():
		world.segment_group_request(to)   # der Hub entscheidet; der Wechsel kommt als seg_switch (force_switch)
		return "loading"
	switch_to(to)
	return "switched"

## T452: Der Autopilot faehrt geradeaus auf die Grenze zu: das Nachbarsegment in Fahrtrichtung (der Punkt `ahead`, lokal, liegt jenseits der Mitte der Rinne
## zwischen den Segmenten) rechtzeitig vorbauen - nicht den zufaellig naechsten Nachbarn, sonst baut die Ueberfahrt ein zweites Mal.
func prepare_ahead(ahead: Vector2) -> void:
	if not enabled or world == null or world.segment_block_reason() != "":
		return
	var h := spacing * 0.5
	var to := cur + Vector2i(1 if ahead.x > h else (-1 if ahead.x < -h else 0), 1 if ahead.y > h else (-1 if ahead.y < -h else 0))
	if to == cur or not _in_grid(to):
		return
	if pre.is_empty() or pre["ij"] != to:
		_start_prebuild(to)
	if not pre.is_empty() and pre["ij"] == to:
		pre["course_ms"] = Time.get_ticks_msec()

## T174 Etappe 3: der Hub hat die Ueberfahrt der Gruppe bestaetigt - wechseln, egal wo der Spieler gerade steht (im Boot oder bei der Gruppe).
func force_switch(to: Vector2i) -> void:
	if to != cur and _in_grid(to):
		switch_to(to)

# ---------------------------------------------------------------- Silhouetten

func _update_silhouettes(p: Vector2) -> void:
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var ij := cur + Vector2i(di, dj)
			if ij == cur or not _in_grid(ij):
				continue
			var key := key_of(ij)
			var dist := land_dist(p, ij)
			if not sil.has(key):
				if dist > SIL_PREP_R or _sil_running() >= 2:   # hoechstens zwei Silhouetten-Threads zugleich
					continue
				var cfg := config_of(ij)
				var e := {"arr": [], "node": null}
				e["task"] = BgJobs.add(func() -> void: e["arr"] = Silhouette.arrays(cfg))
				sil[key] = e
			var s: Dictionary = sil[key]
			if s["node"] == null:
				if not BgJobs.is_done(int(s["task"])):
					continue
				BgJobs.wait(int(s["task"]))
				s["tris"] = Silhouette.triangles(s["arr"])
				var n := Silhouette.make_node(s["arr"])
				n.name = "Silhouette_" + key
				(n.material_override as ShaderMaterial).set_shader_parameter("far_col", IslandClimate.params(island_type(ij))["sil"])   # T301
				add_child(n)
				s["node"] = n
				s["arr"] = []
			var node: MeshInstance3D = s["node"]
			node.position = Vector3((ij - cur).x * spacing, 0.0, (ij - cur).y * spacing)
			var real: bool = not pre.is_empty() and pre["ij"] == ij and bool(pre.get("attached", false))
			node.visible = dist <= SIL_R and not real
			if node.visible:
				var sm := node.material_override as ShaderMaterial
				sm.set_shader_parameter("haze", lerpf(HAZE_NEAR, HAZE_FAR, clampf((dist - REAL_R) / (SIL_R - REAL_R), 0.0, 1.0)))
				sm.set_shader_parameter("light", world.time_of_day.daylight() if world != null and world.get("time_of_day") != null else 1.0)   # T205
	# Silhouetten, die keine Nachbarn mehr sind (nach einem Wechsel), ausblenden
	for key in sil:
		var s: Dictionary = sil[key]
		if s["node"] == null:
			continue
		var ij := _ij_of(key)
		if absi(ij.x - cur.x) > 1 or absi(ij.y - cur.y) > 1 or ij == cur:
			(s["node"] as Node3D).visible = false

## Beim Verlassen des Baums (Spielende, Pruefstand-quit): auf laufende Threads warten, sonst bricht die Engine beim Beenden ab (beobachtet: Exit 134 in tree_check,
## das die Welt nach drei Bildern anhaelt, waehrend Silhouetten-Threads noch rechnen). Nicht eingehaengte Vorbau-Teile freigeben.
func _exit_tree() -> void:
	for k in outlines:
		if outlines[k].has("task"):
			BgJobs.finish(int(outlines[k]["task"]))
			outlines[k].erase("task")
	for k in sil:
		if sil[k]["node"] == null:
			BgJobs.finish(int(sil[k]["task"]))
	var all := _trash.duplicate()
	if not pre.is_empty():
		all.append(pre)
	for e in all:
		if not e.has("done"):
			BgJobs.finish(int(e["task"]))
		if not e.get("attached", false) and world != null and e.has("parts"):   # T557: gestrichener Vorbau hat keine Teile
			world.segment_parts_free(e["parts"])
	_trash.clear()
	pre = {}
	# Statische Shader (T174) jetzt freigeben, solange der Renderer noch lebt: beim Abbau der Engine danach hing quit() (pony_render_check reproduzierbar).
	Creatures._body_sh = null
	Creatures._eye_sh = null
	Creatures._bar_sh = null
	Silhouette._shader = null
	SmokePlume._shader = null   # T177
	SmokePlume._tex = null

## T174 Etappe 3: Landmaske des Segments ij fuer die Karte (Silhouette.GRID^2, 1 = Land) oder leer, solange der Thread rechnet (startet ihn beim ersten Aufruf).
func outline_mask(ij: Vector2i) -> PackedByteArray:
	if not _in_grid(ij) or world == null:
		return PackedByteArray()
	var key := key_of(ij)
	if not outlines.has(key):
		var cfg := config_of(ij)
		var e := {"mask": PackedByteArray()}
		e["task"] = BgJobs.add(func() -> void: e["mask"] = Silhouette.land_mask(cfg))
		outlines[key] = e
	var o: Dictionary = outlines[key]
	if o.has("task"):
		if not BgJobs.is_done(int(o["task"])):
			return PackedByteArray()
		BgJobs.wait(int(o["task"]))
		o.erase("task")
	return o["mask"]

func _sil_running() -> int:
	var n := 0
	for k in sil:
		if sil[k]["node"] == null:
			n += 1
	return n

static func _ij_of(key: String) -> Vector2i:
	var a := key.split("_")
	return Vector2i(int(a[0]), int(a[1]))

## Sichtbare Silhouetten (Pruefstand): Schluessel -> Dreiecke.
func visible_silhouettes() -> Dictionary:
	var out := {}
	for key in sil:
		if sil[key]["node"] != null and (sil[key]["node"] as Node3D).visible:
			out[key] = int(sil[key].get("tris", 0))
	return out

# ---------------------------------------------------------------- Vorbau

func _update_prebuild(p: Vector2) -> void:
	for t in _trash.duplicate():
		if BgJobs.is_done(int(t["task"])):
			BgJobs.wait(int(t["task"]))
			world.segment_parts_free(t["parts"])
			_trash.erase(t)
	# naechster Nachbar in Reichweite
	var best := Vector2i(999, 999)
	var bd := INF
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var ij := cur + Vector2i(di, dj)
			if ij == cur or not _in_grid(ij):
				continue
			var dist := land_dist(p, ij)
			if dist < bd:
				bd = dist
				best = ij
	if not pre.is_empty():
		var pd := land_dist(p, pre["ij"])
		if pd > PREP_DROP_R and Time.get_ticks_msec() - int(pre.get("course_ms", -100000)) > 1500:   # T452: ein vom Autopilot bestellter Vorbau bleibt, solange er bestellt wird
			_drop_prebuild()
		elif _pre_ready():
			if not pre.get("attached", false) and pd <= REAL_R:
				_attach(true)
			elif pre.get("attached", false) and pd > REAL_R + REAL_HYST:
				_attach(false)
	if pre.is_empty() and bd <= PREP_R and world.segment_block_reason() == "":
		_start_prebuild(best)

func _start_prebuild(ij: Vector2i) -> void:
	if not pre.is_empty():
		if pre["ij"] == ij:
			return
		_drop_prebuild()
	var cfg := config_of(ij)
	var e := {"ij": ij, "parts": {}, "attached": false, "t0": Time.get_ticks_msec()}
	var w := world
	var k := key_of(ij)
	e["task"] = BgJobs.add(func() -> void: e["parts"] = w.segment_prebuild_job(cfg, k))
	pre = e

func _pre_ready() -> bool:
	if pre.is_empty():
		return false
	if not pre.has("done"):
		if not BgJobs.is_done(int(pre["task"])):
			return false
		BgJobs.wait(int(pre["task"]))
		pre["done"] = true
		prep_ms = Time.get_ticks_msec() - int(pre["t0"])
		var a := Node3D.new()   # Anker: das Nachbargelaende haengt hier um den Mittelpunktabstand verschoben
		a.name = "Vorbau_" + key_of(pre["ij"])
		add_child(a)
		pre["anchor"] = a
	return true

func prebuild_state() -> String:
	if pre.is_empty():
		return "keiner"
	return "%s %s" % [key_of(pre["ij"]), "Kueste sichtbar" if pre.get("attached", false) else ("fertig" if pre.has("done") else "laeuft")]

## Echte Kueste ein- oder aushaengen (Gelaende unter dem Anker, Kacheln mit Bau-Budget, grob zuerst).
func _attach(on: bool) -> void:
	var a: Node3D = pre["anchor"]
	var t: HeightField = pre["parts"]["terrain"]
	a.position = Vector3((pre["ij"] - cur).x * spacing, 0.0, (pre["ij"] - cur).y * spacing)
	if on:
		if t.chunks != null:
			t.chunks.budget_ms = BUILD_MS
			t.chunks.coarse_first = true
		a.add_child(t)
		var lk: Node3D = pre["parts"].get("lakes")
		if lk != null:
			world.segment_lake_material(lk)
			a.add_child(lk)
	else:
		a.remove_child(t)
		var lk: Node3D = pre["parts"].get("lakes")
		if lk != null and lk.get_parent() == a:
			a.remove_child(lk)
	pre["attached"] = on
	pre["frame"] = Engine.get_process_frames()

## T548: Wird der Vorbau erst knapp vor der Grenze fertig, zeichnet das Spiel die neue Kueste ATTACH_FRAMES Bilder lang (Puffer, Shader), bevor es wechselt -
## beides in einem Bild dauerte doppelt so lang wie ein normales. Bei 60 Bildern/s 0,2 s, das Boot faehrt so lange auf offenem Wasser weiter.
const ATTACH_FRAMES := 12
func _just_attached() -> bool:
	return pre.get("attached", false) and Engine.get_process_frames() - int(pre["frame"]) < ATTACH_FRAMES

func _drop_prebuild() -> void:
	if pre.is_empty():
		return
	if pre.get("attached", false):
		_attach(false)
	if pre.has("anchor"):
		(pre["anchor"] as Node).queue_free()
	if pre.has("done"):
		world.segment_parts_free(pre["parts"])
	elif not BgJobs.cancel(int(pre["task"])):   # T557: noch nicht begonnen = streichen
		_trash.append(pre)
	pre = {}

## Wechsel in Segment `to` (Nachbar oder weiter). Reihenfolge: Zustand ablegen, ALTES Segment entladen, dann das neue einsetzen (vorgebaut: nur umhaengen;
## ohne Vorbau: hier aufbauen), dann dessen abgelegten Zustand einsetzen.
func switch_to(to: Vector2i) -> void:
	var t0 := Time.get_ticks_usec()
	var from := cur
	var parts := {}
	if not pre.is_empty() and pre["ij"] == to and _pre_ready():
		if pre.get("attached", false):
			_attach(false)
		parts = pre["parts"]
		(pre["anchor"] as Node).queue_free()
		pre = {}
	elif not pre.is_empty():
		_drop_prebuild()
	store[key_of(from)] = world.segment_stash()
	var shift := Vector2(to - from) * spacing
	world.segment_unload()
	cur = to
	world.segment_load(cur_seed(), shift, parts)
	world.segment_restore(store.get(key_of(to), {}))
	world.segment_stage_in()   # T557
	switches += 1
	last_switch_ms = int((Time.get_ticks_usec() - t0) / 1000)
	last_switch_us = Time.get_ticks_usec() - t0
	switched.emit(from, to)

var last_switch_us := 0

# ---------------------------------------------------------------- T243 Dauer-Diagnose
## Liegt eine Insel (eigenes Land oder Nachbar) innerhalb SIL_R, muss sie gezeichnet sein: als Silhouette oder als echte Kueste (Gelaende sichtbar, mit
## Kacheln). Ist laenger als DIAG_S keine davon gezeichnet, schreibt der Client EINE Zeile "INSELDIAG" ins Log (Position, Segment, Zustand jeder Insel in
## Reichweite, Vorbau, Boot/Zeitraffer/Autopilot, fps) und eine zweite, sobald wieder etwas gezeichnet wird. Nur Zustand, kein Pixelzaehlen (kostet < 0,1 ms).
const DIAG_S := 1.0
var diag_none_s := 0.0          ## so lange ist gerade keine Insel in Reichweite gezeichnet (s)
var diag_logged := false
var diag_lines: Array[String] = []   ## geschriebene Zeilen (Pruefstand; hoechstens die letzten 20)

func _diag_terrain_drawn(t: HeightField) -> bool:
	if t == null or not t.is_visible_in_tree():
		return false
	if t.chunks == null:
		return true
	return (t.chunks._lazy_tiles.size() if t.chunks.lazy else t.chunks.tiles.size()) > 0

## Inseln in Reichweite und ob sie gezeichnet sind: {near: ["0_0 1234 m Silhouette gezeigt", ...], drawn: bool}.
func island_state(p: Vector2) -> Dictionary:
	var near: Array[String] = []
	var drawn := false
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var ij := cur + Vector2i(di, dj)
			if not _in_grid(ij):
				continue
			var dist := land_dist(p, ij)
			if dist > SIL_R:
				continue
			var key := key_of(ij)
			var st := ""
			var ok := false
			if ij == cur:
				var t: HeightField = world.get("terrain") if world != null else null
				ok = _diag_terrain_drawn(t)
				st = "Gelaende %s" % ("sichtbar" if ok else ("fehlt" if t == null else ("unsichtbar" if not t.is_visible_in_tree() else "ohne Kacheln")))
			else:
				var s_st := "kein Auftrag"
				if sil.has(key):
					var n: Node3D = sil[key]["node"]
					s_st = "Thread laeuft" if n == null else ("gezeigt" if n.is_visible_in_tree() else "aus")
					ok = n != null and n.is_visible_in_tree()
				var r_st := "-"
				if not pre.is_empty() and pre["ij"] == ij:
					r_st = prebuild_state()
					if pre.get("attached", false):
						var a: Node3D = pre.get("anchor")
						var pt: HeightField = pre["parts"].get("terrain")
						var vis := a != null and a.is_visible_in_tree() and _diag_terrain_drawn(pt)
						ok = ok or vis
						r_st += " (%s)" % ("gezeichnet" if vis else "NICHT gezeichnet")
				st = "Silhouette %s, Vorbau %s" % [s_st, r_st]
			drawn = drawn or ok
			near.append("%s %.0f m %s" % [key, dist, st])
	return {"near": near, "drawn": drawn}

func _diag_tick(p: Vector2, dt: float) -> void:
	var s := island_state(p)
	if s["near"].is_empty() or s["drawn"]:
		if diag_logged:
			if s["near"].is_empty():
				_diag_log("INSELDIAG keine Insel mehr in Reichweite (%.0f m) nach %.1f s ohne: Segment %s, Position %.0f/%.0f" % [SIL_R, diag_none_s, key_of(cur), p.x, p.y])
			else:
				_diag_log("INSELDIAG wieder gezeichnet nach %.1f s: Segment %s, Position %.0f/%.0f; %s" % [diag_none_s, key_of(cur), p.x, p.y, "; ".join(s["near"])])
		diag_none_s = 0.0
		diag_logged = false
		return
	diag_none_s += dt
	if diag_none_s >= DIAG_S and not diag_logged:
		diag_logged = true
		var pl: Node = world.get("player") if world != null else null
		var tl: Node = world.get("time_lapse") if world != null else null
		var bt: Node = world.get("boats") if world != null else null
		var extra := "Boot %s, Zeitraffer %s, Autopilot %s, %d fps, Wechsel %d (letzter %d ms)" % [
			str(pl != null and int(pl.get("riding")) >= 0), str(int(tl.get("factor")) if tl != null else 1), str(bt != null and bt.call("auto_active")),
			Engine.get_frames_per_second(), switches, last_switch_ms]
		_diag_log("INSELDIAG seit %.1f s keine Insel gezeichnet: Segment %s, Position %.0f/%.0f (global %.0f/%.0f); %s; Vorbau %s; %s" % [
			diag_none_s, key_of(cur), p.x, p.y, p.x + cur.x * spacing, p.y + cur.y * spacing, "; ".join(s["near"]), prebuild_state(), extra])

func _diag_log(line: String) -> void:
	print(line)
	diag_lines.append(line)
	if diag_lines.size() > 20:
		diag_lines.pop_front()
