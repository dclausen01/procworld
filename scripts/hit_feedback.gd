class_name HitFeedback
extends CanvasLayer

## T183: Rueckmeldung, wenn der Spieler Schaden nimmt (Vitals.hit_taken - ein gezaehlter Treffer; geblockte Treffer erreichen Vitals.damage gar nicht,
## andauernder Schaden wie kaltes Wasser (drain) loest nichts aus). Im Koop meldet der Hub den Treffer nur dem Getroffenen (cdamage), also zeigt nur
## dessen Client etwas.
## Roter Schleier: Vollbild, Alpha 0,20, 50 ms sichtbar, dann in 30 ms aus (mindestens ein gezeichnetes Bild, auch bei sehr langsamen Bildern).
## Kamera-Wackler: h_offset/v_offset der Kamera (verschiebt die Ansicht, dreht sie nicht), 0,06 m, drei Ausschlaege, klingt ueber 0,25 s ab, danach exakt 0.
## Laeuft auch bei angehaltenem Spiel (Modals) weiter, damit nichts stehen bleibt.
const VEIL_ALPHA := 0.20
const VEIL_HOLD := 0.05
const VEIL_FADE := 0.03
const SHAKE_AMP := 0.06
const SHAKE_S := 0.25
const SHAKE_SWINGS := 3.0

var camera: Camera3D
var veil: ColorRect
var t := INF          ## Sekunden seit dem letzten Treffer (INF: ruhig)
var triggers := 0     ## Zaehler fuer Pruefungen
var _drawn := false   ## Schleier mindestens einmal gezeichnet

func _init() -> void:
	name = "HitFeedback"
	layer = 8   # ueber dem HUD, unter Fund-Hinweis (10), Spickzettel (50) und Abstimmung (60)
	process_mode = Node.PROCESS_MODE_ALWAYS
	veil = ColorRect.new()
	veil.name = "Veil"
	veil.color = Color(1.0, 0.0, 0.0, VEIL_ALPHA)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.visible = false
	add_child(veil)

## Ein Treffer: Schleier an, Wackler von vorn.
func trigger(_n: int = 1) -> void:
	triggers += 1
	t = 0.0
	_drawn = false
	veil.color.a = VEIL_ALPHA
	veil.visible = true
	_apply_shake()
	RenderingServer.frame_post_draw.connect(_on_drawn, CONNECT_ONE_SHOT)

func _on_drawn() -> void:
	_drawn = true

func _process(delta: float) -> void:
	advance(delta)

func active() -> bool:
	return t < SHAKE_S or veil.visible

## Zeit fortschreiben (Pruefstand: von Hand mit festen Schritten).
func advance(dt: float) -> void:
	if t == INF:
		return
	t += dt
	if t < VEIL_HOLD:
		veil.color.a = VEIL_ALPHA
	elif t < VEIL_HOLD + VEIL_FADE:
		veil.color.a = VEIL_ALPHA * (1.0 - (t - VEIL_HOLD) / VEIL_FADE)
	elif _drawn:
		veil.visible = false
	_apply_shake()
	if t >= SHAKE_S and not veil.visible:
		t = INF

## Versatz der Ansicht zum Zeitpunkt t (Meter, x = waagerecht, y = senkrecht); ab SHAKE_S exakt null.
static func shake_at(s: float) -> Vector2:
	if s >= SHAKE_S or s < 0.0:
		return Vector2.ZERO
	var decay := 1.0 - s / SHAKE_S
	var ph := TAU * SHAKE_SWINGS * s / SHAKE_S
	return Vector2(sin(ph), 0.5 * sin(ph + 1.3)) * SHAKE_AMP * decay

func _apply_shake() -> void:
	if camera == null or not is_instance_valid(camera):
		return
	var o := shake_at(t)
	camera.h_offset = o.x
	camera.v_offset = o.y
