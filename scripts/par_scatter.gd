class_name ParScatter
extends RefCounted

## T88: Zeilenweise Streuung (Jitter-Raster) auf mehreren Kernen mit BITGLEICHEM Ergebnis wie die sequentielle Version.
## Godots RandomNumberGenerator ist ein PCG32: jede Ziehung schaltet den Zustand um genau einen LCG-Schritt weiter (randf/randf_range zwei,
## randi/randi_range einen). Weil jede Rasterzelle immer gleich viele Schritte braucht, laesst sich der Startzustand jedes Zeilenbands per
## Sprungformel (affine Abbildung, Potenzierung durch Quadrieren) berechnen. Jedes Band schreibt in eigene Ergebnisse; zusammengefuegt wird in
## Bandreihenfolge. Sicherung: der Endzustand jedes Bands muss dem berechneten Startzustand des naechsten entsprechen; sonst (z. B. eine
## Ziehung mit Zufallswert 0 braucht nur einen Schritt) laeuft alles sequentiell wie vorher.

const MULT := 6364136223846793005
const INC := 2885390081777926815   ## Godots Standardfolge: (1442695040888963407 << 1) | 1
const BANDS := 8

static var enabled := true         ## false: sequentiell (Vergleich/Test)
static var fallbacks := 0          ## Zaehler der Sicherheits-Rueckfaelle (Test: muss 0 bleiben)
static var last_parallel := false

## Zustand nach k Schritten.
static func jump(state: int, k: int) -> int:
	var a := MULT
	var c := INC
	var ra := 1
	var rc := 0
	var d := k
	while d > 0:
		if d & 1:
			rc = a * rc + c
			ra = ra * a
		c = (a + 1) * c
		a = a * a
		d >>= 1
	return ra * state + rc

## Streut `rows` Zeilen zu je `cols` Zellen mit `steps_per_cell` RNG-Schritten je Zelle.
## body(rng, j0, j1, out): verarbeitet die Zeilen j0..j1-1 mit dem uebergebenen Generator und haengt an die Listen in `out` an.
## Gibt die Ergebnisse je Band (Array[Dictionary], in Reihenfolge) zurueck; `rng` steht danach auf dem Zustand nach allen Zeilen.
static func run(rng: RandomNumberGenerator, rows: int, cols: int, steps_per_cell: int, body: Callable) -> Array:
	var state0 := rng.state
	var total_steps := rows * cols * steps_per_cell
	var end_state := jump(state0, total_steps)
	if enabled and rows >= BANDS * 2:
		var bounds: Array[int] = []
		for b in BANDS + 1:
			bounds.append(rows * b / BANDS)
		var starts: Array[int] = []
		for b in BANDS:
			starts.append(jump(state0, bounds[b] * cols * steps_per_cell))
		var outs: Array = []
		var ends: Array[int] = []
		for b in BANDS:
			outs.append({})
			ends.append(0)
		var task := func(b: int) -> void:
			var r := RandomNumberGenerator.new()
			r.state = starts[b]
			body.call(r, bounds[b], bounds[b + 1], outs[b])
			ends[b] = r.state
		var gid := WorkerThreadPool.add_group_task(task, BANDS, BgJobs.group_threads(), true, "ParScatter")
		WorkerThreadPool.wait_for_group_task_completion(gid)
		var ok := true
		for b in BANDS:
			var expect: int = starts[b + 1] if b + 1 < BANDS else end_state
			if ends[b] != expect:
				ok = false
		if ok:
			last_parallel = true
			rng.state = end_state
			return outs
		fallbacks += 1
	last_parallel = false
	var out := {}
	rng.state = state0
	body.call(rng, 0, rows, out)
	return [out]
