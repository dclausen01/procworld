extends SceneTree

## T355: Pony am Hang. Aufruf ueber tools/pony_slope_check.sh. Echte Welt (E ueber den Vermittler, Tasten ueber Input.parse_input_event,
## Physikschritte der Welt); fuer die Hanglagen bekommen Spieler und Ponys ein kuenstliches Hoehenfeld (Baeume/Bauten dort aus).
## Teil A Hang 50 voraus / 25 seitlich, B Pony steht selbst auf 45 Grad, C Sackgasse vor senkrechter Wand, D Anstupsen zu Fuss,
## E 200 Zufallslagen im Klippengelaende, F 200 steile Stellen im echten Gelaende, G normaler Hang unveraendert.
## Nutzt nur, was es auch vor T355 gab: dieselbe Datei ist die Gegenprobe.

class Field extends HeightField:
	var f: Callable
	func plan_height_at(x: float, z: float) -> float:   # T560: Rechenhoehe und gezeichneter Boden sind im Kunstgelaende dasselbe
		return height_at(x, z)
	func height_at(x: float, z: float) -> float:
		return f.call(x, z)
	func water_surface_at(_x: float, _z: float) -> float:
		return -1000.0
	func above_water_at(x: float, z: float) -> float:
		return height_at(x, z) + 1000.0
	func ice_at(_x: float, _z: float) -> float:
		return -INF

const T25 := 0.46631
const T40 := 0.8391
const T45 := 1.0
const T50 := 1.19175

var fails := 0
var w: Node
var p: PlayerController
var po: Ponies
var field: Field

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func slope(x: float, z: float) -> float:
	var t: HeightField = p.terrain
	var gx := (t.height_at(x + 1.0, z) - t.height_at(x - 1.0, z)) * 0.5
	var gz := (t.height_at(x, z + 1.0) - t.height_at(x, z - 1.0)) * 0.5
	return Vector2(gx, gz).length()

func deg(s: float) -> float:
	return rad_to_deg(atan(s))

func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: int) -> void:
	key(code, true)
	await process_frame
	key(code, false)
	await process_frame

func physics(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame
	await process_frame

## Pony 0 an (x, z), Reiter sitzt darauf, Blick `yaw`.
func seat(x: float, z: float, yaw: float) -> void:
	if p.riding_pony >= 0:
		w._end_ride()
	var pony: Dictionary = po.list[0]
	pony.erase("slide")
	pony["pos"] = Vector3(x, p.terrain.height_at(x, z), z)
	pony["trust"] = 0.9
	pony["tame"] = true
	pony["feeds"] = 5
	pony["rideable"] = true
	pony["state"] = &"calm"
	pony["rider"] = 0
	p.position = pony["pos"]
	p.yaw = yaw
	p.pitch = 0.0
	w.pony_interact.close_menu()
	w._ride_request(0)
	p.ride_heading = yaw

func flat_pos() -> Vector2:
	return Vector2(p.position.x, p.position.z)

func use_field(f: Callable) -> void:
	field.f = f
	p.terrain = field
	po.terrain = field
	p.vegetation = null
	p.builder = null
	p.ruins = null
	po.vegetation = null
	po.builder = null
	po.ruins = null

# ------------------------------------------------------------------ A bis D (echte Tasten, echte Physik)

func part_a() -> void:
	# Blick nach -z: vor z = -3 steigt es mit 50 Grad, quer dazu (x) 25 Grad Seitenhang
	use_field(func(x: float, z: float) -> float: return 20.0 + T25 * clampf(x, -30.0, 30.0) + T50 * clampf(-3.0 - z, 0.0, 12.0))
	seat(0.0, 0.0, 0.0)
	p.set_physics_process(true)
	key(KEY_W, true)
	await physics(1.5)   # bis an den Fuss
	var a := flat_pos()
	var smax := 0.0
	for i in 120:
		await physics_frame
		smax = maxf(smax, slope(p.position.x, p.position.z))
	key(KEY_W, false)
	var d := flat_pos().distance_to(a)
	print("METRIC A hang50_voraus: Weg in 2 s nach Anstossen %.2f m, groesste Neigung unter dem Pony %.1f Grad, im Sattel %s" % [d, deg(smax), str(p.riding_pony == 0)])
	check("A vorwaerts zu steil, seitlich begehbar: Pony gleitet weiter (>= 1,5 m in 2 s), bleibt im Sattel, nie ueber 35 Grad", d >= 1.5 and p.riding_pony == 0 and deg(smax) <= 35.05, "%.2f m, %.1f Grad" % [d, deg(smax)])

func part_b() -> void:
	# 45-Grad-Hang von z = -6 (oben) bis z = 4 (unten, danach eben)
	use_field(func(_x: float, z: float) -> float: return 20.0 + T45 * clampf(4.0 - z, 0.0, 10.0))
	var res := []
	var worst := 99.0
	var up_worst := -99.0
	for c in [["W bergauf", KEY_W, 0.0], ["W quer", KEY_W, PI * 0.5], ["W bergab", KEY_W, PI], ["S", KEY_S, 0.0]]:
		seat(0.0, 0.0, c[2])
		p.set_physics_process(true)
		var a := flat_pos()
		var h0 := p.position.y
		var top := h0
		key(c[1], true)
		for i in 180:
			await physics_frame
			top = maxf(top, p.position.y)
		key(c[1], false)
		var d := flat_pos().distance_to(a)
		worst = minf(worst, d)
		up_worst = maxf(up_worst, top - h0)
		res.append("%s %.2f m -> %.0f Grad" % [c[0], d, deg(slope(p.position.x, p.position.z))])
	print("METRIC B pony_steht_auf_45_grad: %s; hoechster Gewinn an Hoehe %.2f m" % [", ".join(res), up_worst])
	check("B Pony auf 45 Grad: mit jeder Taste kommt man weg (>= 1,5 m in 3 s), ohne Hoehe zu gewinnen", worst >= 1.5 and up_worst <= 0.05, "%.2f m, +%.2f m" % [worst, up_worst])

## Sackgasse: Gang |x| < 1,2 m, Waende links, rechts und voraus (z < -1,2) senkrecht (8 m), offen nur nach hinten.
func niche(x: float, z: float) -> float:
	return 28.0 if absf(x) > 1.2 or z < -1.2 else 20.0

func part_c() -> void:
	use_field(niche)
	var spots := []
	var info := []
	var first_at := Vector3.ZERO
	for run in 2:
		seat(first_at.x, first_at.z, 0.0)
		p.set_physics_process(true)
		if run == 0:
			key(KEY_W, true)
			await physics(1.5)
			key(KEY_W, false)
		await physics(0.2)   # zweiter Versuch: genau am selben Punkt
		var pony_at: Vector3 = po.list[0]["pos"]
		first_at = pony_at
		await tap(KEY_E)
		await physics(0.5)
		var sp := flat_pos()
		spots.append(sp)
		info.append("%s Neigung %.0f Grad, %.2f m vom Pony, Hoehe %.1f, Pony bewegt %.2f m" % [str(sp.snappedf(0.01)), deg(slope(sp.x, sp.y)), Vector2(pony_at.x, pony_at.z).distance_to(sp), p.position.y, (po.list[0]["pos"] as Vector3).distance_to(pony_at)])
		var ok: bool = "Zu steil" in str(w.ui._flash) and p.riding_pony < 0 and deg(slope(sp.x, sp.y)) <= 40.0 and Vector2(pony_at.x, pony_at.z).distance_to(sp) <= 3.0 and absf(p.position.y - 20.0) < 0.1 and (po.list[0]["pos"] as Vector3).distance_to(pony_at) < 0.2
		check("C%d Sackgasse: E steigt ab, Stelle <= 40 Grad in <= 3 m, auf dem Boden des Gangs, Pony bleibt, Meldung" % (run + 1), ok, info[-1] + ", '%s'" % w.ui._flash)
	check("C zweiter Versuch fuehrt zur selben Stelle", spots[0].distance_to(spots[1]) < 0.05, "%.3f m" % spots[0].distance_to(spots[1]))

func part_d() -> void:
	use_field(func(_x: float, z: float) -> float: return 20.0 + T45 * clampf(4.0 - z, 0.0, 10.0))
	# echter Weg: im Sattel (ein Reitschritt), mit E absteigen, dann zu Fuss anstupsen
	seat(0.0, 0.5, 0.0)
	p.set_physics_process(true)
	await physics(0.2)
	p.set_physics_process(false)
	await tap(KEY_E)
	var pony: Dictionary = po.list[0]
	# Spieler 2 m seitlich, schaut das Pony an
	p.position = Vector3(2.0, field.height_at(2.0, 0.5), 0.5)
	p.yaw = atan2(2.0, 0.0)   # Blick nach -x
	p.rotation.y = p.yaw
	p.set_physics_process(false)
	await process_frame
	await process_frame
	var a := Vector2(pony["pos"].x, pony["pos"].z)
	var hint: String = w.interact.hint
	await tap(KEY_E)
	for i in 180:
		await process_frame
	var b := Vector2(pony["pos"].x, pony["pos"].z)
	var menu: bool = w.pony_interact.menu_open
	w.pony_interact.close_menu()
	print("METRIC D anstupsen: Hinweis '%s', Pony %.2f m bergab bewegt, Neigung dort %.1f Grad, Auswahl offen %s" % [hint, b.distance_to(a), deg(slope(b.x, b.y)), str(menu)])
	check("D E am Pony auf Steilhang: rutscht bergab bis zu begehbarem Grund (<= 5 m, <= 35 Grad)", b.distance_to(a) > 0.5 and b.distance_to(a) <= 5.05 and deg(slope(b.x, b.y)) <= 35.05 and field.height_at(b.x, b.y) < field.height_at(a.x, a.y), "%.2f m, %.1f Grad" % [b.distance_to(a), deg(slope(b.x, b.y))])

# ------------------------------------------------------------------ E/F Zufallslagen

## Klippengelaende: Terrassen mit fast senkrechten Stufen, dazu Rippen und Mulden.
func cliffs(x: float, z: float) -> float:
	var n: float = noise.get_noise_2d(x, z) * 14.0 + noise.get_noise_2d(x * 3.1 + 71.0, z * 3.1) * 3.0
	var step := floorf(n / 3.0) * 3.0
	var k := clampf((n - step) / 3.0 * 4.0 - 3.0, 0.0, 1.0)
	return 40.0 + lerpf(step + (n - step) * 0.25, step + 3.0, k)

var noise := FastNoiseLite.new()

## Unabhaengig vom Spielcode: gibt es in 3 m ueberhaupt eine begehbare Stelle (<= 40 Grad, trocken, ohne Baum, Hoehenunterschied <= 3 m)?
func spot_exists(x: float, z: float) -> bool:
	var h0 := p.terrain.height_at(x, z)
	for i in range(-30, 31):
		for j in range(-30, 31):
			var q := Vector2(x + i * 0.1, z + j * 0.1)
			if Vector2(i, j).length() > 29.0 or slope(q.x, q.y) > T40 - 0.01:
				continue
			var ok := absf(p.terrain.height_at(q.x, q.y) - h0) <= 2.9 and p.terrain.water_surface_at(q.x, q.y) - p.terrain.height_at(q.x, q.y) <= 0.5
			for k in range(1, 5):
				var m := Vector2(x, z).lerp(q, k / 4.0)
				ok = ok and absf(p.terrain.height_at(m.x, m.y) - h0) <= 2.9
			if ok and p.vegetation != null and p.vegetation.push_out(q, PlayerController.BODY_RADIUS).distance_to(q) > 0.01:
				ok = false
			if ok:
				return true
	return false

## Zu Fuss nach dem Absteigen: kommt man in einer der 8 Richtungen >= 1,5 m weit?
func foot_mobile() -> bool:
	var at := p.position
	for k in 8:
		p.position = at
		p.velocity = Vector3.ZERO
		p.on_ground = true
		p.yaw = k / 8.0 * TAU
		for i in 120:
			p.step(1.0 / 60.0, Vector2(0, 1), false, false)
			if flat_pos().distance_to(Vector2(at.x, at.z)) >= 1.5:
				return true
	return false

## Kann man sich aus der Lage wegbewegen (>= 1,5 m)? Tasten wie ein Spieler: W, W mit Lenken links/rechts, S. Schritte ueber PlayerController.step.
func mobile(x: float, z: float, yaw: float) -> bool:
	for c in [[Vector2(0, 1), 3.0], [Vector2(1, 1), 3.0], [Vector2(-1, 1), 3.0], [Vector2(0, -1), 2.0]]:
		seat(x, z, yaw)
		for i in int(float(c[1]) * 60.0):
			p.step(1.0 / 60.0, c[0], false, false)
			if flat_pos().distance_to(Vector2(x, z)) >= 1.5:
				return true
	return false

func sweep(name: String, poses: Array) -> void:
	p.set_physics_process(false)
	var immobile := 0
	var bad_dismount := 0
	var stuck := 0
	var far := 0.0
	var example := ""
	var none := 0
	var foot_stuck := 0
	var left_behind := 0   # Pony bleibt in einer Tasche: kommt wenigstens der Spieler weg?
	for q: Array in poses:
		var m := mobile(q[0], q[1], q[2])
		seat(q[0], q[1], q[2])
		await tap(KEY_E)
		var sp := flat_pos()
		var dist := sp.distance_to(Vector2(q[0], q[1]))
		var off := p.riding_pony < 0 and dist <= 3.01
		var good := off and slope(sp.x, sp.y) <= T40 + 1e-3
		if off and not good and not spot_exists(q[0], q[1]):
			none += 1   # grosser Steilhang: in 3 m gibt es nichts - dann zaehlt, ob man zu Fuss wegkommt
			good = foot_mobile()
			foot_stuck += 0 if good else 1
		far = maxf(far, dist)
		immobile += 0 if m else 1
		if not m and not foot_mobile():
			left_behind += 1
		if not m and OS.has_environment("SLOPE_DEBUG"):
			print("METRIC debug unbeweglich %s x %.2f z %.2f Blick %.2f Neigung %.1f" % [name, q[0], q[1], q[2], deg(slope(q[0], q[1]))])
		bad_dismount += 0 if good else 1
		if not m and not good:
			stuck += 1
			example = "x %.1f z %.1f Blick %.2f, Neigung %.0f Grad" % [q[0], q[1], q[2], deg(slope(q[0], q[1]))]
	print("METRIC %s %d Lagen: unbeweglich %d, Absteigen gescheitert %d (ohne begehbare Stelle in 3 m: %d, davon zu Fuss fest %d), festgefahren (beides) %d, weitester Abstieg %.2f m %s" % [name, poses.size(), immobile, bad_dismount, none, foot_stuck, stuck, far, example])
	check("%s: 0 festgefahrene Lagen" % name, stuck == 0 and poses.size() == 200, "%d von %d" % [stuck, poses.size()])
	check("%s: Absteigen geht immer: begehbare Stelle (<= 40 Grad, <= 3 m), und wo es dort keine gibt, kommt man zu Fuss weg" % name, bad_dismount == 0, "%d gescheitert" % bad_dismount)
	check("%s: wo das Pony nicht 1,5 m weit kommt, kommt der Spieler nach dem Absteigen zu Fuss weg" % name, left_behind == 0, "%d Lagen mit unbeweglichem Pony, davon Spieler fest %d" % [immobile, left_behind])

func part_e() -> void:
	noise.seed = 355
	noise.frequency = 0.03
	use_field(cliffs)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3551
	var poses := []
	var steep := 0
	while poses.size() < 200:
		var x := rng.randf_range(-150.0, 150.0)
		var z := rng.randf_range(-150.0, 150.0)
		# jede zweite Lage direkt auf zu steilem Grund (dorthin kommt das Pony von selbst oder durch Wegschieben)
		var want := poses.size() % 2 == 0
		if (slope(x, z) > Player_max()) != want:
			continue
		steep += 1 if want else 0
		poses.append([x, z, rng.randf_range(-PI, PI)])
	print("INFO E Klippengelaende: %d der 200 Lagen stehen auf mehr als 35 Grad" % steep)
	await sweep("E Klippen", poses)

func Player_max() -> float:
	return PlayerController.PONY_MAX_SLOPE

## Echtes Gelaende (Welt wie geladen, mit Baeumen): 200 trockene Stellen ab 33 Grad.
func part_f(real: HeightField, veg: Vegetation, bld: Builder, ru: Ruins) -> void:
	p.terrain = real
	po.terrain = real
	p.vegetation = veg
	p.builder = bld
	p.ruins = ru
	var rng := RandomNumberGenerator.new()
	rng.seed = 3552
	var half := real.config.size_m * 0.5 - 40.0
	var poses := []
	var tries := 0
	while poses.size() < 200 and tries < 400000:
		tries += 1
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if real.above_water_at(x, z) < 1.0 or slope(x, z) < 0.65:
			continue
		poses.append([x, z, rng.randf_range(-PI, PI)])
	await sweep("F echtes Gelaende", poses)

# ------------------------------------------------------------------ G normaler Hang

func part_g() -> void:
	var out := []
	var ok := true
	for g in [0.0, 20.0, 34.0, 37.0]:
		var t := tan(deg_to_rad(g))
		use_field(func(_x: float, z: float) -> float: return 20.0 + t * clampf(-3.0 - z, 0.0, 400.0))
		p.set_physics_process(false)
		seat(0.0, -10.0 if g <= 35.0 else 0.0, 0.0)
		for i in 60:
			p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		var a := flat_pos()
		var smax := 0.0
		for i in 120:
			p.step(1.0 / 60.0, Vector2(0, 1), false, false)
			smax = maxf(smax, slope(p.position.x, p.position.z))
		var v := flat_pos().distance_to(a) / 2.0
		out.append("%.0f Grad: %.2f m/s, groesste Neigung %.1f" % [g, v, deg(smax)])
		if g <= 35.0:
			ok = ok and absf(v - 7.0) <= 0.35
		else:
			ok = ok and deg(smax) <= 35.05 and p.position.z > -4.1   # 37 Grad bleibt gesperrt (Steigung ueber 1 m gemittelt: Sperre knapp hinter dem Hangfuss)
	print("METRIC G bergauf: %s" % " | ".join(out))
	check("G bergauf unveraendert: 0/20/34 Grad 7,0 m/s +-5 %, 37 Grad wird nicht betreten", ok, "")

func _initialize() -> void:
	ToolGuard.watch(self, 800.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	po = w.ponies
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	var real: HeightField = p.terrain
	var veg: Vegetation = p.vegetation
	var bld: Builder = p.builder
	var ru: Ruins = p.ruins
	field = Field.new()
	await part_a()
	await part_b()
	await part_c()
	await part_d()
	await part_g()
	await part_e()
	await part_f(real, veg, bld, ru)
	p.set_physics_process(false)
	field.free()
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)
