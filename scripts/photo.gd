class_name Photo
extends RefCounted

## Foto-Taste: Dateinamen und Speichern. Die Aufnahme selbst (HUD aus, Frame abwarten) macht world.gd.

## T83: Fotos liegen im Home-Verzeichnis unter ProcWorld (Linux/macOS: $HOME, Windows: %USERPROFILE%), nicht im Spielordner. Fehlt das Home (ungewoehnliche Umgebung),
## faellt es auf user://photos zurueck. `home_override` nur fuer Tests und Pruefskripte.
const FOLDER := "ProcWorld"
const FALLBACK_DIR := "user://photos"
static var home_override := ""

static func home() -> String:
	if home_override != "":
		return home_override
	for key in ["HOME", "USERPROFILE"]:
		var h := OS.get_environment(key)
		if h != "":
			return h
	return ""

## Fotoordner: <Home>/ProcWorld (wird beim Speichern angelegt).
static func dir() -> String:
	var h := home()
	return h.path_join(FOLDER) if h != "" else FALLBACK_DIR

## procworld_<seed>_<JJJJMMTT>_<HHMMSS>.png aus einem Zeitwoerterbuch (Time.get_datetime_dict_from_system).
static func filename(seed_v: int, dt: Dictionary) -> String:
	return "procworld_%d_%04d%02d%02d_%02d%02d%02d.png" % [seed_v, dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"], dt["second"]]

## Speichert nach dir/name; ueberschreibt nie, haengt bei Kollision _2, _3 ... an. Gibt den Pfad oder "" bei Fehler.
static func save(img: Image, dir: String, name: String) -> String:
	if img == null or img.is_empty():
		return ""
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		return ""
	var base := name.get_basename()
	var ext := name.get_extension()
	var path := dir.path_join(name)
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s_%d.%s" % [base, n, ext])
		n += 1
	if img.save_png(path) != OK:
		return ""
	return path
