class_name ExploreMap
extends RefCounted

## T71: Karte (Zweig ERKUNDUNG). Aufdeckungsraster ueber die ganze Welt (N x N Zellen), gespeichert als Bytes. Das Bild entsteht aus der
## Hoehenkarte; nur aufgedeckte Zellen werden gezeichnet, der Rest bleibt dunkel. Marker: gefundene (entdeckte) POIs, Bauten, eigene Position.

const N := 96                     ## Aufdeckungszellen je Seite
const REVEAL_R := 45.0            ## Aufdeckradius um den Spieler (m)
const IMG := 384                  ## Kartenbild (Pixel je Seite)
const HIDDEN := Color(0.10, 0.10, 0.12)

var size_m := 1100.0
var cells := PackedByteArray()
var all_known := false   ## T415: Verwitterte Karte - die ganze Insel ist verzeichnet (alle Zellen, POIs und Namen), nicht nur das Gelaufene

func _init(world_size_m: float = 1100.0) -> void:
	size_m = world_size_m
	cells.resize(N * N)

func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int(floor((x / size_m + 0.5) * N)), 0, N - 1), clampi(int(floor((z / size_m + 0.5) * N)), 0, N - 1))

func is_revealed(x: float, z: float) -> bool:
	var c := cell_of(x, z)
	return cells[c.y * N + c.x] != 0

## Deckt alle Zellen auf, deren Mitte hoechstens `radius` von (x, z) entfernt ist. Gibt die Zahl neu aufgedeckter Zellen zurueck.
func reveal(x: float, z: float, radius: float = REVEAL_R) -> int:
	var cs := size_m / N
	var c := cell_of(x, z)
	var span := int(ceil(radius / cs)) + 1
	var fresh := 0
	for j in range(maxi(c.y - span, 0), mini(c.y + span, N - 1) + 1):
		for i in range(maxi(c.x - span, 0), mini(c.x + span, N - 1) + 1):
			var cx := (float(i) + 0.5) / N * size_m - size_m * 0.5
			var cz := (float(j) + 0.5) / N * size_m - size_m * 0.5
			if Vector2(cx - x, cz - z).length() <= radius and cells[j * N + i] == 0:
				cells[j * N + i] = 1
				fresh += 1
	return fresh

## T415: alles aufdecken (Verwitterte Karte). Gibt die Zahl neu aufgedeckter Zellen zurueck.
func reveal_all() -> int:
	var fresh := 0
	for i in cells.size():
		if cells[i] == 0:
			cells[i] = 1
			fresh += 1
	all_known = true
	return fresh

func revealed_count() -> int:
	var n := 0
	for v in cells:
		if v != 0:
			n += 1
	return n

## Spielstand: Base64 der Zellen; leer/fehlerhaft = nichts aufgedeckt.
func to_text() -> String:
	return Marshalls.raw_to_base64(cells)

func restore(text: String) -> void:
	var raw := Marshalls.base64_to_raw(text) if text != "" else PackedByteArray()
	cells = PackedByteArray()
	cells.resize(N * N)
	if raw.size() == N * N:
		cells = raw

## Marker: [{kind: &"poi"/&"build"/&"player", pos: Vector2 (x, z)}]. POIs nur, wenn entdeckt; Bauten je 12-m-Zelle einer (nur aufgedeckte Gegend).
static func markers(ruins: Ruins, discovered: Dictionary, pieces: Array, player_pos: Vector3, map: ExploreMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ruins != null:
		for s in ruins.all_sites():
			if discovered.has(s["id"]) or (map != null and map.all_known):   # T415: Verwitterte Karte zeigt alle POIs mit Namen
				var k: StringName = s.get("kind", &"ruin")
				out.append({"kind": &"poi", "pos": Vector2(s["pos"].x, s["pos"].z), "id": s["id"], "poi": k, "name": Ruins.NAMES.get(k, "")})   # T363
	var seen := {}
	for p in pieces:
		var key := Vector2i(int(floor(p["pos"].x / 12.0)), int(floor(p["pos"].z / 12.0)))
		if seen.has(key):
			continue
		seen[key] = true
		out.append({"kind": &"build", "pos": Vector2(p["pos"].x, p["pos"].z)})
	out.append({"kind": &"player", "pos": Vector2(player_pos.x, player_pos.z)})
	return out

func px_of(x: float, z: float) -> Vector2:
	return Vector2((x / size_m + 0.5) * IMG, (z / size_m + 0.5) * IMG)

## Kartenbild aus der Hoehenkarte. Aufgedeckt: Wasser (blau, tiefer dunkler), Land nach Hoehe (gruen, braun, Fels, Schnee) mit Hangschattierung.
func render(field: HeightField, marks: Array[Dictionary], yaw: float = 0.0, draw_player: bool = true) -> Image:
	var img := Image.create(IMG, IMG, false, Image.FORMAT_RGBA8)
	var step := size_m / IMG
	for py in IMG:
		for px in IMG:
			var x := (float(px) + 0.5) * step - size_m * 0.5
			var z := (float(py) + 0.5) * step - size_m * 0.5
			if not is_revealed(x, z):
				img.set_pixel(px, py, HIDDEN)
				continue
			var h := field.plan_height_at(x, z)
			var ws := field.water_surface_at(x, z)
			var col: Color
			if h < ws:
				col = Color(0.12, 0.30, 0.52).lerp(Color(0.25, 0.55, 0.70), clampf(1.0 - (ws - h) / 8.0, 0.0, 1.0))
			else:
				var t := clampf((h - field.water_level) / 140.0, 0.0, 1.0)
				col = Color(0.78, 0.72, 0.52) if h < ws + 2.5 else Color(0.30, 0.55, 0.25).lerp(Color(0.50, 0.40, 0.28), smoothstep(0.1, 0.5, t)).lerp(Color(0.92, 0.93, 0.96), smoothstep(0.65, 0.9, t))
				var shade := (field.plan_height_at(x - step, z - step) - field.plan_height_at(x + step, z + step)) * 0.04   # Licht von links oben
				col = col.lightened(clampf(shade, -0.25, 0.25)) if shade > 0.0 else col.darkened(clampf(-shade, 0.0, 0.25))
			img.set_pixel(px, py, col)
	for m in marks:
		var p := px_of(m["pos"].x, m["pos"].y)
		match m["kind"]:
			&"poi":
				_dot(img, p, 4, MapView.PLACE_COLORS.get(m.get("poi", &""), Color(0.45, 0.90, 0.35) if m.get("poi", &"") == &"herbspot" else Color(0.98, 0.80, 0.25)), Color(0.2, 0.15, 0.0))   # T403: eigene Farbe je neuer Ortsart
			&"build":
				_dot(img, p, 3, Color(1.0, 0.62, 0.25), Color(0.2, 0.08, 0.0))   # T375
			&"player":
				if not draw_player:
					continue   # T102: MapView zeichnet den Punkt live als eigenes Overlay
				_dot(img, p, 5, Color(0.95, 0.15, 0.15), Color.WHITE)
				# Blickrichtung: Strich in Blickrichtung (Norden = -z, yaw wie PlayerController)
				var f := Vector2(-sin(yaw), -cos(yaw))
				for k in range(6, 16):
					var q := p + f * k
					if q.x >= 0 and q.y >= 0 and q.x < IMG and q.y < IMG:
						img.set_pixelv(Vector2i(q), Color(0.95, 0.15, 0.15))
	return img

## T172: Ausschnitt `extent` m (Seitenlaenge) um `center` (Welt-xz) als Bild mit `res` Pixeln je Seite. Ausserhalb der Welt: offenes Wasser mit Schraffur
## (Rand der Welt). Marker wie in render(); der Spieler wird nicht gezeichnet (Overlay). Pixel (px, py) = Weltpunkt center + ((px+0.5)/res - 0.5) * extent.
## T375: Meerfarbe. Kuestenwasser (tief) = SEA_COAST; offenes Meer = dieselbe Farbe, dunkler: ab OPEN_FROM m Abstand von jedem Land 85 %, ab FAR_FROM m 70 %,
## Uebergang je ueber SEA_BLEND m (kein harter Ring). Nicht aufgedecktes Meer erscheint erst ab OPEN_FROM m Abstand zum Land (naeher bleibt Nebel:
## sonst verriete die Meerlinie die Umrisse unentdeckter Inseln).
const SEA_COAST := Color(0.12, 0.30, 0.52)
const SEA_OPEN_K := 0.85
const SEA_FAR_K := 0.70
const OPEN_FROM := 150.0
const FAR_FROM := 1000.0
const SEA_BLEND := 40.0
const COAST_CELL := 128.0
const OUTSIDE := Color(0.12 * 0.70, 0.30 * 0.70, 0.52 * 0.70)   ## ausserhalb der Welt: wie das ferne offene Meer
const HATCH := Color(0.07, 0.16, 0.28)

## Helligkeitsfaktor der Meerfarbe im Abstand `d` m vom Land (1,0 an der Kueste).
static func sea_factor(d: float) -> float:
	var k := 1.0
	k -= (1.0 - SEA_OPEN_K) * smoothstep(OPEN_FROM - SEA_BLEND * 0.5, OPEN_FROM + SEA_BLEND * 0.5, d)
	k -= (SEA_OPEN_K - SEA_FAR_K) * smoothstep(FAR_FROM - SEA_BLEND * 0.5, FAR_FROM + SEA_BLEND * 0.5, d)
	return k

var open_sea := true   ## T375: false = Karte wie bis Stand 2941 (Pruefstand: Zeitvergleich)
var _coast := PackedFloat32Array()   ## Abstand zum naechsten Land (m) je Zelle (COAST_CELL), ueber die ganze Welt
var _coast_n := 0
var _coast_field: HeightField = null

func _build_coast(field: HeightField) -> void:
	_coast_field = field
	var half := size_m * 0.5
	_coast_n = int(ceil(size_m / COAST_CELL)) + 1
	var n := _coast_n
	_coast.resize(n * n)
	for j in n:
		for i in n:
			var x := -half + float(i) * COAST_CELL
			var z := -half + float(j) * COAST_CELL
			_coast[j * n + i] = 0.0 if field.plan_height_at(x, z) > field.water_level else 1e9
	var diag := COAST_CELL * 1.4142
	for pass_i in 2:   # Fasen-Abstand (8 Nachbarn), vorwaerts und rueckwaerts
		var rng_j := range(n) if pass_i == 0 else range(n - 1, -1, -1)
		var rng_i := range(n) if pass_i == 0 else range(n - 1, -1, -1)
		var st := 1 if pass_i == 0 else -1
		for j in rng_j:
			for i in rng_i:
				var v: float = _coast[j * n + i]
				for o: Vector3i in [Vector3i(-st, 0, 0), Vector3i(0, -st, 0), Vector3i(-st, -st, 1), Vector3i(st, -st, 1)]:
					var qi: int = i + o.x
					var qj: int = j + o.y
					if qi < 0 or qj < 0 or qi >= n or qj >= n:
						continue
					v = minf(v, float(_coast[qj * n + qi]) + (diag if o.z == 1 else COAST_CELL))
				_coast[j * n + i] = v

const LUT_STEP := 2.0
const LUT_N := 1100   ## bis 2200 m; weiter ist alles gleich
static var _lut_un := PackedColorArray()   ## ungesehenes Meer: Nebel -> Meerfarbe nach Abstand
static var _lut_k := PackedFloat32Array()  ## Helligkeitsfaktor nach Abstand

static func _ensure_lut() -> void:
	if not _lut_k.is_empty():
		return
	_lut_un.resize(LUT_N)
	_lut_k.resize(LUT_N)
	for i in LUT_N:
		var d := float(i) * LUT_STEP
		var k := sea_factor(d)
		var t := smoothstep(OPEN_FROM - SEA_BLEND * 0.5, OPEN_FROM + SEA_BLEND * 0.5, d)
		_lut_k[i] = k
		_lut_un[i] = HIDDEN.lerp(Color(SEA_COAST.r * k, SEA_COAST.g * k, SEA_COAST.b * k), t)

## Abstand (m) vom Punkt zum naechsten Land (bilinear aus dem groben Raster; Land selbst = 0).
func coast_distance(field: HeightField, x: float, z: float) -> float:
	if _coast_field != field or _coast.is_empty():
		_build_coast(field)
	var half := size_m * 0.5
	var fx := clampf((x + half) / COAST_CELL, 0.0, float(_coast_n - 1) - 0.001)
	var fz := clampf((z + half) / COAST_CELL, 0.0, float(_coast_n - 1) - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - float(i)
	var tz := fz - float(j)
	var n := _coast_n
	var a := lerpf(_coast[j * n + i], _coast[j * n + i + 1], tx)
	var b := lerpf(_coast[(j + 1) * n + i], _coast[(j + 1) * n + i + 1], tx)
	return lerpf(a, b, tz)

## T185: `limits` = Rand der Welt (lokal); leer = das Landquadrat (eine Welt ohne Segmente). Ausserhalb des Landquadrats, aber innerhalb der Grenzen:
## offenes Meer ohne Schraffur (dort liegen die Nachbar-Archipele, MapView zeichnet ihre Umrisse).
## T476: Das Bild laesst sich in Zeilenscheiben rechnen (Minimap: ein Neuaufbau auf einmal kostete 17-46 ms und gab alle 0,5 s eine Bildzeit-Spitze).
## render_region = begin + alle Zeilen auf einmal; derselbe Rechenweg, also dasselbe Bild. Zustand in einem Dictionary: {img, kimg, field, center, extent, res,
## marks, limits, half, step, row, done}. render_region_rows(st, n) rechnet n Zeilen und gibt true zurueck, wenn das Bild fertig ist (Marken eingezeichnet).
func render_region_begin(field: HeightField, center: Vector2, extent: float, res: int, marks: Array[Dictionary], limits := Rect2()) -> Dictionary:
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var step := extent / res
	var half := size_m * 0.5
	var kimg: Image = null
	if open_sea:
		# T375: Meer-Untergrund aus einem groben Raster (res/8) bilinear hochgezogen: Nebel -> Meerfarbe nach Abstand vom Land (weicher Uebergang);
		# die Pixelschleife schreibt dann nur noch Land, Kuestenwasser und Randschraffur
		_ensure_lut()
		var lr := maxi(res / 8, 8)
		var low := Image.create(lr, lr, false, Image.FORMAT_RGBA8)
		kimg = Image.create(lr, lr, false, Image.FORMAT_RF)
		for qy in lr:
			for qx in lr:
				var wx := center.x + ((float(qx) + 0.5) / lr - 0.5) * extent
				var wz := center.y + ((float(qy) + 0.5) / lr - 0.5) * extent
				var over := Vector2(maxf(absf(wx) - half, 0.0), maxf(absf(wz) - half, 0.0)).length()
				var dq := coast_distance(field, clampf(wx, -half, half), clampf(wz, -half, half)) + over
				var li := mini(int(dq * (1.0 / LUT_STEP)), LUT_N - 1)
				var kq: float = _lut_k[li]
				low.set_pixel(qx, qy, Color(SEA_COAST.r * kq, SEA_COAST.g * kq, SEA_COAST.b * kq) if over > 0.0 else _lut_un[li])
				kimg.set_pixel(qx, qy, Color(kq, 0, 0))
		low.resize(res, res, Image.INTERPOLATE_BILINEAR)
		kimg.resize(res, res, Image.INTERPOLATE_BILINEAR)
		img = low
	if limits.size == Vector2.ZERO:
		limits = Rect2(-half, -half, size_m, size_m)
	return {"img": img, "kimg": kimg, "field": field, "center": center, "extent": extent, "res": res, "marks": marks, "limits": limits, "half": half, "step": step, "row": 0, "done": false}

func render_region_rows(st: Dictionary, count: int) -> bool:
	if bool(st["done"]):
		return true
	var img: Image = st["img"]
	var kimg: Image = st["kimg"]
	var field: HeightField = st["field"]
	var center: Vector2 = st["center"]
	var extent: float = st["extent"]
	var res: int = st["res"]
	var marks: Array = st["marks"]
	var limits: Rect2 = st["limits"]
	var half: float = st["half"]
	var step: float = st["step"]
	var last := mini(int(st["row"]) + count, res)
	for py in range(int(st["row"]), last):
		for px in res:
			var x := center.x + ((float(px) + 0.5) / res - 0.5) * extent
			var z := center.y + ((float(py) + 0.5) / res - 0.5) * extent
			if absf(x) > half or absf(z) > half:
				var beyond := x < limits.position.x or z < limits.position.y or x > limits.end.x or z > limits.end.y
				if beyond and (px + py) % 6 < 2:
					img.set_pixel(px, py, HATCH)   # Rand der Welt: Wasser mit Schraffur
				elif not open_sea:
					img.set_pixel(px, py, Color(0.16, 0.34, 0.52))   # davor offenes Meer (alt: ohne Abstufung)
				continue
			if not is_revealed(x, z):
				if not open_sea:
					img.set_pixel(px, py, HIDDEN)
				continue
			var h := field.plan_height_at(x, z)
			var ws := field.water_surface_at(x, z)
			var col: Color
			if h < ws:
				col = SEA_COAST.lerp(Color(0.25, 0.55, 0.70), clampf(1.0 - (ws - h) / 8.0, 0.0, 1.0))
				if open_sea and ws == field.water_level:   # Meer (kein Binnensee): weit vom Land dunkler wie das ungesehene
					var kd := kimg.get_pixel(px, py).r
					col = Color(col.r * kd, col.g * kd, col.b * kd)
			else:
				var t := clampf((h - field.water_level) / 140.0, 0.0, 1.0)
				col = Color(0.78, 0.72, 0.52) if h < ws + 2.5 else Color(0.30, 0.55, 0.25).lerp(Color(0.50, 0.40, 0.28), smoothstep(0.1, 0.5, t)).lerp(Color(0.92, 0.93, 0.96), smoothstep(0.65, 0.9, t))
				var shade := (field.plan_height_at(x - step, z - step) - field.plan_height_at(x + step, z + step)) * 0.04
				col = col.lightened(clampf(shade, -0.25, 0.25)) if shade > 0.0 else col.darkened(clampf(-shade, 0.0, 0.25))
			img.set_pixel(px, py, col)
	st["row"] = last
	if last < res:
		return false
	for m in marks:
		var p := Vector2(((m["pos"].x - center.x) / extent + 0.5) * res, ((m["pos"].y - center.y) / extent + 0.5) * res)
		match m["kind"]:
			&"poi":
				_dot_res(img, p, 3, Color(0.98, 0.80, 0.25), Color(0.2, 0.15, 0.0))
			&"build":
				_dot_res(img, p, 2, Color(1.0, 0.62, 0.25), Color(0.2, 0.08, 0.0))   # T375: Kontrast zum Meer >= 4,5:1

	st["done"] = true
	return true

func render_region(field: HeightField, center: Vector2, extent: float, res: int, marks: Array[Dictionary], limits := Rect2()) -> Image:
	var st := render_region_begin(field, center, extent, res, marks, limits)
	render_region_rows(st, res)
	return st["img"]

static func _dot_res(img: Image, c: Vector2, r: int, fill: Color, edge: Color) -> void:
	for dy in range(-r - 1, r + 2):
		for dx in range(-r - 1, r + 2):
			var d := maxi(absi(dx), absi(dy))
			var q := Vector2i(int(c.x) + dx, int(c.y) + dy)
			if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
				continue
			if d <= r:
				img.set_pixelv(q, fill)
			elif d == r + 1:
				img.set_pixelv(q, edge)

static func _dot(img: Image, c: Vector2, r: int, fill: Color, edge: Color) -> void:
	for dy in range(-r - 1, r + 2):
		for dx in range(-r - 1, r + 2):
			var d := maxi(absi(dx), absi(dy))
			var q := Vector2i(int(c.x) + dx, int(c.y) + dy)
			if q.x < 0 or q.y < 0 or q.x >= IMG or q.y >= IMG:
				continue
			if d <= r:
				img.set_pixelv(q, fill)
			elif d == r + 1:
				img.set_pixelv(q, edge)
