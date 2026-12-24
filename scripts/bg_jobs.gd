class_name BgJobs
extends RefCounted

## T557: Lange Hintergrund-Auftraege des Spiels (Vorbau der Nachbarinsel, Silhouetten, Umrisse, Pflanzenkacheln, Blumen, Fundstellen) auf EIGENEN Threads
## statt im WorkerThreadPool. Grund (Godot 4.7.2, belegt mit Thread-Abzug): gibt der Hauptthread das letzte Material zu einem Shader frei, haelt er dessen
## Sperre und wartet auf die noch laufenden Pipeline-Uebersetzungen. Die sind nachrangige Pool-Auftraege, und davon laufen auf 4 Kernen nur einer (30 %).
## Belegt den ein Vorbau, der selbst Material anlegt und dafuer dieselbe Sperre braucht, wartet jeder auf den anderen: das Bild steht fuer immer.
## Mit eigenen Threads bleibt der Pool fuer die Uebersetzungen frei. Rechen-Gruppen ohne Material (ParScatter, WindowLakes) bleiben im Pool, aber
## aus dem Hintergrund nur auf der Haelfte davon (group_threads) - auf allen Kernen hielten sie eine Uebersetzung bis zu 3,4 s auf.
##
## Benutzung wie beim Pool, nur vom Hauptthread aus: add() -> Nummer, is_done() je Bild fragen, genau einmal wait(), finish() oder ein erfolgreiches cancel() je Auftrag.
## Hoechstens limit() Auftraege zugleich (wie bisher im Pool), die uebrigen warten in Reihenfolge; nachgerueckt wird bei jedem Aufruf.

static var _jobs := {}                 ## Nummer -> {"call": Callable, "thread": Thread oder null}
static var _queue: Array[int] = []     ## noch nicht gestartet
static var _next := 0

static func limit() -> int:
	return maxi(1, int(OS.get_processor_count() * 0.3))

## Zahl der Pool-Threads fuer eine Rechen-Gruppe: im Hauptthread (Weltstart) alle (-1), aus einem Hintergrund-Auftrag die Haelfte.
static func group_threads() -> int:
	return -1 if OS.get_thread_caller_id() == OS.get_main_thread_id() else maxi(1, OS.get_processor_count() / 2)

static func add(job: Callable) -> int:
	_next += 1
	_jobs[_next] = {"call": job, "thread": null}
	_queue.append(_next)
	_pump()
	return _next

static func is_done(id: int) -> bool:
	_pump()
	var t: Thread = _jobs[id]["thread"]
	return t != null and not t.is_alive()

## Auf den Auftrag warten und ihn abschliessen. Ein noch wartender Auftrag startet sofort, auch ueber limit() hinaus.
static func wait(id: int) -> void:
	if _jobs[id]["thread"] == null:
		_queue.erase(id)
		_start(id)
	(_jobs[id]["thread"] as Thread).wait_to_finish()
	_jobs.erase(id)
	_pump()

## Auftrag wird nicht mehr gebraucht (Weltende, verworfener Vorbau): noch nicht gestartet = streichen (true), sonst false und weiter mit wait().
static func cancel(id: int) -> bool:
	if _jobs[id]["thread"] != null:
		return false
	_queue.erase(id)
	_jobs.erase(id)
	return true

## Beim Verlassen des Baums: streichen oder zu Ende laufen lassen.
static func finish(id: int) -> void:
	if not cancel(id):
		wait(id)

static func running() -> int:
	var n := 0
	for id: int in _jobs:
		var t: Thread = _jobs[id]["thread"]
		n += int(t != null and t.is_alive())
	return n

static func _pump() -> void:
	while not _queue.is_empty() and running() < limit():
		_start(_queue.pop_front())

static func _start(id: int) -> void:
	var t := Thread.new()
	_jobs[id]["thread"] = t
	t.start(_jobs[id]["call"])
