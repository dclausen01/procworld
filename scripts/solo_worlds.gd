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

# ---------------------------------------------------------------- T404: Loeschen mit Papierkorb

## Papierkorb: <Ablage>/Geloescht/<Name>-<Datum>/ mit dem Spielstand (unter seinem Dateinamen) und meta.json (Eintrag der Liste + Zeitpunkt).
## Nichts wird beim Loeschen vernichtet; erst "Papierkorb leeren" loescht endgueltig. Wiederherstellen legt Eintrag und Spielstand zurueck.
const TRASH := "Geloescht"
const META := "meta.json"

static func trash_dir() -> String:
	return dir().path_join(TRASH)

static func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)

## Ordner samt Inhalt entfernen (nur unterhalb des Papierkorbs benutzt).
static func _rm_rf(path_abs: String) -> void:
	var d := DirAccess.open(path_abs)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(path_abs.path_join(f))
	for s in d.get_directories():
		_rm_rf(path_abs.path_join(s))
	DirAccess.remove_absolute(path_abs)

## "" = darf geloescht werden, sonst der Grund. Die letzte verbleibende Welt nie.
static func delete_error(n: String) -> String:
	if find(n).is_empty():
		return "Diese Welt gibt es nicht (mehr)"
	if list().size() <= 1:
		return "Das ist die letzte Welt"
	return ""

## Welt in den Papierkorb legen. {ok, error, path}. Ein Fehlschlag aendert nichts (Eintrag und Spielstand bleiben).
static func trash(n: String) -> Dictionary:
	var err := delete_error(n)
	if err != "":
		return {"ok": false, "error": err, "path": ""}
	var e := find(n)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var base := "%s-%s" % [str(e["name"]), stamp]
	var folder := base
	var k := 2
	while DirAccess.dir_exists_absolute(_abs(trash_dir().path_join(folder))):
		folder = "%s-%d" % [base, k]
		k += 1
	var tdir := trash_dir().path_join(folder)
	if DirAccess.make_dir_recursive_absolute(_abs(tdir)) != OK:
		return {"ok": false, "error": "Papierkorb kann nicht angelegt werden", "path": ""}
	var src := str(e["file"])
	var moved := false
	if FileAccess.file_exists(src):
		if DirAccess.rename_absolute(_abs(src), _abs(tdir.path_join(src.get_file()))) != OK:
			_rm_rf(_abs(tdir))
			return {"ok": false, "error": "Spielstand kann nicht verschoben werden", "path": ""}
		moved = true
	var meta := {"name": str(e["name"]), "seed": e.get("seed", 0), "preset": e.get("preset", ""), "created": e.get("created", 0), "played": e.get("played", 0),
		"legacy": bool(e.get("legacy", false)), "file": src.get_file(), "has_save": moved, "deleted_at": Time.get_unix_time_from_system()}
	var mf := FileAccess.open(tdir.path_join(META), FileAccess.WRITE)
	var undo := func():
		if moved:
			DirAccess.rename_absolute(_abs(tdir.path_join(src.get_file())), _abs(src))
		_rm_rf(_abs(tdir))
	if mf == null:
		undo.call()
		return {"ok": false, "error": "Papierkorb kann nicht beschrieben werden", "path": ""}
	mf.store_string(JSON.stringify(meta, "\t"))
	mf.close()
	if not e.get("legacy", false):
		var d := _read()
		var keep: Array = []
		for x in d["worlds"]:
			if not (typeof(x) == TYPE_DICTIONARY and str(x.get("name", "")).to_lower() == str(e["name"]).to_lower()):
				keep.append(x)
		d["worlds"] = keep
		if not _write(d):
			undo.call()
			return {"ok": false, "error": "Liste der Welten kann nicht geschrieben werden", "path": ""}
	return {"ok": true, "error": "", "path": tdir}

## Inhalt des Papierkorbs, zuletzt geloeschte zuerst. Eintrag {folder, path, name, seed, preset, deleted_at, legacy, has_save}.
static func trash_list() -> Array:
	var out: Array = []
	var d := DirAccess.open(_abs(trash_dir()))
	if d == null:
		return out
	for f in d.get_directories():
		var mp := trash_dir().path_join(f).path_join(META)
		if not FileAccess.file_exists(mp):
			continue
		var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(mp))
		if typeof(m) != TYPE_DICTIONARY or not m.has("name"):
			continue
		var x: Dictionary = m.duplicate()
		x["folder"] = f
		x["path"] = trash_dir().path_join(f)
		out.append(x)
	out.sort_custom(func(a, b): return float(a.get("deleted_at", 0)) > float(b.get("deleted_at", 0)))
	return out

## Welt aus dem Papierkorb zurueck. {ok, error, entry}. Ist der Name inzwischen vergeben, bleibt alles im Papierkorb.
static func restore(folder: String) -> Dictionary:
	var tdir := trash_dir().path_join(folder)
	var mp := tdir.path_join(META)
	if folder == "" or folder.contains("/") or folder.contains("..") or not FileAccess.file_exists(mp):
		return {"ok": false, "error": "Eintrag im Papierkorb nicht gefunden", "entry": {}}
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(mp))
	if typeof(m) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Eintrag im Papierkorb nicht lesbar", "entry": {}}
	var n := str(m.get("name", ""))
	if not find(n).is_empty() or n.to_lower() == LEGACY_NAME.to_lower() and bool(m.get("legacy", false)) == false:
		return {"ok": false, "error": "Name vergeben: es gibt schon eine Welt '%s' - erst die andere umbenennen oder loeschen" % n, "entry": {}}
	var legacy := bool(m.get("legacy", false))
	var dst := Savegame.PATH if legacy else file_for(n)
	if bool(m.get("has_save", false)):
		if FileAccess.file_exists(dst):
			return {"ok": false, "error": "Zieldatei liegt schon da: %s" % dst.get_file(), "entry": {}}
		if DirAccess.rename_absolute(_abs(tdir.path_join(str(m.get("file", dst.get_file())))), _abs(dst)) != OK:
			return {"ok": false, "error": "Spielstand kann nicht zurueckgelegt werden", "entry": {}}
	if not legacy:
		var d := _read()
		(d["worlds"] as Array).append({"name": n, "seed": m.get("seed", 0), "preset": str(m.get("preset", "")), "created": m.get("created", 0), "played": Time.get_unix_time_from_system()})
		if not _write(d):
			if bool(m.get("has_save", false)):
				DirAccess.rename_absolute(_abs(dst), _abs(tdir.path_join(str(m.get("file", dst.get_file())))))
			return {"ok": false, "error": "Liste der Welten kann nicht geschrieben werden", "entry": {}}
	_rm_rf(_abs(tdir))
	return {"ok": true, "error": "", "entry": find(n)}

## Papierkorb endgueltig leeren. Gibt die Zahl der entfernten Welten zurueck.
static func empty_trash() -> int:
	var items := trash_list()
	for x in items:
		_rm_rf(_abs(str(x["path"])))
	return items.size()
