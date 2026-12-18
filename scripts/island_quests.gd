class_name IslandQuests
extends RefCounted

## T322: Inselaufgaben. Jede Insel (Segment) mit eigenem Typ bietet genau eine Aufgabe an, je Spieler (Spielstand, nicht im Hub).
## Ereignisse zaehlen nur fuer die Aufgabe der Insel, auf der man gerade ist. Belohnung: hoechstens EIN Aufgaben-Herz je Spieler insgesamt;
## jede weitere Herz-Aufgabe gibt die Ersatz-Veredelung. Ist eine Veredelung schon gebaut, gibt es ihre Materialien (Entscheid Dennis 18.12.).

signal offered(quest: Dictionary)

var heart := false      ## das Aufgaben-Herz ist vergeben
var logs := {}          ## Segment -> QuestLog
var here := ""          ## Segment, auf dem der Spieler steht

## Betreten: true, wenn hier neu angeboten wurde.
func enter(seg: String, isle: StringName) -> bool:
	here = seg
	if logs.has(seg):
		return false
	var q := Quests.for_island(isle)
	if q.is_empty():
		return false
	var lg := QuestLog.new()
	lg.setup(q)
	logs[seg] = lg
	offered.emit(q)
	return true

func current() -> QuestLog:
	return logs.get(here) as QuestLog

## Ein Ereignis {on, ...}. Gibt die Aufgabe zurueck, wenn sie dadurch gerade fertig wurde, sonst leer.
func notify(ev: Dictionary) -> Dictionary:
	var lg := current()
	if lg == null or lg.done:
		return {}
	lg.notify(ev)
	return lg.quest if lg.done else {}

## Belohnung einer fertigen Aufgabe ausgeben. Liefert den Meldungstext; das Herz setzt der Aufrufer (heart == true).
func grant(q: Dictionary, hand: HandTool, inventory: Inventory) -> String:
	var r: Dictionary = q["reward"]
	if r["art"] == &"heart":
		if not heart:
			heart = true
			return "ein Herz mehr"
		r = {"art": &"item", "id": r["sonst"]}
	var id: StringName = r["id"]
	var row: Dictionary = Veredelung.TABLE[id]
	if hand.built.has(id):
		for m: StringName in row["cost"]:
			inventory.add(m, int(row["cost"][m]))
		return "%s (schon gebaut)" % Veredelung.cost_text(row["cost"])
	hand.built[id] = true
	if hand.fitted_of(row["tool"]).size() < Veredelung.MAX_FIT:
		hand.fitted[id] = true
	hand.sync_levels()
	hand.changed.emit()
	return "Veredelung %s" % row["name"]

static func reward_text(q: Dictionary) -> String:
	var r: Dictionary = q["reward"]
	return "ein Herz" if r["art"] == &"heart" else "Veredelung %s" % Veredelung.TABLE[r["id"]]["name"]

## Zeilen fuer die Aufgabenkarte ("" = hier keine Aufgabe).
func text() -> String:
	var lg := current()
	if lg == null:
		return ""
	if lg.done:
		return "Inselaufgabe erledigt: %s" % lg.quest["title"]
	var reward := reward_text(lg.quest)
	if lg.quest["reward"]["art"] == &"heart" and heart:
		reward = "Veredelung %s" % Veredelung.TABLE[lg.quest["reward"]["sonst"]]["name"]
	return "Inselaufgabe: %s\n> %s\nBelohnung: %s" % [lg.quest["title"], lg.step_text(0), reward]

func to_dict() -> Dictionary:
	var out := {}
	for seg in logs:
		var lg := logs[seg] as QuestLog
		out[seg] = lg.to_dict()
	return {"heart": heart, "segs": out}

func restore(d: Dictionary) -> void:
	logs.clear()
	heart = bool(d.get("heart", false))
	var segs: Dictionary = d.get("segs", {})
	for seg in segs:
		var sd: Dictionary = segs[seg]
		for q: Dictionary in Quests.ISLAND:
			if str(q["id"]) == str(sd.get("id", "")):
				var lg := QuestLog.new()
				lg.setup(q)
				if lg.restore(sd):
					logs[str(seg)] = lg
