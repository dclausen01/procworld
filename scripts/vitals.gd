class_name Vitals
extends RefCounted

## T60: Herzen des Spielers. Drei Herzen; Treffer kosten eins (danach kurze Unverwundbarkeit), ohne Treffer fuellen sie sich langsam auf.
## Bei null Herzen kommt `fainted` (Ohnmacht): die Welt setzt den Spieler an den Startpunkt zurueck und ruft restore(); das Inventar bleibt
## unberuehrt (Vitals kennt es gar nicht). Zeit laeuft nur ueber advance(dt).

signal changed
signal fainted

const MAX_HEARTS := 3
const INVULN_S := 1.0        ## Schonzeit nach einem Treffer
const REGEN_DELAY_S := 15.0  ## so lange ohne Treffer, bevor Herzen nachwachsen
const REGEN_EVERY_S := 20.0  ## danach ein Herz je so viele Sekunden

var hearts := MAX_HEARTS
var invuln := 0.0
var since_hit := 1e9
var _regen := 0.0

## Ein Treffer. Gibt true, wenn er zaehlte (nicht waehrend der Schonzeit).
func damage(n: int = 1) -> bool:
	if invuln > 0.0 or hearts <= 0:
		return false
	hearts = maxi(hearts - n, 0)
	invuln = INVULN_S
	since_hit = 0.0
	_regen = 0.0
	changed.emit()
	if hearts <= 0:
		fainted.emit()
	return true

func restore() -> void:
	hearts = MAX_HEARTS
	invuln = 0.0
	since_hit = 1e9
	_regen = 0.0
	changed.emit()

func advance(dt: float) -> void:
	invuln = maxf(invuln - dt, 0.0)
	since_hit += dt
	if hearts > 0 and hearts < MAX_HEARTS and since_hit >= REGEN_DELAY_S:
		_regen += dt
		if _regen >= REGEN_EVERY_S:
			_regen = 0.0
			hearts += 1
			changed.emit()
