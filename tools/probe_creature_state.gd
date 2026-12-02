extends SceneTree

## Probe (kein Ticket, kein Abnahmecharakter): Zustand aller Kreaturen der Heimatinsel,
## Trefferwirkung und Bewegung. Beantwortet: "Schattenwolf treffbar, aber keine HP" und
## "Steinriese weder treffbar noch bewegt".
##
## Ausgabe je Kreatur: i, Art, Variante, Zustand, hp, Position.
## Dann je Kreatur: hp vor/nach einem Treffer von vorn (creatures.hit, wie im Nahkampf),
## hp vor/nach einem Pfeiltreffer (arrow_hit) und Weg in 2 s (advance).

var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
const DT := 1.0 / 60.0

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.hand.set_process(false)
	cs = w.creatures
	cs.set_process(false)
	f = w.terrain
	cs.vegetation = null
	cs.ruins = null
	await process_frame

	print("ANZAHL ", cs.list.size())
	for i in cs.list.size():
		var cr: Dictionary = cs.list[i]
		print("KREATUR %d kind=%s var=%d state=%s hp=%.2f pos=(%.2f, %.2f, %.2f) prov=%s" % [
			i, str(cs.kind_of(cr)), int(cr.get("var", 1)), str(cr["state"]), float(cr["hp"]),
			cr["pos"].x, cr["pos"].y, cr["pos"].z, str(cr.get("prov", null))])

	# Je Art einen Vertreter: Treffer (Nahkampf) und Pfeil, danach Bewegung 2 s
	var seen := {}
	for i in cs.list.size():
		var cr: Dictionary = cs.list[i]
		var k := str(cs.kind_of(cr))
		if seen.has(k):
			continue
		seen[k] = true
		_probe(i, k)
	print("PROBE FERTIG fehler=", fails)
	quit(0 if fails == 0 else 1)

func _probe(i: int, kind: String) -> void:
	var cr: Dictionary = cs.list[i]
	var p0: Vector3 = cr["pos"]
	var hp0 := float(cr["hp"])
	var from := p0 + Vector3(0.0, 0.0, 2.5)   # Schuetz 2,5 m vor der Kreatur
	var hit_ok := cs.hit(i, 1.0, from, false, false)
	var hp1 := float(cr["hp"])
	var arrow_res: StringName = cs.arrow_hit(i, 1.0, from)
	var hp2 := float(cr["hp"])
	var t := 0.0
	var moved := 0.0
	var far := p0 + Vector3(0.0, 0.0, 30.0)   # Spieler 30 m weg, damit Verfolgung messbar ist
	while t < 2.0:
		cs.advance(DT, far)
		t += DT
		var p: Vector3 = cs.list[i]["pos"]
		moved = maxf(moved, Vector2(p.x - p0.x, p.z - p0.z).length())
	var cr2: Dictionary = cs.list[i]
	print("TREFFER %s i=%d nahkampf=%s hp %.2f -> %.2f | pfeil=%s -> %.2f | weg2s=%.2f m | state=%s prov=%s" % [
		kind, i, str(hit_ok), hp0, hp1, str(arrow_res), hp2, moved, str(cr2["state"]), str(cr2.get("prov", null))])
	if hp1 >= hp0:
		print("  BEFUND ", kind, ": Nahkampf senkt hp NICHT (", hp0, " -> ", hp1, ")")
	if not (hp2 < hp1 or arrow_res == &"killed"):
		print("  BEFUND ", kind, ": Pfeil senkt hp NICHT (", hp1, " -> ", hp2, ", Ergebnis ", arrow_res, ")")
	if moved < 0.01:
		print("  BEFUND ", kind, ": bewegt sich in 2 s nicht (state ", str(cr2["state"]), ")")
