class_name MapMarks
extends RefCounted

## T367: eigene Markierungen auf der Karte. Privat, im Spielstand der Welt; mit `shared` bekommen Mitspieler sie (Hub reicht sie weiter).
## Position je Markierung: Segment + lokale Koordinaten.

signal changed

const MAX := 20
const NAME_MAX := 16
const SYMBOLS: Array[String] = ["Punkt", "Fahne", "Haus", "Stern"]
const SMOKE := 9   ## T552: Rauchzeichen; nicht waehlbar und nie gespeichert, nur gezeichnet

var list: Array[Dictionary] = []   ## {seg: Vector2i, x, z, sym: int, name: String}
var shared := false

## Kurzname ohne Steuerzeichen, hoechstens NAME_MAX Zeichen (auch fuer Namen von Mitspielern).
static func clean(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 32 and c != 127 and not (c >= 0x80 and c < 0xA0) and not (c >= 0x2028 and c <= 0x202E):
			out += s[i]
	return out.strip_edges().left(NAME_MAX)

func full() -> bool:
	return list.size() >= MAX

## Index der neuen Markierung, -1 wenn die Liste voll ist.
func add(seg: Vector2i, x: float, z: float, sym: int, title: String) -> int:
	if full():
		return -1
	list.append({"seg": seg, "x": x, "z": z, "sym": clampi(sym, 0, SYMBOLS.size() - 1), "name": clean(title)})
	changed.emit()
	return list.size() - 1

func edit(i: int, sym: int, title: String) -> void:
	if i >= 0 and i < list.size():
		list[i]["sym"] = clampi(sym, 0, SYMBOLS.size() - 1)
		list[i]["name"] = clean(title)
		changed.emit()

func remove(i: int) -> void:
	if i >= 0 and i < list.size():
		list.remove_at(i)
		changed.emit()

static func title_of(m: Dictionary) -> String:
	return str(m["name"]) if str(m["name"]) != "" else SYMBOLS[int(m["sym"])]

## Lage in den Koordinaten des Segments `cur`.
static func local(m: Dictionary, cur: Vector2i, spacing: float) -> Vector2:
	return Vector2(float(m["x"]), float(m["z"])) + Vector2((m["seg"] as Vector2i) - cur) * spacing

## Eintraege als JSON-taugliche Liste (Spielstand und Hub).
func pack() -> Array:
	return list.map(func(m): return [(m["seg"] as Vector2i).x, (m["seg"] as Vector2i).y, snappedf(m["x"], 0.01), snappedf(m["z"], 0.01), m["sym"], m["name"]])

static func unpack(a: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if a is Array:
		for e in a:
			if e is Array and e.size() == 6 and out.size() < MAX:
				out.append({"seg": Vector2i(int(e[0]), int(e[1])), "x": float(e[2]), "z": float(e[3]), "sym": clampi(int(e[4]), 0, SYMBOLS.size() - 1), "name": clean(str(e[5]))})
	return out

func to_dict() -> Dictionary:
	return {"list": pack(), "shared": shared}

func restore(d: Dictionary) -> void:
	list = unpack(d.get("list", []))
	shared = bool(d.get("shared", false))
	changed.emit()

## Symbol an Bildpunkt q (Karte und Minikarte); `k` = Groesse (1 = Karte).
static func draw_symbol(c: CanvasItem, q: Vector2, sym: int, col: Color, k := 1.0) -> void:
	var edge := Color(0.05, 0.05, 0.05)
	var pts := PackedVector2Array()
	match sym:
		1:   # Fahne
			c.draw_line(q + Vector2(-3, 7) * k, q + Vector2(-3, -8) * k, edge, 3.0 * k)
			pts = PackedVector2Array([q + Vector2(-2, -8) * k, q + Vector2(8, -4) * k, q + Vector2(-2, 0) * k])
		2:   # Haus
			pts = PackedVector2Array([q + Vector2(0, -8) * k, q + Vector2(8, -1) * k, q + Vector2(5, -1) * k, q + Vector2(5, 7) * k, q + Vector2(-5, 7) * k, q + Vector2(-5, -1) * k, q + Vector2(-8, -1) * k])
		3:   # Stern
			for i in 10:
				pts.append(q + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (9.0 if i % 2 == 0 else 4.0) * k)
		SMOKE:   # drei Schwaden, die nach oben breiter werden
			for r: Array in [[Vector2(0, 6), 2.5], [Vector2(-2, 1), 3.8], [Vector2(2, -5), 5.0]]:
				c.draw_circle(q + (r[0] as Vector2) * k, (float(r[1]) + 1.5) * k, edge)
			for r: Array in [[Vector2(0, 6), 2.5], [Vector2(-2, 1), 3.8], [Vector2(2, -5), 5.0]]:
				c.draw_circle(q + (r[0] as Vector2) * k, float(r[1]) * k, col)
			return
		_:   # Punkt
			c.draw_circle(q, 6.5 * k, edge)
			c.draw_circle(q, 5.0 * k, col)
			return
	c.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	c.draw_polyline(pts, edge, 1.5 * k)
