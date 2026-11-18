class_name Photo
extends RefCounted

## Foto-Taste: Dateinamen und Speichern. Die Aufnahme selbst (HUD aus, Frame abwarten) macht world.gd.

const DIR := "user://photos"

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
