class_name QuestLog
extends RefCounted

## Fortschritt eines Quests (T33), datengetrieben aus `Quests`. Rein, ohne Szene: Ereignisse rein, Zustand raus.
## Kein Lohn, keine Freischaltung: der Quest schaltet nichts frei.

signal step_done(index: int)
signal completed

var quest: Dictionary = {}
var step := 0
var progress := 0
var done := false

func setup(q: Dictionary) -> bool:
	if not Quests.valid(q):
		return false
	quest = q
	step = 0
	progress = 0
	done = false
	return true

func steps() -> Array:
	return quest.get("steps", [])

func current() -> Dictionary:
	if quest.is_empty() or done:
		return {}
	return steps()[step]

static func _needed(s: Dictionary) -> int:
	return int(s.get("amount", 1))

## Ein Ereignis {on, ...}. Gibt true zurueck, wenn der aktuelle Schritt Fortschritt gemacht hat.
func notify(ev: Dictionary) -> bool:
	var s := current()
	if s.is_empty() or ev.get("on") != s["on"]:
		return false
	for k in s:
		if k == "on" or k == "amount" or k == "text":
			continue
		if ev.get(k) != s[k]:
			return false
	progress += maxi(int(ev.get("amount", 1)), 0)
	if progress >= _needed(s):
		var finished := step
		step += 1
		progress = 0
		done = step >= steps().size()
		step_done.emit(finished)
		if done:
			completed.emit()
	return true

## Text eines Schritts mit Fortschritt: "Sammle Holz (3/8)" (nur bei Menge > 1).
func step_text(i: int) -> String:
	var s: Dictionary = steps()[i]
	var need := _needed(s)
	if need <= 1:
		return s["text"]
	var have := need if (done or i < step) else (progress if i == step else 0)
	return "%s (%d/%d)" % [s["text"], have, need]

## 0 = erledigt, 1 = aktuell, 2 = offen
func state_of(i: int) -> int:
	if done or i < step:
		return 0
	return 1 if i == step else 2

func to_dict() -> Dictionary:
	return {"id": str(quest.get("id", "")), "step": step, "progress": progress, "done": done}

## Stellt den Fortschritt wieder her. Unbekannte ID oder unmoegliche Werte -> false, Zustand unveraendert.
func restore(d: Dictionary) -> bool:
	if quest.is_empty() or str(quest["id"]) != str(d.get("id", "")):
		return false
	var st := int(d.get("step", 0))
	var pr := int(d.get("progress", 0))
	var dn := bool(d.get("done", false))
	if st < 0 or st > steps().size() or pr < 0 or (dn and st != steps().size()) or (not dn and st >= steps().size()):
		return false
	step = st
	progress = pr
	done = dn
	return true

## Verdrahtet die Spielereignisse mit dem Quest (Lebensdauer = Spiel).
## Zustandsschritte (Ruine gefunden, Fundstueck gefunden) werden beim Erreichen des Schritts angerechnet: wer die Ruine oder das
## Fundstueck vor dem Schritt hatte, bleibt nicht haengen (sonst waere der Quest unloesbar, sobald alle Ruinen entdeckt sind).
static func wire(log: QuestLog, gathering: Gathering, builder: Builder, pois: Pois) -> void:
	if pois != null:
		# T211: das Lambda haengt am eigenen Signal des Logs - mit einem starken Verweis auf `log` hielte sich das RefCounted selbst am Leben
		# (Zyklus Log -> Verbindung -> Lambda -> Log; je Welt ein QuestLog nie freigegeben). Daher nur ein schwacher Verweis.
		var wlog: WeakRef = weakref(log)
		var catch_up := func() -> void:
			var lg := wlog.get_ref() as QuestLog
			while lg != null and not lg.done:
				var st: Dictionary = lg.current()
				var progressed := false
				if st["on"] == &"discover" and not pois.discovered_ids.is_empty():
					progressed = lg.notify({"on": &"discover", "poi": &"ruin"})
				elif st["on"] == &"loot" and not pois.funde.is_empty():
					progressed = lg.notify({"on": &"loot", "fund": pois.funde.keys()[0]})
				if not progressed:
					break
		log.step_done.connect(func(_i): catch_up.call())
	if gathering != null:
		gathering.harvested.connect(func(_id, kind, amount, _pos): log.notify({"on": &"harvest", "kind": kind, "amount": amount}))
	if builder != null:
		builder.piece_placed.connect(func(id, _uid): log.notify({"on": &"place", "recipe": id}))
	if pois != null:
		pois.discovered.connect(func(_id): log.notify({"on": &"discover", "poi": &"ruin"}))
		pois.looted.connect(func(_id, fund, _pos): log.notify({"on": &"loot", "fund": fund}))
