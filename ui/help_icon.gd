class_name HelpIcon
extends Control

## T260: kleine, gezeichnete Symbole fuer das F1-Menue (Reiter, Gruppen, Anzeigen) und die Maustasten-Kappen.
## Alles mit draw_* im Einheitsquadrat, keine Bilddateien, keine Emoji (die Standardschrift hat keine).
## Unbekannte Art: ein Punkt im Kreis (sichtbar falsch, aber kein Fehler).

var kind: StringName = &"info"
var tint := Color(1.0, 0.86, 0.5)

func _init(k: StringName = &"info", px: float = 28.0, col: Color = Color(1.0, 0.86, 0.5)) -> void:
	kind = k
	tint = col
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

const KINDS := [&"keyboard", &"eye", &"bubble", &"gear", &"walk", &"hand", &"hammer", &"boat", &"system", &"heart", &"compass", &"map",
	&"clock", &"cloud", &"wind", &"pony", &"bar", &"ring", &"moon", &"stack", &"slots", &"text", &"star", &"crosshair", &"mountains",
	&"snow", &"search", &"help", &"mouse_l", &"mouse_r", &"mouse_w", &"arrows", &"info"]

func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	var c := tint
	var w := maxf(1.5, s * 0.07)
	var dark := Color(0.08, 0.09, 0.12)
	match kind:
		&"keyboard":
			_rrect(o, s, Rect2(0.06, 0.26, 0.88, 0.5), c, w)
			for r in 2:
				for k in 5:
					draw_rect(Rect2(o + Vector2(0.15 + k * 0.15, 0.34 + r * 0.14) * s, Vector2(0.09, 0.08) * s), c)
			draw_rect(Rect2(o + Vector2(0.27, 0.62) * s, Vector2(0.46, 0.07) * s), c)
		&"eye":
			var pts := PackedVector2Array()
			for i in 25:
				var a := TAU * i / 24.0
				pts.append(o + Vector2(0.5 + 0.42 * cos(a), 0.5 + 0.24 * sin(a) * (1.0 - 0.3 * absf(cos(a)))) * s)
			draw_polyline(pts, c, w, true)
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.14, c)
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.06, dark)
		&"bubble":
			_rrect(o, s, Rect2(0.08, 0.14, 0.84, 0.56), c, w)
			draw_colored_polygon(PackedVector2Array([o + Vector2(0.24, 0.68) * s, o + Vector2(0.44, 0.68) * s, o + Vector2(0.22, 0.88) * s]), c)
			for k in 3:
				draw_circle(o + Vector2(0.32 + k * 0.18, 0.42) * s, s * 0.05, c)
		&"gear":
			var pts := PackedVector2Array()
			for i in 49:
				var a := TAU * i / 48.0
				var r := 0.40 if (i / 3) % 2 == 0 else 0.30
				pts.append(o + Vector2(0.5 + r * cos(a), 0.5 + r * sin(a)) * s)
			draw_colored_polygon(pts, c)
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.13, dark)
		&"walk":
			# Fussabdruecke
			for f in [Vector2(0.34, 0.62), Vector2(0.62, 0.36)]:
				_ellipse(o + f * s, Vector2(0.11, 0.17) * s, c)
				for t in 3:
					draw_circle(o + (f + Vector2(-0.07 + t * 0.07, -0.22)) * s, s * 0.035, c)
		&"hand":
			_rrect_fill(o, s, Rect2(0.28, 0.42, 0.46, 0.44), c)
			for k in 4:
				_rrect_fill(o, s, Rect2(0.28 + k * 0.12, 0.14 + absf(k - 1.5) * 0.05, 0.09, 0.36), c)
			_rrect_fill(o, s, Rect2(0.12, 0.46, 0.2, 0.1), c)
		&"hammer":
			draw_line(o + Vector2(0.28, 0.86) * s, o + Vector2(0.6, 0.36) * s, c, w * 1.6)
			var head := PackedVector2Array([Vector2(0.38, 0.16), Vector2(0.86, 0.44), Vector2(0.76, 0.6), Vector2(0.3, 0.3)])
			for i in head.size():
				head[i] = o + head[i] * s
			draw_colored_polygon(head, c)
		&"boat":
			draw_colored_polygon(PackedVector2Array([o + Vector2(0.08, 0.62) * s, o + Vector2(0.92, 0.62) * s, o + Vector2(0.76, 0.82) * s, o + Vector2(0.24, 0.82) * s]), c)
			draw_line(o + Vector2(0.5, 0.12) * s, o + Vector2(0.5, 0.62) * s, c, w)
			draw_colored_polygon(PackedVector2Array([o + Vector2(0.54, 0.14) * s, o + Vector2(0.82, 0.54) * s, o + Vector2(0.54, 0.54) * s]), c)
		&"system":
			_rrect(o, s, Rect2(0.1, 0.16, 0.8, 0.54), c, w)
			draw_line(o + Vector2(0.5, 0.7) * s, o + Vector2(0.5, 0.84) * s, c, w)
			draw_line(o + Vector2(0.3, 0.86) * s, o + Vector2(0.7, 0.86) * s, c, w)
			draw_line(o + Vector2(0.24, 0.36) * s, o + Vector2(0.36, 0.44) * s, c, w)
			draw_line(o + Vector2(0.36, 0.44) * s, o + Vector2(0.24, 0.52) * s, c, w)
			draw_line(o + Vector2(0.42, 0.54) * s, o + Vector2(0.6, 0.54) * s, c, w)
		&"heart":
			var hp := GameUi.HeartsBar.heart_points(Vector2.ZERO)
			for i in hp.size():
				hp[i] = o + Vector2(0.5, 0.52) * s + hp[i] * (s / 30.0)
			draw_colored_polygon(hp, Color(0.9, 0.22, 0.26))
		&"compass":
			draw_arc(o + Vector2(0.5, 0.5) * s, s * 0.4, 0, TAU, 32, c, w, true)
			draw_colored_polygon(PackedVector2Array([o + Vector2(0.5, 0.14) * s, o + Vector2(0.6, 0.5) * s, o + Vector2(0.4, 0.5) * s]), Color(0.9, 0.3, 0.28))
			draw_colored_polygon(PackedVector2Array([o + Vector2(0.5, 0.86) * s, o + Vector2(0.4, 0.5) * s, o + Vector2(0.6, 0.5) * s]), c)
		&"map":
			var pts := PackedVector2Array([Vector2(0.08, 0.2), Vector2(0.36, 0.12), Vector2(0.64, 0.22), Vector2(0.92, 0.14), Vector2(0.92, 0.8), Vector2(0.64, 0.88), Vector2(0.36, 0.78), Vector2(0.08, 0.86)])
			for i in pts.size():
				pts[i] = o + pts[i] * s
			draw_colored_polygon(pts, Color(c, 0.35))
			draw_polyline(pts + PackedVector2Array([pts[0]]), c, w, true)
			draw_line(o + Vector2(0.36, 0.12) * s, o + Vector2(0.36, 0.78) * s, c, w * 0.7)
			draw_line(o + Vector2(0.64, 0.22) * s, o + Vector2(0.64, 0.88) * s, c, w * 0.7)
			draw_circle(o + Vector2(0.5, 0.48) * s, s * 0.07, Color(0.9, 0.3, 0.28))
		&"clock":
			draw_arc(o + Vector2(0.5, 0.5) * s, s * 0.4, 0, TAU, 32, c, w, true)
			draw_line(o + Vector2(0.5, 0.5) * s, o + Vector2(0.5, 0.22) * s, c, w)
			draw_line(o + Vector2(0.5, 0.5) * s, o + Vector2(0.7, 0.6) * s, c, w)
		&"cloud":
			for b in [Vector3(0.34, 0.56, 0.18), Vector3(0.54, 0.44, 0.22), Vector3(0.72, 0.58, 0.16)]:
				draw_circle(o + Vector2(b.x, b.y) * s, s * b.z, c)
			draw_rect(Rect2(o + Vector2(0.24, 0.56) * s, Vector2(0.52, 0.18) * s), c)
			for k in 3:
				draw_line(o + Vector2(0.32 + k * 0.17, 0.8) * s, o + Vector2(0.28 + k * 0.17, 0.92) * s, Color(0.55, 0.75, 1.0), w)
		&"wind":
			for k in 3:
				var y := 0.3 + k * 0.2
				var l := 0.7 - absf(k - 1) * 0.2
				draw_line(o + Vector2(0.1, y) * s, o + Vector2(0.1 + l, y) * s, c, w)
				draw_arc(o + Vector2(0.1 + l, y - 0.07) * s, s * 0.07, -PI * 0.5, PI * 0.9, 8, c, w)
		&"pony":
			# Hufeisen
			draw_arc(o + Vector2(0.5, 0.46) * s, s * 0.3, PI * 0.82, PI * 2.18, 20, c, w * 2.2)
			for k in 6:
				var a := PI * (0.95 + k * 0.22)
				draw_circle(o + Vector2(0.5, 0.46) * s + Vector2(cos(a), sin(a)) * s * 0.3, s * 0.03, Color(0.08, 0.09, 0.12))
		&"bar":
			_rrect(o, s, Rect2(0.08, 0.38, 0.84, 0.24), c, w)
			for k in 3:
				draw_rect(Rect2(o + Vector2(0.14 + k * 0.18, 0.44) * s, Vector2(0.14, 0.12) * s), Color(0.9, 0.3, 0.28))
		&"ring":
			draw_arc(o + Vector2(0.5, 0.56) * s, s * 0.38, 0, TAU, 32, Color(0.95, 0.25, 0.22), w * 1.4, true)
			draw_line(o + Vector2(0.5, 0.2) * s, o + Vector2(0.5, 0.5) * s, Color(0.95, 0.25, 0.22), w * 1.6)
			draw_circle(o + Vector2(0.5, 0.64) * s, s * 0.05, Color(0.95, 0.25, 0.22))
		&"moon":
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.36, c)
			draw_circle(o + Vector2(0.64, 0.4) * s, s * 0.3, Color(0.10, 0.11, 0.15))
		&"stack":
			for k in 3:
				var y := 0.64 - k * 0.2
				draw_colored_polygon(PackedVector2Array([o + Vector2(0.5, y - 0.12) * s, o + Vector2(0.88, y) * s, o + Vector2(0.5, y + 0.12) * s, o + Vector2(0.12, y) * s]), c if k % 2 == 0 else Color(c, 0.6))
		&"slots":
			for k in 4:
				_rrect(o, s, Rect2(0.04 + k * 0.24, 0.36, 0.2, 0.28), c, w * 0.8)
			draw_rect(Rect2(o + Vector2(0.3, 0.42) * s, Vector2(0.12, 0.16) * s), c)
		&"text":
			for k in 4:
				draw_line(o + Vector2(0.14, 0.24 + k * 0.17) * s, o + Vector2(0.86 - (0.24 if k == 3 else 0.0), 0.24 + k * 0.17) * s, c, w)
		&"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + PI * i / 5.0
				var r := 0.42 if i % 2 == 0 else 0.18
				pts.append(o + Vector2(0.5 + r * cos(a), 0.54 + r * sin(a)) * s)
			draw_colored_polygon(pts, c)
		&"crosshair":
			draw_arc(o + Vector2(0.5, 0.5) * s, s * 0.3, 0, TAU, 28, c, w, true)
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				draw_line(o + (Vector2(0.5, 0.5) + d * 0.18) * s, o + (Vector2(0.5, 0.5) + d * 0.44) * s, c, w)
		&"mountains":
			draw_colored_polygon(PackedVector2Array([o + Vector2(0.04, 0.84) * s, o + Vector2(0.36, 0.3) * s, o + Vector2(0.56, 0.6) * s, o + Vector2(0.7, 0.42) * s, o + Vector2(0.96, 0.84) * s]), Color(c, 0.55))
			draw_colored_polygon(PackedVector2Array([o + Vector2(0.36, 0.3) * s, o + Vector2(0.45, 0.45) * s, o + Vector2(0.27, 0.45) * s]), Color(1, 1, 1, 0.9))
		&"snow":
			var col := Color(0.7, 0.88, 1.0)
			for k in 3:
				var a := PI * k / 3.0
				var d := Vector2(cos(a), sin(a)) * 0.4
				draw_line(o + (Vector2(0.5, 0.5) - d) * s, o + (Vector2(0.5, 0.5) + d) * s, col, w)
		&"search":
			draw_arc(o + Vector2(0.42, 0.42) * s, s * 0.26, 0, TAU, 24, c, w * 1.2, true)
			draw_line(o + Vector2(0.61, 0.61) * s, o + Vector2(0.88, 0.88) * s, c, w * 1.8)
		&"help":
			draw_arc(o + Vector2(0.5, 0.5) * s, s * 0.42, 0, TAU, 32, c, w, true)
			var f := get_theme_default_font()
			var fsz := int(s * 0.62)
			var tw := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			draw_string(f, o + Vector2(s * 0.5 - tw * 0.5, s * 0.5 + fsz * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, c)
		&"mouse_l", &"mouse_r", &"mouse_w":
			_mouse(o, s, c, w)
		&"arrows":
			var m := o + Vector2(0.5, 0.5) * s
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var tip: Vector2 = m + d * s * 0.42
				var base: Vector2 = m + d * s * 0.16
				var side := Vector2(-d.y, d.x) * s * 0.13
				draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), c)
		_:
			draw_arc(o + Vector2(0.5, 0.5) * s, s * 0.4, 0, TAU, 28, c, w, true)
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.08, c)

## Maus von oben: Koerper, Mittelfuge, die gemeinte Taste (oder das Rad) hervorgehoben.
func _mouse(o: Vector2, s: float, c: Color, w: float) -> void:
	var body := Rect2(0.24, 0.08, 0.52, 0.84)
	var hi := Color(1.0, 0.62, 0.2)
	if kind == &"mouse_l":
		_rrect_fill(o, s, Rect2(0.24, 0.08, 0.26, 0.36), hi)
	elif kind == &"mouse_r":
		_rrect_fill(o, s, Rect2(0.5, 0.08, 0.26, 0.36), hi)
	_rrect(o, s, body, c, w)
	draw_line(o + Vector2(0.24, 0.44) * s, o + Vector2(0.76, 0.44) * s, c, w * 0.8)
	draw_line(o + Vector2(0.5, 0.08) * s, o + Vector2(0.5, 0.44) * s, c, w * 0.8)
	if kind == &"mouse_w":
		_rrect_fill(o, s, Rect2(0.44, 0.14, 0.12, 0.22), hi)

func _rrect(o: Vector2, s: float, r: Rect2, c: Color, w: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = c
	sb.set_border_width_all(int(ceil(w)))
	sb.set_corner_radius_all(int(s * minf(r.size.x, r.size.y) * 0.3))
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(o + r.position * s, r.size * s))

func _rrect_fill(o: Vector2, s: float, r: Rect2, c: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(s * minf(r.size.x, r.size.y) * 0.35))
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(o + r.position * s, r.size * s))

func _ellipse(center: Vector2, radii: Vector2, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, c)
