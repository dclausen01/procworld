extends SceneTree

## T300: Inseltyp je Segment. Aufruf ueber tools/island_type_check.sh.
## Teil 1 (rein rechnerisch): Abgleich mit der Hub-Referenz (procworld-server/tools/t300_reference.json), Pflichttypen und genau ein Vulkan
## ueber 200 Seeds, alte Welt ohne gen.islands -> heimat, Spielstand-Feld, Weltvergleich beim Beitritt (Text statt Zahl).
## Teil 2 (xvfb): Karte zeigt den Namen betretener Inseln; alte Welt zeigt keinen.
var fails := 0
var ref_path := ""

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key_m() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_M
	ev.keycode = KEY_M
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await process_frame
	await process_frame

func pure() -> void:
	# Abgleich mit dem Hub (gleiche Formel in Python)
	var txt := FileAccess.get_file_as_string(ref_path)
	var ref: Variant = JSON.parse_string(txt)
	check("T300 Hub-Referenz lesbar", typeof(ref) == TYPE_DICTIONARY, ref_path)
	if typeof(ref) == TYPE_DICTIONARY:
		var diff := 0
		var n := 0
		for s: String in ref:
			var mine := IslandTypes.all_types(int(s))
			for k: String in ref[s]:
				n += 1
				if str(mine.get(k, "")) != str(ref[s][k]):
					diff += 1
		print("METRIC t300 Abgleich GDScript/Python: %d Segmente, %d Abweichungen" % [n, diff])
		check("T300 GDScript = Python (5 Seeds x 25 Segmente)", n == 125 and diff == 0, "%d/%d abweichend" % [diff, n])
	var ring1_ok := 0
	var vulkan_ok := 0
	var fixed_ok := 0
	for s in range(1, 201):
		var t := IslandTypes.all_types(s)
		fixed_ok += int(t["0_0"] == &"heimat" and t["1_0"] == &"mischwald")
		var r1: Array = []
		var vul := 0
		var vul_r2 := 0
		for k: String in t:
			var p := k.split("_")
			var ring := maxi(absi(int(p[0])), absi(int(p[1])))
			if t[k] == &"vulkan":
				vul += 1
				vul_r2 += int(ring == 2)
			if ring == 1 and k != "1_0":
				r1.append(t[k])
		ring1_ok += int(&"nord" in r1 and &"tropen" in r1 and &"fels" in r1 and not (&"vulkan" in r1))
		vulkan_ok += int(vul == 1 and vul_r2 == 1)
	check("T300 (0,0) heimat, (1,0) mischwald", fixed_ok == 200, "%d/200" % fixed_ok)
	check("T300 Ring 1 je ein nord/tropen/fels", ring1_ok == 200, "%d/200" % ring1_ok)
	check("T300 genau ein Vulkan, in Ring 2", vulkan_ok == 200, "%d/200" % vulkan_ok)
	# alte Welt, Spielstand, Beitritt
	var old_all := true
	for i in range(-2, 3):
		for j in range(-2, 3):
			old_all = old_all and IslandTypes.type_of(1337, i, j, "") == &"heimat"
	check("T300 alte Welt (kein Schluessel): ueberall heimat", old_all)
	var cfg := WorldConfig.new()
	var gen := Savegame.gen_of(cfg)
	check("T300 neue Welt: gen.islands = types1", str(gen.get("islands", "")) == IslandTypes.VERSION, str(gen.get("islands", "<fehlt>")))
	check("T300 alter Spielstand ohne Feld -> \"\"", Savegame.gen_islands({"gen": {"size_m": 1100.0}}) == "")
	cfg.islands = ""
	check("T300 alte Welt speichert kein islands-Feld", not Savegame.gen_of(cfg).has("islands"))
	var a := {"seed": 1, "gen": {"size_m": 1100.0, "islands": "types1"}}
	var b := {"seed": 1, "gen": {"size_m": 1100.0, "islands": "types2"}}
	var c := {"seed": 1, "gen": {"size_m": 1100.0}}
	check("T300 Beitritt: anderer Inselschluessel wird erkannt", WorldJoin.world_differs(a, b) != "", WorldJoin.world_differs(a, b))
	check("T300 Beitritt: Server ohne Feld (Altstand) zaehlt nicht", WorldJoin.world_differs(a, c) == "")

func map_labels(old_world: bool) -> Array:
	var w = load("res://scenes/world.tscn").instantiate()
	w.config = WorldConfig.new()
	if old_world:
		w.config.islands = ""
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return []
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.finds.visible = false
	w.pois.funde[&"verwitterte_karte"] = true
	w.segments.visited["1_0"] = true
	await frames(5)
	await key_m()
	var mv = w.map_view
	mv.set_zoom(mv.zooms()[0])
	await frames(6)
	var labels: Array = mv.island_labels.duplicate()
	if not old_world:
		root.get_viewport().get_texture().get_image().save_png("res://renders/t300_karte_inselnamen.png")
	print("METRIC t300 Karte (%s): offen %s, Zoom %.3f, Namen %s" % ["alt" if old_world else "neu", mv.is_open, mv.zoom, str(labels)])
	w.queue_free()
	await frames(3)
	return labels

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--ref")
	ref_path = args[i + 1] if i >= 0 else "../procworld-server/tools/t300_reference.json"
	pure()
	if not "--pure" in args:
		var neu := await map_labels(false)
		check("T300 Karte: Heimatinsel und Mischwaldinsel (1,0) beschriftet", "Heimatinsel" in neu and "Mischwaldinsel" in neu, str(neu))
		var alt := await map_labels(true)
		check("T300 alte Welt: keine Inselnamen auf der Karte", alt.is_empty(), str(alt))
	print("RESULT ", "OK" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)
