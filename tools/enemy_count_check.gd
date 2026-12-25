extends SceneTree

## T549: doppelt so viele Gegner, der Drache ausgenommen. Zaehlt nach der echten Erzeugung (Reihenfolge wie World) je Inseltyp ueber 10 Seeds, was wirklich
## entsteht: Bestand je Art gegen die Zahlen des Tickets (hier ausgeschrieben, nicht aus IslandEnemies gelesen), Drache 1, nie ueber 48.
## Die Nachtkreaturen fuellen nur den Rest bis 48: Soll ist das Doppelte oder, wenn die uebrigen Arten den Platz brauchen, eine volle Liste - nie weniger
## als vor T549 (Haelfte des Solls). Argumente: Weltgroesse (archipel_gross | klein), Zahl der Seeds, Inseltyp (sonst alle).
const SOLL := {   # Nachtkreatur je Ruine, Steinlaeufer, Woelfe, Riesen, dann die eigenen Arten (Krabben in Gruppen, Frostwoelfe in Rudeln)
	&"heimat": {"night": 2.0, "runner": 8, "wolf": 8, "giant": 4},
	&"mischwald": {"night": 2.0, "runner": 8, "wolf": 8, "giant": 4},
	&"nord": {"night": 1.0, "runner": 8, "wolf": 0, "giant": 4, "alpha": 4},
	&"tropen": {"night": 2.0, "runner": 4, "wolf": 0, "giant": 2, "crab": 8, "lizard": 6},
	&"fels": {"night": 1.0, "runner": 16, "wolf": 4, "giant": 6, "eagle": 8},
	&"moor": {"night": 3.0, "runner": 4, "wolf": 8, "giant": 2, "lizard": 8},
	&"vulkan": {"night": 1.0, "runner": 8, "wolf": 0, "giant": 4, "ember": 14},
}
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var preset: StringName = StringName(args[0]) if args.size() > 0 else &"archipel_gross"
	var seeds: int = int(args[1]) if args.size() > 1 else 10
	for isle: StringName in SOLL:
		if args.size() > 2 and args[2] != str(isle):
			continue
		var got := {}      # Art -> [je Seed]
		var bad := []
		var dragons := []
		var totals := []
		var extras := []
		var ruins_n := []
		for sd in range(1, seeds + 1):
			var cfg := WorldConfig.new()
			cfg.apply_preset(preset)
			cfg.world_seed = sd * 7919
			cfg.island_type = isle
			var f := HeightField.new()
			f.generate(cfg)
			var ru := Ruins.new()
			ru.generate(f, cfg.world_seed)
			var cr := Creatures.new()
			cr.isle = isle
			cr.setup(f, null, null, ru, null)
			var sp := f.find_spawn()
			cr.generate(cfg.world_seed)
			cr.generate_runners(cfg.world_seed, sp)
			cr.generate_guards(cfg.world_seed)
			cr.generate_beasts(cfg.world_seed, sp)
			cr.generate_crabs(cfg.world_seed, sp)
			cr.generate_frost(cfg.world_seed, sp)
			cr.generate_lizards(cfg.world_seed, sp)
			cr.generate_eagles(cfg.world_seed, sp)
			cr.generate_embers(cfg.world_seed, sp)
			cr.generate_dragon()
			var base := cr.list.size()
			var n := {}
			for c in cr.list:
				var k := str(Creatures.kind_of(c))
				n[k if k != "" else "night"] = int(n.get(k if k != "" else "night", 0)) + 1
			cr.generate_extra(cfg.world_seed, sp)
			var sites := ru.sites.filter(func(s): return not s.get("tutorial", false)).size()
			ruins_n.append(sites)
			totals.append(cr.list.size())
			extras.append(cr.list.size() - base)
			dragons.append(int(n.get("dragon", 0)))
			for k: String in n:
				if not got.has(k):
					got[k] = []
				got[k].append(n[k])
			for k: String in SOLL[isle]:
				var want: int = floori(sites * float(SOLL[isle][k]) + 1e-6) if k == "night" else int(SOLL[isle][k])
				var have := int(n.get(k, 0))
				if k == "night":
					var half := floori(sites * float(SOLL[isle][k]) * 0.5 + 1e-6)
					if have > want or have < half or (have < want - 1 and base < 44):   # 44: Krabben-Paare, 4er-Rudel und Arten mit einem Tier weniger lassen hoechstens 4 Plaetze offen
						bad.append("Seed %d Nacht %d statt %d (Bestand %d)" % [cfg.world_seed, have, want, base])
				elif k == "crab":   # Gruppen zu 2 bis 3 Tieren
					if have < (want - 1) * 2 or have > want * 3:
						bad.append("Seed %d %s %d statt %d Gruppen" % [cfg.world_seed, k, have, want])
				elif have > want or have < want - (1 if want > 0 else 0):
					bad.append("Seed %d %s %d statt %d" % [cfg.world_seed, k, have, want])
			cr.free()
			f.free()
		var line := []
		for k: String in got:
			var s := 0
			for v: int in got[k]:
				s += v
			line.append("%s %.1f" % [k, float(s) / seeds])
		print("METRIC %s: %s; Ruinen %s; Zusaetze %s; gesamt %s" % [isle, ", ".join(line), str(ruins_n), str(extras), str(totals)])
		check("%s: jede Art doppelt (hoechstens 1 weniger, nie mehr)" % isle, bad.is_empty(), "%d Abweichungen %s" % [bad.size(), str(bad.slice(0, 4))])
		check("%s: Liste nie ueber 48" % isle, totals.max() <= 48, str(totals.max()))
		if isle == &"vulkan":
			check("vulkan: genau ein Drache", dragons.min() == 1 and dragons.max() == 1, str(dragons))
		else:
			check("%s: kein Drache" % isle, dragons.max() == 0, str(dragons))
	print("ERGEBNIS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
