class_name DeviceGuard
extends Node

## T235: Grafikgeraet verloren (Windows-TDR: "Vulkan device was lost") darf das Spiel nicht wortlos beenden.
## 1) Ein Logger faengt die Engine-Fehlermeldung ab (jeder Thread): sofort eine Notiz user://gpu_lost.txt, dann setzt er nur ein Flag.
## 2) Im Hauptthread: Spielstand schreiben (save_game), lesbare Meldung (OS.alert, ausserdem Ueberlagerung im Fenster), Ende mit Rueckgabewert 3.
## 3) Hat das Spiel nicht mehr dazu kommen koennen (Prozess tot): die Notiz bleibt - der naechste Start zeigt die Meldung (Rest im Startskript).
## 4) Vorab: Haengt ein einzelnes Bild laenger als SPIKE_S (Vorbote des TDR), wird gesichert (hoechstens alle SAVE_GAP_S).
## Pruefstand: --force-device-lost (Nutzerargument) loest nach FORCE_AFTER_FRAMES Bildern denselben Weg ueber die echte Logger-Meldung aus.
const NOTE_PATH := "user://gpu_lost.txt"
const MESSAGE := "Der Grafiktreiber wurde zurueckgesetzt. Das Spiel wird beendet; bitte mit ProcWorld-OpenGL.bat starten. Dein Spielstand ist gesichert."
const NEEDLES := ["device was lost", "DEVICE_LOST", "device lost"]
const SPIKE_S := 1.5
const SAVE_GAP_S := 30.0
const FORCE_AFTER_FRAMES := 30
const EXIT_CODE := 3
const FORCED_WAIT_S := 20.0

class Watch extends Logger:
	var owner_ref: WeakRef
	var hit := false
	var text := ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array) -> void:
		var msg := code + " " + rationale
		for n in DeviceGuard.NEEDLES:
			if msg.containsn(n):
				if not hit:
					hit = true
					text = msg.strip_edges().left(200)
					var f := FileAccess.open(DeviceGuard.NOTE_PATH, FileAccess.WRITE)   # sofort, auch wenn der Prozess gleich stirbt
					if f != null:
						f.store_string("%d %s\n" % [Time.get_unix_time_from_system(), text])
				return

var world: Node
var watch: Watch
var forced := false
var handled := false
var frames := 0
var last_save_ms := -1000000
var spike_saves := 0
var alert_enabled := true   ## Pruefstand: kein modales Fenster
var exit_code_seen := -1
var last_note := ""

func _ready() -> void:
	name = "DeviceGuard"
	process_mode = Node.PROCESS_MODE_ALWAYS
	watch = Watch.new()
	OS.add_logger(watch)
	forced = OS.get_cmdline_user_args().has("--force-device-lost")
	if forced:
		alert_enabled = false
	# Hinweis vom vorigen Start (Prozess starb ohne Meldung)
	if FileAccess.file_exists(NOTE_PATH) and not forced:
		last_note = FileAccess.get_file_as_string(NOTE_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(NOTE_PATH))
		call_deferred("_show", "Beim letzten Mal ist der Grafiktreiber ausgefallen. Wenn das wieder passiert: ProcWorld-OpenGL.bat starten.", false)

func _exit_tree() -> void:
	if watch != null:
		OS.remove_logger(watch)

func _process(delta: float) -> void:
	frames += 1
	if forced and frames == FORCE_AFTER_FRAMES:
		push_error("Vulkan device was lost. (erzwungen: --force-device-lost)")   # derselbe Weg wie die echte Meldung: ueber den Logger
	if watch.hit and not handled:
		handle_loss()
		return
	if delta >= SPIKE_S and world != null and Time.get_ticks_msec() - last_save_ms >= int(SAVE_GAP_S * 1000.0):
		last_save_ms = Time.get_ticks_msec()
		spike_saves += 1
		world.save_game(false)

## Spielstand sichern, Meldung zeigen, beenden. Auch vom Pruefstand aufrufbar.
func handle_loss() -> void:
	handled = true
	var saved := false
	if world != null and world.has_method("save_game"):
		saved = world.save_game(false)
	var f := FileAccess.open(NOTE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("%d %s saved=%s\n" % [Time.get_unix_time_from_system(), watch.text, str(saved)])
	print("GERAETEVERLUST: %s - Spielstand %s" % [watch.text, "gesichert" if saved else "NICHT gesichert"])
	_show(MESSAGE, true)
	if alert_enabled:
		OS.alert(MESSAGE, "ProcWorld - Grafikfehler")
	await get_tree().create_timer(0.0 if alert_enabled else FORCED_WAIT_S, true, false, true).timeout   # Pruefstand: Zeit fuer Pixelprobe und Dateipruefung
	exit_code_seen = EXIT_CODE
	get_tree().quit(EXIT_CODE)

var _label: Label

func _show(text: String, fatal: bool) -> void:
	var layer := CanvasLayer.new()
	layer.name = "GpuMessage"
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.45, 0.04, 0.04, 0.92) if fatal else Color(0.12, 0.12, 0.30, 0.92)
	bg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bg.custom_minimum_size = Vector2(900, 90)
	bg.size = Vector2(900, 90)
	bg.position = Vector2((get_viewport().get_visible_rect().size.x - 900) * 0.5, 40)
	layer.add_child(bg)
	_label = Label.new()
	_label.name = "Text"
	_label.text = text
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 22)
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 14
	_label.offset_right = -14
	_label.offset_top = 10
	bg.add_child(_label)
	if not fatal:
		get_tree().create_timer(12.0).timeout.connect(func(): layer.queue_free())
