class_name WorldObjects
extends RefCounted

## T421: Weltobjekt-Register - EIN Ort fuer alles, was in der Welt steht.
## Objekt: {id, kind, seg, pos (Vector3), state (Dictionary), owner ("hub"|"client"), persist (bool)}.
## Arten melden sich selbst an: jede Datei `scripts/objects/kind_*.gd` hat `static func spec() -> Dictionary` mit
##   kind (StringName), defaults (Standard-State), owner, persist, optional on_tick (Callable(obj, dt), nur zur Laufzeit angemeldete Arten) und
##   `static func collect(world) -> Array` von {key, seg, pos, state} fuer Arten, die ein bestehendes System spiegeln. Eine neue Art = eine Datei (oder `register_kind` zur Laufzeit), kein Eingriff hier.
## Die bestehenden Systeme (Ruinen, Module, Kreaturen, Orte, Fundstellen) laufen unveraendert weiter und werden ueber `collect` ins Register gespiegelt
## (`sync`, bei Aenderung); das Register ist die gemeinsame Abfrage- und Speicherstelle.

const KIND_DIR := "res://scripts/objects/"
const CELL := 16.0   ## Zellgroesse des Suchrasters (at())

static var kinds := {}   ## kind -> spec

var objects := {}        ## id -> Objekt
var _grid := {}          ## Vector2i -> Array[id]
var _by_kind := {}       ## kind -> {id: true}
var _next := 1
var violations := 0      ## Verstoesse (unbekannte Art, Segment fehlt) - werden abgewiesen
var world: Node
var enabled := true
var _sig := ""
var _tick_acc := 0.0
var _pending := {}      ## id -> gespeicherter Eintrag einer Art mit `merge`, deren Objekt noch nicht gesetzt ist (anderes Segment, noch nicht besucht)

static func register_kind(spec: Dictionary) -> void:
	kinds[StringName(spec["kind"])] = spec

## Alle Dateien in scripts/objects/ anmelden (exportiert heissen sie *.gd.remap bzw. *.gdc).
static func register_builtin() -> void:
	var d := DirAccess.open(KIND_DIR)
	if d == null:
		return
	var names := d.get_files()
	names.sort()
	for f in names:
		var n := f.trim_suffix(".remap").trim_suffix(".gdc")
		if n.begins_with("kind_") and (n.ends_with(".gd") or f.ends_with(".gdc")):
			var sc: GDScript = load(KIND_DIR + n.trim_suffix(".gdc") + (".gd" if not n.ends_with(".gd") else ""))
			if sc != null and sc.has_method("spec"):
				var sp: Dictionary = sc.call("spec")
				sp["script"] = sc   # keine Lambdas im statischen Speicher (Absturz beim Beenden): Aufruf ueber das Skript
				register_kind(sp)

func _init() -> void:
	if kinds.is_empty():
		register_builtin()

func spawn(kind: StringName, seg: String, pos: Vector3, state := {}, key := "") -> StringName:
	if not kinds.has(kind) or seg == "":
		violations += 1
		return &""
	var spec: Dictionary = kinds[kind]
	var id := StringName("%s:%s:%s" % [kind, seg, key if key != "" else str(_next)])
	if key == "":
		_next += 1
	if objects.has(id):
		violations += 1   # kein Objekt doppelt
		return &""
	var st: Dictionary = (spec.get("defaults", {}) as Dictionary).duplicate(true)
	st.merge(state, true)
	objects[id] = {"id": id, "kind": kind, "seg": seg, "pos": pos, "state": st, "owner": spec.get("owner", "client"), "persist": bool(spec.get("persist", false)), "dirty": false}
	if _pending.has(id) and not spec.has("ref"):   # gespeicherter Zustand wartete auf dieses Objekt
		_apply_pending(id)
	_by_kind.get_or_add(kind, {})[id] = true
	_grid.get_or_add(_cell(pos), []).append(id)
	return id

## Wie spawn, aber der State ist der uebergebene Dictionary SELBST (keine Kopie): eine Kreatur hat genau einen Datensatz, ihr System arbeitet darauf.
func spawn_ref(kind: StringName, seg: String, pos: Vector3, state: Dictionary, key: String) -> StringName:
	var id := spawn(kind, seg, pos, {}, key)
	if id == &"":
		return id
	objects[id]["state"] = state
	_apply_pending(id)
	return id

func _apply_pending(id: StringName) -> void:
	if not _pending.has(id):
		return
	var o: Dictionary = objects[id]
	var sc: GDScript = (kinds[o["kind"]] as Dictionary).get("script")
	if sc != null and sc.has_method("load_state"):
		sc.call("load_state", o, (_pending[id] as Dictionary).get("state", {}))
	else:
		(o["state"] as Dictionary).merge((_pending[id] as Dictionary).get("state", {}), true)
	o["dirty"] = true
	_pending.erase(id)

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

## Setzt das Objekt, wenn es noch nicht da ist (Segment wird wieder betreten); gibt die Kennung.
func ensure(kind: StringName, seg: String, pos: Vector3, state: Dictionary, key: String) -> StringName:
	var id := StringName("%s:%s:%s" % [kind, seg, key])
	if objects.has(id):
		return id
	return spawn(kind, seg, pos, state, key)

func get_obj(id: StringName) -> Dictionary:
	return objects.get(id, {})

## `who` (T422): &"hub" (Standard: Hub-Nachricht oder interne Pflege), &"solo", &"client" (lokale Eingabe im Koop-Spiel). Hub-Arten weisen &"client" ab.
func remove(id: StringName, who: StringName = &"hub") -> bool:
	if not objects.has(id):
		return false
	if not Authority.assert_authority(objects[id]["kind"], who):
		return false
	var o: Dictionary = objects[id]
	var arr: Array = _grid.get(_cell(o["pos"]), [])
	arr.erase(id)
	if arr.is_empty():
		_grid.erase(_cell(o["pos"]))
	(_by_kind.get(o["kind"], {}) as Dictionary).erase(id)
	objects.erase(id)
	return true

## Position eines Objekts aendern (Raster nachfuehren). `who` wie bei set_state (T422).
func move(id: StringName, pos: Vector3, who: StringName = &"hub") -> bool:
	if not objects.has(id):
		return false
	if not Authority.assert_authority(objects[id]["kind"], who):
		return false
	var o: Dictionary = objects[id]
	var arr: Array = _grid.get(_cell(o["pos"]), [])
	arr.erase(id)
	if arr.is_empty():
		_grid.erase(_cell(o["pos"]))
	o["pos"] = pos
	_grid.get_or_add(_cell(pos), []).append(id)
	return true

func set_state(id: StringName, st: Dictionary, who: StringName = &"hub") -> bool:
	if not objects.has(id):
		return false
	if not Authority.assert_authority(objects[id]["kind"], who):
		return false   # Zustand bleibt unveraendert, Zaehler steigt (Authority.violations)
	(objects[id]["state"] as Dictionary).merge(st, true)
	objects[id]["dirty"] = true
	return true

## Alle Objekte eines Segments (optional nur einer Art; kind &"" = alle Arten).
func query(seg: String, kind: StringName = &"") -> Array:
	var out := []
	if kind != &"":
		for id in _by_kind.get(kind, {}):
			if objects[id]["seg"] == seg:
				out.append(objects[id])
		return out
	for id in objects:
		if objects[id]["seg"] == seg:
			out.append(objects[id])
	return out

func count(kind: StringName = &"", seg := "") -> int:
	if kind == &"" and seg == "":
		return objects.size()
	if seg == "":
		return (_by_kind.get(kind, {}) as Dictionary).size()
	var n := 0
	for id in (_by_kind.get(kind, {}) if kind != &"" else objects):
		if seg == "" or objects[id]["seg"] == seg:
			n += 1
	return n

## Objekte im Umkreis (waagerecht); optional nur eine Art.
func at(pos: Vector3, radius: float, kind: StringName = &"") -> Array:
	var out := []
	var c0 := _cell(pos - Vector3(radius, 0, radius))
	var c1 := _cell(pos + Vector3(radius, 0, radius))
	var r2 := radius * radius
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for id in _grid.get(Vector2i(cx, cz), []):
				var o: Dictionary = objects[id]
				if kind != &"" and o["kind"] != kind:
					continue
				var dx: float = o["pos"].x - pos.x
				var dz: float = o["pos"].z - pos.z
				if dx * dx + dz * dz <= r2:
					out.append(o)
	return out

## Zustand einer Art mit `merge`/`sparse` aus einem Spielstand holen: nur die gespeicherten Eintraege dieser Art.
func to_save_kind(kind: StringName) -> Array:
	return to_save().filter(func(e): return e["kind"] == str(kind))

func to_save_kinds(list: Array) -> Array:
	var names := list.map(func(k): return str(k))
	return to_save().filter(func(e): return names.has(e["kind"]))

func clear(kind: StringName = &"", seg := "") -> void:
	for id in objects.keys():
		var o: Dictionary = objects[id]
		if (kind == &"" or o["kind"] == kind) and (seg == "" or o["seg"] == seg):
			remove(id)

## Speichern: nur Arten mit persist; JSON-sicher (Vektoren als Liste), nach id sortiert.
func to_save() -> Array:
	var out := []
	var ids := objects.keys()
	ids.sort_custom(func(a, b): return str(a) < str(b))   # StringName.sort ist nicht nach Text geordnet
	for id in ids:
		var o: Dictionary = objects[id]
		if not o["persist"]:
			continue
		if bool((kinds[o["kind"]] as Dictionary).get("sparse", false)) and not o["dirty"]:
			continue   # Arten mit `sparse`: nur geaenderte Objekte speichern (Rest ergibt sich aus dem Seed)
		var p: Vector3 = o["pos"]
		var st: Dictionary = o["state"]
		var sc: GDScript = (kinds[o["kind"]] as Dictionary).get("script")
		if sc != null and sc.has_method("save_state"):
			st = sc.call("save_state", o)   # Art entscheidet, was gespeichert wird (leer = nichts zu speichern)
			if st.is_empty():
				continue
		out.append({"id": str(id), "kind": str(o["kind"]), "seg": o["seg"], "pos": [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)],
			"state": JSON.parse_string(JSON.stringify(st)), "owner": o["owner"]})
	var pend := _pending.keys()
	pend.sort_custom(func(a, b): return str(a) < str(b))
	for id in pend:
		out.append(_pending[id])
	return out

func from_save(data: Array) -> int:
	var n := 0
	for e in data:
		var kind := StringName(e["kind"])
		if not kinds.has(kind):
			violations += 1
			continue
		var id := StringName(e["id"])
		if bool((kinds[kind] as Dictionary).get("merge", false)):
			# Arten, deren Objekte aus dem Seed entstehen: gespeicherter Zustand wird aufgelegt (oder wartet, bis das Objekt gesetzt wird)
			if objects.has(id):
				_pending[id] = e
				_apply_pending(id)
			else:
				_pending[id] = e
			n += 1
			continue
		if objects.has(id):
			remove(id)
		var a: Array = e["pos"]
		var key := str(e["id"]).get_slice(":", 2)
		var st: Dictionary = e.get("state", {})
		var sc: GDScript = (kinds[kind] as Dictionary).get("script")
		if sc != null and sc.has_method("from_state"):
			st = sc.call("from_state", st)   # Art baut ihren Datensatz aus der gespeicherten Form
			spawn_ref(kind, str(e["seg"]), Vector3(a[0], a[1], a[2]), st, key)
		else:
			spawn(kind, str(e["seg"]), Vector3(a[0], a[1], a[2]), st, key)
		n += 1
	return n

func to_text() -> String:
	return JSON.stringify(to_save(), "", true)

## Verstoesse zaehlen: Objekte ohne Segment, doppelte Kennung ueber Raster und Tabelle.
func integrity() -> int:
	var bad := 0
	var seen := {}
	for id in objects:
		if str(objects[id]["seg"]) == "":
			bad += 1
	for cell in _grid:
		for id in _grid[cell]:
			if seen.has(id) or not objects.has(id):
				bad += 1
			seen[id] = true
	if seen.size() != objects.size():
		bad += 1
	return bad

func tick(dt: float) -> void:
	for kind in _by_kind:
		var f: Variant = (kinds[kind] as Dictionary).get("on_tick")
		if f is Callable and (f as Callable).is_valid():
			for id in (_by_kind[kind] as Dictionary).keys():
				(f as Callable).call(objects[id], dt)

## Spiegel: Arten mit `collect` aus den lebenden Systemen neu fuellen (nur diese Arten, nur die Segmente, die sie liefern).
func sync(w: Node) -> void:
	world = w
	for kind in kinds:
		var spec: Dictionary = kinds[kind]
		var sc: GDScript = spec.get("script")
		if sc == null or not sc.has_method("collect"):
			continue
		clear(kind)
		for e: Dictionary in sc.call("collect", w):
			spawn(kind, str(e["seg"]), e["pos"], e.get("state", {}), str(e["key"]))
	_sig = signature(w)

func signature(w: Node) -> String:
	var b: Builder = w.get("builder")
	var c: Creatures = w.get("creatures")
	var r: Ruins = w.get("ruins")
	return "%d|%d|%d|%d|%s" % [b.revision if b != null else -1, c.list.size() if c != null else -1, r.get_instance_id() if r != null else 0,
		r.all_sites().size() if r != null else -1, str(b.seg) if b != null else ""]

## Aus dem Bild heraus billig aufrufen: gleiche Signatur = nichts zu tun.
func poll(w: Node, delta: float) -> void:
	if not enabled:
		return
	_tick_acc += delta
	if _tick_acc < 0.5:
		return
	_tick_acc = 0.0
	if signature(w) != _sig:
		sync(w)
	tick(0.5)
