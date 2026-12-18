class_name QuestLog
extends RefCounted

## Fortschritt eines Quests (T33), datengetrieben aus `Quests`. Rein, ohne Szene: Ereignisse rein, Zustand raus.
## Kein Lohn, keine Freischaltung: der Quest schaltet nichts frei.

signal step_done(index: int)
signal completed
signal restored   ## T468: nach restore() eines alten Stands - Zustandsschritte nachrechnen

var quest: Dictionary = {}
var counts: Array[int] = []   ## T468: Fortschritt je Schritt; jeder Schritt zaehlt fuer sich, in beliebiger Reihenfolge
var done := false
## Erster offener Schritt (Anzahl Schritte, wenn fertig) und sein Fortschritt - nur abgeleitet.
var step: int:
	get:
		for i in counts.size():
			if not step_complete(i):
				return i
		return counts.size()
var progress: int:
	get:
		var i := step
		return counts[i] if i < counts.size() else 0

func setup(q: Dictionary) -> bool:
	if not Quests.valid(q):
		return false
	quest = q
	counts.clear()
	counts.resize(steps().size())
	counts.fill(0)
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

func step_complete(i: int) -> bool:
	return counts[i] >= _needed(steps()[i])

static func _matches(s: Dictionary, ev: Dictionary) -> bool:
	if ev.get("on") != s["on"]:
		return false
	for k in s:
		if k == "on" or k == "amount" or k == "text":
			continue
		if ev.get(k) != s[k]:
			return false
	return true

## Ein Ereignis {on, ...}: zaehlt beim ersten offenen Schritt, zu dem es passt. Gibt true zurueck, wenn es Fortschritt gab.
func notify(ev: Dictionary) -> bool:
	if done:
		return false
	for i in counts.size():
		var s: Dictionary = steps()[i]
		if step_complete(i) or not _matches(s, ev):
			continue
		var add := maxi(int(ev.get("amount", 1)), 0)
		counts[i] = mini(counts[i] + add, _needed(s))
		if step_complete(i):
			done = step >= counts.size()
			step_done.emit(i)
			if done:
				completed.emit()
		return true
	return false

## Text eines Schritts mit Fortschritt: "Sammle Holz (3/8)" (nur bei Menge > 1).
func step_text(i: int) -> String:
	var s: Dictionary = steps()[i]
	var need := _needed(s)
	if need <= 1:
		return s["text"]
	return "%s (%d/%d)" % [s["text"], counts[i], need]

## 0 = erledigt, 2 = offen
func state_of(i: int) -> int:
	return 0 if step_complete(i) else 2

func to_dict() -> Dictionary:
	# step/progress bleiben dabei, damit ein aelterer Stand die Datei noch lesen kann
	return {"id": str(quest.get("id", "")), "counts": Array(counts), "step": step, "progress": progress, "done": done}

## Stellt den Fortschritt wieder her. Unbekannte ID oder unmoegliche Werte -> false, Zustand unveraendert.
## Ohne "counts" (bis 3011): die ersten `step` Schritte gelten als erledigt, der laufende behaelt `progress`, der Rest 0.
func restore(d: Dictionary) -> bool:
	if quest.is_empty() or str(quest["id"]) != str(d.get("id", "")):
		return false
	var n := steps().size()
	var next: Array[int] = []
	if d.has("counts"):
		var c: Variant = d["counts"]
		if not c is Array or (c as Array).size() != n:
			return false
		for i in n:
			var v := int(c[i])
			if v < 0:
				return false
			next.append(mini(v, _needed(steps()[i])))
	else:
		var st := int(d.get("step", 0))
		var pr := int(d.get("progress", 0))
		var dn := bool(d.get("done", false))
		if st < 0 or st > n or pr < 0 or (dn and st != n) or (not dn and st >= n):
			return false
		for i in n:
			next.append(_needed(steps()[i]) if i < st else (mini(pr, _needed(steps()[i]) - 1) if i == st else 0))   # der laufende war nicht fertig
	counts = next
	done = step >= n
	if not d.has("counts"):
		restored.emit()
	return true

## Verdrahtet die Spielereignisse mit dem Quest (Lebensdauer = Spiel).
## Zustandsschritte (Ruine gefunden, Fundstueck gefunden) werden nach dem Laden nachgerechnet: wer die Ruine oder das Fundstueck laut
## Spielstand schon hat, bleibt nicht haengen (sonst waere der Quest unloesbar, sobald alle Ruinen entdeckt sind).
## Fuer "Nimm ein Fundstueck mit" zaehlt jedes Aufheben: Ruinenfund, Vorratskorb und Beute (T468).
static func wire(log: QuestLog, gathering: Gathering, builder: Builder, pois: Pois, loot: Loot = null) -> void:
	if pois != null:
		# T211: das Lambda haengt am eigenen Signal des Logs - mit einem starken Verweis auf `log` hielte sich das RefCounted selbst am Leben
		# (Zyklus Log -> Verbindung -> Lambda -> Log; je Welt ein QuestLog nie freigegeben). Daher nur ein schwacher Verweis.
		var wlog: WeakRef = weakref(log)
		log.restored.connect(func():
			var lg := wlog.get_ref() as QuestLog
			if lg == null:
				return
			if not pois.discovered_ids.is_empty():
				lg.notify({"on": &"discover", "poi": &"ruin"})
			if not pois.funde.is_empty():
				lg.notify({"on": &"loot", "fund": pois.funde.keys()[0]}))
	if gathering != null:
		gathering.harvested.connect(func(_id, kind, amount, _pos): log.notify({"on": &"harvest", "kind": kind, "amount": amount}))
	if builder != null:
		builder.piece_placed.connect(func(id, _uid): log.notify({"on": &"place", "recipe": id}))
	if pois != null:
		pois.discovered.connect(func(_id): log.notify({"on": &"discover", "poi": &"ruin"}))
		pois.looted.connect(func(_id, fund, _pos): log.notify({"on": &"loot", "fund": fund}))
		pois.goods_taken.connect(func(_id, _goods, _pos): log.notify({"on": &"loot"}))
	if loot != null:
		loot.taken.connect(func(_item, _n): log.notify({"on": &"loot"}))
