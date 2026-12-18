class_name Veredelung
extends RefCounted

## T325: Veredelungen fuer Axt, Bogen und Schild aus Inselbeute (docs/plan-zukunft.md 6.2). Einmal an der Werkbank gebaut, bleiben sie
## freigeschaltet und lassen sich dort kostenlos umstecken; je Werkzeug hoechstens MAX_FIT gleichzeitig. Besitz und Belegung: HandTool.

const MAX_FIT := 2
const TOOLS: Array[StringName] = [&"axe", &"bow", &"shield"]
const TABLE := {
	&"obsidian_edge": {"tool": &"axe", "name": "Obsidianschneide", "cost": {&"obsidian": 3}, "text": "Schaden +1"},
	&"ember_blade": {"tool": &"axe", "name": "Glutklinge", "cost": {&"ember_stone": 2}, "text": "+1 Schaden nach 2 s"},
	&"fletching": {"tool": &"bow", "name": "Befiederung", "cost": {&"feather": 4}, "text": "Pfeil 42 statt 35 m/s"},
	&"lizard_grip": {"tool": &"bow", "name": "Echsengriff", "cost": {&"lizard_skin": 2}, "text": "Spannen 0,9 statt 1,2 s"},
	&"frost_string": {"tool": &"bow", "name": "Frostsehne", "cost": {&"frost_crystal": 3}, "text": "Treffer bremst 3 s auf halbes Tempo"},
	&"iron_tips": {"tool": &"bow", "name": "Eisenspitzen", "cost": {&"barren": 1}, "text": "75 % der Pfeile wiederfinden"},
	&"armor_plating": {"tool": &"shield", "name": "Panzerplatte", "cost": {&"armor_plate": 3}, "text": "Blickwinkel +5 Grad"},
	&"frost_cover": {"tool": &"shield", "name": "Frostfellbezug", "cost": {&"frost_pelt": 2}, "text": "kein Frost- und Giftbiss"},
	&"fire_shield": {"tool": &"shield", "name": "Feuerschild", "cost": {&"dragon_scale": 5}, "text": "blockt Feuer von vorn"},
}

const BURN_S := 2.0        ## Glutklinge: Nachbrennen nach so vielen Sekunden ...
const BURN_DMG := 1        ## ... um so viel
const SLOW_S := 3.0        ## Frostsehne
const SLOW_X := 0.5
const SPEED_FLETCH := 42.0
const DRAW_GRIP_S := 0.9
const PLATE_DEG := 5.0

static func of_tool(tool: StringName) -> Array:
	return TABLE.keys().filter(func(id): return TABLE[id]["tool"] == tool)

## Sichtbar im Panel: Werkzeug im Besitz und gebaut oder Material schon einmal gehabt (Freischaltart "material").
static func visible(id: StringName, hand: HandTool, ctx: Dictionary) -> bool:
	if not hand.owned.has(TABLE[id]["tool"]):
		return false
	if hand.built.has(id):
		return true
	for m: StringName in TABLE[id]["cost"]:
		if not Unlocks.check({"unlock": {"art": &"material", "id": m}}, ctx)["ok"]:
			return false
	return true

static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for m: StringName in cost:
		parts.append("%d %s" % [cost[m], GameUi.MAT_NAMES[m]])
	return ", ".join(parts)

## {ok, button, reason}: was der Knopf tut (Bauen / Einsetzen / Abnehmen) und ob es jetzt geht.
static func state(id: StringName, hand: HandTool, near_bench: bool) -> Dictionary:
	var row: Dictionary = TABLE[id]
	var button := "Bauen"
	if hand.built.has(id):
		button = "Abnehmen" if hand.fitted.has(id) else "Einsetzen"
	if not near_bench:
		return {"ok": false, "button": button, "reason": "Werkbank noetig"}
	if button != "Abnehmen" and hand.fitted_of(row["tool"]).size() >= MAX_FIT:
		return {"ok": false, "button": button, "reason": "hoechstens zwei - erst eine abnehmen"}
	if button == "Bauen":
		var miss := {}
		for m: StringName in row["cost"]:
			var lack: int = row["cost"][m] - hand.inventory.count(m)
			if lack > 0:
				miss[m] = lack
		if not miss.is_empty():
			return {"ok": false, "button": button, "reason": "Fehlt: " + cost_text(miss)}
	return {"ok": true, "button": button, "reason": ""}

## Knopfdruck: bauen (Material weg, gleich eingesetzt), einsetzen oder abnehmen (beides kostenlos). Liefert die Meldung.
static func press(id: StringName, hand: HandTool, near_bench: bool) -> String:
	var st := state(id, hand, near_bench)
	var row: Dictionary = TABLE[id]
	if not st["ok"]:
		return st["reason"]
	var msg := "%s abgenommen" % row["name"]
	match st["button"]:
		"Bauen":
			for m: StringName in row["cost"]:
				hand.inventory.items[m] = hand.inventory.count(m) - row["cost"][m]
			hand.built[id] = true
			hand.fitted[id] = true
			msg = "%s gebaut und eingesetzt" % row["name"]
		"Einsetzen":
			hand.fitted[id] = true
			msg = "%s eingesetzt" % row["name"]
		_:
			hand.fitted.erase(id)
	hand.sync_levels()
	hand.changed.emit()
	return msg
