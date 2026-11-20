class_name Crosshair
extends Control

## T54: Fadenkreuz in der Bildmitte. Zeigt, ob E bzw. Klick jetzt etwas bewirkt: ernten, Tuer, Wachs, bauen (Geist setzbar).
## Ruhig: kleine Striche in gedaempftem Weiss; bei gueltigem Ziel groesser, warm und mit Ring. Canvas-Zeichnung, keine 3D-Kosten.
## Aus bei offenem Rezeptpanel und Debug-Menue (Maus frei). Das Startmenue gibt es vor dem HUD: dort existiert kein Kreuz.
## Ziel per Blickstrahl aus der Bildmitte (Aim): das Kreuz wird nur gelb, wenn E das Objekt UNTER dem Kreuz erreicht.

const COL_IDLE := Color(1.0, 1.0, 1.0, 0.55)
const COL_VALID := Color(1.0, 0.82, 0.30, 0.95)
const COL_SHADOW := Color(0.0, 0.0, 0.0, 0.45)
const IDLE := {"gap": 5.0, "len": 6.0, "ring": 0.0, "width": 2.0}
const VALID := {"gap": 8.0, "len": 9.0, "ring": 11.0, "width": 2.5}

var builder: Builder
var gathering: Gathering
var player: Node3D
var ui: GameUi
var debug_panel: DebugPanel
var state: StringName = &"none"   ## off / none / harvest / door / hive / build
var progress := 0.0                 ## T63-Nachtrag: Ernte-Fortschritt 0..1 als Ring um das Kreuz
var _drawn: StringName = &""
var _drawn_size := Vector2.ZERO

func setup(g_ui: GameUi, b: Builder, g: Gathering, p: Node3D) -> void:
	ui = g_ui
	builder = b
	gathering = g
	player = p
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	name = "Crosshair"
	_fit()
	get_viewport().size_changed.connect(_fit)

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size

## Zustand des Ziels in der Bildmitte; reine Abfrage, aendert nichts.
func compute_state() -> StringName:
	if (ui != null and (ui.panel_open or not ui.mouse_captured)) or (debug_panel != null and debug_panel.is_open):
		return &"off"
	if builder != null and builder.active and builder.camera != null:
		var hit := builder.raycast(builder.camera.global_position, -builder.camera.global_transform.basis.z)
		if hit["hit"] and builder.ghost_target(hit["point"])["plan"]["ok"]:
			return &"build"
		return &"none"
	if builder != null and builder.camera != null:
		var cam := builder.camera
		return Aim.resolve(cam.global_position, -cam.global_transform.basis.z, gathering, builder)["kind"]
	return &"none"

static func style_of(s: StringName) -> Dictionary:
	if s == &"off":
		return {}
	var st: Dictionary = IDLE if s == &"none" else VALID
	var out := st.duplicate()
	out["color"] = COL_IDLE if s == &"none" else COL_VALID
	return out

func _process(_delta: float) -> void:
	state = compute_state()
	var pr := gathering.progress_display() if gathering != null else 0.0
	if not is_equal_approx(pr, progress):
		progress = pr
		queue_redraw()
	visible = state != &"off"
	if state != _drawn or size != _drawn_size:
		_drawn = state
		_drawn_size = size
		queue_redraw()

func _draw() -> void:
	var st := style_of(state)
	if st.is_empty():
		return
	var c := size * 0.5
	var gap: float = st["gap"]
	var ln: float = st["len"]
	var wd: float = st["width"]
	var col: Color = st["color"]
	for pass_i in 2:
		var o := Vector2(1.0, 1.0) if pass_i == 0 else Vector2.ZERO   # Schatten zuerst, damit das Kreuz auf hellem Grund lesbar bleibt
		var cc := COL_SHADOW if pass_i == 0 else col
		var w := wd + 1.0 if pass_i == 0 else wd
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + o + d * gap, c + o + d * (gap + ln), cc, w)
		if st["ring"] > 0.0:
			draw_arc(c + o, st["ring"], 0.0, TAU, 28, cc, w * 0.6)
	if progress > 0.0:
		var r := 20.0
		draw_arc(c + Vector2(1, 1), r, 0.0, TAU, 40, COL_SHADOW, 5.0)
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), 40, COL_VALID, 4.0)
