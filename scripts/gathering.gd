class_name Gathering
extends Node
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## Ernte: Taste E erntet den nächsten bereiten Knoten in Reichweite. Der Knoten
## verschwindet und wächst nach RESPAWN_S wieder. Die Zeit läuft nur über
## advance(dt), damit Tests sie simulieren können (deterministisch, kein Zufall).

signal harvested(id: int, kind: StringName, amount: int, pos: Vector3)
## T76: aktuelle Jahreszeit (season_day, von der Welt gesetzt). Sie entscheidet, ob ein geernteter Knoten zusaetzlich einen saisonalen Stoff abwirft.
var season_day := Seasons.START_OFFSET
const RESIN_EVERY := 10        ## jeder 10. Baum (nach stabilem Schluessel-Hash, T93) ist ein Harzbaum (nur Fruehling)
const MUSHROOM_EVERY := 6      ## jeder 6. Busch ist ein Pilzplatz (Sommer und Herbst)
const ICE_MIN_H := 80.0        ## Fels ab dieser Hoehe traegt Eiskristalle (nur Winter)
signal inventory_full(kind: StringName)   ## T69: Grundlimit erreicht, Ernte abgelehnt

const REACH := 3.0
const RESPAWN_S := 90.0
const GRID_CELL := 8.0
## Menge pro Knoten laut docs/building.md.
const YIELD := {&"wood": 3, &"stone": 3, &"fiber": 2}

## UI offen: Taste E erntet nicht.
var blocked := false
var vegetation: Vegetation
var inventory: Inventory
var player: Node3D
## Blickstrahl-Quelle (T54-Nachtrag): mit Kamera erntet E das Objekt unter dem Kreuz (Aim), ohne Kamera wie frueher das naechste in Reichweite.
var camera: Camera3D
## T59: Werkzeug in der Hand und zeitliches Ernten. Mit `timed` startet E einen Hieb-Vorgang (Dauer je Werkzeug), die Ernte folgt am Ende;
## Wegsehen vom Ziel bricht ab. Ohne `timed` (Tests, API) erntet E sofort wie vorher.
var hand: HandTool
var timed := false
var _work := {}
const BACK_S := 0.3               ## T63-Nachtrag: so lange laeuft der Fortschritt nach Abbruch sichtbar zurueck
const WOBBLE_HZ := 9.0
const WOBBLE_AMP := {&"wood": 0.025, &"stone": 0.0, &"fiber": 0.07}   ## rad bei Fortschritt 1 (Felsen: Zittern ueber die Hoehe, siehe `wobble_angle`)
var _back_from := 0.0             ## Fortschritt beim Abbruch, laeuft in BACK_S auf 0
var _back_t := 0.0
var wobble_angle := 0.0           ## aktueller Ausschlag des Zielobjekts (rad), 0 in Ruhe
var _wob_t := 0.0
## Optional (T38): E gehoert einer Tuer in Reichweite; dann erntet Gathering nicht, egal in welcher Reihenfolge die Knoten E bekommen.
var builder: Builder
var clock := 0.0
## Knoten: Art, Position, Index in der jeweiligen Vegetationsliste.
var kinds: Array[StringName] = []
var positions := PackedVector3Array()
var indices := PackedInt32Array()
var regrow_at := PackedFloat64Array()  # 0 = bereit
## T93: stabiler Schluessel je Knoten (Art + Position auf 1/32 m), unabhaengig von der Reihenfolge der Erzeugung und davon, welche Kacheln gerade
## geladen sind. Spielstaende speichern Nachwachs-Zustaende unter diesem Schluessel; die Knoten-ID bleibt ein reiner Laufzeit-Handle.
var keys := PackedInt64Array()
var _key_id := {}                      ## Schluessel -> Knoten-ID (nur geladene Knoten)
var _parked := {}                      ## Schluessel -> absolute Nachwachszeit (clock) fuer Knoten, die gerade nicht geladen sind
var _grid := {}
var _pending: Array[int] = []

var _free_ids: Array[int] = []

## T174: Segmentwechsel: alle Ernteknoten des alten Segments vergessen (die Vegetation wird danach frei gegeben, setup() bindet die neue an).
func clear_world() -> void:
	kinds.clear()
	positions = PackedVector3Array()
	indices = PackedInt32Array()
	regrow_at = PackedFloat64Array()
	keys = PackedInt64Array()
	_key_id.clear()
	_parked.clear()
	_grid.clear()
	_pending.clear()
	_free_ids.clear()
	_work.clear()
	vegetation = null

func setup(veg: Vegetation, inv: Inventory) -> void:
	vegetation = veg
	inventory = inv
	if veg.tiled:   # T93: Knoten entstehen und verschwinden mit den Kacheln
		veg.tile_loaded.connect(_on_tile_loaded)
		veg.tile_unloaded.connect(_on_tile_unloaded)
		for t: Dictionary in veg._by_idx.values():
			_on_tile_loaded(t)
		return
	for k in veg.tree_xf.size():
		_add(&"wood", veg.tree_xf[k].origin, k)
	for k in veg.rock_xf.size():
		_add(&"stone", veg.rock_xf[k].origin, k)
	for k in veg.bush_xf.size():
		_add(&"fiber", veg.bush_xf[k].origin, k)

const KIND_CODE := {&"wood": 1, &"stone": 2, &"fiber": 3}
const KEY_Q := 32.0
const KEY_OFF := 1 << 21

## Stabiler Schluessel: Art (2 Bit) | x (22 Bit) | z (22 Bit), Position auf 1/32 m. Gleiche Welt -> gleiche Schluessel, egal wie erzeugt.
static func make_key(kind: StringName, pos: Vector3) -> int:
	var qx := roundi(pos.x * KEY_Q) + KEY_OFF
	var qz := roundi(pos.z * KEY_Q) + KEY_OFF
	return (int(KIND_CODE.get(kind, 0)) << 44) | (qx << 22) | qz

func key_of(id: int) -> int:
	return keys[id]

## Laufzeit-ID zu einem Schluessel, -1 wenn der Knoten nicht geladen ist.
func id_of_key(key: int) -> int:
	return int(_key_id.get(key, -1))

## Wurf 0..2^31 aus dem Schluessel (Zusatzstoffe: jeder N-te Knoten, aber unabhaengig von Ladereihenfolge).
static func key_roll(key: int) -> int:
	var h := key * 2654435761
	h = (h ^ (h >> 29)) * 1274126177
	h = h ^ (h >> 32)
	return h & 0x7fffffff

func bonus_roll(id: int) -> int:
	return key_roll(keys[id])

func _add(kind: StringName, pos: Vector3, idx: int) -> int:
	var key := make_key(kind, pos)
	while _key_id.has(key):   # zwei Knoten derselben Art in einer 1/32-m-Zelle: deterministisch weiterzaehlen
		key += 1
	var id: int
	if not _free_ids.is_empty():   # T93: freigewordene Laufzeit-ID (entladene Kachel) wiederverwenden
		id = _free_ids.pop_back()
		keys[id] = key
		kinds[id] = kind
		positions[id] = pos
		indices[id] = idx
		regrow_at[id] = 0.0
	else:
		id = kinds.size()
		keys.append(key)
		kinds.append(kind)
		positions.append(pos)
		indices.append(idx)
		regrow_at.append(0.0)
	_key_id[key] = id
	var gk := Vector2i(floori(pos.x / GRID_CELL), floori(pos.z / GRID_CELL))
	if not _grid.has(gk):
		_grid[gk] = PackedInt32Array()
	_grid[gk].append(id)
	return id

## T93: Kachel geladen: Knoten anlegen; geparkter Nachwachs-Zustand (Spielstand oder frueher entladen) wird wieder angewendet.
func _on_tile_loaded(tile: Dictionary) -> void:
	var gids := PackedInt32Array()
	for kind in [&"wood", &"stone", &"fiber"]:
		var xf: Array = tile["xf"][kind]
		for k in xf.size():
			var id := _add(kind, xf[k].origin, (int(tile["idx"]) << Vegetation.TILE_SHIFT) | k)
			gids.append(id)
			var parked: float = _parked.get(keys[id], 0.0)
			if parked > 0.0:
				_parked.erase(keys[id])
				if parked > clock:
					regrow_at[id] = parked
					_pending.append(id)
					vegetation.set_node_active(kind, indices[id], false)
			elif _parked.has(keys[id]):
				_parked.erase(keys[id])
	tile["gids"] = gids

## T93: Kachel entladen: Knoten entfernen, laufender Nachwuchs wird unter dem Schluessel geparkt.
func _on_tile_unloaded(tile: Dictionary) -> void:
	for id: int in tile["gids"]:
		if kinds[id] == &"":
			continue
		if regrow_at[id] > 0.0:
			_parked[keys[id]] = regrow_at[id]
			regrow_at[id] = 0.0
			_pending.erase(id)
		_key_id.erase(keys[id])
		var gk := Vector2i(floori(positions[id].x / GRID_CELL), floori(positions[id].z / GRID_CELL))
		if _grid.has(gk):
			var arr: PackedInt32Array = _grid[gk]
			var at := arr.find(id)
			if at >= 0:
				arr.remove_at(at)
			if arr.is_empty():
				_grid.erase(gk)
			else:
				_grid[gk] = arr
		kinds[id] = &""
		keys[id] = 0
		_free_ids.append(id)

## Nächster bereiter Knoten innerhalb REACH (horizontal), sonst -1.
func nearest_ready(p: Vector3) -> int:
	var cx := floori(p.x / GRID_CELL)
	var cz := floori(p.z / GRID_CELL)
	var best := -1
	var best_d := REACH * REACH
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not _grid.has(key):
				continue
			for id: int in _grid[key]:
				if regrow_at[id] > 0.0:
					continue
				var o := positions[id]
				var d := Vector2(o.x - p.x, o.z - p.z).length_squared()
				if d <= best_d:
					best_d = d
					best = id
	return best

## Bereiter Knoten unter dem Kreuz: {id, t}; id = -1, wenn der Strahl keinen trifft oder er weiter als Aim.REACH entfernt ist.
func aimed(origin: Vector3, dir: Vector3) -> Dictionary:
	var best := -1
	var best_t := Aim.REACH
	var cx := floori(origin.x / GRID_CELL)
	var cz := floori(origin.z / GRID_CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not _grid.has(key):
				continue
			for id: int in _grid[key]:
				if regrow_at[id] > 0.0:
					continue
				var body: Dictionary = Aim.BODY[kinds[id]]
				var r := Aim.ray_segment(origin, dir, positions[id], body["h"])
				if r["dist"] <= body["r"] and r["t"] <= best_t:
					best_t = r["t"]
					best = id
	return {"id": best, "t": best_t if best >= 0 else 1e9}

## T76: Zusatzstoff, den Knoten `id` jetzt zusaetzlich abwirft (&"" = keiner). Harz: Baeume jeder RESIN_EVERY-ten ID im Fruehling; Pilz: Buesche jeder
## MUSHROOM_EVERY-ten ID im Herbst; Eiskristall: Fels ab ICE_MIN_H im Winter. (Honig kommt vom Bienenkorb, Builder.)
func bonus_for(id: int) -> StringName:
	match kinds[id]:
		&"wood":
			if bonus_roll(id) % RESIN_EVERY == 0 and Seasons.available(&"resin", season_day):
				return &"resin"
		&"fiber":
			if bonus_roll(id) % MUSHROOM_EVERY == 0 and Seasons.available(&"mushroom", season_day):
				return &"mushroom"
		&"stone":
			if positions[id].y >= ICE_MIN_H and Seasons.available(&"ice", season_day):
				return &"ice"
	return &""

var _pine_harvests := {}   ## T303: Ernten je Kiefer (Knoten-ID), jede dritte gibt Harz

## T511: Passt der Ertrag nicht mehr ins Gepaeck? Es zaehlt, was der Knoten wirklich gibt: Bambus steht als Baum in der Welt, gibt aber kein Holz.
func _no_room(id: int) -> bool:
	var kind := kinds[id]
	if not inventory.is_full(kind):
		return false
	if kind != &"wood" or vegetation == null or not vegetation.species_mode():
		return true
	return int(TreeSpecies.info(vegetation.species_of(indices[id]))["wood"]) > 0

## T302/T303: Ertrag einer Ernte. Holz je Baumart (TreeSpecies: Eiche 4, Birke 2 + 1 Faser, Palme 2 + Kokosnuss, Bambus 3 Bambus ...),
## alte Welten und Stein/Faser wie vorher (YIELD).
func _give_yield(id: int, kind: StringName) -> void:
	if kind != &"wood" or vegetation == null or not vegetation.species_mode():
		inventory.add(kind, YIELD[kind])
		harvested.emit(id, kind, YIELD[kind], positions[id])
		return
	var sp := vegetation.species_of(indices[id])
	var info := TreeSpecies.info(sp)
	if int(info["wood"]) > 0:
		inventory.add(&"wood", int(info["wood"]))
		harvested.emit(id, &"wood", int(info["wood"]), positions[id])
	var extra: Dictionary = info["extra"]
	for m: StringName in extra:
		inventory.add(m, int(extra[m]))
		harvested.emit(id, m, int(extra[m]), positions[id])
	if sp == TreeSpecies.KIEFER:
		_pine_harvests[id] = int(_pine_harvests.get(id, 0)) + 1
		if int(_pine_harvests[id]) % TreeSpecies.PINE_RESIN_EVERY == 0:
			inventory.add(&"resin", 1)
			harvested.emit(id, &"resin", 1, positions[id])

## T353: Schwefel (SULFUR_PM Promille) und Kohle (COAL_PM) zusaetzlich aus Steinen, unabhaengig von Jahreszeit und Eiskristall. Wurf aus dem
## Knotenschluessel mit eigenem Salz (deterministisch, unabhaengig von der Ladereihenfolge und vom Harz-/Pilzwurf); der Steinertrag bleibt YIELD.
const SULFUR_PM := 120    ## T469: 12 % (vorher 6 %, T353)
const COAL_PM := 160      ## T469: 16 % (vorher 9 %)
const MINERAL_SALT := 0x5ca1ab1e
const SULFUR_VOLCANO := 3     ## T320: auf der Vulkaninsel dreimal so viel Schwefel
## T320: Ortsgebundenes waechst erst nach 2 Spieltagen nach (Spieltag = 60 min Spielzeit).
const ISLAND_RESPAWN_S := 2.0 * 3600.0

func _island() -> StringName:
	if vegetation == null or vegetation.terrain == null or vegetation.terrain.config == null:
		return &"heimat"
	return vegetation.terrain.config.island_type

func respawn_of(id: int) -> float:
	if kinds[id] == &"wood" and vegetation != null and vegetation.species_mode() and vegetation.species_of(indices[id]) == TreeSpecies.BAMBUS:
		return ISLAND_RESPAWN_S
	return RESPAWN_S

func mineral_for(id: int) -> StringName:
	if kinds[id] != &"stone":
		return &""
	var r := key_roll(keys[id] ^ MINERAL_SALT) % 1000
	var sulfur := SULFUR_PM * (SULFUR_VOLCANO if _island() == &"vulkan" else 1)   # T320
	if r < sulfur:
		return &"sulfur"
	if r < sulfur + COAL_PM:
		return &"coal"
	return &""

func _give_bonus(id: int) -> void:
	for b: StringName in [bonus_for(id), mineral_for(id)]:
		if b != &"":
			inventory.add(b, 1)
			harvested.emit(id, b, 1, positions[id])

## Erntet den Knoten `id` (bereit vorausgesetzt). Gibt die ID oder -1.
func harvest_id(id: int) -> int:
	if id < 0 or regrow_at[id] > 0.0:
		return -1
	var kind := kinds[id]
	if _no_room(id):
		inventory_full.emit(kind)   # T69: Limit erreicht, der Knoten bleibt stehen
		return -1
	_give_yield(id, kind)
	regrow_at[id] = clock + respawn_of(id)
	_pending.append(id)
	vegetation.set_node_active(kind, indices[id], false)
	_give_bonus(id)
	return id

## Erntet am Ort p. Gibt die Knoten-ID zurück oder -1, wenn nichts in Reichweite ist.
func harvest(p: Vector3) -> int:
	var id := nearest_ready(p)
	if id < 0:
		return -1
	var kind := kinds[id]
	if _no_room(id):
		inventory_full.emit(kind)
		return -1
	_give_yield(id, kind)
	regrow_at[id] = clock + respawn_of(id)
	_pending.append(id)
	vegetation.set_node_active(kind, indices[id], false)
	_give_bonus(id)
	return id

func is_ready(id: int) -> bool:
	return regrow_at[id] <= 0.0

## Stellt nachwachsende Knoten aus einem Spielstand wieder her: {id: Restzeit in s}. Alle anderen sind bereit.
func restore(remaining: Dictionary) -> void:
	for id in kinds.size():
		if regrow_at[id] > 0.0 and kinds[id] != &"":
			regrow_at[id] = 0.0
			vegetation.set_node_active(kinds[id], indices[id], true)
	_pending.clear()
	for id: int in remaining:
		if id < 0 or id >= kinds.size():
			continue
		regrow_at[id] = clock + maxf(float(remaining[id]), 0.001)
		_pending.append(id)
		vegetation.set_node_active(kinds[id], indices[id], false)

## T93: Nachwachs-Zustaende fuer den Spielstand: [[Schluessel, Restzeit s], ...], geladene und (T93.2) gerade entladene Knoten.
func regrow_state() -> Array:
	var out := []
	for id in regrow_at.size():
		if regrow_at[id] > 0.0:
			out.append([keys[id], regrow_at[id] - clock])
	for key in _parked:
		if float(_parked[key]) > clock:
			out.append([key, float(_parked[key]) - clock])
	return out

## T93: wie restore(), aber nach Schluessel: {Schluessel: Restzeit}. Schluessel ohne geladenen Knoten werden vorgemerkt und beim Laden der Kachel angewendet.
func restore_keys(remaining: Dictionary) -> void:
	var by_id := {}
	_parked.clear()
	for key: int in remaining:
		var id := id_of_key(key)
		if id >= 0:
			by_id[id] = remaining[key]
		else:
			_parked[key] = clock + maxf(float(remaining[key]), 0.001)
	restore(by_id)

## Lässt die simulierte Zeit laufen und lässt fällige Knoten nachwachsen.
func advance(dt: float) -> void:
	clock += dt
	var still: Array[int] = []
	for id in _pending:
		if clock >= regrow_at[id]:
			regrow_at[id] = 0.0
			vegetation.set_node_active(kinds[id], indices[id], true)
		else:
			still.append(id)
	_pending = still

## T59: Beginnt das zeitliche Ernten des Knotens `id` (Dauer nach Werkzeug in der Hand). Gibt die Dauer (s) oder -1.
func begin_work(id: int) -> float:
	if hand != null and hand.shield_up:
		hand.notice.emit("Schild oben - Werkzeug gesperrt")   # T149
		return -1.0
	if id < 0 or regrow_at[id] > 0.0 or not _work.is_empty():
		return -1.0
	if inventory != null and _no_room(id):
		inventory_full.emit(kinds[id])   # T91: Grund melden, keine Animation
		return -1.0
	if hand != null and not hand.can_harvest(kinds[id]):
		return -1.0   # T444: falsches Werkzeug (Hinweis kommt ueber das Register)
	var d := hand.harvest_time(kinds[id]) if hand != null else 0.0
	_work = {"id": id, "left": d, "total": d}
	if hand != null:
		hand.swing()
	return d

## T61: Hieb auf den Erntepunkt unter dem Kreuz. Nur mit Axt (Holz, Faser) oder Spitzhacke (Stein, T444): Baum, Fels oder Busch in Aim.REACH werden in einem Hieb geerntet.
## Gibt die geerntete Knoten-ID oder -1 (kein Ziel / zu weit / keine Axt).
func strike_harvest(origin: Vector3, dir: Vector3) -> int:
	if hand == null or (hand.current != &"axe" and hand.current != &"pickaxe"):
		return -1
	var g := aimed(origin, dir)
	if g["id"] < 0 or not hand.can_harvest(kinds[g["id"]]):   # T444: Axt nicht an den Stein, Spitzhacke nicht an Baum/Faser
		return -1
	if not _work.is_empty() and _work["id"] == g["id"]:
		_work = {}
	return harvest_id(g["id"])

func is_working() -> bool:
	return not _work.is_empty()

## Fortschritt des Erntevorgangs 0..1 (0 = keiner).
func work_progress() -> float:
	return 1.0 - float(_work["left"]) / maxf(float(_work["total"]), 1e-6) if not _work.is_empty() else 0.0

## Vorgang um dt fortschreiben: Hiebe wiederholen, abbrechen, wenn das Ziel nicht mehr unter dem Kreuz liegt, am Ende ernten.
## T63-Nachtrag: das Zielobjekt wackelt mit wachsendem Ausschlag; Abbruch laesst den Fortschritt sichtbar zurueckfallen.
func advance_work(dt: float) -> void:
	if _work.is_empty():
		if _back_t > 0.0:
			_back_t = maxf(_back_t - dt, 0.0)
		return
	if camera != null:
		var tgt := Aim.resolve(camera.global_position, -camera.global_transform.basis.z, self, builder)
		if tgt["kind"] != &"harvest" or tgt["id"] != _work["id"]:
			cancel_work()
			return
	_work["left"] -= dt
	if _work["left"] <= 0.0:
		var id: int = _work["id"]
		_wobble(id, 0.0)
		_work = {}
		harvest_id(id)
	else:
		_wob_t += dt
		_wobble(_work["id"], work_progress())
		if hand != null and not hand.is_swinging():
			hand.swing()

## Erntevorgang abbrechen (Taste losgelassen, weggesehen): Wackeln aus, Fortschritt faellt in BACK_S zurueck.
func cancel_work() -> void:
	if _work.is_empty():
		return
	_back_from = work_progress()
	_back_t = BACK_S
	_wobble(_work["id"], 0.0)
	_work = {}

## Fortschritt fuer die Anzeige: laufend = work_progress, nach Abbruch auf 0 zurueckfallend.
func progress_display() -> float:
	if not _work.is_empty():
		return work_progress()
	return _back_from * (_back_t / BACK_S) if _back_t > 0.0 else 0.0

func _wobble(id: int, p: float) -> void:
	var kind := kinds[id]
	var a := 0.0
	if p > 0.0:
		var amp: float = WOBBLE_AMP.get(kind, 0.03)
		if kind == &"stone":
			amp = 0.03
		a = sin(_wob_t * WOBBLE_HZ * TAU) * amp * (0.4 + 0.6 * p)
	wobble_angle = a
	if vegetation != null and regrow_at[id] <= 0.0:
		vegetation.set_node_wobble(kind, indices[id], a, Vector2(1.0, 0.3))

func _process(delta: float) -> void:
	advance(delta)
	advance_work(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.pressed and event.physical_keycode == KEY_E and timed:
		cancel_work()   # T63-Nachtrag: Taste loslassen bricht ab
		return
	# T171: mit Vermittler vergibt der Druck auf E World._aim_offers (Ernten unter dem Kreuz); hier bleibt dann nur das Loslassen (Abbruch).
	if not mediated and player != null and not blocked and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if camera != null:
			# Ziel per Blickstrahl: nur ein Erntepunkt unter dem Kreuz wird geerntet (Tuer/Wachs gehoeren dem Builder)
			var tgt := Aim.resolve(camera.global_position, -camera.global_transform.basis.z, self, builder)
			if tgt["kind"] == &"harvest":
				if timed and hand != null:
					begin_work(tgt["id"])
				else:
					harvest_id(tgt["id"])
			return
		if builder != null and builder.nearest_door(player.global_position) >= 0:
			return
		harvest(player.global_position)
