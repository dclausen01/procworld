extends SceneTree

## T353 Teil 1: Abnahme Schwefel/Kohle aus Steinen, Schiesspulver, Lagerfeuer (Aufruf ueber tools/campfire_check.sh). Reine Pruefung, kein Spielcode.
## Neue Gueter werden ueber ihren Anzeigenamen in GameUi.MAT_NAMES gefunden ("Schwefel", "Kohle", "Schiesspulver", "Lagerfeuer"), das
## Lagerfeuer-Modul ueber seinen Namen in Recipes.list() ("Lagerfeuer"). So braucht die Pruefung keine geratenen ids.
## Modus "drops" (kopflos, Welt Seed 1337 Standardgroesse, Sommer): die 1000 Steinknoten mit den kleinsten Schluesseln (Gathering.keys, unabhaengig
##   von der Ladereihenfolge) je einmal ernten (Gathering.harvest_id, derselbe Aufruf wie am Ende der Ernte-Haltezeit), Gepaeck vorher leer.
##   Schwefel 6 % +-1,5, Kohle 9 % +-1,5, Stein zusammen 3000 (= 3 je Stein, gemessen am Stand c8f06a1). Das .sh startet zweimal und vergleicht
##   die Zeile "METRIC drops" (zwei Laeufe gleicher Seed identisch).
## Modus "feuer" (kopflos, --fixed-fps 60, Welt Seed 1337 "klein", Nacht 23 Uhr, damit Lampen leuchten):
##   - Schiesspulver im Tab-Fenster (Bereich Verarbeiten, Knoepfe CraftBtn_*) aus 1 Schwefel + 1 Kohle, 40 m vom naechsten Feuer: genau -1/-1/+1.
##   - Lagerfeuer: Gepaeck 3 Holz + 1 Schiesspulver (ist "Lagerfeuer" ein Gut, wird es vorher im Tab-Fenster hergestellt), Builder.place des Moduls
##     "Lagerfeuer" auf ebenem Boden ohne Unterbau: gesetzt, liegt auf dem Gelaende (+-0,3 m), Holz/Pulver verbraucht.
##   - Licht/Waerme wie der Kamin: Recipes-Eintraege "light.range" und "warms" gleich denen des Kamins; brennend ein sichtbares OmniLight3D
##     im Umkreis von 2 m, Builder.warmth_at 1 m daneben > 0.
##   - Regen 60 s (Weather.force rain) ab dem Setzen: brennt danach weiter.
##   - Brenndauer: Spielzeit bis das Licht weg ist, Engine.time_scale 20 (Bild = 1/3 s): 600 s +-10 s. Danach kein Modul mehr an der Stelle,
##     kein sichtbares Licht im Umkreis von 3 m, keine Waerme.
## Offen (nicht geraten): Aschehaufen (nur INFO: Knoten im Umkreis von 1,5 m nach dem Erloeschen), Bildzeit +5 %, Koop (Lagerfeuer hub-autoritativ).

const STONES := 1000
const SULFUR_P := 12.0   # T469 (vorher 6)
const COAL_P := 16.0     # T469 (vorher 9)
const TOL_P := 2.5   # T469: nur 1000 Steine (Streuung ~1 %); die 10 000-Stein-Pruefung (+-1 %) steht in explosive_arrow_check
const STONE_SUM_OLD := 3000   ## 1000 Steine x 3 (Gathering.YIELD am Stand c8f06a1)
const BURN_S := 600.0
const BURN_TOL := 10.0

var fails := 0
var w: Node
var b: Builder
var inv: Inventory

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_s(s: float) -> float:
	var t := 0.0
	while t < s - 1e-6:
		await process_frame
		t += root.get_process_delta_time()
	return t

## Gut nach Anzeigenamen (GameUi.MAT_NAMES), &"" = gibt es nicht.
static func mat(name: String) -> StringName:
	for k in GameUi.MAT_NAMES:
		if str(GameUi.MAT_NAMES[k]).to_lower() == name.to_lower():
			return k
	return &""

## Modul-Rezept nach Namen, {} = gibt es nicht.
static func module(name: String) -> Dictionary:
	for r: Dictionary in Recipes.list():
		if str(r.get("name", "")).to_lower() == name.to_lower():
			return r
	return {}

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "feuer"
	if mode == "drops":
		await drops()
	else:
		await fire(mode == "attrappe")
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func make_world(cli: PackedStringArray) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = cli
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.creatures.set_process(false)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.player.set_physics_process(false)
	b = w.builder
	inv = w.inventory
	inv.base_cap = -1
	return true

# ------------------------------------------------------------------ Drops

func drops() -> void:
	if not await make_world(PackedStringArray(["--seed", "1337"])):
		return
	var g: Gathering = w.gathering
	g.set_process(false)
	g.season_day = 4.5   # Sommer: kein Eiskristall vom Fels
	var ids := []
	for id in g.kinds.size():
		if g.kinds[id] == &"stone" and g.is_ready(id):
			ids.append(id)
	ids.sort_custom(func(a: int, c: int) -> bool: return g.keys[a] < g.keys[c])
	check("Ausgangslage: mindestens %d Steinknoten geladen" % STONES, ids.size() >= STONES, "%d" % ids.size())
	ids = ids.slice(0, STONES)
	var sulfur := mat("Schwefel")
	var coal := mat("Kohle")
	check("Gut 'Schwefel' vorhanden (Anzeigename)", sulfur != &"", str(sulfur))
	check("Gut 'Kohle' vorhanden (Anzeigename)", coal != &"", str(coal))
	var stone_sum := 0
	var n_s := 0
	var n_c := 0
	var other := {}
	var trace := PackedInt32Array()
	for id: int in ids:
		inv.items = {}
		g.harvest_id(id)
		for m in inv.items:
			var v := int(inv.items[m])
			if v <= 0:
				continue
			if m == &"stone":
				stone_sum += v
			elif sulfur != &"" and m == sulfur:
				n_s += 1
				trace.append(id * 2)
			elif coal != &"" and m == coal:
				n_c += 1
				trace.append(id * 2 + 1)
			else:
				other[m] = int(other.get(m, 0)) + v
	var ps := 100.0 * n_s / STONES
	var pc := 100.0 * n_c / STONES
	print("METRIC drops seed 1337: %d Steine, Stein %d, Schwefel %d (%.1f %%), Kohle %d (%.1f %%), sonst %s, Spur %d" % [ids.size(), stone_sum, n_s, ps, n_c, pc, other, hash(trace)])
	check("Schwefel %.0f %% +-%.1f" % [SULFUR_P, TOL_P], sulfur != &"" and absf(ps - SULFUR_P) <= TOL_P, "%.1f %%" % ps)
	check("Kohle %.0f %% +-%.1f" % [COAL_P, TOL_P], coal != &"" and absf(pc - COAL_P) <= TOL_P, "%.1f %%" % pc)
	check("Steinertrag unveraendert (%d)" % STONE_SUM_OLD, stone_sum == STONE_SUM_OLD, "%d" % stone_sum)

# ------------------------------------------------------------------ Schiesspulver und Lagerfeuer

func flat_site(from: Vector2, avoid := Vector2.INF) -> Vector2:
	var f: HeightField = w.terrain
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			if avoid != Vector2.INF and p.distance_to(avoid) < 30.0:
				continue
			var h: float = f.height_at(p.x, p.y)
			var ok: bool = h > f.water_level + 1.5
			for gx in [-6.0, 0.0, 6.0]:
				for gz in [-6.0, 0.0, 6.0]:
					if absf(f.height_at(p.x + gx, p.y + gz) - h) > 0.4:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
		r += 6.0
	return from

## Im Tab-Fenster den ersten freien Verarbeiten-Knopf (CraftBtn_*) druecken; gibt die Gepaeck-Aenderung oder {} (kein freier Knopf).
func craft_any() -> Dictionary:
	var ui: GameUi = w.ui
	if not ui.panel_open:
		ui.open_panel()
	ui._refresh(true)
	await frames(2)
	var before := inv.items.duplicate()
	var pressed := ""
	for c in ui._inv_box.find_children("CraftBtn_*", "Button", true, false):
		if not (c as Button).disabled:
			pressed = String(c.name)
			(c as Button).pressed.emit()
			break
	await frames(2)
	ui.close_panel()
	await frames(1)
	var delta := {}
	for k in inv.items.keys() + before.keys():
		var dv := inv.count(k) - int(before.get(k, 0))
		if dv != 0:
			delta[k] = dv
	if pressed != "":
		print("INFO Knopf %s -> %s" % [pressed, delta])
	return delta

func lights_near(p: Vector3, r: float) -> Array:
	var out := []
	var stack: Array = [w]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is OmniLight3D and (n as OmniLight3D).is_visible_in_tree() and (n as OmniLight3D).light_energy > 0.0 and (n as OmniLight3D).global_position.distance_to(p) <= r:
			out.append(n)
		stack.append_array(n.get_children())
	return out

## attrappe = Selbsttest der Pruefung: der Kamin steht fuer das Lagerfeuer, Stein fuer das Pulver (brennt nie aus: Brenndauer muss rot sein).
func fire(dummy := false) -> void:
	if not await make_world(PackedStringArray(["--seed", "1337", "--world", "klein"])):
		return
	w.time_of_day.hour = 23.0
	await frames(3)
	print("INFO Bildlaenge %.4f s (erwartet 1/60 durch --fixed-fps 60)" % root.get_process_delta_time())
	var sulfur := mat("Schwefel")
	var coal := mat("Kohle")
	var powder := mat("Schiesspulver")
	check("Gut 'Schiesspulver' vorhanden (Anzeigename)", powder != &"", str(powder))
	var site := flat_site(w.terrain.find_spawn())
	w.player.place_at(site.x + 40.0, site.y + 40.0)
	await frames(2)
	if sulfur != &"" and coal != &"" and powder != &"":
		inv.items = {sulfur: 1, coal: 1}
		var d := await craft_any()
		check("Schiesspulver ueberall (40 m vom Feuer): 1 Schwefel + 1 Kohle -> 1 Schiesspulver", d == {sulfur: -1, coal: -1, powder: 1}, str(d))
	else:
		check("Schiesspulver ueberall: 1 Schwefel + 1 Kohle -> 1 Schiesspulver", false, "Gueter fehlen (Schwefel '%s', Kohle '%s', Schiesspulver '%s')" % [sulfur, coal, powder])
	var r := module("Lagerfeuer")
	if dummy:
		r = Recipes.find(Builder.FLUE_ID)
		powder = &"stone"
		print("INFO Selbsttest: Kamin statt Lagerfeuer, Stein statt Schiesspulver")
	check("Modul 'Lagerfeuer' in den Rezepten", not r.is_empty(), str(r.get("id", "-")))
	if r.is_empty() or powder == &"":
		return
	var fp := Recipes.find(Builder.FLUE_ID)
	check("Lagerfeuer leuchtet wie der Kamin (light.range gleich)", r.has("light") and is_equal_approx(float(r["light"]["range"]), float(fp["light"]["range"])), str(r.get("light", {}).get("range", "-")))
	check("Lagerfeuer waermt wie der Kamin (warms gleich)", r.get("warms", {}) == fp["warms"], "%s / %s" % [r.get("warms", "-"), fp["warms"]])
	b.funde[&"zimmermannsplan"] = true
	inv.items = {&"wood": 3, powder: 1} if not dummy else {&"wood": 3, powder: 6}
	var item := mat("Lagerfeuer")
	if item != &"":
		var d2 := await craft_any()
		check("Lagerfeuer herstellen: 3 Holz + 1 Schiesspulver -> 1 Lagerfeuer", d2 == {&"wood": -3, powder: -1, item: 1}, str(d2))
	w.player.place_at(site.x + 4.0, site.y + 4.0)
	await frames(2)
	var at := Vector3(site.x, w.terrain.height_at(site.x, site.y), site.y)
	var lights0 := lights_near(at, 3.0).size()
	var u := b.place(r["id"], at, 0)
	var pc: Dictionary = b.piece_by_uid(u) if u > 0 else {}
	print("METRIC lagerfeuer gesetzt: uid %d, Meldung '%s', Lage %s, Gelaende %.2f, Gepaeck %s, Licht vorher %d" % [u, b.message, pc.get("pos", "-"), at.y, inv.items, lights0])
	check("Lagerfeuer als Modul gesetzt (ebener Boden, kein Unterbau)", u > 0, b.message)
	if u <= 0:
		return
	check("Lagerfeuer liegt auf dem Gelaende (+-0,3 m)", absf(float(pc["pos"].y) - at.y) <= 0.3, "%.2f" % (float(pc["pos"].y) - at.y))
	check("Holz und Schiesspulver verbraucht", (dummy or inv.count(&"wood") == 0) and inv.count(powder) == 0 and (item == &"" or inv.count(item) == 0), str(inv.items))
	await frames(2)
	var lit0 := lights_near(at, 2.0).size()
	var warm0: float = b.warmth_at(at + Vector3(1.0, 0.0, 0.0))
	check("brennt: Licht im Umkreis von 2 m, Waerme 1 m daneben", lit0 > 0 and warm0 > 0.0, "Lichter %d, Waerme %.2f" % [lit0, warm0])
	# Regen 60 s
	w.weather.force(&"rain")
	var t := await wait_s(60.0)
	var lit_rain := lights_near(at, 2.0).size()
	print("METRIC regen 60 s: Regen %.2f, Lichter %d, Modul da %s" % [float(w.weather.rain), lit_rain, not b.piece_by_uid(u).is_empty()])
	check("Regen 60 s loescht nicht", lit_rain > 0 and not b.piece_by_uid(u).is_empty(), "Lichter %d" % lit_rain)
	w.weather.force(&"clear")
	# Brenndauer, Zeit gerafft
	Engine.time_scale = 20.0
	while t < BURN_S + 90.0:
		await process_frame
		t += root.get_process_delta_time()
		if lights_near(at, 2.0).is_empty():
			break
	Engine.time_scale = 1.0
	await frames(3)
	var gone := b.piece_by_uid(u).is_empty()
	var lit_end := lights_near(at, 3.0).size()
	var warm_end: float = b.warmth_at(at + Vector3(1.0, 0.0, 0.0))
	var ash := []
	var stack: Array = [w]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree() and (n as MeshInstance3D).global_position.distance_to(at) < 1.5:
			ash.append(String(n.get_parent().name) + "/" + String(n.name))
		stack.append_array(n.get_children())
	print("METRIC brenndauer: Licht aus nach %.1f s, Modul weg %s, Lichter 3 m %d, Waerme %.2f; INFO Knoten an der Stelle (Asche?) %s" % [t, gone, lit_end, warm_end, ash])
	check("brennt 10 min +-10 s", absf(t - BURN_S) <= BURN_TOL, "%.1f s" % t)
	check("danach kein Modul, kein Licht, keine Waerme", gone and lit_end == 0 and warm_end == 0.0, "Modul weg %s, Lichter %d, Waerme %.2f" % [gone, lit_end, warm_end])
