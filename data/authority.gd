class_name Authority
extends RefCounted

## T422: Autoritaetsregel (Dennis, 12.12.2026): "Alles, was der Client verwalten kann, ohne dass es zu Sync-Problemen im Koop-Game kommen kann,
## macht der Client. Alles sync-relevante der Hub." Eine Liste, ein Waechter; Begruendung je Eintrag in docs/AUTHORITAET.md.
## `kind` = Art im Weltobjekt-Register (scripts/objects/kind_*.gd) oder Systemname. `who`: &"hub" (Hub-Nachricht angewendet), &"solo" (kein Hub:
## der Client ist allein zustaendig, wie der Hub), &"client" (lokale Eingabe im Koop-Spiel).

## Nur der Hub aendert den Zustand; der Client fragt und zeigt. (Eintraege mit "geplant" gibt es noch nicht; die Regel steht schon. `ore` gibt es seit T418.)
const HUB_ONLY: Array[StringName] = [&"module", &"creature", &"pony", &"harvest_stock", &"tame_animal", &"trade", &"lock", &"ore"]
## Der Client entscheidet allein, nichts davon geht ins Netz.
const CLIENT_ONLY: Array[StringName] = [&"poi", &"place", &"find", &"camera", &"animation", &"particles", &"audio", &"water_foam", &"daylight", &"bird_flight", &"grass_wind", &"hud"]
## Noch nicht gebaut (T418/T419/T420): die Regel gilt trotzdem ab dem ersten Tag.
const PLANNED: Array[StringName] = [&"trade"]   # T419: tame_animal ist gebaut (kind_tame_animal.gd)   # T418 Teil B: ore ist gebaut (kind_ore.gd, Hub: ore_mine)

static var _runtime := {}     ## Testarten, die zur Laufzeit angemeldet werden: kind -> &"hub" | &"client"
static var violations := {}   ## kind -> Zahl abgewiesener Schreibzugriffe
static var report := true     ## Debug: Fehlermeldung; Release oder false: stilles Ignorieren mit Zaehler

static func is_hub_only(kind: StringName) -> bool:
	return HUB_ONLY.has(kind)

static func is_client_only(kind: StringName) -> bool:
	return CLIENT_ONLY.has(kind)

## &"hub", &"client" oder &"unklar" (darf es nicht geben).
static func classify(kind: StringName) -> StringName:
	if _runtime.has(kind):
		return _runtime[kind]
	if HUB_ONLY.has(kind):
		return &"hub"
	if CLIENT_ONLY.has(kind):
		return &"client"
	return &"unklar"

## true = der Schreibzugriff ist erlaubt. Hub-Arten: nur `hub` und `solo`. Client-Arten: jeder. Unklare Art: abgewiesen (wie ein Verstoss).
static func assert_authority(kind: StringName, who: StringName) -> bool:
	var c := classify(kind)
	var ok: bool = c == &"client" or (c == &"hub" and (who == &"hub" or who == &"solo"))
	if not ok:
		violations[kind] = int(violations.get(kind, 0)) + 1
		if report and OS.is_debug_build():
			push_error("Autoritaet: %s darf %s nicht schreiben (%s)" % [who, kind, "Hub" if c == &"hub" else "unklar"])
	return ok

static func violation_count() -> int:
	var n := 0
	for k in violations:
		n += int(violations[k])
	return n

static func reset() -> void:
	violations.clear()

## Nur fuer Pruefungen: eine Art ohne Eintrag oben zur Laufzeit einordnen (eine echte neue Art bekommt eine Zeile in HUB_ONLY oder CLIENT_ONLY).
static func register_runtime(kind: StringName, side: StringName) -> void:
	_runtime[kind] = side

static func unregister_runtime(kind: StringName) -> void:
	_runtime.erase(kind)
