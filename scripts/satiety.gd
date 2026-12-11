class_name Satiety
extends Node

## T384: Saettigung ist ein Buff, kein Hunger: nach einer Mahlzeit laeuft eine Restzeit (Eintopf 10 min, Brot 20 min Spielzeit), im HUD ein
## kleines Zeichen mit Restzeit. Ohne Essen passiert nichts - keine Meldung, keine Einbusse. Eine kuerzere Mahlzeit verkuerzt nie die Restzeit.
## T400: wer satt ist, erholt seine Ausdauer schneller (Stamina.regen_factor). In der Kaelte waermt eine Mahlzeit (Frost, T401).

const STEW_S := 600.0
const BREAD_S := 1200.0

var left := 0.0              ## Restzeit (s)
var food: StringName = &""   ## was gerade wirkt (&"stew" | &"bread" | &"")

func _init() -> void:
	name = "Satiety"

func full() -> bool:
	return left > 0.0

func meal(kind: StringName) -> void:
	var d := BREAD_S if kind == &"bread" else STEW_S
	if d > left:
		left = d
		food = kind

func advance(dt: float) -> void:
	if left <= 0.0:
		return
	left = maxf(left - dt, 0.0)
	if left <= 0.0:
		food = &""

func _process(delta: float) -> void:
	advance(delta)

## Restzeit als "m:ss".
func text() -> String:
	var s := ceili(left)
	return "%d:%02d" % [s / 60, s % 60]

func to_dict() -> Dictionary:
	return {"left": snappedf(left, 0.1), "food": str(food)}

func restore(d: Dictionary) -> void:
	left = clampf(float(d.get("left", 0.0)), 0.0, BREAD_S)
	food = StringName(str(d.get("food", ""))) if left > 0.0 else &""
