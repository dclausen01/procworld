extends SceneTree

## T127: Startmenue wie beim Spielstart (ohne Argumente zeigt die Welt das Menue): Vorgabe "Archipel gross (10 km)" vorausgewaehlt, Zuordnung ueber den NAMEN,
## alle drei Formen waehlbar, alter Stand mit "klein" laedt unveraendert, Render 86_startmenu. Aufruf ueber tools/start_menu_check.sh -- --pick default|klein|archipel
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 150.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var pick: String = args[args.find("--pick") + 1] if args.has("--pick") else "default"
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray()   # leer: OS.get_cmdline_user_args() (nur --pick), kein --seed -> die Welt oeffnet das Startmenue
	root.add_child(w)
	var t := 0
	while w.menu_nodes.is_empty() and t < 600:
		await process_frame
		t += 1
	if w.menu_nodes.is_empty():
		check("Startmenue erscheint", false, "")
		quit(1)
		return
	for i in 4:
		await process_frame
	var pr: OptionButton = w.menu_nodes["preset"]
	var ids := []
	for i in pr.item_count:
		ids.append(str(pr.get_item_metadata(i)))
	if pick == "default":
		var names := []
		for i in pr.item_count:
			names.append(pr.get_item_text(i))
		print("INFO Eintraege %s Ids %s vorausgewaehlt %d" % [str(names), str(ids), pr.selected])
		check("drei Formen waehlbar: Archipel gross, Archipel, Klein", ids == ["archipel_gross", "archipel", "klein"], str(ids))
		check("vorausgewaehlt ist 'Archipel gross (10 km)' (Index 0)", pr.selected == 0 and str(pr.get_item_metadata(pr.selected)) == "archipel_gross" and "10 km" in pr.get_item_text(pr.selected), "%d: %s" % [pr.selected, pr.get_item_text(pr.selected)])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
		root.get_viewport().get_texture().get_image().save_png("res://renders/86_startmenu.png")
		# umsortierte Liste: jeder Eintrag liefert seine Voreinstellung (Zuordnung ueber den Namen)
		var shuffled := OptionButton.new()
		for entry: Array in [["Welt: Klein", &"klein"], ["Welt: Archipel gross", &"archipel_gross"], ["Welt: Archipel", &"archipel"]]:
			shuffled.add_item(entry[0])
			shuffled.set_item_metadata(shuffled.item_count - 1, entry[1])
		var got := []
		for i in 3:
			shuffled.select(i)
			got.append("%s=%s" % [shuffled.get_item_text(i), str(w._preset_of(shuffled))])
		check("umsortierte Liste (Klein, Gross, Archipel): jeder Eintrag liefert SEINE Voreinstellung", got == ["Welt: Klein=klein", "Welt: Archipel gross=archipel_gross", "Welt: Archipel=archipel"], str(got))
		# alter Spielstand mit Weltform klein
		var old := WorldConfig.new()
		old.world_seed = 1337
		old.apply_preset(&"klein")
		var gen := Savegame.gen_of(old)
		var probe := WorldConfig.new()
		probe.apply_preset(&"archipel_gross")
		var ok := Savegame.adopt_gen({"gen": gen, "seed": 1337}, probe)
		print("METRIC alter_stand_klein geladen %.0f m aufloesung %d" % [probe.size_m, probe.resolution])
		check("alter Spielstand mit Weltform 'klein' laedt unveraendert (1100 m), trotz neuer Vorgabe", ok and absf(probe.size_m - 1100.0) < 1.0 and probe.resolution == old.resolution, "%.0f m" % probe.size_m)
	else:
		for i in pr.item_count:
			if str(pr.get_item_metadata(i)) == pick:
				pr.select(i)
	w.menu_nodes["new"].pressed.emit()
	t = 0
	while w.player == null and t < 4000:
		await process_frame
		t += 1
	var want: float = {"default": 10000.0, "klein": 1100.0, "archipel": 2200.0}[pick]
	print("METRIC wahl_%s weltgroesse_m %.0f aufloesung %d" % [pick, w.config.size_m, w.config.resolution])
	check("Auswahl '%s' + 'Neue Welt' baut eine Welt von %.0f m" % [pick, want], w.player != null and absf(w.config.size_m - want) < 1.0, "%.0f m" % w.config.size_m)
	quit(1 if fails > 0 else 0)
