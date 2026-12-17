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
## T412: Werkzeuge (Items.Kat.WERKZEUG) liegen nie im Inventar: add() reicht sie an den Handplatz weiter (HandTool.grant, von der Welt gesetzt). Ohne Senke bleibt es beim alten Weg.
var tool_sink: Callable = Callable()
## T320: Merkliste: jedes Material, das je im Gepaeck war (schaltet Rezepte der Art `material` frei, bleibt auch nach dem Verbauen).
var seen := {}

## T320: Merkliste samt dem, was gerade im Gepaeck liegt (Zugaenge ohne add(), z. B. Tausch oder alter Spielstand).
func known() -> Dictionary:
	for m in items:
		if int(items[m]) > 0:
			seen[m] = true
	return seen

## T91: Bestand aus Spielstaenden vor dem Limit (z. B. Holz 93) -> je Material mindestens dieser Bestand als Kapazitaet.
var legacy_cap := {}

func capacity() -> int:
	return -1 if base_cap < 0 else base_cap + cap_bonus

## Kapazitaet fuer ein Material: max(Limit, beim Laden vorgefundener Altbestand).
func capacity_for(material: StringName) -> int:
	var c := capacity()
	return c if c < 0 else maxi(c, int(legacy_cap.get(material, 0)))

## Nach dem Laden aufrufen: merkt Bestand ueber dem Limit als Kapazitaet, es geht nichts verloren.
func adopt_stock() -> void:
	legacy_cap.clear()
	for m in CAPPED:
		if capacity() >= 0 and count(m) > capacity():
			legacy_cap[m] = count(m)

func is_full(material: StringName) -> bool:
	return capacity() >= 0 and material in CAPPED and count(material) >= capacity_for(material)

func count(material: StringName) -> int:
	return items.get(material, 0)

## Legt `amount` hinein, hoechstens bis zum Limit; gibt die aufgenommene Menge zurueck. Bestand ueber dem Limit (Kiste abgerissen, Spielstand) bleibt.
func add(material: StringName, amount: int) -> int:
	if tool_sink.is_valid() and Items.goes_to_hand(material):
		return int(tool_sink.call(material, amount))
	var n := maxi(amount, 0)
	if capacity() >= 0 and material in CAPPED:
		n = clampi(capacity_for(material) - count(material), 0, n)
	items[material] = count(material) + n
	if n > 0:
		seen[material] = true
	return n

func is_empty() -> bool:
	for k in items:
		if items[k] > 0:
			return false
	return true

## Anzeige: alle drei Sorten, auch bei 0.
func hud_text() -> String:
	return "Holz %d   Stein %d   Faser %d" % [count(&"wood"), count(&"stone"), count(&"fiber")]
