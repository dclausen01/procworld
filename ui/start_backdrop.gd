class_name StartBackdrop
extends Control
## T350: Gemalter Hintergrund des Startbildschirms im Stil der Welt (runde, weiche Formen wie T255/T341): Morgenhimmel mit Sonne,
## runde Wolken, drei Reihen Inseln mit Dunst (je ferner, desto blasser), Meer mit sanften Wellen, auf der nahen Insel runde Baeume.
## Kein 3D, keine Texturen: alles in _draw, langsam bewegt (Wolken, Wellen). Links ein dunkler Verlauf, damit die Tafel lesbar bleibt.

const SKY_TOP := Color(0.13, 0.22, 0.40)
const SKY_MID := Color(0.42, 0.58, 0.76)
const SKY_LOW := Color(0.98, 0.80, 0.60)
const SEA_TOP := Color(0.36, 0.56, 0.66)
const SEA_LOW := Color(0.08, 0.20, 0.30)
const HORIZON := 0.60   ## Anteil der Hoehe, auf dem der Horizont liegt
var t := 0.0
var animate := true

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	if animate:
		t += delta
		queue_redraw()

func _band(y0: float, y1: float, c0: Color, c1: Color) -> void:
	var w := size.x
	draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]), PackedColorArray([c0, c0, c1, c1]))

## Huegelkante: Summe weicher Buckel (Kosinus-Glocken), ergibt runde Kuppen ohne Spitzen.
func _hill_y(x: float, base: float, bumps: Array) -> float:
	var y := base
	for b in bumps:
		var d: float = (x - float(b[0]) * size.x) / (float(b[1]) * size.x)
		if absf(d) < 1.0:
			y -= float(b[2]) * size.y * (0.5 + 0.5 * cos(d * PI))
	return y

func _island(base: float, bumps: Array, col: Color, foot: float) -> void:
	var pts := PackedVector2Array()
	var steps := 96
	for i in steps + 1:
		var x := size.x * float(i) / steps
		pts.append(Vector2(x, _hill_y(x, base, bumps)))
	pts.append(Vector2(size.x, base + foot))
	pts.append(Vector2(0, base + foot))
	draw_colored_polygon(pts, col)

func _cloud(c: Vector2, s: float, a: float) -> void:
	var col := Color(1.0, 0.97, 0.93, a)
	for p in [[-1.1, 0.25, 0.55], [-0.45, -0.1, 0.8], [0.35, 0.0, 0.7], [1.0, 0.25, 0.5], [0.0, 0.3, 0.6]]:
		draw_circle(c + Vector2(float(p[0]), float(p[1])) * s, float(p[2]) * s, col)

func _tree(foot: Vector2, s: float, crown: Color) -> void:
	draw_rect(Rect2(foot.x - s * 0.08, foot.y - s * 0.9, s * 0.16, s * 0.9), Color(0.30, 0.22, 0.16))
	draw_circle(foot + Vector2(0, -s * 1.15), s * 0.55, crown)
	draw_circle(foot + Vector2(-s * 0.28, -s * 0.9), s * 0.38, crown.darkened(0.12))
	draw_circle(foot + Vector2(s * 0.3, -s * 0.95), s * 0.40, crown.darkened(0.06))
	draw_circle(foot + Vector2(-s * 0.12, -s * 1.35), s * 0.22, crown.lightened(0.18))

## Kleines Segelboot (rundes Segel, wie die Boote im Spiel aus der Ferne).
func _boat(p: Vector2, s: float) -> void:
	var hull := PackedVector2Array()
	for i in 13:
		var a := PI * float(i) / 12.0
		hull.append(p + Vector2(cos(a) * s * 0.9, sin(a) * s * 0.28))
	draw_colored_polygon(hull, Color(0.42, 0.28, 0.18))
	draw_line(p, p + Vector2(0, -s * 1.3), Color(0.30, 0.22, 0.16), maxf(1.5, s * 0.06), true)
	var sail := PackedVector2Array([p + Vector2(s * 0.06, -s * 1.25)])
	for i in 9:
		var a := -PI * 0.5 + PI * float(i) / 8.0
		sail.append(p + Vector2(s * 0.06 + cos(a) * s * 0.55, -s * 0.72 + sin(a) * s * 0.53))
	draw_colored_polygon(sail, Color(0.98, 0.95, 0.88))
	draw_line(p + Vector2(-s * 0.8, s * 0.32), p + Vector2(s * 0.8, s * 0.32), Color(1, 1, 1, 0.25), 1.5, true)

func _draw() -> void:
	var w := size.x
	var h := size.y
	var hz := h * HORIZON
	_band(0, hz * 0.55, SKY_TOP, SKY_MID)
	_band(hz * 0.55, hz, SKY_MID, SKY_LOW)
	# Sonne mit weichem Hof
	var sun := Vector2(w * 0.74, hz - h * 0.09)
	for k in 24:
		draw_circle(sun, h * (0.20 - 0.006 * k), Color(1.0, 0.86, 0.6, 0.018))
	draw_circle(sun, h * 0.048, Color(1.0, 0.93, 0.78))
	# Wolken (ziehen langsam)
	for c in [[0.18, 0.13, 0.055, 0.50, 6.0], [0.55, 0.08, 0.07, 0.42, 4.0], [0.88, 0.20, 0.05, 0.55, 7.5], [0.38, 0.27, 0.035, 0.35, 5.0]]:
		var x := fposmod(float(c[0]) * w + t * float(c[4]), w * 1.2) - w * 0.1
		_cloud(Vector2(x, float(c[1]) * h), float(c[2]) * h, float(c[3]))
	# Meer
	_band(hz, h, SEA_TOP, SEA_LOW)
	# Inseln: fern (Dunst), mittel, nah
	_island(hz + 2, [[0.10, 0.10, 0.05], [0.30, 0.12, 0.08], [0.62, 0.09, 0.045], [0.93, 0.11, 0.07]], Color(0.52, 0.62, 0.70), 6)
	_island(hz + h * 0.05, [[0.48, 0.16, 0.13], [0.62, 0.12, 0.09], [0.80, 0.10, 0.05]], Color(0.36, 0.52, 0.46), 10)
	# Glanzstreifen der Sonne auf dem Wasser
	for k in 7:
		var y := hz + h * (0.10 + 0.035 * k)
		var ww := w * (0.05 + 0.018 * k) * (1.0 + 0.15 * sin(t * 0.8 + k))
		draw_line(Vector2(sun.x - ww * 0.5, y), Vector2(sun.x + ww * 0.5, y), Color(1.0, 0.9, 0.7, 0.22 - 0.025 * k), 2.0 + k * 0.4, true)
	# nahe Insel rechts unten mit Strand und runden Baeumen
	_boat(Vector2(w * 0.58, hz + h * 0.13 + sin(t * 1.2) * 1.5), h * 0.05)
	var near_base := h * 1.0
	var near := [[0.80, 0.26, 0.16], [1.0, 0.20, 0.14], [0.64, 0.12, 0.05]]
	_island(near_base + h * 0.012, near, Color(0.86, 0.78, 0.58), h * 0.1)   # Sandsaum
	_island(near_base, near, Color(0.30, 0.50, 0.30), h * 0.1)
	for tr in [[0.70, 0.050, Color(0.24, 0.46, 0.26)], [0.75, 0.065, Color(0.20, 0.42, 0.22)], [0.80, 0.055, Color(0.27, 0.50, 0.28)], [0.86, 0.075, Color(0.21, 0.44, 0.24)], [0.92, 0.060, Color(0.25, 0.48, 0.27)], [0.965, 0.07, Color(0.22, 0.43, 0.23)]]:
		var x := float(tr[0]) * w
		_tree(Vector2(x, _hill_y(x, near_base, near) + h * 0.012), float(tr[1]) * h, tr[2])
	# sanfte Wellen
	for k in 9:
		var y := hz + h * 0.03 + k * h * 0.035
		var x0 := fposmod(k * 173.0 + t * (8.0 + k), w * 0.9)
		var pts := PackedVector2Array()
		for i in 13:
			var x := x0 + i * w * 0.006
			pts.append(Vector2(x, y + sin(i * 0.5 + t * 1.5 + k) * 1.5))
		draw_polyline(pts, Color(1, 1, 1, 0.10 + 0.01 * k), 1.6, true)
	# Lesbarkeit: dunkler Verlauf von links
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.55, 0), Vector2(w * 0.55, h), Vector2(0, h)]),
		PackedColorArray([Color(0.03, 0.05, 0.09, 0.6), Color(0.03, 0.05, 0.09, 0.0), Color(0.03, 0.05, 0.09, 0.0), Color(0.03, 0.05, 0.09, 0.6)]))
