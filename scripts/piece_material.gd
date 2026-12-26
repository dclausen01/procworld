class_name PieceMaterial
extends RefCounted

## T52: Leichte, prozedurale Maserung der Bauteile (Holz, Stein) ohne Texturdateien. Zwei kleine Graustufen-Texturen (128 x 128, nahtlos,
## im Code erzeugt, einmal je Spiel) liegen als Albedo-Textur im bestehenden StandardMaterial3D, Objekt-Triplanar (Texel je Meter,
## unabhaengig von der Boxgroesse). Die Albedo-Farbe bleibt die Rezeptfarbe und multipliziert die Textur: Tint, Rot bei fehlender
## Auflage und Lampen-Emission bleiben unveraendert. Gleiche Materialzahl und Draw-Calls wie ohne Textur.
## Holz: Fasern entlang v (senkrecht an Waenden), Brettfugen; Stein: feines Korn, Quaderfugen. Mittelwert 0,95 (festgenagelt): Gesamthelligkeit bleibt.
## Eine Materiallogik fuer Module, Moebel, Tuerblatt und Werkbank (Builder._make_node ruft `apply` an allen Stellen).

const SIZE := 128
const MEAN := 0.95   ## Zielmittelwert der Texturen
const WOOD := &"wood"
const STONE := &"stone"
const SOIL := &"soil"   ## T406: Beeterde (Schollen und Kruemel statt Maserung und Fugen)
const PEAT := &"peat"   ## T554: Torfsoden: flache, versetzt gestapelte Stuecke mit dunklen Fugen
const NONE := &""

## Texel je Meter (Wiederholungen der Kachel pro Meter, Objektraum).
const SCALE := {WOOD: 0.5, STONE: 0.5, SOIL: 1.0, PEAT: 0.5}

static var _tex := {}
static var enabled := true   ## false: neue Materialien ohne Textur (Vergleichsrender "plain")

## Materialart eines Rezepts: Stein, wenn nur Stein gekostet wird (Steinboden, -wand, Turmwand, Schieferdach), sonst Holz.
static func kind_of(recipe: Dictionary) -> StringName:
	if recipe.has("material"):
		return recipe["material"]   # T179: Rahmen in der Art seiner Wand (Steinrahmen = Stein)
	var cost: Dictionary = recipe.get("cost", {})
	if cost.has(&"stone") and not cost.has(&"wood"):
		return STONE
	return WOOD

## Haengt die Maserung an `mat` (Art `kind`). Merkt sich die Art, damit `set_textured` umschalten kann.
static func apply(mat: StandardMaterial3D, kind: StringName) -> void:
	mat.set_meta("pm_kind", kind)
	set_textured(mat, enabled)

static func set_textured(mat: StandardMaterial3D, on: bool) -> void:
	var kind: StringName = mat.get_meta("pm_kind", NONE)
	if kind == NONE:
		return
	if not on:
		mat.albedo_texture = null
		mat.uv1_triplanar = false
		return
	mat.albedo_texture = texture(kind)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	var s: float = SCALE[kind]
	mat.uv1_scale = Vector3(s, s, s)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

static func texture(kind: StringName) -> ImageTexture:
	if not _tex.has(kind):
		_tex[kind] = ImageTexture.create_from_image(image(kind))
	return _tex[kind]

# ---------------------------------------------------------------- Bilder (rein, nahtlos)

static func _h(x: int, y: int, salt: int) -> float:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0

## Nahtloses Wertrauschen: Gitter mit `cx` x `cy` Zellen ueber die Kachel, Position u, v in 0..1.
static func _vn(u: float, v: float, cx: int, cy: int, salt: int) -> float:
	var x := u * float(cx)
	var y := v * float(cy)
	var ix := floori(x)
	var iy := floori(y)
	var fx := x - float(ix)
	var fy := y - float(iy)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var x0 := posmod(ix, cx)
	var x1 := posmod(ix + 1, cx)
	var y0 := posmod(iy, cy)
	var y1 := posmod(iy + 1, cy)
	return lerpf(lerpf(_h(x0, y0, salt), _h(x1, y0, salt), fx), lerpf(_h(x0, y1, salt), _h(x1, y1, salt), fx), fy)

## Helligkeit (Faktor ~0,75..1,0, Mittel ~0,95) eines Texels, Farbstich je Art.
static func shade(kind: StringName, u: float, v: float) -> float:
	var k := 1.0
	if kind == WOOD:
		# Fasern: schnell in u, kaum in v (Streifen laufen entlang v), dazu feine Faser und Jahresring-Welle
		var grain := _vn(u, v, 24, 2, 1) * 0.55 + _vn(u, v, 48, 3, 2) * 0.30 + _vn(u, v, 8, 2, 3) * 0.15
		k = 0.84 + 0.16 * grain
		# Brettfuge: vier Bretter je Kachel, dunkle Linie
		var seam := absf(fposmod(u * 4.0 + 0.5, 1.0) - 0.5) * 2.0   # 1 in der Brettmitte, 0 an der Fuge
		k *= 0.86 + 0.14 * smoothstep(0.0, 0.10, seam)
	elif kind == SOIL:
		# T406: aufgelockerte Erde: grobe Schollen (dunkle Mulden zwischen helleren Kuppen), feine Kruemel, keine Fugen und keine Streifen
		var clod := _vn(u, v, 6, 6, 7) * 0.5 + _vn(u, v, 14, 14, 8) * 0.35 + _vn(u, v, 40, 40, 9) * 0.15
		k = 0.62 + 0.38 * clod
		k *= 0.80 + 0.20 * smoothstep(0.25, 0.55, _vn(u, v, 10, 10, 10))   # vereinzelte tiefe Mulden
	elif kind == PEAT:
		# T554: gestapelte Soden, kein Mauerwerk: acht wellige Lagen je Kachel (rund 25 cm), je drei ungleich lange Soden mit regellosem Versatz und
		# weichen Stossfugen, oben an jeder Lage ein heller Wurzelfilz, darunter dunkler Torf, dazu Krume und liegende Fasern
		var y := fposmod(v * 8.0 + 0.55 * (_vn(u, v, 5, 8, 21) - 0.5) + 0.25 * (_vn(u, v, 17, 8, 22) - 0.5), 8.0)
		var row := floori(y)
		var rv := y - float(row)
		var x := u * 3.0 + _h(row, 3, 23) + 0.30 * (_vn(u, v, 6, 24, 24) - 0.5)
		var sod := floori(x)
		var cu := x - float(sod)
		k = 0.60 + 0.25 * _h(posmod(sod, 3), row, 11)
		k += 0.30 * smoothstep(0.45, 0.05, rv) * _vn(u, v, 40, 32, 25)   # Wurzelfilz
		k *= 0.72 + 0.28 * (_vn(u, v, 12, 48, 12) * 0.5 + _vn(u, v, 44, 44, 14) * 0.5)
		k *= 0.45 + 0.55 * smoothstep(0.0, 0.10 + 0.16 * _vn(u, v, 11, 16, 26), minf(rv, 1.0 - rv))
		k *= 0.70 + 0.30 * smoothstep(0.0, 0.06, minf(cu, 1.0 - cu))
	else:
		# Korn: feines Rauschen plus grosse Flecken
		var grain := _vn(u, v, 32, 32, 4) * 0.5 + _vn(u, v, 12, 12, 5) * 0.35 + _vn(u, v, 4, 4, 6) * 0.15
		k = 0.83 + 0.17 * grain
		# Quaderfugen: zwei Reihen je Kachel, gegeneinander versetzt, Moertel dunkler
		var row := floori(v * 2.0)
		var rv := fposmod(v * 2.0, 1.0)
		var cu := fposmod(u * 2.0 + float(row) * 0.5, 1.0)
		var joint := minf(minf(rv, 1.0 - rv) * 2.0 * 0.5, minf(cu, 1.0 - cu) * 2.0 * 0.5)   # Abstand zur naechsten Fuge, grob
		k *= 0.84 + 0.16 * smoothstep(0.0, 0.07, joint)
	return k

static func image(kind: StringName) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	# leichter Farbstich: Holz warm, Stein kuehl (Faktoren knapp um 1)
	var tint := Color(1.0, 0.97, 0.93) if kind == WOOD else (Color(1.0, 1.0, 1.0) if kind == SOIL or kind == PEAT else Color(0.97, 0.98, 1.0))
	var ks := PackedFloat32Array()
	var sum := 0.0
	for y in SIZE:
		for x in SIZE:
			var k := shade(kind, (float(x) + 0.5) / float(SIZE), (float(y) + 0.5) / float(SIZE))
			ks.append(k)
			sum += k
	var norm := MEAN / (sum / float(ks.size()))   # Mittelwert festnageln: Gesamthelligkeit bleibt (Spitzen werden bei 1,0 gekappt)
	for y in SIZE:
		for x in SIZE:
			var k := ks[y * SIZE + x] * norm
			img.set_pixel(x, y, Color(clampf(k * tint.r, 0.0, 1.0), clampf(k * tint.g, 0.0, 1.0), clampf(k * tint.b, 0.0, 1.0)))
	return img
