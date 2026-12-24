class_name Stamina
extends RefCounted

## T400: Ausdauer 0-100. Sprinten, Springen und Klettern kosten, nach einer kurzen Pause kommt sie zurueck; satt (T384) erholt man sich schneller.
## Rein lokal und nicht im Spielstand: jeder Start ist voll. Kein Tod, keine Strafe beim Bauen oder Kaempfen.
## Ein laufender Sprint geht bis 0. Neu beginnen kann man ihn erst ab LOW; wer ausser Atem ist, muss ausserdem Shift einmal loslassen.

signal exhausted   ## "Ausser Atem" - genau einmal je Erschoepfung

const MAX := 100.0
const SPRINT_COST := 12.0    ## je s: volle Leiste = 8,3 s
const SWIM_COST := 2.0       ## je s, nur beim Sprinten im Wasser
const CLIMB_COST := 4.0      ## je s, Leiter und Steigeisen
const JUMP_COST := 5.0
const REST_DELAY := 1.5      ## s ohne Verbrauch bis zur Erholung
const REGEN_REST := 8.0      ## je s
const REGEN_WALK := 3.0
const REGEN_WATER := 4.0
const STEW_X := 1.25
const BREAD_X := 1.5
const LOW := 5.0             ## darunter beginnt kein Sprint
const LOCK_S := 2.0          ## so lange nach der Erschoepfung geht gar nichts
const LINGER_S := 2.0        ## so lange leuchtet der Balken nach

var value := MAX
var satiety: Satiety         ## null = ohne Mahlzeit
var vitals: Vitals           ## T542: solange ein Eintopf wirkt, kostet nichts
var cold_x := 1.0            ## T401: in der Kaelte erholt man sich halb so schnell
var lock := 0.0              ## Rest der Sperre (s)
var _show := 0.0
var _rest := REST_DELAY
var _running := false
var _winded := false         ## erst Shift loslassen

## Darf in diesem Schritt gesprintet werden? `held` = Shift, `moving` = es gibt etwas zu rennen (zu Fuss oder schwimmend, mit Richtung).
func gate(held: bool, moving: bool) -> bool:
	if not held:
		_winded = false
	if not held or not moving or _winded or lock > 0.0:
		_running = false
		return false
	if not _running and value < LOW:
		_tire()
		return false
	_running = true
	return true

## Nach dem Schritt: `cost` = laufender Verbrauch je s (0 = keiner), `jumped` = Absprung in diesem Schritt.
func advance(dt: float, cost: float, jumped: bool, walking: bool, in_water: bool) -> void:
	lock = maxf(lock - dt, 0.0)
	if vitals != null and vitals.stew_works():
		cost = 0.0
		jumped = false
	var used := cost * dt + (JUMP_COST if jumped else 0.0)
	if used > 0.0:
		value = maxf(value - used, 0.0)
		_rest = 0.0
		if _running and value <= 0.0:
			_tire()
	else:
		var before := _rest
		_rest += dt
		if _rest > REST_DELAY:
			var rate := REGEN_WATER if in_water else (REGEN_WALK if walking else REGEN_REST)
			value = minf(value + rate * regen_factor() * cold_x * (_rest - maxf(before, REST_DELAY)), MAX)
	if cost > 0.0 or lock > 0.0:
		_show = LINGER_S
	else:
		_show = maxf(_show - dt, 0.0)

## T368: ausgeschlafen - volle Leiste, keine Sperre.
func fill() -> void:
	value = MAX
	lock = 0.0
	_winded = false

func regen_factor() -> float:
	if satiety == null or not satiety.full():
		return 1.0
	return BREAD_X if satiety.food == &"bread" else STEW_X

## Balken zeigen? Nur beim Sprinten, Klettern oder ausser Atem (mit Nachleuchten), nie bei vollem Wert.
func visible() -> bool:
	return _show > 0.0 and value < MAX

func _tire() -> void:
	lock = LOCK_S
	_winded = true
	_running = false
	_show = LINGER_S
	exhausted.emit()
