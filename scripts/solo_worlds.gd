class_name SoloWorlds
extends RefCounted
## T350: Einzelspieler-Welten auf diesem Rechner. Eine kleine Liste (user://solo_worlds.json: Name, Datei, Seed, Weltform, angelegt, zuletzt)
## und je Welt ein Spielstand user://solo_<name>.json im ueblichen Format (Savegame). Der bisherige Einzelspieler-Stand user://savegame.json
## bleibt, wo er ist, und erscheint als "Bisherige Welt". Keine Netzverbindung noetig.
## Weltnamen wie im Hub: 3-24 Zeichen, Buchstaben, Ziffern, Leerzeichen, - und _ (kein Punkt, kein Pfadtrenner), Dubletten ohne Ruecksicht
## auf Gross-/Kleinschreibung.

const INDEX := "solo_worlds.json"
const LEGACY_NAME := "Bisherige Welt"
const NAME_MIN := 3
const NAME_MAX := 24
const NAME_CHARS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789ÄÖÜäöüß _-"

## Ablageordner: Umgebungsvariable PW_SOLO_DIR (Pruefungen, eigener Ordner je Lauf), sonst user://.
static func dir() -> String:
	var e := OS.get_environment("PW_SOLO_DIR")
	return e if e != "" else "user://"

static func index_path() -> String:
	return dir().path_join(INDEX)

## "" = gueltiger Weltname, sonst der Grund (Text fuers Menue). Gleiche Regeln wie hub.py world_name_error.
static func name_error(n: String) -> String:
	if n.length() < NAME_MIN or n.length() > NAME_MAX:
		return "Weltname muss %d bis %d Zeichen haben" % [NAME_MIN, NAME_MAX]
	for ch in n:
		if not NAME_CHARS.contains(ch):
			return "Weltname: nur Buchstaben, Ziffern, Leerzeichen, - und _"
	if n.begins_with(" ") or n.ends_with(" ") or n.contains("  "):
		return "Weltname: kein Leerzeichen am Anfang oder Ende"
	return ""

static func file_for(n: String) -> String:
	return dir().path_join("solo_%s.json" % n.to_lower().replace(" ", "_"))

static func _read() -> Dictionary:
	if not FileAccess.file_exists(index_path()):
		return {"worlds": []}
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(index_path()))
	if typeof(p) != TYPE_DICTIONARY or typeof(p.get("worlds")) != TYPE_ARRAY:
		return {"worlds": []}
	return p

static func _write(d: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir()))
	var f := FileAccess.open(index_path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	return true

## Alle Welten, zuletzt gespielte zuerst. Eintrag {name, file, seed, preset, created, played, legacy}.
static func list() -> Array:
	var out: Array = []
	for e in _read()["worlds"]:
		if typeof(e) == TYPE_DICTIONARY and e.has("name"):
			var x: Dictionary = e.duplicate()
			x["file"] = file_for(str(e["name"]))
			x["legacy"] = false
			out.append(x)
	out.sort_custom(func(a, b): return float(a.get("played", 0)) > float(b.get("played", 0)))
	if FileAccess.file_exists(Savegame.PATH) and dir() == "user://":
		out.append({"name": LEGACY_NAME, "file": Savegame.PATH, "legacy": true, "played": 0})
	return out

static func find(n: String) -> Dictionary:
	for e in list():
		if str(e["name"]).to_lower() == n.to_lower():
			return e
	return {}

## Neue Welt eintragen. {ok, error, entry}. Ein Fehlschlag aendert nichts.
static func add(n: String, seed_v: int, preset: StringName) -> Dictionary:
	var err := name_error(n)
	if err != "":
		return {"ok": false, "error": err, "entry": {}}
	if not find(n).is_empty() or n.to_lower() == LEGACY_NAME.to_lower():
		return {"ok": false, "error": "Name vergeben: es gibt schon eine Welt '%s' auf diesem Rechner" % (find(n).get("name", n)), "entry": {}}
	var d := _read()
	var now := Time.get_unix_time_from_system()
	var e := {"name": n, "seed": seed_v, "preset": str(preset), "created": now, "played": now}
	(d["worlds"] as Array).append(e)
	if not _write(d):
		return {"ok": false, "error": "Liste der Welten kann nicht geschrieben werden", "entry": {}}
	var x := e.duplicate()
	x["file"] = file_for(n)
	x["legacy"] = false
	return {"ok": true, "error": "", "entry": x}

## Zuletzt gespielt jetzt (Reihenfolge der Liste).
static func touch(n: String) -> void:
	var d := _read()
	for e in d["worlds"]:
		if typeof(e) == TYPE_DICTIONARY and str(e.get("name", "")).to_lower() == n.to_lower():
			e["played"] = Time.get_unix_time_from_system()
	_write(d)

## Vorschlag fuer das Namensfeld: "Neue Welt", "Neue Welt 2", ... (frei).
static func suggest() -> String:
	var n := "Neue Welt"
	var k := 2
	while not find(n).is_empty():
		n = "Neue Welt %d" % k
		k += 1
	return n
