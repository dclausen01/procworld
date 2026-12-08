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
			if discovered.has(s["id"]):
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
			var h := field.height_at(x, z)
			var ws := field.water_surface_at(x, z)
			var col: Color
			if h < ws:
				col = Color(0.12, 0.30, 0.52).lerp(Color(0.25, 0.55, 0.70), clampf(1.0 - (ws - h) / 8.0, 0.0, 1.0))
			else:
				var t := clampf((h - field.water_level) / 140.0, 0.0, 1.0)
				col = Color(0.78, 0.72, 0.52) if h < ws + 2.5 else Color(0.30, 0.55, 0.25).lerp(Color(0.50, 0.40, 0.28), smoothstep(0.1, 0.5, t)).lerp(Color(0.92, 0.93, 0.96), smoothstep(0.65, 0.9, t))
				var shade := (field.height_at(x - step, z - step) - field.height_at(x + step, z + step)) * 0.04   # Licht von links oben
				col = col.lightened(clampf(shade, -0.25, 0.25)) if shade > 0.0 else col.darkened(clampf(-shade, 0.0, 0.25))
			img.set_pixel(px, py, col)
	for m in marks:
		var p := px_of(m["pos"].x, m["pos"].y)
		match m["kind"]:
			&"poi":
				_dot(img, p, 4, Color(0.98, 0.80, 0.25), Color(0.2, 0.15, 0.0))
			&"build":
				_dot(img, p, 3, Color(0.95, 0.45, 0.15), Color(0.2, 0.08, 0.0))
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
const OUTSIDE := Color(0.16, 0.34, 0.52)
const HATCH := Color(0.08, 0.18, 0.30)

## T185: `limits` = Rand der Welt (lokal); leer = das Landquadrat (eine Welt ohne Segmente). Ausserhalb des Landquadrats, aber innerhalb der Grenzen:
## offenes Meer ohne Schraffur (dort liegen die Nachbar-Archipele, MapView zeichnet ihre Umrisse).
func render_region(field: HeightField, center: Vector2, extent: float, res: int, marks: Array[Dictionary], limits := Rect2()) -> Image:
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var step := extent / res
	var half := size_m * 0.5
	if limits.size == Vector2.ZERO:
		limits = Rect2(-half, -half, size_m, size_m)
	for py in res:
		for px in res:
			var x := center.x + ((float(px) + 0.5) / res - 0.5) * extent
			var z := center.y + ((float(py) + 0.5) / res - 0.5) * extent
			if absf(x) > half or absf(z) > half:
				var beyond := x < limits.position.x or z < limits.position.y or x > limits.end.x or z > limits.end.y
				img.set_pixel(px, py, HATCH if beyond and (px + py) % 6 < 2 else OUTSIDE)   # Rand der Welt: Wasser mit Schraffur; davor offenes Meer
				continue
			if not is_revealed(x, z):
				img.set_pixel(px, py, HIDDEN)
				continue
			var h := field.height_at(x, z)
			var ws := field.water_surface_at(x, z)
			var col: Color
			if h < ws:
				col = Color(0.12, 0.30, 0.52).lerp(Color(0.25, 0.55, 0.70), clampf(1.0 - (ws - h) / 8.0, 0.0, 1.0))
			else:
				var t := clampf((h - field.water_level) / 140.0, 0.0, 1.0)
				col = Color(0.78, 0.72, 0.52) if h < ws + 2.5 else Color(0.30, 0.55, 0.25).lerp(Color(0.50, 0.40, 0.28), smoothstep(0.1, 0.5, t)).lerp(Color(0.92, 0.93, 0.96), smoothstep(0.65, 0.9, t))
				var shade := (field.height_at(x - step, z - step) - field.height_at(x + step, z + step)) * 0.04
				col = col.lightened(clampf(shade, -0.25, 0.25)) if shade > 0.0 else col.darkened(clampf(-shade, 0.0, 0.25))
			img.set_pixel(px, py, col)
	for m in marks:
		var p := Vector2(((m["pos"].x - center.x) / extent + 0.5) * res, ((m["pos"].y - center.y) / extent + 0.5) * res)
		match m["kind"]:
			&"poi":
				_dot_res(img, p, 3, Color(0.98, 0.80, 0.25), Color(0.2, 0.15, 0.0))
			&"build":
				_dot_res(img, p, 2, Color(0.95, 0.45, 0.15), Color(0.2, 0.08, 0.0))
	return img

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
