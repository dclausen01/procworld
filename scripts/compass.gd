class_name Compass
extends Control

## T71: Kompassband oben im HUD (Zweig ERKUNDUNG). Norden = -z, Osten = +x. Peilung in Grad (0 = N, 90 = O) aus dem Blickwinkel des Spielers:
## Blick = Basis(UP, yaw) * (0, 0, -1) = (-sin yaw, 0, -cos yaw), also Peilung = -yaw.

const HALF_FOV := 70.0   ## sichtbarer Bereich je Seite (Grad)
const MARKS := {0: "N", 45: "NO", 90: "O", 135: "SO", 180: "S", 225: "SW", 270: "W", 315: "NW"}

var yaw := 0.0
var unlocked := true   ## T240: Band ohne Fund; set_state kann es fuer Sonderfaelle weiter abschalten

static func bearing_deg(yaw_rad: float) -> float:
	return fposmod(-rad_to_deg(yaw_rad), 360.0)

## Beschriftungen im Band: [{label, x}] mit x = -1 (links) .. +1 (rechts), 0 = Blickrichtung.
static func ticks(yaw_rad: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var b := bearing_deg(yaw_rad)
	for deg in MARKS:
		var d := fposmod(float(deg) - b + 180.0, 360.0) - 180.0
		if absf(d) <= HALF_FOV:
			out.append({"label": MARKS[deg], "x": d / HALF_FOV})
	return out

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(420, 34)
	_fit()
	get_viewport().size_changed.connect(_fit)
	visible = true   # T240: von Anfang an sichtbar

## Unter einer CanvasLayer liefern Anker keine Flaeche (siehe GameUi._fit): Mitte oben von Hand, unter Herzen und Hinweiszeile.
func _fit() -> void:
	position = Vector2((get_viewport_rect().size.x - size.x) * 0.5, 52.0)

func set_state(new_yaw: float, is_unlocked: bool) -> void:
	if not is_equal_approx(new_yaw, yaw) or is_unlocked != unlocked:
		yaw = new_yaw
		unlocked = is_unlocked
		queue_redraw()
	visible = unlocked

func _draw() -> void:
	var w := size.x
	draw_rect(Rect2(0, 0, w, size.y), Color(0, 0, 0, 0.35))
	var font := ThemeDB.fallback_font
	for t in ticks(yaw):
		var x := w * 0.5 + float(t["x"]) * w * 0.5
		var north: bool = t["label"] == "N"
		draw_line(Vector2(x, 20), Vector2(x, size.y - 4), Color(1, 1, 1, 0.8), 2.0 if north else 1.0)
		draw_string(font, Vector2(x - 20, 16), t["label"], HORIZONTAL_ALIGNMENT_CENTER, 40, 16, Color(1.0, 0.45, 0.35) if north else Color(1, 1, 1))
	draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, 6), Color(0.98, 0.80, 0.25), 3.0)
