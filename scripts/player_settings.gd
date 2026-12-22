class_name PlayerSettings
extends RefCounted

## T157-Ergaenzung: Einstellungen gehoeren zum Spieler (nicht zum Spielstand), liegen in user://world_cfg.json und gelten sofort ohne Neustart. Im Koop lokal:
## nichts davon geht ans Netz. Wer einen Wert braucht, liest ihn im Moment der Verwendung (get_bool), damit eine Aenderung sofort greift.
const DEFAULTS := {"hud_hints": true, "find_banner": true, "center_hint": true, "gfx_low": false, "build_list_hidden": false, "form_style": 1, "cold_flash": true, "minimap": true, "pvp": false, "fps_anzeige": false}   ## T176: center_hint = Hinweis des E-Vermittlers in der Bildmitte; T245: build_list_hidden = Bauliste per V aus

const DEFAULT_PATH := "user://world_cfg.json"

## Pfad: Umgebungsvariable PW_CFG_PATH (Tests, ein eigener Pfad je Pruefung), sonst user://world_cfg.json. Bewusst keine statische Variable: die haelt
## nicht zuverlaessig, wenn Skripte beim Laden einer Szene neu eingelesen werden.
static func path() -> String:
	var e := OS.get_environment("PW_CFG_PATH")
	return e if e != "" else DEFAULT_PATH
static var _data := {}
static var _loaded := false

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	if FileAccess.file_exists(path()):
		var f := FileAccess.open(path(), FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				_data = parsed

static func get_bool(key: String) -> bool:
	_load()
	var v: Variant = _data.get(key, DEFAULTS.get(key, true))
	return bool(v) if typeof(v) == TYPE_BOOL else bool(DEFAULTS.get(key, true))

## T341: ganze Zahl (form_style 0..2). Fehlt der Wert oder ist er kein Zahlenwert, gilt die Vorgabe.
static func get_int(key: String) -> int:
	_load()
	var v: Variant = _data.get(key, DEFAULTS.get(key, 0))
	return int(v) if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT else int(DEFAULTS.get(key, 0))

## T346: Kopie der gelesenen Datei (rohe Werte, auch kaputte), damit die Formstufen selbst pruefen koennen.
static func raw() -> Dictionary:
	_load()
	return _data.duplicate()

static func set_int(key: String, value: int) -> bool:
	_load()
	_data[key] = value
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_data, "\t"))
	return true

## Setzt und schreibt sofort. Andere Schluessel in der Datei bleiben erhalten.
static func set_bool(key: String, value: bool) -> bool:
	_load()
	_data[key] = value
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_data, "\t"))
	return true

## Nur fuer Tests: Cache verwerfen (naechster Zugriff liest die Datei neu, z. B. "nach Neustart").
static func reload() -> void:
	_loaded = false
