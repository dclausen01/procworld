class_name Inventory
extends RefCounted

## Material -> Anzahl. Startet leer; Mengen werden nie negativ.

var items := {}

## T69: Limit je Grundmaterial (Holz, Stein, Faser). `base_cap` < 0 = unbegrenzt (Tests, Renders); die Welt setzt BASE_CAP.
## `cap_bonus` kommt von Lagerkisten (Builder). Zusatzstoffe wie Wachs zaehlen nicht ins Grundlimit.
const BASE_CAP := 60
const CAPPED: Array[StringName] = [&"wood", &"stone", &"fiber"]
var base_cap := -1
var cap_bonus := 0

func capacity() -> int:
	return -1 if base_cap < 0 else base_cap + cap_bonus

func is_full(material: StringName) -> bool:
	return capacity() >= 0 and material in CAPPED and count(material) >= capacity()

func count(material: StringName) -> int:
	return items.get(material, 0)

## Legt `amount` hinein, hoechstens bis zum Limit; gibt die aufgenommene Menge zurueck. Bestand ueber dem Limit (Kiste abgerissen, Spielstand) bleibt.
func add(material: StringName, amount: int) -> int:
	var n := maxi(amount, 0)
	if capacity() >= 0 and material in CAPPED:
		n = clampi(capacity() - count(material), 0, n)
	items[material] = count(material) + n
	return n

func is_empty() -> bool:
	for k in items:
		if items[k] > 0:
			return false
	return true

## Anzeige: alle drei Sorten, auch bei 0.
func hud_text() -> String:
	return "Holz %d   Stein %d   Faser %d" % [count(&"wood"), count(&"stone"), count(&"fiber")]
