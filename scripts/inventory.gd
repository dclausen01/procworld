class_name Inventory
extends RefCounted

## Material -> Anzahl. Startet leer; Mengen werden nie negativ.

var items := {}

func count(material: StringName) -> int:
	return items.get(material, 0)

func add(material: StringName, amount: int) -> void:
	items[material] = count(material) + maxi(amount, 0)

func is_empty() -> bool:
	for k in items:
		if items[k] > 0:
			return false
	return true

## Anzeige: alle drei Sorten, auch bei 0.
func hud_text() -> String:
	return "Holz %d   Stein %d   Faser %d" % [count(&"wood"), count(&"stone"), count(&"fiber")]
