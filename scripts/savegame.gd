class_name Savegame
extends RefCounted

## Spielstand als JSON mit Versionsnummer. capture()/apply() arbeiten auf den
## Spielobjekten (Inventar, Builder, Gathering, Spieler, TimeOfDay), damit Tests
## ohne Szene rundlaufen. Reihenfolge der Ernte-Knoten ist durch den Seed fest.

const SAVE_VERSION := SaveMigration.CURRENT   ## T423: Formatversion, gepflegt in scripts/save_migration.gd (T174 Etappe 3: "segment" und "segments"; die Felder oben bleiben das Heimatsegment 0_0)
const PATH := "user://savegame.json"
const GEN_KEYS := ["size_m", "resolution", "max_height_m", "sea_fraction"]

# ---------------------------------------------------------------- Seed

## Ganze Zahl direkt, anderer Text deterministisch gehasht, leer = zufällig (rng optional für Tests).
static func _str_keys(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[str(k)] = d[k]
	return out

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

## T508: Restwaerme (heat_e: davon aus Glutstein, T551) und Brennstoff des Schmelzofens. Auch 0 wird gespeichert: wood_in 0 heisst "nicht mit Holz geheizt", ein fehlendes Feld Holz (alte Staende).
const FURNACE_KEYS := ["heat", "heat_e", "wood_in", "ember_in"]

## T213: Modul (Bauer-Form) als Spielstand-Satz; der Satz traegt sein Segment ("seg"), damit ein falsch einsortierter Satz erkannt wird.
static func record_of(p: Dictionary, seg_default: String) -> Dictionary:
	var sp := {"uid": p["uid"], "seg": str(p.get("seg", seg_default)), "id": str(p["id"]), "pos": _v3(p["pos"]), "rot": p["rot"]}   # T213: Segment im Datensatz
	if p.get("by", "") != "":
		sp["by"] = str(p["by"])   # T110: Erbauer (Mehrspieler)
	if str(p.get("frame", "")) != "":
		sp["frame"] = str(p["frame"])   # T179: Wandart eines Tuer-Rahmens; aeltere Staende ohne Feld: Holz
	if p.has("open"):
		sp["open"] = bool(p["open"])   # Tuerblatt offen/zu (T38); aeltere Spielstaende ohne Feld laden geschlossen
	if int(p.get("stock", 0)) > 0:
		sp["stock"] = int(p["stock"])   # T210: Vorrat eines Brunnens (von der Zisterne nachgefuellt)
	if p.has("wax"):
		sp["wax"] = float(p["wax"])   # Wachs im Bienenkorb (T45); aeltere Spielstaende ohne Feld: 0
		sp["honey"] = float(p.get("honey", 0.0))   # Honig (T76); aeltere Spielstaende: 0
	if p.has("burn"):
		sp["burn"] = snappedf(float(p["burn"]), 0.1)   # T353: Restbrennzeit des Lagerfeuers (s)
	if int(p.get("stew", 0)) > 0:
		sp["stew"] = int(p["stew"])   # T353: Eintopf im Topf (allein; am Hub haelt ihn der Besitzer lokal)
	if p.get("fert", false):
		sp["fert"] = true   # T555: Feld mit Torf geduengt (bis zur Ernte)
	if p.has("grow"):
		sp["grow"] = snappedf(float(p["grow"]), 0.01)   # T383: Wachstum des Felds in Spielstunden (-1 = leer)
	for k in ["in", "out", "korn"]:
		if int(p.get(k, 0)) > 0:
			sp[k] = int(p[k])   # T383: wartendes und fertiges Gut in Muehle/Ofen; T419: Korn im Trog
	for k in FURNACE_KEYS:
		if p.has(k):
			sp[k] = int(p[k])
	if float(p.get("work", 0.0)) > 0.0:
		sp["work"] = snappedf(float(p["work"]), 0.1)
	return sp

static func capture(config: WorldConfig, player: PlayerController, tod: TimeOfDay, inv: Inventory,
		builder: Builder, gathering: Gathering, pois: Pois = null, quest: QuestLog = null, weather: Weather = null, hand: HandTool = null, map: ExploreMap = null, boats: Boats = null, ponies: Ponies = null, clothing: Clothing = null) -> Dictionary:
	var items := {}
	for k in inv.items:
		items[str(k)] = int(inv.items[k])
	var pieces := []
	pieces = builder.module_records()   # T434: aus dem Weltobjekt-Register
	var regrow := []
	for id in gathering.regrow_at.size():
		if gathering.regrow_at[id] > 0.0:
			regrow.append([id, gathering.regrow_at[id] - gathering.clock])
	var gen := gen_of(config)
	return {
		"version": SAVE_VERSION,
		"gen_version": SaveMigration.GEN_VERSION,   # T423: Fassung der Weltserzeugung, getrennt von der Formatversion
		"seed": config.world_seed,
		"gen": gen,
		"player": {"pos": _v3(player.position), "yaw": player.yaw, "pitch": player.pitch, "cave": player.caves != null and player.caves.inside},   # T506: im Gang
		"hour": tod.hour,
		"day": tod.day,   # T46: ganze Spieltage (Wettermodell); optional, alte Spielstaende laden mit 0
		"snow_cover": weather.snow_cover if weather != null else 0.0,
		"inventory": items,
		"materials": inv.known().keys().map(func(k): return str(k)),   # T320: Merkliste (aeltere Staende ohne Feld: was im Gepaeck liegt)
		"map": map.to_text() if map != null else "",   # T71: aufgedeckte Kartenzellen (Base64); aeltere Spielstaende ohne Feld: nichts aufgedeckt
		"carried_boat": boats.carried if boats != null else -1,   # T105: getragenes Boot (uid, -1 = keins; aeltere Spielstaende ohne Feld: keins)
		"boats": boats.to_array() if boats != null else [],   # T74: Boote (uid, Position, Blick); aeltere Spielstaende ohne Feld: keine
		"riding": player.riding,                               # T74: uid des Boots, in dem der Spieler sitzt (-1 = an Land)
		"spawn_bed": builder.spawn_bed,   # T70: zuletzt benutztes Bett (uid), -1 = keines; aeltere Spielstaende ohne Feld: keines
		"hand": {"owned": hand.owned.keys().map(func(k): return str(k)), "current": str(hand.current_or_stowed()), "levels": _str_keys(hand.levels), "built": hand.built.keys().map(func(k): return str(k)), "fitted": hand.fitted.keys().map(func(k): return str(k))} if hand != null else {"owned": [], "current": ""},   # T59
		"kleidung": clothing.to_dict() if clothing != null else {"owned": [], "worn": {}},   # T411: aeltere Staende ohne Feld: nichts besessen, nichts an
		"builder": {"pieces": pieces, "next_uid": builder._next_uid},
		"gathering": {"nodes": gathering.kinds.size(), "regrow": regrow, "regrow_keys": gathering.regrow_state()},   # T93: Schluessel statt Reihenfolge; "regrow" (Ordnungszahl) bleibt fuer aeltere Staende lesbar
		"poi": pois.to_dict() if pois != null else {"discovered": []},
		"funde": pois.funde_ids() if pois != null else [],
		"quest": quest.to_dict() if quest != null else {},
		"ponies": ponies.to_dict() if ponies != null and not ponies.hub_mode else {},   # T130: Zutraulichkeit je Pony; im Hub-Betrieb gehoeren die Herden dem Hub-Stand
		"boat_rafts": boats.rafts.keys() if boats != null else [],   # T320: auch das getragene Floss
		"boat_sails": boats.sails.keys() if boats != null else [],   # T174 Etappe 3: Boote mit Segel (auch das getragene)
		"segment": [0, 0],
		"segments": {"0_0": {"seed": config.world_seed, "heimat": true}},
	}

# ---------------------------------------------------------------- T174 Etappe 3: Segmente im Spielstand
## Format: Die Felder oben (builder, poi, map, gathering, boats, ponies) sind IMMER das Heimatsegment 0_0 - so lesen Hub (teilt nur die Heimat) und aeltere
## Leser den Stand unveraendert. "segment" = [i, j], wo der Spieler steht (seine Position ist lokal in diesem Segment); Inventar, Herzen, Werkzeuge,
## Fundstueck-Besitz ("funde"), Quest und Zeit sind global. "segments" = {"i_j": {seed, module: {pieces}, funde: [genommene Fundstellen], poi: {discovered,
## gliders}, map, gathering: {regrow_keys}, boats, ponies (T509)}} fuer jedes andere Segment; "0_0" traegt nur {seed, heimat}.

## Ablage eines Segments (Segments.store, Form von World.segment_stash) als Spielstand-Eintrag.
static func entry_from_stash(st: Dictionary, seed_v: int, taken_sites: Array) -> Dictionary:
	return {"seed": seed_v, "module": {"pieces": st.get("pieces", [])}, "funde": taken_sites,
		"poi": {"discovered": st.get("discovered", []), "gliders": st.get("gliders", [])}, "map": str(st.get("map", "")),
		"gathering": {"regrow_keys": st.get("regrow", [])}, "boats": st.get("boats", []), "ponies": st.get("ponies", {})}

static func stash_from_entry(e: Dictionary) -> Dictionary:
	var poi: Dictionary = e.get("poi", {})
	return {"pieces": (e.get("module", {}) as Dictionary).get("pieces", []), "regrow": (e.get("gathering", {}) as Dictionary).get("regrow_keys", []),
		"map": str(e.get("map", "")), "boats": e.get("boats", []), "discovered": poi.get("discovered", []), "gliders": poi.get("gliders", []), "ponies": e.get("ponies", {})}

static func stash_from_top(d: Dictionary) -> Dictionary:
	var poi: Dictionary = d.get("poi", {})
	return {"pieces": (d.get("builder", {}) as Dictionary).get("pieces", []), "regrow": (d.get("gathering", {}) as Dictionary).get("regrow_keys", []),
		"map": str(d.get("map", "")), "boats": d.get("boats", []), "discovered": poi.get("discovered", []), "gliders": poi.get("gliders", []), "ponies": d.get("ponies", {})}

## Speichern: `d` = capture() des laufenden Segments. Steht der Spieler nicht daheim, wandert der laufende Stand nach segments[cur] und die Felder oben
## bekommen die abgelegte Heimat. Alle abgelegten Segmente und die genommenen Fundstellen (Pois.taken, "i_j:id") kommen dazu.
static func add_segments(d: Dictionary, seg: Segments, taken: Dictionary) -> Dictionary:
	var key := seg.cur_key()
	var by := {}
	for t in taken:
		var parts := str(t).split(":")
		if parts.size() == 2:
			if not by.has(parts[0]):
				by[parts[0]] = []
			(by[parts[0]] as Array).append(parts[1])
	var segs := {"0_0": {"seed": seg.base_seed, "heimat": true}}
	if key != "0_0":
		var live := stash_from_top(d)
		segs[key] = entry_from_stash(live, seg.cur_seed(), by.get(key, []))
		var home: Dictionary = seg.store.get("0_0", {})
		d["builder"]["pieces"] = home.get("pieces", [])
		d["map"] = str(home.get("map", ""))
		d["boats"] = home.get("boats", [])
		d["poi"] = {"discovered": home.get("discovered", []), "gliders": home.get("gliders", [])}
		d["gathering"] = {"nodes": 0, "regrow": [], "regrow_keys": home.get("regrow", [])}
		d["ponies"] = home.get("ponies", {})   # T509
	for k in seg.store:
		if k != "0_0" and k != key:
			var ij := Segments._ij_of(k)
			segs[k] = entry_from_stash(seg.store[k], Segments.segment_seed(seg.base_seed, ij.x, ij.y), by.get(k, []))
	for k in segs:   # T229: betreten (Autopilot-Ziel); fehlt das Feld (Stand vor T229), gilt der Eintrag als betreten
		if k != "0_0":
			segs[k]["betreten"] = seg.visited.has(k)
	d["segment"] = [seg.cur.x, seg.cur.y]
	d["segments"] = segs
	return d

## Laden: legt alle Segmente ausser dem, in dem der Spieler steht, in seg.store ab und gibt den Stand mit dem laufenden Segment oben zurueck (fuer apply()).
## Die genommenen Fundstellen aller Segmente landen in `taken` ("i_j:id").
static func live_view(d: Dictionary, seg: Segments, taken: Dictionary) -> Dictionary:
	var cur := Vector2i(int(d.get("segment", [0, 0])[0]), int(d.get("segment", [0, 0])[1]))
	var key := Segments.key_of(cur)
	var segs: Dictionary = d.get("segments", {})
	for k in segs:
		if bool((segs[k] as Dictionary).get("betreten", true)):   # T229
			seg.visited[k] = true
		for site in (segs[k] as Dictionary).get("funde", []):
			taken["%s:%s" % [k, site]] = true
		if k != "0_0" and k != key:
			seg.store[k] = stash_from_entry(segs[k])
	if key == "0_0" or not segs.has(key):
		return d
	seg.store["0_0"] = stash_from_top(d)
	var e: Dictionary = segs[key]
	var out := d.duplicate(true)
	out["builder"]["pieces"] = (e.get("module", {}) as Dictionary).get("pieces", [])
	out["map"] = str(e.get("map", ""))
	out["boats"] = e.get("boats", [])
	out["poi"] = e.get("poi", {"discovered": []})
	out["gathering"] = {"nodes": 0, "regrow": [], "regrow_keys": (e.get("gathering", {}) as Dictionary).get("regrow_keys", [])}
	out["ponies"] = e.get("ponies", {})   # T509
	return out

## Weltform fuers Speichern und fuer den Hub (T110).
static func gen_of(config: WorldConfig) -> Dictionary:
	var gen := {}
	for k in GEN_KEYS:
		gen[k] = config.get(k)
	gen["peak_round"] = config.peak_round   # T103: Gipfelrundung; aeltere Spielstaende ohne Feld haben spitze Gipfel (0)
	gen["ridge_soft"] = config.ridge_soft   # T77: Gelaendeform; aeltere Spielstaende ohne Feld stammen von der steileren Welt (1,0)
	if config.islands != "":
		gen["islands"] = config.islands   # T300: Inseltypen; aeltere Spielstaende ohne Feld bleiben ueberall Heimat-Typ
	if config.world2 > 0:
		gen["world2"] = config.world2   # T426: aeltere Spielstaende ohne Feld behalten ihre Welt (kein Kleinkram, alte Fundstellendichte)
	if config.shapes > 0:
		gen["shapes"] = config.shapes   # T547: aeltere Spielstaende ohne Feld behalten Gelaende und Wald
	if config.rivers > 0:
		gen["rivers"] = config.rivers   # T380: aeltere Spielstaende ohne Feld bekommen keine Flussrinnen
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
		return {"ok": false, "data": {}, "error": "Dieser Spielstand stammt aus einer neueren Version (Spielstand %d, dieses Spiel %d)" % [v, SAVE_VERSION], "newer": true}
	if int(d.get("gen_version", 0)) > SaveMigration.GEN_VERSION:
		return {"ok": false, "data": {}, "error": "Dieser Spielstand stammt aus einer neueren Version (Welterzeugung %d, dieses Spiel %d)" % [int(d["gen_version"]), SaveMigration.GEN_VERSION], "newer": true}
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

## T423: die Schritte stehen in scripts/save_migration.gd (MIGRATIONS).
static func _migrate(d: Dictionary, from: int) -> Dictionary:
	return SaveMigration.run(d, from)

## Welt-Parameter des Spielstands gegen die aktuelle Konfiguration. Leer = passt.
## T77: Gratstaerke, mit der die Welt des Spielstands erzeugt wurde (fehlt = 1,0: Gelaende wie vor T77, damit alte Bauten auf dem alten Gelaende stehen).
static func gen_ridge_soft(d: Dictionary) -> float:
	return float((d.get("gen", {}) as Dictionary).get("ridge_soft", 1.0))

## T300: Versionsschluessel der Inseltypen im Spielstand (fehlt = "": alte Welt, ueberall Heimat-Typ).
static func gen_islands(d: Dictionary) -> String:
	return str((d.get("gen", {}) as Dictionary).get("islands", ""))

## T380: Flussfassung der Welt des Spielstands (fehlt = 0: keine Fluesse, Gelaende wie vorher).
static func gen_world2(d: Dictionary) -> int:
	return int((d.get("gen", {}) as Dictionary).get("world2", 0))

## T547: Fassung der Inselformen (fehlt = 0: Gelaende und Wald wie vorher).
static func gen_shapes(d: Dictionary) -> int:
	return int((d.get("gen", {}) as Dictionary).get("shapes", 0))

static func gen_rivers(d: Dictionary) -> int:
	return int((d.get("gen", {}) as Dictionary).get("rivers", 0))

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
		if p.has("seg"):
			np["seg"] = str(p["seg"])   # T213: eigenes Segment des Satzes (heal erkennt falsch einsortierte)
		if p.get("by", "") != "":
			np["by"] = str(p["by"])
		if str(p.get("frame", "")) != "":
			np["frame"] = StringName(p["frame"])
		if Recipes.has_leaf(Recipes.find(np["id"])):
			np["open"] = bool(p.get("open", false))
		if int(p.get("stock", 0)) > 0:
			np["stock"] = int(p["stock"])   # T210
		if Recipes.find(np["id"]).has("produces"):
			np["wax"] = float(p.get("wax", 0.0))
			np["honey"] = float(p.get("honey", 0.0))
		if Recipes.find(np["id"]).has("burns"):
			np["burn"] = Builder.burn_left_of(p, Recipes.find(np["id"]))   # T353 (Hub-Stand: burn_end)
		if int(p.get("stew", 0)) > 0:
			np["stew"] = int(p["stew"])   # T353
		if p.get("fert", false):
			np["fert"] = true   # T555
		if p.has("grow"):
			np["grow"] = float(p["grow"])   # T383
		for k in ["in", "out", "korn"] + FURNACE_KEYS:
			if p.has(k):
				np[k] = int(p[k])
		if p.has("work"):
			np["work"] = float(p["work"])
		pieces.append(np)
	return pieces


## Setzt Inventar, Module, Ernte, Spieler und Zeit. Vorher parse()/gen_mismatch() prüfen;
## gibt Fehlertext zurück (leer = ok), bevor etwas verändert wird, wenn die Knotenzahl nicht passt.
static func apply(d: Dictionary, player: PlayerController, tod: TimeOfDay, inv: Inventory,
		builder: Builder, gathering: Gathering, pois: Pois = null, quest: QuestLog = null, weather: Weather = null, hand: HandTool = null, map: ExploreMap = null, boats: Boats = null, ponies: Ponies = null, clothing: Clothing = null) -> String:
	if ponies != null and not ponies.hub_mode and d.has("ponies"):
		ponies.restore(d["ponies"])   # T130
	if not d["gathering"].has("regrow_keys") and int(d["gathering"]["nodes"]) != gathering.kinds.size():
		return "Ernte-Knoten passen nicht zur Welt (%d gespeichert, %d vorhanden)" % [int(d["gathering"]["nodes"]), gathering.kinds.size()]
	inv.items.clear()
	for k in d["inventory"]:
		inv.items[StringName(k)] = int(d["inventory"][k])
	inv.seen.clear()   # T320
	for m in d.get("materials", []):
		inv.seen[StringName(m)] = true
	inv.known()
	inv.adopt_stock()   # T91: Altbestand ueber dem Limit bleibt Kapazitaet
	if hand != null:
		hand.owned.clear()
		var hd: Dictionary = d.get("hand", {})   # aeltere Spielstaende ohne Feld: keine Werkzeuge
		for id in hd.get("owned", []):
			if HandTool.TOOLS.has(StringName(id)):
				hand.owned[StringName(id)] = true
		for tid: StringName in inv.items.keys():   # T412: Werkzeug im Inventar (Fischernetz aus aelteren Staenden) gehoert in den Handplatz
			if Items.goes_to_hand(tid) and HandTool.TOOLS.has(tid):
				if int(inv.items[tid]) > 0:
					hand.owned[tid] = true
				inv.items.erase(tid)
		hand.levels.clear()   # T239: aeltere Staende ohne Feld: alles Stufe 0
		var lv: Dictionary = hd.get("levels", {})
		for k in lv:
			if HandTool.UPGRADES.has(StringName(k)):
				hand.levels[StringName(k)] = clampi(int(lv[k]), 0, 2)
		hand.built.clear()   # T325
		hand.fitted.clear()
		for k in hd.get("built", []):
			if Veredelung.TABLE.has(StringName(str(k))):
				hand.built[StringName(str(k))] = true
		for k in hd.get("fitted", []):
			var mid := StringName(str(k))
			if hand.built.has(mid) and hand.fitted_of(Veredelung.TABLE[mid]["tool"]).size() < Veredelung.MAX_FIT:
				hand.fitted[mid] = true
		hand.sync_levels()
		hand.select(StringName(hd.get("current", "")) if hand.owned.has(StringName(hd.get("current", ""))) else &"")
	if clothing != null:
		clothing.restore(d.get("kleidung", {}))   # T411
	var into := "%d_%d" % [int(d.get("segment", [0, 0])[0]), int(d.get("segment", [0, 0])[1])]   # T213: Segment, das hier geladen wird
	var pieces := builder.heal(pieces_of(d["builder"]["pieces"]), into)   # T209: alte Spielstaende heilen
	builder.restore(pieces, int(d["builder"]["next_uid"]), into)
	if map != null:
		map.restore(str(d.get("map", "")))
	if boats != null:
		boats.restore(d.get("boats", []), int(d.get("carried_boat", -1)))
		var cr := int(d.get("carried_boat", -1))
		if cr >= 0 and (d.get("boat_rafts", []) as Array).any(func(u): return int(u) == cr):
			boats.rafts[cr] = true   # T320
		var cb := int(d.get("carried_boat", -1))
		if cb >= 0 and (d.get("boat_sails", []) as Array).any(func(u): return int(u) == cb):
			boats.sails[cb] = true   # T174 Etappe 3: Segel des getragenen Boots (abgesetzte tragen "sail" in ihrem Eintrag)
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
	if player.caves != null and bool(pl.get("cave", true)):   # T506: im Gang gespeichert; aeltere Staende ohne Feld: aus Ort und Hoehe
		player.caves.enter_at(player.position)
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
