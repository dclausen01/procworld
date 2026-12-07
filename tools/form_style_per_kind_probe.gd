extends SceneTree

## T346 Gegenprobe: laeuft im Stand 2924 (rot) und im neuen Stand (gruen). Spieler-Datei mit den vier Werten laden, Netze je Art zaehlen.
## Nutzt nur Aufrufe, die es auch vor T346 gibt.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

static func tris(m: Mesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3

func _initialize() -> void:
	var veg := Vegetation.new()
	veg.tree_material = ShaderMaterial.new()
	var f := FileAccess.open(PlayerSettings.path(), FileAccess.WRITE)
	f.store_string("{\"form_style\": 1, \"form_trees\": 2, \"form_creatures\": 1, \"form_rocks\": 2, \"form_bushes\": 0}")
	f.close()
	PlayerSettings.reload()
	FormStyle.load_from_settings()
	var t := tris(veg._tree_mesh(0))
	var r := tris(veg._rock_mesh(0))
	var b := tris(veg._bush_mesh(0))
	var g := tris(Creatures._kind_mesh(&"guard"))
	check("Datei Baeume 2: Baum 224 Dreiecke", t == 224, str(t))
	check("Datei Steine 2: Fels 48 Dreiecke", r == 48, str(r))
	check("Datei Buesche 0: Busch 48 Dreiecke", b == 48, str(b))
	check("Datei Tiere 1: Waechter 1072 Dreiecke", g == 1072, str(g))
	veg.free()
	print("FORM-KIND probe %s" % ("OK" if fails == 0 else "ROT (%d)" % fails))
	quit(1 if fails > 0 else 0)
