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
	# Ursache: je Reh Uferabstand der Reviermitte am Anfang und am Ende, der Endposition
	var rows := []
	for i in pick:
		var h0: Vector2 = start[i]
		var h1: Vector2 = wl.animals[i]["home"]
		var pe: Vector3 = wl.animals[i]["pos"]
		rows.append("%.0f>%.0f/%.0f" % [shore(h0.x, h0.y), shore(h1.x, h1.y), shore(pe.x, pe.z)])
	print("METRIC lauf %s je Reh (Reviermitte Ufer anfangs > Reviermitte Ufer am Ende / Endposition Ufer, m): %s" % [label, " ".join(rows)])
	var res := {"stuck": stuck, "worst": worst_all, "mean": mean, "drift": dmax, "near": near_share}
	wl.queue_free()
	return res

## T178 Nachtrag: der echte Fall - 300 s ohne Spieler in der Naehe (er steht 500 m entfernt still). Mittlerer Uferabstand der 10 Rehe alle 10 s;
## Drift = groesste Abweichung vom Startwert; Rehe, deren letzte 120 s vollstaendig innerhalb 10 m der Uferlinie liegen.
func run_idle() -> Dictionary:
	build()
	var deer := []
	for i in wl.animals.size():
		if wl.animals[i]["sp"] == &"deer":
			var p: Vector3 = wl.animals[i]["pos"]
			deer.append([shore(p.x, p.z), i])
	deer.sort()
	var pick: Array = deer.slice(0, 10).map(func(e): return e[1])
	var c := Vector2.ZERO
	for i in pick:
		c += Vector2(wl.animals[i]["pos"].x, wl.animals[i]["pos"].z)
	c /= pick.size()
	var player := Vector3(c.x + 500.0, 0, c.y)
	var series := []
	var last_far := {}   ## Zeitpunkt, an dem das Reh zuletzt weiter als 10 m vom Ufer war
	for i in pick:
		last_far[i] = 0.0
	var dt := 0.1
	for s in 3001:
		var tsec := s * dt
		if s % 100 == 0:
			var m := 0.0
			for i in pick:
				var p: Vector3 = wl.animals[i]["pos"]
				m += shore(p.x, p.z)
			series.append(m / pick.size())
		for i in pick:
			var p: Vector3 = wl.animals[i]["pos"]
			if shore(p.x, p.z, 12.0) > 10.0:
				last_far[i] = tsec
		if s < 3000:
			wl.advance(dt, player)
	var swing := 0.0   ## groesster Ausschlag eines Einzelwerts vom Start
	for v in series:
		swing = maxf(swing, absf(v - series[0]))
	var first := 0.0   ## Mittel der ersten Minute (Proben 0..60 s) und der letzten Minute (240..300 s)
	var last := 0.0
	for k in 7:
		first += series[k] / 7.0
		last += series[series.size() - 1 - k] / 7.0
	var drift := last - first
	var stuck := 0
	var homes := []
	for i in pick:
		if 300.0 - last_far[i] >= 120.0:
			stuck += 1
		var h: Vector2 = wl.animals[i]["home"]
		homes.append("%.0f" % shore(h.x, h.y))
	var every := []
	for k in series.size():
		every.append("%.1f" % series[k])
	print("METRIC lauf ohne Spieler (300 s, Spieler 500 m entfernt, steht): mittlerer Uferabstand alle 10 s %s m" % " ".join(every))
	print("METRIC lauf ohne Spieler: Drift (Mittel letzte Minute minus erste Minute) %+.1f m, groesster Einzelausschlag vom Start %.1f m; Rehe mit den letzten 120 s ganz in 10 m vom Ufer: %d; Reviermitte je Reh vom Ufer (m): %s" % [drift, swing, stuck, " ".join(homes)])
	var res := {"drift": drift, "delta": swing, "stuck": stuck, "start": first, "end": last}
	wl.queue_free()
	return res

func _initialize() -> void:
	await process_frame
	var idle := run_idle()
	print("RESULT3 drift=%.2f swing=%.2f stuck=%d start=%.2f end=%.2f" % [idle["drift"], idle["delta"], idle["stuck"], idle["start"], idle["end"]])
	await process_frame
	var to_sea := run("zum See", true)
	await process_frame
	var away := run("vom See weg", false)
	print("RESULT stuck=%d mean=%.2f drift=%.1f away_stuck=%d away_mean=%.2f near=%.3f" % [to_sea["stuck"], to_sea["mean"], to_sea["drift"], away["stuck"], away["mean"], to_sea["near"]])
	# Flucht: Ausloesung bei 12 m, Strecke 1 s nach einem Pfeiltreffer (wie T152/T153)
	build()
	# festes Reh an festem Ort (erster Gitterpunkt im Lebensraum mit > 30 m Uferabstand, Suche vom Ursprung): in beiden Staenden dasselbe Tier am selben Ort
	# (die Reviere der ufernahen Rehe ruecken seit dem Nachtrag landeinwaerts, der Listenindex zeigt dann auf ein anderes Tier)
	var di := -1
	for i in wl.animals.size():
		if wl.animals[i]["sp"] == &"deer":
			di = i
			break
	var spot := Vector2.INF
	for r in range(0, 400, 10):
		for k in 16:
			var q := Vector2.from_angle(TAU * k / 16.0) * r
			if wl.habitat(q.x, q.y) and shore(q.x, q.y) > 30.0:
				spot = q
				break
		if spot != Vector2.INF:
			break
	var a: Dictionary = wl.animals[di]
	a["pos"] = Vector3(spot.x, f.height_at(spot.x, spot.y), spot.y)
	a["home"] = spot
	a["state"] = &"idle"
	a["t"] = 3.0
	(a["rng"] as RandomNumberGenerator).seed = 178   # fester Wuerfel (sonst je nach Herkunftszelle verschiedene Laufziele vor dem Treffer)
	(a["rng"] as RandomNumberGenerator).state = 178
	print("INFO Fluchtprobe: Reh %d bei (%.0f, %.0f)" % [di, spot.x, spot.y])
	var ap: Vector3 = a["pos"]
	wl.advance(0.1, Vector3(ap.x + 12.0, ap.y, ap.z))
	var trig: bool = a["state"] == &"flee"
	for k in 100:
		wl.advance(0.1, Vector3(INF, 0, INF))
	# vor dem Treffer zurueck an den festen Ort, stehend (das Umherlaufen hat T178 geaendert, die Flucht selbst nicht; so misst der Vergleich nur die Flucht)
	a["pos"] = Vector3(spot.x, f.height_at(spot.x, spot.y), spot.y)
	a["state"] = &"idle"
	a["t"] = 100.0
	a["acc"] = 0.0
	a["yaw"] = 0.0
	a["facing"] = 0.0   # Blickrichtung fest (die Flucht dreht mit begrenzter Rate aus ihr heraus)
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
