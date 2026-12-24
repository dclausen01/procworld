class_name Vitals
extends RefCounted

## T60/T158: Leben des Spielers in VIERTELN: ein Herz = 4 Viertel, drei Herzen = 12 Viertel (mit dem Bernsteinherz, T159, vier Herzen = 16).
## Treffer kosten Viertel (Werte je Gegner und Variante: Creatures.dmg_of); danach kurze Schonzeit (gilt nur fuer einzelne Treffer, nicht fuer
## andauernden Schaden wie kaltes Wasser, T160: drain). Ohne Treffer fuellen sich die Viertel langsam auf. Bei 0 kommt `fainted` (Ohnmacht): die Welt
## setzt den Spieler an den Startpunkt zurueck und ruft restore(); das Inventar bleibt unberuehrt (Vitals kennt es gar nicht). Zeit nur ueber advance(dt).

signal changed
signal fainted
signal hit_taken(n: int)   ## T183: ein gezaehlter Treffer (nicht drain, nicht waehrend der Schonzeit)

const QUARTERS := 4          ## Viertel je Herz
const MAX_HEARTS := 3        ## Grundausstattung (ohne Bernsteinherz)
const INVULN_S := 1.0        ## Schonzeit nach einem Treffer
const REGEN_DELAY_S := 15.0  ## so lange ohne Treffer, bevor Viertel nachwachsen
const REGEN_EVERY_S := 10.0  ## danach ein Viertel je so viele Sekunden (T545: ein Herz in 40 s; Thymian im Sitzen: in 20 s)

var max_hearts := MAX_HEARTS   ## T159: 4 mit Bernsteinherz
var quarters := MAX_HEARTS * QUARTERS
var invuln := 0.0
var since_hit := 1e9
var _regen := 0.0
var no_regen := false   ## T401: in beissender Kaelte waechst nichts nach (Heilung durch Essen wirkt weiter)
## T191: Heilung ueber Zeit (Eintopf): noch zu gebende Viertel, Abstand je Viertel, Uhr bis zum naechsten. Laeuft neben dem Nachwachsen, auch nach Treffern.
var heal_left := 0
var heal_every := 5.0
var _heal_t := 0.0
var _heal_stew := false   ## T542: die laufende Heilung kommt vom Eintopf (nicht vom Brot)

## Abgeleitet: angefangene Herzen (aufgerundet). Setzen setzt ganze Herzen (Pruefstand: auffuellen).
var hearts: int:
	get:
		return ceili(float(quarters) / QUARTERS)
	set(v):
		quarters = clampi(v * QUARTERS, 0, max_quarters())
		changed.emit()

func max_quarters() -> int:
	return heart_slots() * QUARTERS

## Ein Treffer von `n` Vierteln. Gibt true, wenn er zaehlte (nicht waehrend der Schonzeit).
func damage(n: int = QUARTERS) -> bool:
	if invuln > 0.0 or quarters <= 0 or n <= 0:
		return false
	_take(n)
	invuln = INVULN_S
	hit_taken.emit(n)
	return true

## T160: andauernder Schaden (z. B. kaltes Wasser): laeuft an der Schonzeit vorbei und setzt keine; setzt das Nachwachsen zurueck. true, wenn abgezogen.
func drain(n: int = 1) -> bool:
	if quarters <= 0 or n <= 0:
		return false
	_take(n)
	return true

func _take(n: int) -> void:
	quarters = maxi(quarters - n, 0)
	since_hit = 0.0
	_regen = 0.0
	changed.emit()
	if quarters <= 0:
		fainted.emit()

## T191: `n` Viertel gleichmaessig ueber `seconds` (das erste nach seconds/n). Bei vollen Herzen endet die Wirkung.
func heal_over(n: int, seconds: float, stew := false) -> void:
	_heal_stew = stew
	heal_left = maxi(n, 0)
	heal_every = seconds / maxf(float(n), 1.0)
	_heal_t = 0.0

## T542: Wirkt gerade ein (normaler) Eintopf? Dann kostet nichts Ausdauer.
func stew_works() -> bool:
	return _heal_stew and heal_left > 0

## T368: `n` Viertel sofort (ausgeruht am Feuer), nie ueber das Maximum.
func give(n: int) -> void:
	if n <= 0 or quarters >= max_quarters():
		return
	quarters = mini(quarters + n, max_quarters())
	changed.emit()

func restore() -> void:
	heal_left = 0
	_heal_t = 0.0
	quarters = max_quarters()
	invuln = 0.0
	since_hit = 1e9
	_regen = 0.0
	changed.emit()

## T321: Wirkung eines Kraeuter-Eintopfs, immer nur eine. rosemary: ein Herz ueber dem Maximum; sage: halber Kaelteschaden (ColdWater);
## thyme: im Sitzen doppeltes Nachwachsen (sitting setzt die Welt); mugwort: doppelter Wasserschlauch (WaterSkin.cap).
var buff := &""
var buff_left := 0.0
var sitting := false

## Herzen samt Rosmarin-Herz.
func heart_slots() -> int:
	return max_hearts + (1 if buff == &"rosemary" else 0)

## Neue Wirkung ersetzt die alte. id &"" = keine; Viertel ueber dem Maximum verfallen.
func set_buff(id: StringName, seconds: float) -> void:
	var had := buff == &"rosemary"
	buff = id
	buff_left = seconds if id != &"" else 0.0
	if id == &"rosemary" and not had and quarters > 0:
		quarters += QUARTERS
	quarters = mini(quarters, max_quarters())
	changed.emit()

## T159: Hoechstzahl der Herzen aendern (vierte Herz), aufgefuellt.
func set_max_hearts(n: int) -> void:
	max_hearts = n
	restore()

func advance(dt: float) -> void:
	invuln = maxf(invuln - dt, 0.0)
	if buff != &"":
		buff_left -= dt
		if buff_left <= 0.0:
			set_buff(&"", 0.0)
	if heal_left > 0:
		_heal_t += dt
		var healed := false
		while heal_left > 0 and _heal_t >= heal_every - 1e-6:
			_heal_t -= heal_every
			heal_left -= 1
			if quarters > 0 and quarters < max_quarters():
				quarters += 1
				healed = true
			if quarters >= max_quarters():
				heal_left = 0
		if healed:
			changed.emit()
	var before := since_hit
	since_hit += dt
	if quarters > 0 and quarters < max_quarters() and since_hit >= REGEN_DELAY_S and not no_regen:
		_regen += minf(dt, since_hit - maxf(before, REGEN_DELAY_S)) * (2.0 if sitting and buff == &"thyme" else 1.0)   # nur die Zeit nach der Wartefrist zaehlt (auch bei grossen Schritten)
		var grew := false
		while _regen >= REGEN_EVERY_S - 1e-6 and quarters < max_quarters():
			_regen -= REGEN_EVERY_S
			quarters += 1
			grew = true
		if grew:
			changed.emit()
	else:
		_regen = 0.0

## T191: laufende Heilung im Spielstand.
func to_dict() -> Dictionary:
	return {"heal_left": heal_left, "heal_every": heal_every, "heal_t": _heal_t, "heal_stew": _heal_stew, "buff": str(buff), "buff_left": buff_left}

func restore_heal(d: Dictionary) -> void:
	heal_left = int(d.get("heal_left", 0))
	heal_every = float(d.get("heal_every", 5.0))
	_heal_t = float(d.get("heal_t", 0.0))
	_heal_stew = bool(d.get("heal_stew", heal_every < 10.0))   # Staende vor T542: Eintopf heilt alle 5 s, Brot nach 20 s
	var full := quarters >= max_quarters()
	buff = StringName(str(d.get("buff", "")))
	buff_left = float(d.get("buff_left", 0.0))
	if full:
		quarters = max_quarters()   # T321: mit Rosmarin-Herz wieder voll
	changed.emit()
