extends SceneTree

## T195: Baumenue zeigt nur, was man wissen kann (echte Szene, kleine Welt, Seed 1337). Auszaehlung je Stufe gegen die Rezeptdaten:
## - frischer Stand ohne Fundstuecke: 0 Zeilen mit Fundstueck-Sperre, 0 Gruppen ohne Zeile; Werkbank-Zeilen sichtbar, grau, "Werkbank noetig".
## - Verwitterter Plan genommen: genau dessen Zeilen (Sollzahl aus den Rezeptdaten) und Kopf erscheinen sofort, andere Fundstueck-Gruppen bleiben weg.
## - Zimmermannsplan in (1,0) an der Werkstatt genommen: wirkt genauso (Zeilen seiner Stufe da).
## - Bestands-Spielstand mit drei Fundstuecken: keine Zeile verschwindet, die vorher (alle Zeilen) freigeschaltet da war.
## - Inhaltshoehe des Baums vorher (alle Zeilen) / nachher; Bildzeit mit offenem Menue Delta < 1 %. Renders 144_baumodus_ohne_plaene, 145_baumodus_mit_plan.
var fails := 0
var w: Node
var ui: GameUi

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func new_world(save := {}) -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		w.pending_save = save
	root.add_child(w)
	await ToolGuard.await_world(self, w)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 10.0
	w._autosave_t = -1e12
	ui = w.ui

## Sichtbare Zeilen je Stufe: {stage: [ids]} und die Gruppen (Spalten) im Baum.
func shown() -> Dictionary:
	var rows := {}
	for c in ui._rows_box.get_children():
		var st := int(str(c.name).substr(6))
		var ids := []
		for b in c.get_children():
			if str(b.name).begins_with("Row_"):
				ids.append(str(b.name).substr(4))
		ids.sort()   # T446: Reihenfolge ist seit den Untergruppen Sache von menu_groups_check/T37; hier zaehlt, WELCHE Zeilen da sind
		rows[st] = ids
	return rows

func fund_rows(rows: Dictionary) -> Array:
	var out := []
	for st in rows:
		for id in rows[st]:
			var u: Dictionary = Recipes.find(StringName(id)).get("unlock", {})
			if StringName(u.get("art", &"")) == &"fundstueck":
				out.append(id)
	return out

## Sollzeilen je Stufe aus den Rezeptdaten bei den Funden `funde`.
func want_rows(funde: Dictionary) -> Dictionary:
	var out := {}
	for r in Recipes.menu():
		if GameUi.plan_hidden(r, {"funde": funde}):
			continue
		var st := Unlocks.stage(r)
		if not out.has(st):
			out[st] = []
		out[st].append(str(r["id"]))
	for st in out:
		(out[st] as Array).sort()
	return out

func counts(rows: Dictionary) -> String:
	var ks := rows.keys()
	ks.sort()
	return ", ".join(PackedStringArray(ks.map(func(k): return "Stufe %d: %d" % [k, (rows[k] as Array).size()])))

func refresh() -> void:
	ui._sig = ""
	ui._refresh(true)
	await frames(3)

func content_h() -> float:
	return ui._rows_box.get_combined_minimum_size().y

func render_time(n: int) -> float:
	var vp_rid := root.get_viewport().get_viewport_rid()
	var ts := []
	for k in n:
		await RenderingServer.frame_post_draw
		ts.append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
	ts.sort()
	return ts[ts.size() / 2]

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	await new_world()
	ui.collapsed.clear()   # alle Gruppen aufgeklappt: jede sichtbare Zeile zaehlt
	ui.open_panel()
	await refresh()
	# ---------------- frischer Stand
	var rows := shown()
	var empty_groups := rows.keys().filter(func(k): return (rows[k] as Array).is_empty())
	var wb_rows := []
	var wb_ok := true
	for r in Recipes.menu():
		if StringName((r.get("unlock", {}) as Dictionary).get("art", &"")) == &"werkbank":
			wb_rows.append(str(r["id"]))
			var rs := ui._panel.find_child("Reason_%s" % r["id"], true, false) as Label
			wb_ok = wb_ok and rs != null and "Werkbank" in rs.text and ui._row_buttons.has(r["id"])
	var h_after := content_h()
	ui.hide_missing_plans = false
	await refresh()
	var h_before := content_h()
	var rows_before := shown()
	ui.hide_missing_plans = true
	await refresh()
	print("METRIC frisch: %s; Fundstueck-Zeilen %d; leere Gruppen %d; Werkbank-Zeilen %d (grau mit 'Werkbank noetig': %s); vorher (alle Zeilen): %s" % [counts(rows), fund_rows(rows).size(), empty_groups.size(), wb_rows.size(), str(wb_ok), counts(rows_before)])
	print("METRIC Inhaltshoehe des Baums: vorher %.0f px, nachher %.0f px (%.0f %%)" % [h_before, h_after, (h_after / h_before - 1.0) * 100.0])
	check("Frisch: 0 Zeilen mit Fundstueck-Sperre, 0 leere Gruppen, Stufen wie aus den Rezeptdaten", fund_rows(rows).is_empty() and empty_groups.is_empty() and rows == want_rows({}), counts(rows))
	check("Frisch: Werkbank-Zeilen sichtbar, grau mit 'Werkbank noetig'", wb_ok and not wb_rows.is_empty(), "%d Zeilen" % wb_rows.size())
	check("Panel-Inhalt niedriger als vorher", h_after < h_before, "%.0f / %.0f px" % [h_after, h_before])
	await frames(3)
	root.get_viewport().get_texture().get_image().save_png("res://renders/144_baumodus_ohne_plaene.png")
	# Bildzeit mit offenem Menue: vorher (alle Zeilen) gegen nachher, ABBA
	var vp_rid := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var ts := [[], [], []]   # nachher, vorher, nachher (Gegenprobe: Grundrauschen der Messung)
	for blk in 30:
		var kind: int = [0, 1, 2, 2, 1, 0][blk % 6]
		ui.hide_missing_plans = kind != 1
		await refresh()
		await frames(2)
		for k in 8:
			await RenderingServer.frame_post_draw
			ts[kind].append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
	ui.hide_missing_plans = true
	await refresh()
	RenderingServer.viewport_set_measure_render_time(vp_rid, false)
	for a2 in ts:
		a2.sort()
	var m_on: float = ts[0][ts[0].size() / 2]
	var m_off: float = ts[1][ts[1].size() / 2]
	var m_on2: float = ts[2][ts[2].size() / 2]
	var dt := absf(m_on - m_off) / m_off
	print("METRIC Bildzeit Menue offen (Median je 40 Bilder, ABCCBA): nachher %.2f ms, vorher %.2f ms, Delta %.2f %%; Gegenprobe nachher/nachher %.2f / %.2f ms (%.2f %%)" % [m_on, m_off, dt * 100.0, m_on, m_on2, absf(m_on2 - m_on) / m_on * 100.0])
	check("Bildzeit-Delta < 1 % (oder nachher schneller)", dt < 0.01 or m_on < m_off, "%.2f %%" % (dt * 100.0))
	# ---------------- Verwitterter Plan
	var site := {}
	for s in w.ruins.all_sites():
		if s["fund"] == &"verwitterter_plan":
			site = s
	var took: StringName = w.pois.try_loot(site["relic"]) if not site.is_empty() else &""
	await refresh()
	var rows2 := shown()
	var st2 := int(Funde.find(&"verwitterter_plan")["stage"])
	var want2: Array = want_rows({&"verwitterter_plan": true}).get(st2, [])
	var others := fund_rows(rows2).filter(func(id): return Unlocks.stage(Recipes.find(StringName(id))) != st2)
	var head2 := ui._rows_box.find_child("GroupHeader_%d" % st2, true, false)
	print("METRIC Plan genommen (%s): %s; Stufe %d: %d Zeilen (Soll %d aus den Rezeptdaten), Kopf %s; andere Fundstueck-Zeilen %d" % [str(took), counts(rows2), st2, (rows2.get(st2, []) as Array).size(), want2.size(), str(head2 != null), others.size()])
	check("Verwitterter Plan: genau dessen Zeilen und Kopf erscheinen sofort, andere Fundstueck-Gruppen bleiben weg", took != &"" and rows2.get(st2, []) == want2 and want2.size() > 0 and head2 != null and others.is_empty(), "")
	await frames(3)
	root.get_viewport().get_texture().get_image().save_png("res://renders/145_baumodus_mit_plan.png")
	# ---------------- Zimmermannsplan in (1,0)
	ui.close_panel()
	w.segments.force_switch(Vector2i(1, 0))
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	var ws: Dictionary = SmokePlume.workshop_of(w.ruins)
	var took3: StringName = w.pois.try_loot(ws["relic"]) if not ws.is_empty() else &""
	ui.open_panel()
	await refresh()
	var rows3 := shown()
	var st3 := int(Funde.find(&"zimmermannsplan")["stage"])
	var want3: Array = want_rows({&"verwitterter_plan": true, &"zimmermannsplan": true}).get(st3, [])
	print("METRIC Zimmermannsplan in (1,0) genommen (%s): %s; Stufe %d: %d Zeilen (Soll %d)" % [str(took3), counts(rows3), st3, (rows3.get(st3, []) as Array).size(), want3.size()])
	check("Plan im fremden Segment (1,0) genommen: wirkt wie in der Heimat", took3 != &"" and w.pois.funde.has(&"zimmermannsplan") and rows3.get(st3, []) == want3 and want3.size() > 0 and rows3 == want_rows(w.pois.funde), counts(rows3))
	ui.close_panel()
	# ---------------- Bestands-Spielstand mit drei Fundstuecken
	var save: Dictionary = w.save_dict()
	save["funde"] = ["verwitterter_plan", "alte_werkzeugkiste", "zimmermannsplan"]
	save["segment"] = [0, 0]
	w.queue_free()
	await frames(3)
	await new_world(Savegame.parse(Savegame.to_text(save))["data"])
	ui.collapsed.clear()
	ui.open_panel()
	await refresh()
	var rows4 := shown()
	var lost := []
	var ctx := {"funde": w.pois.funde}
	for r in Recipes.menu():   # T373: getragene Gueter (Topf) stehen nicht im Baumenue
		var u: Dictionary = r.get("unlock", {})
		var was_there: bool = not (StringName(u.get("art", &"")) == &"fundstueck" and not ctx["funde"].has(StringName(u.get("id", &""))))   # vorher frei bzw. ohne Plan-Sperre
		var now := false
		for st in rows4:
			now = now or (rows4[st] as Array).has(str(r["id"]))
		if was_there and not now:
			lost.append(str(r["id"]))
	print("METRIC Bestand (3 Fundstuecke %s): %s; verschwundene Zeilen %s" % [str(w.pois.funde.keys()), counts(rows4), str(lost)])
	check("Bestand mit drei Fundstuecken: Sichtbarkeit nach den Funden, keine vorher freie Zeile verschwindet", lost.is_empty() and rows4 == want_rows(w.pois.funde) and w.pois.funde.size() == 3, str(lost))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
