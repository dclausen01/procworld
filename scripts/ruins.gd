class_name Ruins
extends RefCounted

## POI-Typ Ruine (T33): Mauerreste um eine Grundflaeche von ~8x6 m mit Eingang, Truemmern, Sockel und Fundstueck.
## Alles deterministisch aus Seed und Gelaende; Mauern sind achsparallele Quader (Welt-AABB), Kollision wie bei
## Builder.push_out (hohe Mauern schieben hinaus, niedrige Reste sind begehbar). Keine Physik-Nodes.

const CELL := 140.0
const MIN_SPACING := 100.0
const MAX_RUINS := 12
const MIN_ABOVE_WATER := 5.0
const MAX_SPAN := 3.0            ## Hoehenspanne der Grundflaeche samt Rand (m); das Gelaende ist zerklueftet (gemessen: nur 8 von 1423 Landzellen <= 1,2 m)
const TUTORIAL_SPANS := [3.0, 4.5, 6.0]   ## Tutorial-Ruine: schrittweise lockern, bis es sie gibt
const WALL_T := 0.5
const SPAWN_MIN := 100.0         ## Tutorial-Ruine: Abstand zum Spawn
const SPAWN_MAX := 290.0
const GRID_SPAWN_MIN := 60.0
const RELIC_HOVER := 0.7         ## Fundstueck schwebt so hoch ueber dem Sockel

## Je Ruine: {id: StringName, pos: Vector3 (Mitte, Gelaende), size: Vector2 (Grundflaeche x,z), tutorial: bool,
##   walls: Array[{c: Vector3, s: Vector3}], rubble: Array[{c, s}], fund: StringName (Fundstueck-ID oder &""), relic: Vector3 (Sockelposition), entrance: Vector2 (Mitte des Eingangs, XZ)}
var sites: Array[Dictionary] = []
## T68: weitere POI-Typen mit je einem Fundstueck (Werkstatt-Ruine, Aussichtsturm). Gleiche Felder wie `sites` plus `kind`,
## Zusatzgeometrie `wood` (Holzteile, nur Optik). Eigene Liste, damit Ruinenzahl und -indizes (Fundstueck i, Kreaturen) unberuehrt bleiben.
var landmarks: Array[Dictionary] = []
## T198: Archipel dieser Ruinen ("i_j"). Fundstuecke liegen nur in ihrem Segment (Funde.SEGMENT); anderswo sind Ruinen Kulisse, Werkstatt/Turm/
## Plateau ohne ihr Fundstueck entfallen ganz (keine leere Werkstatt in der Heimat). Erzeugt wird erst alles wie bisher (gleiche Abstaende, gleiche
## Lage der uebrigen POIs), verteilt danach. "" = nicht verteilen (alle Fundstellen wie vor T198; Einheitstests der Geometrie).
var segment := ""

## T363: zusaetzliche Punkte nach Landflaeche (Kulisse ohne Fundstueck, ohne Waechter). Eigene Liste: Ruinen und Landmarken oben bleiben
## Stueck fuer Stueck wie vorher (Fundstuecke, Kreaturen, Ponys, Spielstaende). Nur im Spielweg (segment != "").
var extras: Array[Dictionary] = []
## T403: vier neue Ortsarten (Fischerhuette, Einsiedlerhuette, Signalstein, Schiffswrack) mit Fund (`goods`), siehe Places. Eigene Liste wie `extras`.
var places: Array[Dictionary] = []
## T403: false = ohne die neuen Orte (Vergleich "Bestand unveraendert", Gegenprobe); im Spiel immer true.
static var with_places := true
var land_km2 := 0.0
var trinkets: Array[Dictionary] = []   ## T426: Kleinkram am Wegrand (nur Welten mit gen.world2); nicht in all_sites(): keine Entdeckung, kein Kartenpunkt
var paths: Array[Dictionary] = []      ## T426: Pfade zwischen zusammengehoerigen Orten (nur gen.world2), siehe Paths
var with_decor := true                 ## false: ohne Kleinkram und Pfade (Hintergrund-Suche nach Fundstellen)
const EXTRA_KINDS: Array[StringName] = [&"ruin", &"workshop", &"tower", &"plateau", &"well_ruin"]
const RUIN_KM2 := 0.8            ## eine Ruine je so viel Land
const RUIN_MAX := 16
const POI_KM2 := 1.2             ## ein Punkt je Typ je so viel Land
const POI_MAX := 12
const POI_KM2_W2 := 0.6          ## T426: Welt-Fassung 2 (gen.world2): ein Punkt je Typ je so viel Land ...
const POI_MAX_W2 := 20           ## ... und hoechstens so viele je Typ
const EXTRA_SPAWN_MIN := 125.0   ## Ticket: nichts im Umkreis von 120 m um den Start
const EXTRA_NEAR_R := 250.0      ## hoechstens EXTRA_NEAR_MAX Punkte (alte mitgezaehlt) in diesem Umkreis
const EXTRA_NEAR_MAX := 2
const EXTRA_SAME := 150.0        ## Abstand gleicher Typ
const EXTRA_OTHER := 100.0       ## Abstand verschiedener Typen (Ticket: >= 60)
const EXTRA_FAR_SHARE := 0.42    ## Anteil weiter als die halbe Inselbreite (Ticket: >= 0,40)
const EXTRA_SPAN := {&"ruin": 3.0, &"workshop": 4.5, &"tower": 6.0, &"plateau": 3.0, &"well_ruin": 3.0}
const EXTRA_POOL := 3000
const NAMES := {&"ruin": "Ruine", &"workshop": "Werkstatt-Ruine", &"tower": "Aussichtsturm", &"plateau": "Steinkreis", &"well_ruin": "Brunnen-Ruine",
	&"fisher": "Fischerhuette", &"hermit": "Einsiedlerhuette", &"signal": "Signalstein", &"wreck": "Schiffswrack"}   # T403

static func target_count(kind: StringName, km2: float, world2 := false) -> int:
	if kind == &"ruin":
		return clampi(int(km2 / RUIN_KM2), 1, RUIN_MAX)
	return clampi(int(km2 / POI_KM2_W2), 1, POI_MAX_W2) if world2 else clampi(int(km2 / POI_KM2), 1, POI_MAX)

static func measure_land_km2(terrain: HeightField) -> float:
	var n := 100
	var size := terrain.config.size_m
	var land := 0
	for j in n:
		for i in n:
			var x := ((float(i) + 0.5) / n - 0.5) * size
			var z := ((float(j) + 0.5) / n - 0.5) * size
			if terrain.plan_height_at(x, z) > terrain.water_surface_at(x, z):
				land += 1
	return float(land) / float(n * n) * size * size / 1e6

const LANDMARK_SPANS := [3.0, 4.5, 6.0]   ## Gelaendespanne der Grundflaeche; schrittweise lockern, bis es den POI gibt
const TOWER_LEG_H := 7.0
const TOWER_PLATFORM := 5.4

## Alle POIs mit Fundstueck/Mesh/Kollision: Ruinen und Landmarken.
func all_sites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(sites)
	out.append_array(landmarks)
	out.append_array(extras)
	out.append_array(places)
	return out

## Ruinen und Landmarken wie vor T363 (Ponys: die Herden sollen sich durch neue Punkte nicht verschieben).
func core_sites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(sites)
	out.append_array(landmarks)
	return out

func generate(terrain: HeightField, seed_v: int) -> void:
	sites.clear()
	landmarks.clear()
	extras.clear()
	places.clear()
	trinkets.clear()
	paths.clear()
	var spawn := terrain.find_spawn()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 1013
	var ang0 := rng.randf() * TAU
	var found := false
	for limit: float in TUTORIAL_SPANS:
		for r in range(int(SPAWN_MIN), int(SPAWN_MAX), 10):
			for k in 16:
				var a := ang0 + float(k) / 16.0 * TAU
				var c := spawn + Vector2(cos(a), sin(a)) * float(r)
				if _span(terrain, c) <= limit:
					_add(terrain, c, seed_v, true)
					found = true
					break
			if found:
				break
		if found:
			break
	var half := terrain.config.size_m * 0.5 - 90.0
	var n := int(floor(2.0 * half / CELL))
	var cells := []
	for j in n:
		for i in n:
			cells.append([rng.randf(), i, j])
	cells.sort_custom(func(a, b): return a[0] < b[0])
	for e in cells:
		if sites.size() >= MAX_RUINS:
			break
		var cr := RandomNumberGenerator.new()
		cr.seed = seed_v * 31337 + int(e[1]) * 977 + int(e[2]) * 7
		if cr.randf() > 0.85:
			continue
		for attempt in 16:
			var c := Vector2(-half + (float(e[1]) + cr.randf()) * CELL, -half + (float(e[2]) + cr.randf()) * CELL)
			if c.distance_to(spawn) >= GRID_SPAWN_MIN and _spaced(c) and _span(terrain, c) <= MAX_SPAN:
				_add(terrain, c, seed_v, false)
				break
	_generate_landmarks(terrain, seed_v)
	_distribute()
	if segment != "":
		_generate_extras(terrain, seed_v)
		if with_places:
			_generate_places(terrain, seed_v)

## T403: neue Ortsarten nach allen anderen Punkten (sie weichen allem Vorhandenen um mindestens Places.OTHER_MIN).
func _generate_places(terrain: HeightField, seed_v: int) -> void:
	var others: Array[Vector2] = []
	for s in all_sites():
		others.append(Vector2(s["pos"].x, s["pos"].z))
	places = Places.generate(terrain, seed_v, others, terrain.find_spawn(), land_km2)
	if terrain.config.world2 > 0 and with_decor:   # T426
		for s in places:
			others.append(Vector2(s["pos"].x, s["pos"].z))
		trinkets = Trinkets.generate(terrain, seed_v, others, terrain.find_spawn(), land_km2)
		paths = Paths.generate(terrain, all_sites(), Places.island_grid(terrain))

## T363: auffuellen bis zur Zahl nach Landflaeche (nie entfernen). Aus einem festen Vorrat gueltiger Stellen jeweils die, die am weitesten
## von allem Bisherigen liegt (flaechig statt geklumpt); ein fester Anteil jenseits der halben Inselbreite. Deterministisch aus dem Segment-Seed.
func _generate_extras(terrain: HeightField, seed_v: int) -> void:
	land_km2 = measure_land_km2(terrain)
	var missing := {}
	var total := 0
	for k: StringName in EXTRA_KINDS:
		var have := core_sites().filter(func(s): return s.get("kind", &"") == k).size()
		missing[k] = maxi(target_count(k, land_km2, terrain.config.world2 > 0) - have, 0)
		total += int(missing[k])
	var need: Array[StringName] = []   # reihum, damit kein Typ die besten Stellen allein bekommt
	while need.size() < total:
		for k: StringName in EXTRA_KINDS:
			if int(missing[k]) > 0:
				missing[k] = int(missing[k]) - 1
				need.append(k)
	if need.is_empty():
		return
	var spawn := terrain.find_spawn()
	var far_r := terrain.config.size_m * 0.5
	var half := far_r - 90.0
	var near_n := 0
	var far_have := 0
	for s in core_sites():
		var d := Vector2(s["pos"].x, s["pos"].z).distance_to(spawn)
		near_n += 1 if d <= EXTRA_NEAR_R else 0
		far_have += 1 if d > far_r else 0
	var far_need := clampi(ceili(EXTRA_FAR_SHARE * (core_sites().size() + need.size())) - far_have, 0, need.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 363])
	var pool := PackedVector2Array()
	var gap := PackedFloat32Array()   # Abstand zum naechsten Punkt
	for k in EXTRA_POOL * 6:
		if pool.size() >= EXTRA_POOL:
			break
		var c := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if c.distance_to(spawn) < EXTRA_SPAWN_MIN or terrain.plan_height_at(c.x, c.y) - terrain.water_surface_at(c.x, c.y) < MIN_ABOVE_WATER:
			continue
		pool.append(c)
		var g := 1e9
		for s in core_sites():
			g = minf(g, c.distance_to(Vector2(s["pos"].x, s["pos"].z)))
		gap.append(g)
	var span := {}   # Vorratsindex -> Gelaendespanne (nur fuer ernsthafte Kandidaten gerechnet)
	var far_done := 0
	for n in need.size():
		var kind := need[n]
		var want_far := far_done < roundi(float((n + 1) * far_need) / float(need.size()))
		var same: Array[Vector2] = []
		for s in all_sites():
			if s.get("kind", &"") == kind:
				same.append(Vector2(s["pos"].x, s["pos"].z))
		var best := -1
		for pass_i in 2:   # erst die gewuenschte Seite (fern/nah), sonst irgendwo
			var best_gap := EXTRA_OTHER
			for i in pool.size():
				if gap[i] < best_gap:
					continue
				var c := pool[i]
				var ds := c.distance_to(spawn)
				if (pass_i == 0 and (ds > far_r) != want_far) or (ds <= EXTRA_NEAR_R and near_n >= EXTRA_NEAR_MAX):
					continue
				if same.any(func(q): return q.distance_to(c) < EXTRA_SAME):
					continue
				if not span.has(i):
					span[i] = _span(terrain, c)
				if float(span[i]) > float(EXTRA_SPAN[kind]):
					continue
				best = i
				best_gap = gap[i]
			if best >= 0:
				break
		if best < 0:
			continue   # kein Platz mehr (kleine Welt)
		var c := pool[best]
		extras.append(_make_extra(terrain, c, seed_v, kind, float(span[best]), n))
		near_n += 1 if c.distance_to(spawn) <= EXTRA_NEAR_R else 0
		far_done += 1 if c.distance_to(spawn) > far_r else 0
		for i in pool.size():
			gap[i] = minf(gap[i], pool[i].distance_to(c))

func _make_extra(terrain: HeightField, c: Vector2, seed_v: int, kind: StringName, span: float, n: int) -> Dictionary:
	var id := StringName("%s_x%d" % [kind, n])
	var site: Dictionary
	match kind:
		&"ruin":
			site = _make_ruin(terrain, c, seed_v, 100 + n, false)
		&"plateau":
			site = _make_plateau(terrain, c, seed_v + n)
		&"well_ruin":
			site = _make_well_ruin(terrain, c)
		_:
			site = _make_landmark(terrain, c, seed_v + n * 17, kind, span)
	site["id"] = id
	site["kind"] = kind
	site["fund"] = &""
	return site

## T363: neue Punkte weichen Bauten (bestehende Welten): steht ein Modul auf der Grundflaeche, entfaellt der Punkt. Gibt die IDs.
func drop_extras_under(pieces: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	var keep: Array[Dictionary] = []
	for s in extras:
		var r: float = maxf(s["size"].x, s["size"].y) * 0.5 + 3.0
		var c := Vector2(s["pos"].x, s["pos"].z)
		if pieces.any(func(p): return Vector2(p["pos"].x, p["pos"].z).distance_to(c) < r):
			out.append(s["id"])
		else:
			keep.append(s)
	extras = keep
	var keep_p: Array[Dictionary] = []   # T403: ebenso die neuen Orte (bestehende Welten: Module gehen nie verloren, der Ort weicht)
	for s in places:
		var r: float = maxf(s["size"].x, s["size"].y) * 0.5 + 3.0
		var c := Vector2(s["pos"].x, s["pos"].z)
		if pieces.any(func(p): return Vector2(p["pos"].x, p["pos"].z).distance_to(c) < r):
			out.append(s["id"])
		else:
			keep_p.append(s)
	places = keep_p
	return out

## T198: Fundstuecke anderer Segmente entfernen (Ruinen bleiben als Kulisse, Landmarken ohne Fundstueck entfallen).
func _distribute() -> void:
	if segment == "":
		return
	for s in sites:
		if s["fund"] != &"" and Funde.segment_of(s["fund"]) != segment:
			s["fund"] = &""
	for f: Dictionary in Funde.ALL:   # T190: Plaene mit fester Ruine (slot) in ihrem Segment
		if f.has("slot") and Funde.segment_of(f["id"]) == segment and int(f["slot"]) < sites.size():
			sites[int(f["slot"])]["fund"] = f["id"]
	var keep: Array[Dictionary] = []
	for s in landmarks:
		var f := Funde.poi_fund(s.get("kind", &""))
		if f != &"" and Funde.segment_of(f) == segment:
			keep.append(s)
	landmarks = keep

func _spaced(c: Vector2) -> bool:
	for s in all_sites():
		if Vector2(s["pos"].x, s["pos"].z).distance_to(c) < MIN_SPACING:
			return false
	return true

## T68: je ein Zimmermannsplan-Werkstatt-Ruine und ein Aussichtsturm. Deterministisch aus Seed; Mindestabstand MIN_SPACING zu allem
## Bisherigen, Abstand zum Spawn, ueber dem Wasser. Der Turm nimmt aus den gueltigen Kandidaten den hoechsten (weithin sichtbar).
func _generate_landmarks(terrain: HeightField, seed_v: int) -> void:
	var spawn := terrain.find_spawn()
	var half := terrain.config.size_m * 0.5 - 90.0
	for kind: StringName in [&"workshop", &"tower"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_v * 65537 + (11 if kind == &"workshop" else 23)
		var best := Vector2.ZERO
		var best_score := -INF
		var best_span := INF
		for limit: float in LANDMARK_SPANS:
			for k in 600:
				var c := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
				if c.distance_to(spawn) < GRID_SPAWN_MIN or not _spaced(c):
					continue
				var sp := _span(terrain, c)
				if sp > limit:
					continue
				var score := terrain.plan_height_at(c.x, c.y) if kind == &"tower" else -float(k)
				if score > best_score:
					best_score = score
					best = c
					best_span = sp
				if kind == &"workshop":
					break   # Werkstatt: erster gueltiger Kandidat
			if best_score > -INF:
				break
		if best_score > -INF:
			_add_landmark(terrain, best, seed_v, kind, best_span)
	_generate_plateau(terrain, seed_v)   # T159: als letzte Landmarke (Werkstatt und Turm bleiben, wo sie waren; Indizes unveraendert)
	_generate_t210(terrain, seed_v)      # T210: danach (Indizes der bisherigen bleiben)

## T210: zweite Truhe in der Werkstatt-Ruine (Steinmetz-Plan) und eine kleine Brunnen-Ruine WELL_RUIN_R m vom Start (Brunnenbauer-Plan).
## Beide sind Landmarken mit eigenem POI-Typ; _distribute laesst sie nur in dem Segment stehen, in dem ihr Plan liegt (Funde.SEGMENT).
const WELL_RUIN_R := 350.0
const WELL_RUIN_TOL := [10.0, 25.0, 45.0]   ## erlaubte Abweichung vom Abstand, schrittweise gelockert
const CHEST_OFF := Vector2(1.4, 1.1)        ## Truhe in der Werkstatt (Mitte + Versatz; Eingang nach +z, Werkbank links)
func _generate_t210(terrain: HeightField, seed_v: int) -> void:
	for s in landmarks.duplicate():
		if s.get("kind", &"") != &"workshop":
			continue
		var c := Vector2(s["pos"].x, s["pos"].z) + CHEST_OFF
		var g := terrain.plan_height_at(c.x, c.y)
		var chest := {"id": &"workshop_chest_0", "kind": &"workshop_chest", "pos": Vector3(c.x, g, c.y), "tutorial": false, "span": 0.0,
			"fund": Funde.poi_fund(&"workshop_chest"), "size": Vector2(1.0, 0.7), "entrance": s.get("entrance", c), "walls": [] as Array[Dictionary],
			"rubble": [] as Array[Dictionary]}
		var wood: Array[Dictionary] = []
		wood.append({"c": Vector3(c.x, g + 0.25, c.y), "s": Vector3(0.9, 0.5, 0.6)})          # Truhenkasten
		wood.append({"c": Vector3(c.x, g + 0.55, c.y - 0.05), "s": Vector3(0.94, 0.1, 0.66)})  # Deckel
		chest["wood"] = wood
		chest["relic"] = Vector3(c.x, g + 0.6 + RELIC_HOVER, c.y)
		landmarks.append(chest)
		break
	var spawn := terrain.find_spawn()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 210
	var a0 := rng.randf() * TAU
	for tol: float in WELL_RUIN_TOL:
		for k in 72:
			for dr: float in [0.0, -tol * 0.5, tol * 0.5, -tol, tol]:
				var c := spawn + Vector2.from_angle(a0 + float(k) / 72.0 * TAU) * (WELL_RUIN_R + dr)
				if absf(c.x) > terrain.config.size_m * 0.5 - 40.0 or absf(c.y) > terrain.config.size_m * 0.5 - 40.0:
					continue
				if not _spaced(c) or _span(terrain, c) > MAX_SPAN:
					continue
				_add_well_ruin(terrain, c)
				return

## Kleine Ruine eines alten Brunnens: niedriger Steinring (vier Mauerstuecke), zwei Mauerreste, Sockel mit dem Plan daneben.
func _add_well_ruin(terrain: HeightField, c: Vector2) -> void:
	landmarks.append(_make_well_ruin(terrain, c))

func _make_well_ruin(terrain: HeightField, c: Vector2) -> Dictionary:
	var gh := terrain.plan_height_at(c.x, c.y)
	var site := {"id": &"well_ruin_0", "kind": &"well_ruin", "pos": Vector3(c.x, gh, c.y), "tutorial": false, "span": _span(terrain, c),
		"fund": Funde.poi_fund(&"well_ruin"), "size": Vector2(5.0, 5.0), "entrance": c + Vector2(0, 2.8)}
	var walls: Array[Dictionary] = []
	for e in [[Vector2(0, -0.9), Vector2(2.0, 0.4)], [Vector2(0, 0.9), Vector2(2.0, 0.4)], [Vector2(-0.9, 0), Vector2(0.4, 1.4)], [Vector2(0.9, 0), Vector2(0.4, 1.4)]]:
		var p: Vector2 = c + e[0]
		var lo := terrain.plan_height_at(p.x, p.y) - 0.5
		walls.append({"c": Vector3(p.x, lo + 0.6, p.y), "s": Vector3(e[1].x, 1.2, e[1].y)})   # Ring bis 0,7 m ueber dem Boden
	for e in [[Vector2(-2.2, -1.6), Vector2(1.6, 0.45), 1.3], [Vector2(2.1, -1.2), Vector2(0.45, 1.4), 0.8]]:
		var p: Vector2 = c + e[0]
		var lo := terrain.plan_height_at(p.x, p.y) - 0.5
		var hi := terrain.plan_height_at(p.x, p.y) + float(e[2])
		walls.append({"c": Vector3(p.x, (lo + hi) * 0.5, p.y), "s": Vector3(e[1].x, hi - lo, e[1].y)})
	var rel := c + Vector2(1.9, 1.2)
	var pg := terrain.plan_height_at(rel.x, rel.y)
	site["walls"] = walls
	site["rubble"] = [{"c": Vector3(rel.x, pg + 0.25, rel.y), "s": Vector3(0.9, 0.7, 0.9)}] as Array[Dictionary]
	site["wood"] = [{"c": Vector3(c.x, gh + 1.0, c.y), "s": Vector3(0.12, 0.12, 2.4)}] as Array[Dictionary]   # Querbalken der alten Winde
	site["relic"] = Vector3(rel.x, pg + 0.6 + RELIC_HOVER, rel.y)
	return site

## T198: Fundstellen des Segments `seg` mit Seed `seed_v` (lokal) - fuer den Quest-Hinweis ueber die Inselgrenze. Baut Gelaende und
## Ruinen ausserhalb des Baums (laeuft im Hintergrund-Thread). {} ohne Fundstelle.
static func fund_sites_in(cfg: WorldConfig, seg: String) -> Array:
	var f := HeightField.new()
	f.generate(cfg)
	var ru := Ruins.new()
	ru.segment = seg
	ru.with_decor = false   # T426
	ru.generate(f, cfg.world_seed)
	var out := []
	for s in ru.all_sites():
		if s["fund"] != &"":
			out.append({"fund": s["fund"], "id": s["id"], "pos": s["pos"], "seg": seg})
	f.free()
	return out

## T159: Felsplateau mit dem Bernsteinherz im aeussersten Ring (Ring des Bergriesen, Creatures.beast_bands): die hoechste Stelle, deren Umgebung (6 m)
## hoechstens PLATEAU_SPAN m Hoehenunterschied hat (flach genug fuer Sockel und Steinkreis), mit Blick ueber die Welt.
const PLATEAU_SPAN := 1.6
func _generate_plateau(terrain: HeightField, seed_v: int) -> void:
	var spawn := terrain.find_spawn()
	var b := Creatures.beast_bands(terrain, spawn)
	var lo: float = b["giant"][0]
	var half := terrain.config.size_m * 0.5 - 20.0
	var step := maxf(terrain.config.size_m / 220.0, 4.0)
	var best := Vector2.INF
	var best_h := -INF
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			var c := Vector2(x, z)
			var h := terrain.plan_height_at(x, z)
			if c.distance_to(spawn) >= lo and h > best_h and terrain.above_water_at(x, z) >= 3.0 and not terrain.in_crater_area(x, z):
				var mn := h
				var mx := h
				for a in 8:
					for r in [3.0, 6.0]:
						var q: Vector2 = c + Vector2(cos(a * TAU / 8.0), sin(a * TAU / 8.0)) * r
						var hq := terrain.plan_height_at(q.x, q.y)
						mn = minf(mn, hq)
						mx = maxf(mx, hq)
				if mx - mn <= PLATEAU_SPAN and _spaced(c):
					best = c
					best_h = h
			z += step
		x += step
	if best == Vector2.INF:
		return
	landmarks.append(_make_plateau(terrain, best, seed_v))

func _make_plateau(terrain: HeightField, best: Vector2, seed_v: int) -> Dictionary:
	var gh := terrain.plan_height_at(best.x, best.y)
	var site := {"id": &"plateau_0", "kind": &"plateau", "pos": Vector3(best.x, gh, best.y), "tutorial": false, "span": PLATEAU_SPAN,
		"fund": Funde.poi_fund(&"plateau"), "size": Vector2(3.0, 3.0), "entrance": best + Vector2(0, 3.0)}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 4099 + 7
	var rubble: Array[Dictionary] = []
	for k in 9:   # Steinkreis um den Sockel
		var a := float(k) / 9.0 * TAU + rng.randf() * 0.2
		var q := best + Vector2(cos(a), sin(a)) * 2.6
		var sz := Vector3(0.45 + rng.randf() * 0.35, 0.5 + rng.randf() * 0.6, 0.45 + rng.randf() * 0.35)
		rubble.append({"c": Vector3(q.x, terrain.plan_height_at(q.x, q.y) + sz.y * 0.35, q.y), "s": sz})
	rubble.append({"c": Vector3(best.x, gh + 0.35, best.y), "s": Vector3(0.9, 0.8, 0.9)})   # Sockel
	site["walls"] = [] as Array[Dictionary]
	site["rubble"] = rubble
	site["wood"] = [] as Array[Dictionary]
	site["relic"] = Vector3(best.x, gh + 0.75 + RELIC_HOVER, best.y)
	return site

func _add_landmark(terrain: HeightField, c: Vector2, seed_v: int, kind: StringName, span: float) -> void:
	landmarks.append(_make_landmark(terrain, c, seed_v, kind, span))

func _make_landmark(terrain: HeightField, c: Vector2, seed_v: int, kind: StringName, span: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 4099 + (3 if kind == &"workshop" else 5)
	var gh := terrain.plan_height_at(c.x, c.y)
	var site := {"id": StringName("%s_0" % kind), "kind": kind, "pos": Vector3(c.x, gh, c.y), "tutorial": false, "span": span,
		"fund": Funde.poi_fund(kind)}
	var walls: Array[Dictionary] = []
	var rubble: Array[Dictionary] = []
	var wood: Array[Dictionary] = []
	var relic_xz := c
	var pedestal_h := 0.6
	if kind == &"workshop":
		site["size"] = Vector2(5.0, 4.0)
		# drei Wandreste (Rueckseite und Seiten), Eingang nach Sueden (+z)
		var segs := [[Vector2(0, -2.0), Vector2(5.0, WALL_T), 1.9], [Vector2(-2.5, 0), Vector2(WALL_T, 4.0), 1.1], [Vector2(2.5, -0.6), Vector2(WALL_T, 2.8), 0.5]]
		for sg in segs:
			var pc: Vector2 = sg[0]
			var ps: Vector2 = sg[1]
			var wx: float = c.x + pc.x
			var wz: float = c.y + pc.y
			var gmin := 1e9
			var gmax := -1e9
			for cx in [-0.5, 0.5]:
				for cz in [-0.5, 0.5]:
					var hh := terrain.plan_height_at(wx + cx * ps.x, wz + cz * ps.y)
					gmin = minf(gmin, hh)
					gmax = maxf(gmax, hh)
			var lo := gmin - 0.6
			var hi := gmax + float(sg[2])
			walls.append({"c": Vector3(wx, (lo + hi) * 0.5, wz), "s": Vector3(ps.x, hi - lo, ps.y)})
		site["entrance"] = c + Vector2(0, 2.0)
		# Werkbank-Reste: Tischplatte auf zwei Boecken, Sagebock, Brettstapel (Holz, nur Optik)
		var bx := c.x - 0.6
		var bz := c.y - 1.2
		var bg := terrain.plan_height_at(bx, bz)
		wood.append({"c": Vector3(bx, bg + 0.85, bz), "s": Vector3(2.0, 0.12, 0.9)})
		wood.append({"c": Vector3(bx - 0.8, bg + 0.4, bz), "s": Vector3(0.12, 0.8, 0.8)})
		wood.append({"c": Vector3(bx + 0.8, bg + 0.4, bz), "s": Vector3(0.12, 0.8, 0.8)})
		var sx := c.x + 1.6
		var sz2 := c.y + 0.2
		var sg2 := terrain.plan_height_at(sx, sz2)
		wood.append({"c": Vector3(sx, sg2 + 0.35, sz2), "s": Vector3(0.9, 0.1, 0.12)})
		wood.append({"c": Vector3(sx - 0.35, sg2 + 0.17, sz2), "s": Vector3(0.1, 0.34, 0.5)})
		wood.append({"c": Vector3(sx + 0.35, sg2 + 0.17, sz2), "s": Vector3(0.1, 0.34, 0.5)})
		var px := c.x + 1.2
		var pz := c.y - 1.4
		var pg := terrain.plan_height_at(px, pz)
		wood.append({"c": Vector3(px, pg + 0.1, pz), "s": Vector3(1.2, 0.2, 0.5)})
		wood.append({"c": Vector3(px, pg + 0.3, pz), "s": Vector3(1.1, 0.2, 0.45)})
		relic_xz = c + Vector2(-1.2, 0.5)
	else:
		site["size"] = Vector2(TOWER_PLATFORM, TOWER_PLATFORM)
		var half := 2.1
		var gmax_all := -1e9
		var gmin_all := 1e9
		for ix in [-1, 1]:
			for iz in [-1, 1]:
				var hh := terrain.plan_height_at(c.x + ix * half, c.y + iz * half)
				gmax_all = maxf(gmax_all, hh)
				gmin_all = minf(gmin_all, hh)
		# vier Steinpfeiler (Sockel), darauf die Holzplattform mit Gelaender; unten offen, die Karte liegt auf dem Mittelsockel
		for ix in [-1, 1]:
			for iz in [-1, 1]:
				var wx: float = c.x + ix * half
				var wz: float = c.y + iz * half
				var lo := terrain.plan_height_at(wx, wz) - 0.8
				var hi := gmax_all + TOWER_LEG_H
				walls.append({"c": Vector3(wx, (lo + hi) * 0.5, wz), "s": Vector3(1.0, hi - lo, 1.0)})
		var top := gmax_all + TOWER_LEG_H
		wood.append({"c": Vector3(c.x, top + 0.15, c.y), "s": Vector3(TOWER_PLATFORM, 0.3, TOWER_PLATFORM)})
		for k in 4:
			var a := float(k) * PI * 0.5
			var side := Vector2(cos(a), sin(a))
			var along := Vector2(-sin(a), cos(a))
			wood.append({"c": Vector3(c.x + side.x * (TOWER_PLATFORM * 0.5 - 0.1), top + 0.9, c.y + side.y * (TOWER_PLATFORM * 0.5 - 0.1)),
				"s": Vector3(0.12 if absf(side.x) > 0.5 else TOWER_PLATFORM, 0.12, 0.12 if absf(side.y) > 0.5 else TOWER_PLATFORM)})
			for e in [-1, 1]:
				var pp := c + side * (TOWER_PLATFORM * 0.5 - 0.1) + along * (float(e) * (TOWER_PLATFORM * 0.5 - 0.1))
				wood.append({"c": Vector3(pp.x, top + 0.6, pp.y), "s": Vector3(0.14, 1.2, 0.14)})
		site["entrance"] = c + Vector2(0, half + 1.0)
		pedestal_h = 0.9
		relic_xz = c
	var pgy := terrain.plan_height_at(relic_xz.x, relic_xz.y)
	for k in 6:
		var rx := c.x + (rng.randf() * 2.0 - 1.0) * (float(site["size"].x) * 0.5 + 1.5)
		var rz := c.y + (rng.randf() * 2.0 - 1.0) * (float(site["size"].y) * 0.5 + 1.5)
		var sz3 := Vector3(0.3 + rng.randf() * 0.4, 0.25 + rng.randf() * 0.2, 0.3 + rng.randf() * 0.4)
		rubble.append({"c": Vector3(rx, terrain.plan_height_at(rx, rz) + sz3.y * 0.3, rz), "s": sz3})
	rubble.append({"c": Vector3(relic_xz.x, pgy + pedestal_h * 0.5 - 0.1, relic_xz.y), "s": Vector3(1.0, pedestal_h, 1.0)})
	site["walls"] = walls
	site["rubble"] = rubble
	site["wood"] = wood
	site["relic"] = Vector3(relic_xz.x, pgy + pedestal_h - 0.1 + RELIC_HOVER, relic_xz.y)
	return site

## Hoehenspanne der Grundflaeche samt Rand (11x9 m); INF, wenn irgendwo weniger als MIN_ABOVE_WATER ueber Meer/See.
func _span(terrain: HeightField, c: Vector2) -> float:
	if terrain.in_crater_area(c.x, c.y):
		return INF   # T335: die Arena des Drachen bleibt frei von Bauten
	var lo := 1e9
	var hi := -1e9
	for iz in 5:
		for ix in 5:
			var x := c.x + (float(ix) / 4.0 - 0.5) * 11.0
			var z := c.y + (float(iz) / 4.0 - 0.5) * 9.0
			var h := terrain.plan_height_at(x, z)
			if h - terrain.water_surface_at(x, z) < MIN_ABOVE_WATER:
				return INF
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo

func _add(terrain: HeightField, c: Vector2, seed_v: int, tutorial: bool) -> void:
	sites.append(_make_ruin(terrain, c, seed_v, sites.size(), tutorial))

func _make_ruin(terrain: HeightField, c: Vector2, seed_v: int, idx: int, tutorial: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 104729 + idx * 31 + 5
	var gh := terrain.plan_height_at(c.x, c.y)
	var site := {"id": StringName("ruin_%d" % idx), "pos": Vector3(c.x, gh, c.y), "tutorial": tutorial, "span": _span(terrain, c),
		"fund": Funde.ruin_fund(idx), "kind": &"ruin"}
	var fx := 8.0
	var fz := 6.0
	if rng.randi() % 2 == 1:
		fx = 6.0
		fz = 8.0
	site["size"] = Vector2(fx, fz)
	# Mauerstuecke entlang der vier Seiten (ca. 2 m lang)
	var pieces: Array[Dictionary] = []
	for side in 4:
		var along_x := side < 2
		var length := fx if along_x else fz
		var cnt := roundi(length / 2.0)
		var off := (fz if along_x else fx) * 0.5 * (-1.0 if side % 2 == 0 else 1.0)
		for k in cnt:
			var t := -length * 0.5 + (float(k) + 0.5) * length / float(cnt)
			var pc := Vector2(t, off) if along_x else Vector2(off, t)
			var ps := Vector2(length / float(cnt), WALL_T) if along_x else Vector2(WALL_T, length / float(cnt))
			pieces.append({"side": side, "t": t, "c": pc, "s": ps})
	var ent_side := rng.randi() % 4
	var keep: Array[bool] = []
	for p in pieces:
		var is_gap: bool = p["side"] == ent_side and absf(p["t"]) <= 1.6
		keep.append(not is_gap and rng.randf() < 0.6)
	var kept := keep.count(true)
	for i in pieces.size():
		if kept >= 4:
			break
		if not keep[i] and not (pieces[i]["side"] == ent_side and absf(pieces[i]["t"]) <= 1.6):
			keep[i] = true
			kept += 1
	# Eingang: Mitte der Seite
	var side_dir := [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)][ent_side] as Vector2
	var entrance := side_dir * (fz * 0.5 if ent_side < 2 else fx * 0.5)
	var walls: Array[Dictionary] = []
	var first := true
	for i in pieces.size():
		if not keep[i]:
			continue
		var p: Dictionary = pieces[i]
		var wx: float = c.x + p["c"].x
		var wz: float = c.y + p["c"].y
		var sx: float = p["s"].x
		var sz: float = p["s"].y
		var gmin := 1e9
		var gmax := -1e9
		for cx in [-0.5, 0.5]:
			for cz in [-0.5, 0.5]:
				var hh := terrain.plan_height_at(wx + cx * sx, wz + cz * sz)
				gmin = minf(gmin, hh)
				gmax = maxf(gmax, hh)
		var u := rng.randf()
		var h := 0.3 + 2.3 * u * u
		if rng.randf() < 0.25:
			h = 0.3 + 0.2 * rng.randf()
		if first and h < 1.8:
			h = 2.4
		first = false
		var lo := gmin - 0.6
		var hi := gmax + h
		walls.append({"c": Vector3(wx, (lo + hi) * 0.5, wz), "s": Vector3(sx, hi - lo, sz)})
	site["walls"] = walls
	site["entrance"] = c + entrance
	# Truemmer (nur Optik) und Sockel mit Fundstueck
	var rubble: Array[Dictionary] = []
	for k in 9:
		var rx := c.x + (rng.randf() * 2.0 - 1.0) * (fx * 0.5 + 2.0)
		var rz := c.y + (rng.randf() * 2.0 - 1.0) * (fz * 0.5 + 2.0)
		var sz3 := Vector3(0.3 + rng.randf() * 0.4, 0.25 + rng.randf() * 0.2, 0.3 + rng.randf() * 0.4)
		var g := terrain.plan_height_at(rx, rz)
		rubble.append({"c": Vector3(rx, g + sz3.y * 0.3, rz), "s": sz3})
	var px := c.x + (rng.randf() * 2.0 - 1.0) * 0.8
	var pz := c.y + (rng.randf() * 2.0 - 1.0) * 0.6
	var pg := terrain.plan_height_at(px, pz)
	rubble.append({"c": Vector3(px, pg + 0.15, pz), "s": Vector3(1.0, 0.6, 1.0)})
	site["rubble"] = rubble
	site["relic"] = Vector3(px, pg + 0.45 + RELIC_HOVER, pz)
	return site

## T53: Mauerkronen als Abdeckung (gleiche Karte wie Builder.rain_cover_into). Ruinen haben kein Dach: innen bleibt es nass.
func rain_cover_into(img: Image, origin: Vector2, cell: float) -> void:
	var n := img.get_width()
	var ext := float(n) * cell
	for s in all_sites():
		if s["pos"].x < origin.x - 12.0 or s["pos"].x > origin.x + ext + 12.0 or s["pos"].z < origin.y - 12.0 or s["pos"].z > origin.y + ext + 12.0:
			continue
		for w: Dictionary in s["walls"]:
			var top: float = w["c"].y + w["s"].y * 0.5
			var i0 := clampi(int(floor((w["c"].x - w["s"].x * 0.5 - origin.x) / cell)), 0, n - 1)
			var i1 := clampi(int(floor((w["c"].x + w["s"].x * 0.5 - origin.x) / cell)), 0, n - 1)
			var j0 := clampi(int(floor((w["c"].z - w["s"].z * 0.5 - origin.y) / cell)), 0, n - 1)
			var j1 := clampi(int(floor((w["c"].z + w["s"].z * 0.5 - origin.y) / cell)), 0, n - 1)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					if top > img.get_pixel(i, j).r:
						img.set_pixel(i, j, Color(top, 0, 0))

## Sperrzonen fuer die Vegetation: je Ruine (Mitte x, Radius, Mitte z). Radius deckt Grundflaeche samt Truemmern (<= 7 m) plus Rand.
const AVOID_R := 8.0
## T371: Punkte, an die kein Binnensee reichen darf.
func lake_avoid() -> Array:
	return all_sites().map(func(s): return Vector2(s["pos"].x, s["pos"].z))

## T547: Zellen (Paths.CLEAR_CELL), in denen kein Tuempel liegen darf: Pfade und Kleinkram am Wegrand. Nur Inseln mit Tuempeln brauchen sie.
func pond_block(terrain: HeightField) -> Dictionary:
	if not IslandShapes.of(terrain.config).has("ponds"):
		return {}
	var out := Paths.clear_cells(paths)
	for t in trinkets:
		var c := Vector2i(floori(t["pos"].x / Paths.CLEAR_CELL), floori(t["pos"].z / Paths.CLEAR_CELL))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				out[c + Vector2i(dx, dy)] = true
	return out

func avoid_zones() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in all_sites():
		out.append(Vector3(s["pos"].x, AVOID_R, s["pos"].z))
	return out

# ---------------------------------------------------------------- Kollision

## T363: Punkte, deren Mitte hoechstens `r` m von `c` liegt (Vorauswahl fuer viele push_out-Abfragen in einem Gebiet).
func sites_near(c: Vector2, r: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in all_sites():
		if Vector2(s["pos"].x, s["pos"].z).distance_to(c) <= r:
			out.append(s)
	return out

## Wie Builder.push_out: Kreis (Radius r) gegen die Mauer-Quader; niedrige Reste (Oberkante <= Fuss + step) sind begehbar.
func push_out(p: Vector2, y: float, r: float, head: float, step: float, only: Variant = null) -> Vector2:
	for s: Dictionary in (all_sites() if only == null else only):
		if Vector2(s["pos"].x, s["pos"].z).distance_to(p) > 9.0:
			continue
		for w: Dictionary in s["walls"]:
			var lo: float = w["c"].y - w["s"].y * 0.5
			var hi: float = lo + w["s"].y
			if hi <= y + step + 0.001:
				continue
			if lo >= y + head or hi <= y + 0.1:
				continue
			var q := Vector2(p.x - w["c"].x, p.y - w["c"].z)
			var half := Vector2(w["s"].x * 0.5, w["s"].z * 0.5)
			var cl := Vector2(clampf(q.x, -half.x, half.x), clampf(q.y, -half.y, half.y))
			var d := q - cl
			if d.length() >= r:
				continue
			var t: Vector2
			if d.length() > 1e-5:
				t = cl + d.normalized() * r
			else:
				var ex := half.x - absf(q.x)
				var ez := half.y - absf(q.y)
				if ex < ez:
					t = Vector2(signf(q.x) * (half.x + r) if q.x != 0.0 else half.x + r, q.y)
				else:
					t = Vector2(q.x, signf(q.y) * (half.y + r) if q.y != 0.0 else half.y + r)
			p = Vector2(w["c"].x + t.x, w["c"].z + t.y)
	return p

# ---------------------------------------------------------------- Mesh

## Ein Mesh je Ruine (Mauern, Truemmer, Sockel), Vertexfarben fuer Steintoene, Ursprung = Ruinenmitte.
static func build_mesh(site: Dictionary) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(site["id"]))
	var origin: Vector3 = site["pos"]
	for list_name in ["walls", "rubble", "wood"]:
		for b: Dictionary in site.get(list_name, []):
			var tone := 0.27 + 0.08 * rng.randf()   # Vertexfarben sind linear: 0.3 wirkt als mittleres Grau
			var col := Color(tone, tone * 0.97, tone * 0.88)
			if list_name == "rubble":
				col = col.darkened(0.08)
			elif list_name == "wood":
				col = Color(0.22 + 0.04 * rng.randf(), 0.12, 0.05)   # T68: Holzteile (linear), dunkler als Stein, warm
			if b.get("wood", false):
				col = Color(0.22 + 0.04 * rng.randf(), 0.12, 0.05)   # T403: Holzwand der Fischerhuette / Wrack
			_add_box(verts, norms, cols, idx, b["c"] - origin, b["s"], col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## T168: `rot` dreht das Kaestchen um seine Mitte (Standard: achsparallel wie bisher) - schraeger Hals, Ohren, Geweih; es bleibt ein Kaestchen.
static func _add_box(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color, rot: Basis = Basis.IDENTITY) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3.UP, Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), 1.0],
		[Vector3.DOWN, Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), 0.6],
		[Vector3.RIGHT, Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, -h.y, -h.z), 0.85],
		[Vector3.LEFT, Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, -h.y, h.z), 0.85],
		[Vector3.BACK, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z), 0.9],
		[Vector3.FORWARD, Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z), 0.9],
	]
	for f in faces:
		var base := verts.size()
		var shade: float = f[5]
		for k in 4:
			verts.append(c + rot * (f[k + 1] as Vector3))
			norms.append(rot * (f[0] as Vector3))
			cols.append(Color(col.r * shade, col.g * shade, col.b * shade))
		# Ecken stehen von aussen gesehen im Uhrzeigersinn (Godot: Vorderseite)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

## T255: Runder Kasten fuer Figuren und Tiere. Gleiche Huelle (Mitte c, Masse s, Drehung rot) wie `_add_box`, aber Kanten und Ecken
## mit Radius r = ROUND * kleinste Halbkante gerundet (Kugelbogen in zwei Schritten zu je 22,5 Grad je Kante) und glatten Normalen.
## Die Grundhelligkeit je Richtung (oben 1,0 / Seite 0,85..0,9 / unten 0,6) folgt der Normalen, wie bisher je Flaeche.
## `round_boxes = false` liefert exakt `_add_box` (Vergleichsrender, Gegenprobe).
const ROUND := 0.6
const ROUND_STEPS := 1      ## Bogenschritte je Kante und Flaeche: 1 = 45-Grad-Fase mit glatten Normalen (108 Dreiecke je Kasten), 2 = 22,5 Grad (300)
const ROUND_MIN := 0.07     ## Kaesten mit kleinster Kante darunter (Augen, Zaehne, Ohrspitzen) bleiben eckig: unsichtbar, spart Dreiecke
## T341: Ansicht auf FormStyle.level: lesen = Stufe >= 1, setzen = Stufe 2 (true, Stand T255) bzw. 0 (false = Quader).
static var round_boxes: bool:
	get:
		return FormStyle.of(FormStyle.CREATURES) >= FormStyle.MID   # T346: Kaesten gehoeren den Tieren
	set(v):
		FormStyle.put(FormStyle.CREATURES, FormStyle.SMOOTH if v else FormStyle.BLOCKS)

static func _add_rbox(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color, rot: Basis = Basis.IDENTITY, round_k := ROUND) -> void:
	if not round_boxes or round_k <= 0.0 or minf(s.x, minf(s.y, s.z)) < ROUND_MIN:
		_add_box(verts, norms, cols, idx, c, s, col, rot)
		return
	if FormStyle.of(FormStyle.CREATURES) == FormStyle.MID:
		_add_fbox(verts, norms, cols, idx, c, s, col, rot, round_k)   # T341: gleiche Huelle, flache Facetten
		return
	_rbox_geometry(verts, norms, cols, idx, c, s, col, rot, round_k)

## Geometrie des runden Kastens (Stufe 2); ohne Blick auf die Formstufe, damit Stufe 1 sie ohne Umschalten (Threads!) nutzen kann.
static func _rbox_geometry(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color, rot: Basis, round_k: float) -> void:
	var h := s * 0.5
	var r := minf(h.x, minf(h.y, h.z)) * round_k
	var core := h - Vector3(r, r, r)
	# Stuetzstellen je Achse: Kante bei d = r (45 Grad), r*tan(22,5) und 0 (Bogenbeginn) auf beiden Seiten
	var t := tan(PI / 8.0)
	var ax := [_axis_steps(core.x, r, t), _axis_steps(core.y, r, t), _axis_steps(core.z, r, t)]
	# Flaechen: Normalenachse a, Tangentenachsen u, v (Reihenfolge so, dass die Wicklung wie in _add_box im Uhrzeigersinn von aussen liegt)
	var faces := [[1, 1.0, 0, 2], [1, -1.0, 2, 0], [0, 1.0, 2, 1], [0, -1.0, 1, 2], [2, 1.0, 1, 0], [2, -1.0, 0, 1]]
	for f in faces:
		var a: int = f[0]
		var sg: float = f[1]
		var ua: int = f[2]
		var va: int = f[3]
		var us: PackedFloat32Array = ax[ua]
		var vs: PackedFloat32Array = ax[va]
		var base := verts.size()
		for j in vs.size():
			for i in us.size():
				var p := Vector3.ZERO
				p[a] = sg * h[a]
				p[ua] = us[i]
				p[va] = vs[j]
				var inner := p.clamp(-core, core)
				var dn := (p - inner).normalized()
				var q := inner + dn * r
				verts.append(c + rot * q)
				norms.append(rot * dn)
				var shade := lerpf(0.87, 1.0, dn.y) if dn.y >= 0.0 else lerpf(0.87, 0.6, -dn.y)
				cols.append(Color(col.r * shade, col.g * shade, col.b * shade))
		var nu := us.size()
		# Wicklung wie _add_box: Kreuzprodukt der ersten Dreieckskanten zeigt nach innen (Godot: Vorderseite im Uhrzeigersinn)
		var out_n := Vector3.ZERO
		out_n[a] = sg
		var e1 := (verts[base + nu] - verts[base])
		var e2 := (verts[base + nu + 1] - verts[base])
		var flip := e1.cross(e2).dot(rot * out_n) > 0.0
		for j in vs.size() - 1:
			for i in nu - 1:
				var k0 := base + j * nu + i
				if flip:
					idx.append_array([k0, k0 + nu + 1, k0 + nu, k0, k0 + 1, k0 + nu + 1])
				else:
					idx.append_array([k0, k0 + nu, k0 + nu + 1, k0, k0 + nu + 1, k0 + 1])

## T341 (Stufe 1): gleiche Huelle und Dreiecke wie der runde Kasten (45-Grad-Fase je Kante), aber jedes Dreieck mit eigener Flaechennormale: die Fasen
## stehen als flache Facetten (Querschnitt 8 Flaechen, aus der Seite 4..5 sichtbar). Grundhelligkeit nach der Flaechennormale wie in T255, dazu
## +-6 % je Flaeche (FormStyle.face_jitter, aus der Position).
static func _add_fbox(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color, rot: Basis, round_k: float) -> void:
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var tc := PackedColorArray()
	var ti := PackedInt32Array()
	_rbox_geometry(tv, tn, tc, ti, c, s, Color.WHITE, rot, round_k)
	for t in range(0, ti.size(), 3):
		var a := tv[ti[t]]
		var b := tv[ti[t + 1]]
		var e := tv[ti[t + 2]]
		var fn := FormStyle.face_normal(a, b, e)
		if fn == Vector3.ZERO:
			continue
		var shade := lerpf(0.87, 1.0, fn.y) if fn.y >= 0.0 else lerpf(0.87, 0.6, -fn.y)
		shade *= FormStyle.face_jitter((a + b + e) / 3.0)
		var base := verts.size()
		for q in 3:
			verts.append(tv[ti[t + q]])
			norms.append(fn)
			cols.append(Color(col.r * shade, col.g * shade, col.b * shade))
		idx.append_array([base, base + 1, base + 2])

static func _axis_steps(core: float, r: float, t: float) -> PackedFloat32Array:
	if ROUND_STEPS <= 1:
		return PackedFloat32Array([-core - r, -core, core, core + r])
	return PackedFloat32Array([-core - r, -core - r * t, -core, core, core + r * t, core + r])
