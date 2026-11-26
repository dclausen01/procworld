extends SceneTree

## T178: Rehe am Wasser. Kopflauf ohne Szene (Seed 1337, kleine Welt): Hoehenfeld, Ruinen, Vegetation, Wildtiere. Die 10 Rehe mit dem kuerzesten Weg zum Wasser.
## 300 s Spielzeit in 0,1-s-Schritten; reihum wird jedes Reh alle 60 s aufgescheucht: der Spieler steht 8 m von ihm auf der Landseite, es flieht zum Wasser
## (Lauf "zum See"); Gegenprobe: der Spieler steht auf der Wasserseite (Lauf "vom See weg").
## Gemessen mit EIGENEN Hilfen (laeuft unveraendert auch gegen den alten Stand, siehe deer_check.sh): je Reh die laengste Zeit untaetig (bewegt < 2 cm je
## Schritt) innerhalb 10 m der Uferlinie, mittlerer Uferabstand der letzten 60 s, groesste Entfernung vom ersten Revier. Dazu Flucht: Ausloesung bei 12 m,
## Strecke 1 s nach einem Pfeiltreffer.
## Ausgabe: METRIC-Zeilen; CHECKs nur fuer das, was jeder Stand erfuellen muss. Den Vergleich alt/neu macht deer_check.sh.
const WATER_MARGIN := 0.8
var f: HeightField
var wl: Wildlife

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)

## Uferabstand: Ringe zu 1 m bis max_r; Wasser = weniger als WATER_MARGIN ueber dem Wasser (wie Wildlife).
func shore(x: float, z: float, max_r := 80.0) -> float:
	if f.above_water_at(x, z) < WATER_MARGIN:
		return 0.0
	var r := 1.0
	while r <= max_r:
		var n := maxi(12, int(r * 1.2))
		for k in n:
			var a := TAU * k / n
			if f.above_water_at(x + cos(a) * r, z + sin(a) * r) < WATER_MARGIN:
				return r
		r += 1.0 if r < 20.0 else 2.0
	return max_r + 1.0

## Richtung (xz, Einheitsvektor) zum naechsten Wasser.
func water_dir(x: float, z: float) -> Vector2:
	for r in range(2, 120, 2):
		var best := Vector2.ZERO
		for k in 32:
			var d := Vector2.from_angle(TAU * k / 32.0)
			if f.above_water_at(x + d.x * r, z + d.y * r) < WATER_MARGIN:
				best += d
		if best != Vector2.ZERO:
			return best.normalized()
	return Vector2.RIGHT

func build() -> void:
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"klein")
	cfg.world_seed = 1337
	f = HeightField.new()
	f.generate(cfg)
	var ru := Ruins.new()
	ru.generate(f, 1337)
	var veg := Vegetation.new()
	veg.avoid = ru.avoid_zones()
	veg.build(f)
	wl = Wildlife.new()
	wl.setup(f, veg, null, ru)
	wl.generate(1337)
	root.add_child(veg)
	root.add_child(wl)
	wl.set_process(false)

## Ein Lauf: toward_water = der Spieler steht auf der Landseite (Flucht zum Wasser) oder auf der Wasserseite.
func run(label: String, toward_water: bool) -> Dictionary:
	build()
	var deer := []
	for i in wl.animals.size():
		if wl.animals[i]["sp"] == &"deer":
			var p: Vector3 = wl.animals[i]["pos"]
			deer.append([shore(p.x, p.z), i])
	deer.sort()
	var pick: Array = deer.slice(0, 10).map(func(e): return e[1])
	var start := {}
	var still := {}
	var worst := {}
	var hist := {}   ## Fenster der letzten 20 s (200 Proben): [Position, Uferabstand]
	var shore_sum := {}
	var shore_n := {}
	var drift := {}
	var near_t := {}   ## Zeit innerhalb 10 m vom Ufer
	for i in pick:
		var p: Vector3 = wl.animals[i]["pos"]
		start[i] = Vector2(p.x, p.z)
		still[i] = 0.0
		worst[i] = 0.0
		hist[i] = []
		shore_sum[i] = 0.0
		shore_n[i] = 0
		drift[i] = 0.0
		near_t[i] = 0.0
	var dt := 0.1
	var steps := 3000
	for s in steps:
		var tsec := s * dt
		var slot := int(tsec / 6.0) % pick.size()
		var player := Vector3(INF, 0, INF)
		if fmod(tsec, 6.0) < 1.0:   # die erste Sekunde jedes 6-s-Fensters: der Spieler steht 8 m neben dem Reh dieses Fensters
			var a: Dictionary = wl.animals[pick[slot]]
			var ap: Vector3 = a["pos"]
			var wd := water_dir(ap.x, ap.z)
			var side := -wd if toward_water else wd   # Landseite: Flucht zum Wasser
			player = Vector3(ap.x + side.x * 8.0, ap.y, ap.z + side.y * 8.0)
		var before := {}
		for i in pick:
			before[i] = wl.animals[i]["pos"]
		wl.advance(dt, player)
		for i in pick:
			var p: Vector3 = wl.animals[i]["pos"]
			# untaetig am Ufer: die letzten 20 s ganz innerhalb 10 m der Uferlinie und dabei keine 1,5 m von der Stelle gekommen (Stehen, Kreisen, Pendeln)
			var sd := shore(p.x, p.z, 12.0)
			if sd <= 10.0:
				near_t[i] += dt
			var h: Array = hist[i]
			h.append([Vector2(p.x, p.z), sd])
			if h.size() > 200:
				h.pop_front()
			if h.size() == 200:
				var all_near := true
				var spread := 0.0
				for e in h:
					if e[1] > 10.0:
						all_near = false
						break
					spread = maxf(spread, (e[0] as Vector2).distance_to(h[0][0]))
				if all_near and spread < 1.5:
					still[i] += dt
					worst[i] = maxf(worst[i], still[i] + 20.0)
				else:
					still[i] = 0.0
			if s % 10 == 0 and tsec >= 240.0:
				shore_sum[i] += shore(p.x, p.z)
				shore_n[i] += 1
			drift[i] = maxf(drift[i], Vector2(p.x, p.z).distance_to(start[i]))
	var stuck := 0
	var worst_all := 0.0
	var mean := 0.0
	var dmax := 0.0
	for i in pick:
		if worst[i] > 20.0:
			stuck += 1
		worst_all = maxf(worst_all, worst[i])
		mean += shore_sum[i] / maxf(shore_n[i], 1)
		dmax = maxf(dmax, drift[i])
	mean /= pick.size()
	var near_share := 0.0
	for i in pick:
		near_share += near_t[i] / (steps * dt)
	near_share /= pick.size()
	print("METRIC lauf %s: Rehe %d, laenger als 20 s untaetig in 10 m vom Ufer (Fenster 20 s, < 1,5 m bewegt): %d (laengste %.1f s), Zeitanteil innerhalb 10 m vom Ufer %.0f %%, mittlerer Uferabstand (letzte 60 s) %.1f m, groesste Entfernung vom ersten Ort %.1f m" % [label, pick.size(), stuck, worst_all, near_share * 100.0, mean, dmax])
	var res := {"stuck": stuck, "worst": worst_all, "mean": mean, "drift": dmax, "near": near_share}
	wl.queue_free()
	return res

func _initialize() -> void:
	await process_frame
	var to_sea := run("zum See", true)
	await process_frame
	var away := run("vom See weg", false)
	print("RESULT stuck=%d mean=%.2f drift=%.1f away_stuck=%d away_mean=%.2f near=%.3f" % [to_sea["stuck"], to_sea["mean"], to_sea["drift"], away["stuck"], away["mean"], to_sea["near"]])
	# Flucht: Ausloesung bei 12 m, Strecke 1 s nach einem Pfeiltreffer (wie T152/T153)
	build()
	var di := -1
	for i in wl.animals.size():
		if wl.animals[i]["sp"] == &"deer" and shore(wl.animals[i]["pos"].x, wl.animals[i]["pos"].z) > 30.0:
			di = i
			break
	var a: Dictionary = wl.animals[di]
	var ap: Vector3 = a["pos"]
	wl.advance(0.1, Vector3(ap.x + 12.0, ap.y, ap.z))
	var trig: bool = a["state"] == &"flee"
	for k in 100:
		wl.advance(0.1, Vector3(INF, 0, INF))
	var p0: Vector3 = a["pos"]
	wl.scare(di, Vector3(p0.x + 3.0, p0.y, p0.z))
	for k in 10:
		wl.advance(0.1, Vector3(INF, 0, INF))
	var fled := Vector2(a["pos"].x - p0.x, a["pos"].z - p0.z).length()
	print("METRIC flucht: Spieler bei 12 m -> Flucht %s; Pfeiltreffer -> %.1f m in 1 s" % [str(trig), fled])
	print("RESULT2 trig=%s fled=%.2f" % [str(trig), fled])
	check("Flucht ausgeloest bei 12 m", trig, "")
	# Strecke nach dem Pfeiltreffer: der Vergleich mit dem alten Stand (unveraendert) steht in deer_check.sh; 9,3 m misst bow_check (T152)
	quit(0)
