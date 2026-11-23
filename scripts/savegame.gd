class_name Savegame
extends RefCounted

## Spielstand als JSON mit Versionsnummer. capture()/apply() arbeiten auf den
## Spielobjekten (Inventar, Builder, Gathering, Spieler, TimeOfDay), damit Tests
## ohne Szene rundlaufen. Reihenfolge der Ernte-Knoten ist durch den Seed fest.

const SAVE_VERSION := 2
const PATH := "user://savegame.json"
const GEN_KEYS := ["size_m", "resolution", "max_height_m", "sea_fraction"]

# ---------------------------------------------------------------- Seed

## Ganze Zahl direkt, anderer Text deterministisch gehasht, leer = zufällig (rng optional für Tests).
static func parse_seed(text: String, rng: RandomNumberGenerator = null) -> int:
	var t := text.strip_edges()
	if t.is_empty():
		if rng == null:
			rng = RandomNumberGenerator.new()
			rng.randomize()
		return rng.randi() & 0x7fffffff
	if t.is_valid_int() and t.length() < 18:
		return t.to_int()
	var h := 5381
	for c in t.to_utf8_buffer():
		h = (h * 33 + c) & 0x7fffffff
	return h

# ---------------------------------------------------------------- Erfassen

static func capture(config: WorldConfig, player: PlayerController, tod: TimeOfDay, inv: Inventory,
		builder: Builder, gathering: Gathering, pois: Pois = null, quest: QuestLog = null, weather: Weather = null, hand: HandTool = null, map: ExploreMap = null, boats: Boats = null, ponies: Ponies = null) -> Dictionary:
	var items := {}
	for k in inv.items:
		items[str(k)] = int(inv.items[k])
	var pieces := []
	for p in builder.pieces:
		var sp := {"uid": p["uid"], "id": str(p["id"]), "pos": _v3(p["pos"]), "rot": p["rot"]}
		if p.get("by", "") != "":
			sp["by"] = str(p["by"])   # T110: Erbauer (Mehrspieler)
		if p.has("open"):
			sp["open"] = bool(p["open"])   # Tuerblatt offen/zu (T38); aeltere Spielstaende ohne Feld laden geschlossen
		if p.has("wax"):
			sp["wax"] = float(p["wax"])   # Wachs im Bienenkorb (T45); aeltere Spielstaende ohne Feld: 0
			sp["honey"] = float(p.get("honey", 0.0))   # Honig (T76); aeltere Spielstaende: 0
		pieces.append(sp)
	var regrow := []
	for id in gathering.regrow_at.size():
		if gathering.regrow_at[id] > 0.0:
			regrow.append([id, gathering.regrow_at[id] - gathering.clock])
	var gen := gen_of(config)
	return {
		"version": SAVE_VERSION,
		"seed": config.world_seed,
		"gen": gen,
		"player": {"pos": _v3(player.position), "yaw": player.yaw, "pitch": player.pitch},
		"hour": tod.hour,
		"day": tod.day,   # T46: ganze Spieltage (Wettermodell); optional, alte Spielstaende laden mit 0
		"snow_cover": weather.snow_cover if weather != null else 0.0,
		"inventory": items,
		"map": map.to_text() if map != null else "",   # T71: aufgedeckte Kartenzellen (Base64); aeltere Spielstaende ohne Feld: nichts aufgedeckt
		"carried_boat": boats.carried if boats != null else -1,   # T105: getragenes Boot (uid, -1 = keins; aeltere Spielstaende ohne Feld: keins)
		"boats": boats.to_array() if boats != null else [],   # T74: Boote (uid, Position, Blick); aeltere Spielstaende ohne Feld: keine
		"riding": player.riding,                               # T74: uid des Boots, in dem der Spieler sitzt (-1 = an Land)
		"spawn_bed": builder.spawn_bed,   # T70: zuletzt benutztes Bett (uid), -1 = keines; aeltere Spielstaende ohne Feld: keines
		"hand": {"owned": hand.owned.keys().map(func(k): return str(k)), "current": str(hand.current_or_stowed())} if hand != null else {"owned": [], "current": ""},   # T59
		"builder": {"pieces": pieces, "next_uid": builder._next_uid},
		"gathering": {"nodes": gathering.kinds.size(), "regrow": regrow, "regrow_keys": gathering.regrow_state()},   # T93: Schluessel statt Reihenfolge; "regrow" (Ordnungszahl) bleibt fuer aeltere Staende lesbar
		"poi": pois.to_dict() if pois != null else {"discovered": []},
		"funde": pois.funde_ids() if pois != null else [],
		"quest": quest.to_dict() if quest != null else {},
		"ponies": ponies.to_dict() if ponies != null and not ponies.hub_mode else {},   # T130: Zutraulichkeit je Pony; im Hub-Betrieb gehoeren die Herden dem Hub-Stand
	}

## Weltform fuers Speichern und fuer den Hub (T110).
static func gen_of(config: WorldConfig) -> Dictionary:
	var gen := {}
	for k in GEN_KEYS:
		gen[k] = config.get(k)
	gen["peak_round"] = config.peak_round   # T103: Gipfelrundung; aeltere Spielstaende ohne Feld haben spitze Gipfel (0)
	gen["ridge_soft"] = config.ridge_soft   # T77: Gelaendeform; aeltere Spielstaende ohne Feld stammen von der steileren Welt (1,0)
	return gen

static func _v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

static func _to_v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

# ---------------------------------------------------------------- Text, Datei

static func to_text(d: Dictionary) -> String:
	return JSON.stringify(d, "\t")

## {ok, data, error}. Prüft Version, Pflichtfelder; zieht Altformate hoch.
static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {"ok": false, "data": {}, "error": "Spielstand unlesbar (kein gültiges JSON)"}
	var d: Dictionary = json.data
	if not d.has("version"):
		return {"ok": false, "data": {}, "error": "Spielstand ohne Versionsnummer"}
	var v := int(d["version"])
	if v > SAVE_VERSION:
		return {"ok": false, "data": {}, "error": "Spielstand ist neuer (Version %d) als dieses Spiel (%d)" % [v, SAVE_VERSION]}
	if v < 0:
		return {"ok": false, "data": {}, "error": "Ungültige Versionsnummer %d" % v}
	d = _migrate(d, v)
	for key in ["seed", "gen", "player", "hour", "inventory", "builder", "gathering", "poi", "funde", "quest"]:
		if not d.has(key):
			return {"ok": false, "data": {}, "error": "Spielstand unvollständig (Feld '%s' fehlt)" % key}
	var pl: Variant = d["player"]
	if typeof(pl) != TYPE_DICTIONARY or not pl.has("pos") or typeof(pl["pos"]) != TYPE_ARRAY or pl["pos"].size() != 3:
		return {"ok": false, "data": {}, "error": "Spielstand unvollständig (Spielerposition)"}
	return {"ok": true, "data": d, "error": ""}

## Ein Schritt je Version. v0 (vor Einführung der Versionsnummer, nur im Test): "time" statt "hour".
## v1 -> v2 (T33): POI-, Fundstueck- und Quest-Zustand fehlen; leer = nichts gefunden, Quest beginnt neu.
static func _migrate(d: Dictionary, from: int) -> Dictionary:
	if from < 1:
		if d.has("time") and not d.has("hour"):
			d["hour"] = d["time"]
			d.erase("time")
		d["version"] = 1
	if from < 2:
		if not d.has("poi"):
			d["poi"] = {"discovered": []}
		if not d.has("funde"):
			d["funde"] = []
		if not d.has("quest"):
			d["quest"] = {}
		d["version"] = 2
	return d

## Welt-Parameter des Spielstands gegen die aktuelle Konfiguration. Leer = passt.
## T77: Gratstaerke, mit der die Welt des Spielstands erzeugt wurde (fehlt = 1,0: Gelaende wie vor T77, damit alte Bauten auf dem alten Gelaende stehen).
static func gen_ridge_soft(d: Dictionary) -> float:
	return float((d.get("gen", {}) as Dictionary).get("ridge_soft", 1.0))

## T103: Gipfelrundung der Welt des Spielstands (fehlt = 0: Gelaende wie vor T103).
static func gen_peak_round(d: Dictionary) -> float:
	return float((d.get("gen", {}) as Dictionary).get("peak_round", 0.0))

## T88: Spielstand bestimmt die Weltform (Groesse, Aufloesung, Meeresanteil, Hoehe): uebernimmt die Parameter in `config`. false, wenn ein Schluessel fehlt.
static func adopt_gen(d: Dictionary, config: WorldConfig) -> bool:
	var gen: Dictionary = d.get("gen", {})
	for k in GEN_KEYS:
		if not gen.has(k):
			return false
	for k in GEN_KEYS:
		config.set(k, int(gen[k]) if k == "resolution" else float(gen[k]))
	return true

static func gen_mismatch(d: Dictionary, config: WorldConfig) -> String:
	var gen: Dictionary = d["gen"]
	for k in GEN_KEYS:
		if not gen.has(k) or not is_equal_approx(float(gen[k]), float(config.get(k))):
			return "Welt-Parameter '%s' weichen vom Spielstand ab" % k
	return ""

static func write(d: Dictionary, path: String = PATH) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(to_text(d))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK

static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "data": {}, "error": "Kein Spielstand vorhanden"}
	return parse(FileAccess.get_file_as_string(path))

# ---------------------------------------------------------------- Anwenden

## Module aus der gespeicherten Form (Spielstand, Hub-welcome) in Bauer-Form.
static func pieces_of(arr: Array) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	for p in arr:
		var np := {"uid": int(p["uid"]), "id": StringName(p["id"]), "pos": _to_v3(p["pos"]),
				"rot": int(p["rot"]), "supported": true}
		if p.get("by", "") != "":
			np["by"] = str(p["by"])
		if Recipes.has_leaf(Recipes.find(np["id"])):
			np["open"] = bool(p.get("open", false))
		if Recipes.find(np["id"]).has("produces"):
			np["wax"] = float(p.get("wax", 0.0))
			np["honey"] = float(p.get("honey", 0.0))
		pieces.append(np)
	return pieces


## Setzt Inventar, Module, Ernte, Spieler und Zeit. Vorher parse()/gen_mismatch() prüfen;
## gibt Fehlertext zurück (leer = ok), bevor etwas verändert wird, wenn die Knotenzahl nicht passt.
static func apply(d: Dictionary, player: PlayerController, tod: TimeOfDay, inv: Inventory,
		builder: Builder, gathering: Gathering, pois: Pois = null, quest: QuestLog = null, weather: Weather = null, hand: HandTool = null, map: ExploreMap = null, boats: Boats = null, ponies: Ponies = null) -> String:
	if ponies != null and not ponies.hub_mode and d.has("ponies"):
		ponies.restore(d["ponies"])   # T130
	if not d["gathering"].has("regrow_keys") and int(d["gathering"]["nodes"]) != gathering.kinds.size():
		return "Ernte-Knoten passen nicht zur Welt (%d gespeichert, %d vorhanden)" % [int(d["gathering"]["nodes"]), gathering.kinds.size()]
	inv.items.clear()
	for k in d["inventory"]:
		inv.items[StringName(k)] = int(d["inventory"][k])
	inv.adopt_stock()   # T91: Altbestand ueber dem Limit bleibt Kapazitaet
	if hand != null:
		hand.owned.clear()
		var hd: Dictionary = d.get("hand", {})   # aeltere Spielstaende ohne Feld: keine Werkzeuge
		for id in hd.get("owned", []):
			if HandTool.TOOLS.has(StringName(id)):
				hand.owned[StringName(id)] = true
		hand.select(StringName(hd.get("current", "")) if hand.owned.has(StringName(hd.get("current", ""))) else &"")
	var pieces := pieces_of(d["builder"]["pieces"])
	builder.restore(pieces, int(d["builder"]["next_uid"]))
	if map != null:
		map.restore(str(d.get("map", "")))
	if boats != null:
		boats.restore(d.get("boats", []), int(d.get("carried_boat", -1)))
		player.boats = boats
		player.riding = int(d.get("riding", -1)) if not boats.by_uid(int(d.get("riding", -1))).is_empty() else -1
	builder.spawn_bed = int(d.get("spawn_bed", -1)) if not builder.piece_by_uid(int(d.get("spawn_bed", -1))).is_empty() else -1
	var regrow := {}
	if d["gathering"].has("regrow_keys"):   # T93: stabile Schluessel (Spielstand-Version ab T93)
		for e in d["gathering"]["regrow_keys"]:
			regrow[int(e[0])] = float(e[1])
		gathering.restore_keys(regrow)
	else:   # aelterer Stand: Ordnungszahlen in der damaligen Erzeugungsreihenfolge (Baeume, Felsen, Buesche)
		for e in d["gathering"]["regrow"]:
			regrow[int(e[0])] = float(e[1])
		gathering.restore(regrow)
	var pl: Dictionary = d["player"]
	player.position = _to_v3(pl["pos"])
	player.velocity = Vector3.ZERO
	player.yaw = float(pl.get("yaw", 0.0))
	player.pitch = float(pl.get("pitch", 0.0))
	player.rotation.y = player.yaw
	if player.camera != null:
		player.camera.rotation.x = player.pitch
	tod.hour = float(d["hour"])
	tod.day = int(d.get("day", 0))
	if weather != null:
		weather.set_cover(float(d.get("snow_cover", 0.0)))
	if pois != null:
		pois.restore(d["poi"], d["funde"])
	if quest != null and not (d["quest"] as Dictionary).is_empty():
		quest.restore(d["quest"])
	return ""
