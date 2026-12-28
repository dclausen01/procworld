class_name Interactions
extends RefCounted

## T424: EIN Register fuer Angebote ("benutzen"). Jedes System meldet seine Angebote ueber eine Funktion (`add_provider`), die eine Liste liefert:
##   {id, text, key, reach, priority, action}  - dazu wie bisher (T171): pos (Ort; fehlt = Angebot ohne Ort), target (gleiches Ziel = ein Hinweis fuer E und
##   Shift+E), force, weak. `act` gilt weiter als Name fuer `action`; fehlt `id`, gilt `target`, sonst der Text; fehlt `priority`, gilt 0.
## `key`: &"e", &"shift_e" oder eine der Tasten in KEYS (neue Tasten eintragen, ohne dass irgendein HUD-Code geaendert wird).
## Reihenfolge: hoehere `priority` zuerst; bei gleicher Prioritaet wie bisher (T171/T191): schwach verliert, kleinster Winkel zum Fadenkreuz, dann Entfernung.
## Angezeigt werden die DREI wichtigsten Angebote. Zwei Angebote auf derselben Taste: das wichtigere gewinnt, das andere erscheint als "(2. Angebot: Text)".
## Das HUD (Interact._process) liest nur `lines()` - kein System schreibt Text ins HUD. Kein Angebot erscheint ausserhalb seiner Reichweite (`reach`, waagerecht).

const MAX_DEG := 35.0
const UNDERFOOT := 1.0
const TIE_DEG := 0.5
const SHOWN := 3
## Taste -> [Beschriftung, physical keycode, Shift]. Eine neue Taste braucht hier eine Zeile.
const KEYS := {&"e": ["E", KEY_E, false], &"shift_e": ["Shift+E", KEY_E, true], &"h": ["H", KEY_H, false]}

var _providers: Array[Callable] = []
var _info_providers: Array[Callable] = []

func add_provider(f: Callable) -> void:
	_providers.append(f)

func add_info(f: Callable) -> void:
	_info_providers.append(f)

func info() -> String:
	for f in _info_providers:
		var s: String = f.call()
		if s != "":
			return s
	return ""

static func key_label(key: StringName) -> String:
	return str((KEYS.get(key, [str(key).capitalize()]) as Array)[0])

## Alle Angebote dieser Runde mit Winkel (Grad) und Entfernung, gefiltert nach Reichweite und Blickfeld; mit id, priority, action ergaenzt.
func candidates(player: Node3D, camera: Camera3D) -> Array:
	var out := []
	if player == null:
		return out
	var pp := player.global_position
	var fwd := Vector2(-sin(float(player.get("yaw"))), -cos(float(player.get("yaw"))))
	if camera != null and camera.is_inside_tree():   # das Fadenkreuz sitzt in der Kamera: deren Blickrichtung (waagerecht) zaehlt
		var cf := -camera.global_transform.basis.z
		if Vector2(cf.x, cf.z).length() > 0.05:
			fwd = Vector2(cf.x, cf.z).normalized()
	for f in _providers:
		var offers: Array = f.call()
		for o: Dictionary in offers:
			if int(player.get("sitting_on")) >= 0 and str(o.get("target", "")) != "seat":
				continue   # T203: im Sitzen gibt es nur "Aufstehen"
			var c := o.duplicate()
			if not c.has("act") and c.has("action"):
				c["act"] = c["action"]
			c["action"] = c.get("act")
			c["id"] = str(c.get("id", c.get("target", c.get("text", ""))))
			c["priority"] = int(c.get("priority", 0))
			if bool(o.get("force", false)):
				c["deg"] = -1.0
				c["dist"] = 0.0
			elif not o.has("pos"):
				c["deg"] = MAX_DEG + 1.0   # ohne Ort: nur, wenn sonst nichts da ist
				c["dist"] = 0.0
			else:
				var p: Vector3 = o["pos"]
				var to := Vector2(p.x - pp.x, p.z - pp.z)
				var d := to.length()
				if d > float(o.get("reach", 3.0)):
					continue
				var deg := 0.0 if d < UNDERFOOT else rad_to_deg(absf(fwd.angle_to(to)))
				if deg > MAX_DEG:
					continue
				c["deg"] = deg
				c["dist"] = d
			out.append(c)
	return out

## a vor b? Prioritaet zuerst, dann die Regel von T171/T191.
static func before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["priority"]) != int(b["priority"]):
		return int(a["priority"]) > int(b["priority"])
	var aw := bool(a.get("weak", false))
	if aw != bool(b.get("weak", false)) and float((b if aw else a)["deg"]) <= MAX_DEG:   # T191: schwache Angebote verlieren gegen jedes Angebot mit Ort
		return not aw
	if absf(float(a["deg"]) - float(b["deg"])) > TIE_DEG:
		return float(a["deg"]) < float(b["deg"])
	return float(a["dist"]) < float(b["dist"])

## Sortiert (stabil: gleichwertige behalten die Reihenfolge der Quellen).
static func ordered(cs: Array) -> Array:
	var out := cs.duplicate()
	for i in range(1, out.size()):   # Einfuegesortierung: stabil, die Listen sind kurz
		var x: Dictionary = out[i]
		var j := i - 1
		while j >= 0 and before(x, out[j]):
			out[j + 1] = out[j]
			j -= 1
		out[j + 1] = x
	return out

## Ziele sind Texte oder Knoten (Katze, Hund, Esel, Dorfbewohner): Text gegen Knoten vergleichen ist in GDScript ein Laufzeitfehler, dann wirkte E gar nicht.
static func _same_target(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b

## Das Winner-Paar wie bisher (E / Shift+E, gleiches Ziel) aus der geordneten Liste: {e, shift}.
static func winners(ord: Array) -> Dictionary:
	if ord.is_empty():
		return {"e": {}, "shift": {}}
	var best: Dictionary = ord[0]
	var other := {}
	for c in ord:
		if c["key"] != best["key"] and best.has("target") and _same_target(c.get("target"), best["target"]):
			other = c
	if best["key"] == &"e":
		return {"e": best, "shift": other}
	if best["key"] == &"shift_e":
		return {"e": other, "shift": best}
	return {"e": other, "shift": {}, "best": best}   # andere Tasten: eigener Gewinner (best)

## Die Zeilen fuers HUD: erst der Hinweis wie bisher (E/Shift+E eines Ziels in einer Zeile), dann die naechsten Angebote, insgesamt SHOWN.
## Wer eine schon vergebene Taste braucht, erscheint als "(2. Angebot: Text)".
static func lines(ord: Array, win: Dictionary) -> Array:
	var out := []
	if ord.is_empty():
		return out
	var taken := {}   # Taste -> Gewinner
	var first: Array[String] = []
	var used := []
	for k in ["e", "shift"]:
		var o: Dictionary = win[k]
		if not o.is_empty():
			first.append("%s — %s" % [key_label(o["key"]), o["text"]])
			taken[o["key"]] = o
			used.append(o)
	if win.has("best"):
		var b: Dictionary = win["best"]
		first.append("%s — %s" % [key_label(b["key"]), b["text"]])
		taken[b["key"]] = b
		used.append(b)
	if not first.is_empty():
		out.append("     ".join(first))
	for c in ord:
		if out.size() >= SHOWN:
			break
		if used.has(c) or float(c["deg"]) > MAX_DEG:
			continue
		if taken.has(c["key"]):
			out.append("(2. Angebot: %s)" % c["text"])
		else:
			out.append("%s — %s" % [key_label(c["key"]), c["text"]])
			taken[c["key"]] = c
	return out
