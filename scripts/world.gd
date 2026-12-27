extends Node3D

## Setzt die Welt zusammen: Höhenfeld, Wasser, Licht, Kamera.
## Startet mit `godot --path .` — mit `-- --render <ordner>` rendert sie
## stattdessen feste Kameraposen als PNG und beendet sich.

@export var config: WorldConfig

var terrain: HeightField
var camera: Camera3D
var sun: DirectionalLight3D
var water: MeshInstance3D
var wildgrain: WildGrain   ## T407
var isle_goods: IslandGoods   ## T320
var _isle_taken := {}   ## T320: geerntete Fundstellen (Schluessel -> Spieltag), alle Segmente
var _wild_taken := {}   ## T407: geerntetes Wildkorn (Schluessel -> Spieltag), alle Segmente
var lakes_node: Node3D
var island_quests := IslandQuests.new()   ## T322
var landmarks: Landmarks   ## T323
var camp: NightCamp   ## T368
var signals: SmokeSignal   ## T552
var sleep_ahead := 0.0   ## T368: Spielstunden, die dieser Spieler der Hub-Uhr voraus ist
var _server_hours := -1.0
var map_marks := MapMarks.new()   ## T367
var mark_dialog: MarkDialog
var _mark_at := Vector3.ZERO
var herbs: Herbs   ## T321
var villagers: Villagers   ## T324
var cat: Cat   ## T480
var dog: Dog   ## T483
var _dog_saved := {}   ## T483: Stand aus dem Spielstand bzw. vor dem Verlassen der Heimat
var donkey: Donkey   ## T486
var _donkey_saved := {}   ## T486: Stand aus dem Spielstand bzw. vor dem Verlassen der Heimat
var _herbs_taken := {}   ## T321: geerntete Kraeuter (Schluessel -> Spieltag), alle Segmente
var player: PlayerController
var env: Environment
var sky_mat: ProceduralSkyMaterial
var time_of_day: TimeOfDay
var moon: DirectionalLight3D
var vegetation: Vegetation
var inventory := Inventory.new()
var gathering: Gathering
var ui: GameUi
var builder: Builder
var feedback: Feedback
var ruins: Ruins
var flowers: Flowers
const SPAWN_SYNC_R := 150.0   ## T93: Kacheln in diesem Umkreis des Spielers werden beim Start sofort gebaut
var load_ms := 0   ## T88: Dauer von Terrain bis Spieler bereit (ms), ohne Menue und Bildausgabe
var weather: Weather
var pois: Pois
var quest: QuestLog
var debug_panel: DebugPanel

## T24: Nebel- und Sonnenparameter (Meter, Grad). Tiefennebel: nichts bis FOG_BEGIN, danach
## wachsend mit Kruemmung FOG_CURVE (>1 = quadratisch-artig) bis FOG_MAX bei FOG_END.
const FOG_BEGIN := 220.0
const FOG_END := 700.0
const FOG_CURVE := 1.2
const FOG_MAX := 0.95
const FOG_AERIAL := 0.35
const FOG_SUN_SCATTER := 0.25
const FOG_SKY_AFFECT := 0.35
## Scheinbare Sonnengröße (Grad Winkeldurchmesser des Lichts) und Hof (sky_mat.sun_angle_max).
const SUN_DISC_DEG := 2.0
const SUN_GLOW_DEG := 25.0
const SUN_CURVE := 0.04

## T28: Spielstand, der nach dem Aufbau der Welt angewendet wird (leer = neue Welt).
var pending_save := {}
var _autosave_t := 0.0
const AUTOSAVE_S := 60.0

## T341: Formstufe umstellen (F1 > Grafik): merken, in der Spieler-Datei sichern, alle Netze der Welt ersetzen (sichtbar ab dem naechsten Bild).
func set_form_style(level: int) -> void:
	FormStyle.save_all(clampi(level, FormStyle.BLOCKS, FormStyle.SMOOTH))   # T346: "Alle auf ..." setzt die Vorgabe und alle vier Arten
	_apply_form_kinds(FormStyle.KINDS)

## T346: nur eine Art umstellen (F1 > Grafik, vier Zeilen): speichern, nur deren Netze ersetzen, sichtbar ab dem naechsten Bild.
func set_form_kind(kind: StringName, level: int) -> void:
	if not FormStyle.KINDS.has(kind):
		return
	FormStyle.save_kind(kind, level)
	_apply_form_kinds([kind])

func _apply_form_kinds(kinds: Array) -> void:
	var veg := kinds.filter(func(k): return k != FormStyle.CREATURES)
	if vegetation != null and not veg.is_empty():
		vegetation.apply_form_style(veg)
	if not kinds.has(FormStyle.CREATURES):
		return
	if creatures != null:
		creatures.apply_form_style()
	if wildlife != null:
		wildlife.apply_form_style()
	if ponies != null:
		ponies.apply_form_style()
	if remote != null:
		remote.apply_form_style()   # T342
	if hand != null:
		hand.apply_form_style()   # T357: Axt in der Hand

func _ready() -> void:
	Modals.clear()   # T155
	FormStyle.load_from_settings()   # T341: Formstufe aus der Spieler-Datei, bevor Netze entstehen
	if config == null:
		config = WorldConfig.new()
	get_tree().set_auto_accept_quit(false)
	get_window().title = "%s %s (Build %d)" % [ProjectSettings.get_setting("application/config/name", "ProcWorld"), Updater.version(), Updater.build()]   # T252
	if get_node_or_null("Updater") == null and not (cli_args if not cli_args.is_empty() else OS.get_cmdline_user_args()).has("--render"):
		add_child(Updater.new())   # T252: fragt nur in exportierten Spielen (oder mit PW_UPDATE_URL) einmal nach latest.json

	var cli := cli_args if not cli_args.is_empty() else OS.get_cmdline_user_args()   # cli_args: Tests setzen eigene Argumente je Instanz
	if skip_cli:
		cli = PackedStringArray()   # T379: zurueck im Startmenue gilt die Kommandozeile (--seed, --hub) nicht mehr
	if not cli.has("--render"):
		var si := cli.find("--seed")
		var wi := cli.find("--world")   # T88: Voreinstellung (klein, archipel)
		if wi >= 0 and cli.size() > wi + 1:
			config.apply_preset(StringName(cli[wi + 1]))
		if si >= 0 and cli.size() > si + 1:
			config.world_seed = Savegame.parse_seed(cli[si + 1])
		var joined_ok := false
		var hi := cli.find("--hub")   # T110: --hub [host:port] --join-welt <w> --join-pw <pw> --join-name <n>; ohne Wert: Host aus --join
		if hi >= 0:
			joined_ok = await _hub_cli(cli, hi)
		var ji := cli.find("--join") if hi < 0 else -1   # T108: --join <url> [--join-welt <name>] [--join-pw <pw>] [--join-name <name>] [--join-local]
		if ji >= 0 and cli.size() > ji + 1:
			joined_ok = await _join_cli(cli, ji)
		if joined_ok:
			pass
		elif si >= 0 and cli.size() > si + 1:
			pass
		else:
			await _start_menu()

	var t_load := Time.get_ticks_msec()   # T88: Generierungszeit ohne Menue und ohne die ersten Bilder
	seg_seed = config.world_seed
	segments = Segments.new()   # T174: Archipel-Segmente; das Heimatsegment 0_0 hat den Grund-Seed
	segments.name = "Segments"
	segments.world = self
	segments.setup(config.world_seed, config.size_m)
	segments.islands = config.islands   # T300
	add_child(segments)
	var start_cfg := config
	if not pending_save.is_empty():   # T174 Etappe 3: der Spielstand nennt das Segment, in dem der Spieler stand
		var sg: Array = pending_save.get("segment", [0, 0])
		segments.cur = Vector2i(int(sg[0]), int(sg[1]))
		if segments.cur != Vector2i.ZERO:
			seg_seed = segments.cur_seed()
			start_cfg = config.duplicate()
			start_cfg.world_seed = seg_seed
	gegner_alt = _old_density_segments(pending_save)   # T358: bestehende Welten behalten ihre Gegner
	_build_segment(start_cfg)
	Recipes.set_island(start_cfg.island_type)   # T323
	pois = Pois.new()
	pois.name = "Pois"
	pois.segment = segments.cur_key()
	pois.objects = objects   # T421: Zustand der Orte lebt im Register
	pois.segs = segments   # T198: Hinweis ueber die Inselgrenze
	_start_remote_finds()
	add_child(pois)
	pois.setup(terrain, ruins)
	_build_environment()
	_build_sun()
	_build_camera()
	_build_moon()
	_build_time_of_day()
	_make_smoke()   # T177

	var args := OS.get_cmdline_user_args()
	var at := args.find("--render")
	if at < 0:
		_spawn_player()
		load_ms = Time.get_ticks_msec() - t_load
	else:
		var out := "res://renders"
		if args.size() > at + 1:
			out = args[at + 1]
		var only := args.find("--only")
		if only >= 0 and args.size() > only + 1:
			await _render_only(out, args[only + 1])
		else:
			await _render_all(out)

## T174: Inhalt eines Segments: Hoehenfeld (Kacheln), Aufdeckung, Seen, Ruinen, Vegetation, Blumen. Das Meer (Wasserflaeche) gehoert keinem Segment.
## `cfg` traegt den Seed des Segments (Heimat: die Weltkonfiguration selbst).
func _build_segment(cfg: WorldConfig) -> void:
	if segments != null:
		cfg.island_type = segments.island_type(segments.cur)   # T301
	terrain = HeightField.new()
	terrain.name = "HeightField"
	add_child(terrain)
	terrain.generate(cfg)
	_lap("gelaende")
	explore_map = ExploreMap.new(cfg.size_m)   # T71
	if water == null:
		_build_water()
	ruins = Ruins.new()
	ruins.segment = segments.cur_key() if segments != null else "0_0"   # T198: Fundstellen je Segment
	ruins.generate(terrain, cfg.world_seed)
	_lap("ruinen")
	terrain.make_lakes(ruins.lake_avoid(), ruins.pond_block(terrain))   # T371: grosse Welt - nach den Ruinen, damit die unveraendert bleiben
	_build_lakes()
	_lap("seen")
	vegetation = Vegetation.new()
	vegetation.name = "Vegetation"
	vegetation.avoid = ruins.avoid_zones()
	vegetation.path_cells = Paths.clear_cells(ruins.paths)   # T426
	add_child(vegetation)
	flowers = Flowers.new()
	flowers.name = "Flowers"
	flowers.avoid = ruins.avoid_zones()
	flowers.path_cells = vegetation.path_cells
	add_child(flowers)
	if config.size_m >= Vegetation.TILE_MIN_WORLD or OS.get_cmdline_user_args().has("--veg-tiles"):
		# T93: Vegetation und Blumen kachelweise nach Spielerposition (Laden/Entladen); Kacheln um den Spieler entstehen beim Spawn
		flowers.build_tiled(terrain)
		vegetation.build_tiled(terrain, flowers)
	else:
		vegetation.build(terrain)
		if config.size_m > Flowers.ASYNC_MIN_SIZE:
			flowers.build_async(terrain)   # T88: grosse Welten: Blumen im Hintergrund
		else:
			flowers.build(terrain)
	_lap("vegetation")

## T174: Zeitmessung der Segmentschritte (ms je Schritt, fuer Pruefstand und Bericht).
var seg_prof := {}
var _lap_t := 0

func _lap(step: String) -> void:
	var now := Time.get_ticks_usec()
	if _lap_t > 0:
		seg_prof[step] = float(seg_prof.get(step, 0.0)) + (now - _lap_t) / 1000.0
	_lap_t = now

## Normalmodus: Spieler auf Land nahe der Kartenmitte, eigene Kamera aktiv.
func _spawn_player() -> void:
	var best := terrain.find_spawn()
	player = PlayerController.new()
	player.name = "Player"
	add_child(player)
	player.setup(terrain, vegetation)
	player.swim_eye_above_water = clampf(config.swim_eye_above_water, 0.02, 0.12)
	if not pending_save.is_empty():   # T95: Fortsetzen: gleich an der gespeicherten Stelle starten, damit Kacheln/Tierfenster dort entstehen (apply setzt die exakte Position)
		var sp: Array = pending_save["player"]["pos"]
		best = Vector2(float(sp[0]), float(sp[2]))
	player.place_at(best.x, best.y)
	vegetation.follow = player
	player.notice.connect(_toast)   # T175
	if terrain.lazy and terrain.chunks != null:
		terrain.chunks.update_lazy(player.position, 9)   # T93: Gelaendekacheln direkt um den Spieler sofort, der Rest folgt nach Kameraabstand
	vegetation.update_tiles(player.position, true, SPAWN_SYNC_R)   # T93: Kacheln direkt um den Spieler stehen sofort, der Rest laedt im Hintergrund
	gathering = Gathering.new()
	gathering.name = "Gathering"
	add_child(gathering)
	gathering.setup(vegetation, inventory)
	gathering.player = player
	builder = Builder.new()
	builder.objects = objects   # T434: Module liegen im gemeinsamen Register
	builder.name = "Builder"
	add_child(builder)
	inventory.base_cap = Inventory.BASE_CAP   # T69: Grundlimit; Lagerkisten erhoehen es (Builder)
	builder.setup(terrain, inventory, player.camera)
	player.builder = builder
	weather.cover_builder = builder
	builder.weather = weather   # T181
	builder.restored.connect(func(): pois.yield_to(builder.pieces))   # T363: neue Punkte weichen bestehenden Bauten
	builder.healed.connect(func(t: String): _toast.call_deferred(t))   # T209: eine Meldung nach dem Laden (nach "Spielstand geladen")
	builder.footprint_changed.connect(func(dirty: Rect2):
		if not _rs.is_empty():   # T408: waehrend des Nachzugs sammeln (je Modul rund 90 ms Gras/Gelaende), am Ende EINMAL anwenden
			_fp_dirty = dirty if _fp_dirty.size == Vector2.ZERO else _fp_dirty.merge(dirty)
			return
		_apply_footprint(dirty))
	builder.player = player
	builder.funde = pois.funde   # dasselbe Dictionary: gefundene Fundstuecke schalten Rezepte im Builder frei (T36)
	gathering.builder = builder
	gathering.camera = player.camera   # T54-Nachtrag: E wirkt auf das Objekt unter dem Kreuz
	vitals = Vitals.new()   # T60: Herzen, Kreaturen, Ohnmacht
	_make_creatures()
	vitals.fainted.connect(_on_faint)
	hit_fb = HitFeedback.new()   # T183: roter Schleier und Kamera-Wackler bei Schaden
	hit_fb.camera = player.camera
	add_child(hit_fb)
	vitals.hit_taken.connect(hit_fb.trigger)
	player.fall_damage.connect(_on_fall_damage)   # T218: Fallschaden ab 10 m
	dive_fx = DiveFx.new()   # T394: Spritzer, Platschen, Wasserschleier
	dive_fx.world = self
	add_child(dive_fx)
	player.dived.connect(dive_fx.on_dived)
	player.surfaced.connect(dive_fx.on_surfaced)
	player.dive_damage.connect(func(q, h):
		if vitals.damage(q):
			_toast("Aufprall im flachen Wasser (%.0f m)" % h))
	hand = HandTool.new()   # T59: Werkzeug in der Hand (Ansichtsmodell an der Kamera)
	hand.setup(inventory, builder, player.camera)
	hand.player = player   # T81: Werkzeug im tiefen Wasser wegstecken
	hand.weather = weather   # T481: Regen daempft die Floete
	hand.note_played.connect(func(_i: int):   # T481: Ponys und friedliche Tiere werden aufmerksam
		if ponies != null:
			ponies.lure(player.global_position)
		if wildlife != null:
			wildlife.lure(player.global_position))
	if player.ego_body != null:
		player.ego_body.hand = hand   # T464: bei Menue/Spickzettel mit ausblenden
	clothing = Clothing.new()   # T411: Kleidung (Besitz und angezogen, im Spielstand)
	clothing.inventory = inventory
	clothing.changed.connect(func():
		if player != null and player.ego_body != null:
			player.ego_body.set_wear(clothing.wear_code())   # T447: Mantel am eigenen Rumpf
		_dress_sleeve())
	clothing.builder = builder
	gathering.hand = hand
	gathering.timed = true
	creatures.hand = hand
	hand.struck.connect(_on_strike)
	hand.notice.connect(_toast)
	builder.gathering = gathering
	player.ruins = ruins
	_make_caves()   # T418
	pois.player = player
	_make_wildlife()
	_make_livestock()   # T419
	_make_wildgrain()   # T407
	_make_herbs()   # T321
	_make_isle_goods()   # T320
	_make_villagers()   # T324
	_make_cat()   # T480
	_make_ponies()
	_make_dog()   # T483
	_make_donkey()   # T486
	bow = Bow.new()   # T152: Bogen (Spannen, Flug, Treffer, liegende Pfeile)
	add_child(bow)
	bow.set_seed(config.world_seed)
	bow.inventory = inventory
	bow.terrain = terrain
	bow.creatures = creatures
	bow.ponies = ponies
	bow.wildlife = wildlife
	bow.camera = player.camera
	bow.player = player
	bow.builder = builder   # T241
	bow.exploded.connect(func(pos: Vector3, ids: Array):
		if hub != null and hub.online:
			hub.send({"t": "blast", "x": pos.x, "y": pos.y, "z": pos.z, "ids": ids.map(func(i): return creatures.hub_of(i))}))
	bow.notice.connect(_toast)
	hand.bow = bow
	pvp = Pvp.new()   # T477: PvP (nur im Hub, nur mit beidseitiger Einwilligung)
	pvp.world = self
	add_child(pvp)
	bow.pvp = pvp
	bow.exploded.connect(func(pos: Vector3, _ids: Array): pvp.blast(pos))
	fishing = Fishing.new()   # T412: Fischernetz (Pilotfall des Gegenstands-Systems)
	add_child(fishing)
	fishing.setup(player, player.camera, terrain, inventory, hand)
	player.leash = fishing   # T432
	fishing.notice.connect(_toast)
	fishing.caught.connect(func(): quest_event({"on": &"catch"}))   # T322
	fishing.world_seed = config.world_seed   # T498: Fangwuerfe aus Welt-Seed und Wurfnummer
	fishing.caught.connect(func(): if catch_banner != null: catch_banner.show_catch())   # T498
	island_quests.offered.connect(_on_island_offer)
	inventory.tool_sink = hand.grant   # T412: Werkzeuge liegen nie im Inventar, sondern im Handplatz
	player.bow = bow   # T216: gespannt kein Einsteigen auf die Leiter
	loot = Loot.new()   # T166: Beute erscheint nach dem Aufloesen an der Todesstelle, E nimmt sie
	add_child(loot)
	loot.inventory = inventory
	loot.terrain = terrain
	loot.player = player
	loot.creatures = creatures
	loot.notice.connect(_toast)
	creatures.hit_landed.connect(_creature_loot)
	creatures.deflected.connect(func(i): ui.flash(creatures.deflect_msg(i)))   # T201, T330
	creatures.howled.connect(func(_i): ui.flash(Creatures.HOWL_MSG, true))   # T331
	creatures.glowed.connect(func(i):   # T334: Warnung, wenn ich im Bereich stehe
		if player != null and Vector2(creatures.list[i]["pos"].x - player.position.x, creatures.list[i]["pos"].z - player.position.z).length() <= Creatures.EM_BURST_R + 1.5:
			ui.flash(Creatures.EM_HOT_MSG, true)
		)
	creatures.screeched.connect(func(i):   # T333: die Warnung nur, wenn der Adler es auf mich abgesehen haben kann
		if player != null and Vector2(creatures.list[i]["pos"].x - player.position.x, creatures.list[i]["pos"].z - player.position.z).length() <= Creatures.EA_SIGHT + 2.0:
			ui.flash(Creatures.SCREECH_MSG, true))
	builder.piece_placed.connect(func(id, uid):
		if id == &"incense":
			creatures.add_incense(builder.piece_by_uid(uid)["pos"]))   # T166: Raeucherwerk brennt ab dem Setzen
	quest = QuestLog.new()
	quest.setup(Quests.find(&"tutorial"))
	QuestLog.wire(quest, gathering, builder, pois, loot)
	feedback = Feedback.new()
	feedback.name = "Feedback"
	add_child(feedback)
	feedback.setup(player, terrain, vegetation, gathering)
	creatures.hit_landed.connect(feedback.on_creature_hit)   # T61: Trefferklang
	pois.looted.connect(func(_id, _fund, pos): feedback.on_harvest(-1, &"fund", 1, pos))
	pois.empty_ruin_near.connect(func(_id): _toast("Hier ist nichts - das Fundstueck liegt woanders"))   # T136
	pois.goods_taken.connect(_on_goods_taken)   # T403
	_build_hud()
	player.camera.current = true
	_setup_finds()   # T156
	cold = ColdWater.new()   # T160: kaltes Wasser im Winter
	cold.vitals = vitals
	cold.player = player
	cold.weather = weather
	cold.banner = finds
	cold.hearts_bar = ui._hearts
	add_child(cold)
	knowledge = Knowledge.new()   # T382: Erkenntnisse (J)
	knowledge.world = self
	add_child(knowledge)
	builder.knowledge = knowledge
	if not pending_save.is_empty():
		knowledge.restore(pending_save.get("wissen", []))   # Spielstand von vor T382: 0
		karte_alles = bool(pending_save.get("karte_alles", false))   # T415
	cheat = CheatSheet.new()   # T157: Spickzettel (F1)
	cheat.ui = ui
	add_child(cheat)
	body_window = BodyWindow.new()   # T412: K, drei Koerperplaetze (leer, T411 fuellt sie)
	body_window.ui = ui
	body_window.clothing = clothing   # T411: fuellt die Plaetze
	add_child(body_window)
	pause_menu = PauseMenu.new()   # T379: Esc
	pause_menu.world = self
	add_child(pause_menu)
	add_to_group(&"pw_world")
	Graphics.apply(self)   # T235: Preset Hoch/Sparsam
	guard = DeviceGuard.new()   # T235: Geraeteverlust abfangen
	guard.world = self
	add_child(guard)
	if not pending_save.is_empty():
		finds.restore(pending_save.get("announced", []))   # T156: Gemeldetes bleibt gemeldet
		island_quests.restore(pending_save.get("inselquests", {}) as Dictionary)   # T322
		map_marks.restore(pending_save.get("marken", {}) as Dictionary)   # T367
		pois.restore_places(pending_save.get("orte", {}) as Dictionary)   # T403: alter Spielstand (vor T421) - wandert ins Register
		objects.from_save(pending_save.get("objekte", []) as Array)   # T421: Zustand der Orte aus dem Register
		creatures._sync()   # T433: geladene tote Kreaturen sofort im Bild
		pois._refresh_goods()
		if wildgrain != null:
			wildgrain.restore(pending_save.get("wildkorn", {}) as Dictionary)   # T407
		if herbs != null:
			herbs.restore(pending_save.get("kraeuter", {}) as Dictionary)   # T321
		if villagers != null:
			villagers.restore(pending_save.get("bewohner", {}) as Dictionary)   # T324
		if dog != null:
			_dog_saved = pending_save.get("hund", {}) as Dictionary   # T483
			dog.rebuild(terrain, dog.present, _dog_saved)
		if donkey != null:
			_donkey_saved = pending_save.get("esel", {}) as Dictionary   # T486
			donkey.rebuild(terrain, donkey.present, _donkey_saved)
		if isle_goods != null:
			isle_goods.restore(pending_save.get("inselgut", {}) as Dictionary)   # T320
		if waystone != null:
			waystone.restore(pending_save.get("waystone", {}))   # T187
		if vitals != null and typeof(pending_save.get("heal")) == TYPE_DICTIONARY:
			vitals.restore_heal(pending_save["heal"])   # T191
		var live := Savegame.live_view(pending_save, segments, pois.taken)   # T174 Etappe 3: andere Segmente in die Ablage, das laufende nach oben
		var err := Savegame.apply(live, player, time_of_day, inventory, builder, gathering, pois, quest, weather, hand, explore_map, boats, ponies, clothing)
		if pois.taken.has("%s:%s" % [creatures.seg_key, Dragon.DEAD_KEY]):
			creatures.bury_dragon()   # T335
		livestock.reload_tamed()   # T504: _make_livestock lief vor objects.from_save
		ore.setup()   # T504: Restbestand der Adern im Bild
		_refile_misfiled()   # T213
		vegetation.update_tiles(player.position, true, SPAWN_SYNC_R)   # T93: gespeicherte Position kann weit vom Spawn liegen
		_toast("Spielstand geladen" if err == "" else "Laden fehlgeschlagen: " + err)
		pending_save = {}
	else:
		_toast("Neue Welt, Seed %d" % config.world_seed)
	_apply_heart_fund()   # T159: Bernsteinherz im Spielstand -> vier Herzen
	_wake_looted_guards()   # T151: Fundstueck schon genommen (Spielstand) -> Waechter wach (der Hub-Export traegt das mit)
	_setup_summit()   # T138
	if hub != null:
		_setup_mp()
	if _join_note != "":
		_toast(_join_note)
	if _upload_on_start:
		save_game()   # T108: lokaler Stand soll auf den Server (Nachfrage im Menue bejaht)

## T174: Segmentgebundene Tiere (Seed des aktuellen Segments). Beim Segmentwechsel neu angelegt, die Verweise setzt _wire_fauna().
func _make_creatures() -> void:
	creatures = Creatures.new()
	creatures.hit_landed.connect(_quest_local_hit)   # T322
	creatures.name = "Creatures"
	add_child(creatures)
	creatures.setup(terrain, vegetation, builder, ruins, vitals)
	creatures.player = player
	creatures.objects = objects   # T433
	creatures.seg_key = segments.cur_key()
	creatures.generate(seg_seed)
	creatures.generate_runners(seg_seed, terrain.find_spawn())   # T150: Steinlaeufer an Felshaengen
	creatures.generate_guards(seg_seed)   # T151: Ruinenwaechter an den Fundstellen (nicht an der Tutorial-Ruine)
	creatures.generate_beasts(seg_seed, terrain.find_spawn())   # T153: Schattenwoelfe und Bergriesen in den aeusseren Ringen
	creatures.generate_crabs(seg_seed, terrain.find_spawn())   # T330: Krabbenpanzer am Tropenstrand
	creatures.generate_frost(seg_seed, terrain.find_spawn())   # T331: Frostwolf-Rudel im Norden
	creatures.generate_lizards(seg_seed, terrain.find_spawn())   # T332: Sumpfechsen im Flachwasser
	creatures.generate_eagles(seg_seed, terrain.find_spawn())   # T333: Klippenadler ueber den Felsen
	creatures.generate_embers(seg_seed, terrain.find_spawn())   # T334: Glutgeister auf dem Vulkan
	creatures.generate_dragon(pois != null and pois.taken.has("%s:%s" % [creatures.seg_key, Dragon.DEAD_KEY]))   # T335
	creatures.generate_extra(seg_seed, terrain.find_spawn())   # T358: mehr Gegner
	creatures.assign_variants(seg_seed, terrain.find_spawn())   # T154: Farbvarianten A..D nach Entfernung
	creatures.use_extras(not gegner_alt.has(segments.cur_key()))

func _make_wildgrain() -> void:
	wildgrain = WildGrain.new()   # T407: goldene Aehrenbueschel im Gras
	wildgrain.taken = _wild_taken
	wildgrain.tod = time_of_day
	wildgrain.player = player
	wildgrain.season_day = Seasons.season_day(time_of_day.total_hours()) if time_of_day != null else Seasons.START_OFFSET
	for s: Dictionary in ruins.all_sites():
		var sz: Vector2 = s.get("size", Vector2(8, 8))
		wildgrain.avoid.append(Vector3(s["pos"].x, maxf(sz.x, sz.y) * 0.5 + 3.0, s["pos"].z))
	wildgrain.blocked_fn = func(x: float, z: float) -> bool: return Builder.covered(builder.floor_rects(), x, z)
	add_child(wildgrain)
	wildgrain.setup(terrain, segments.cur_key() if segments != null else "0_0")
	wildgrain.harvested.connect(_on_wild_harvest)
	if player != null:
		wildgrain.update(player.global_position, true)

## T324: Bewohner dieses Segments (ein Knoten fuer die ganze Sitzung, Figur je Segment neu).
func _make_villagers() -> void:
	if villagers == null:
		villagers = Villagers.new()
		villagers.name = "Villagers"
		villagers.caves_fn = func(): return caves.caves if caves != null and is_instance_valid(caves) else []
		villagers.sites_fn = func(): return ruins.all_sites() if ruins != null else []
		add_child(villagers)
	villagers.player = player
	villagers.tod = time_of_day
	villagers.inventory = inventory
	villagers.segments = segments
	villagers.herbs = herbs
	villagers.rebuild(terrain)
## T480: Katze (ein Knoten fuer die Sitzung, sichtbar nur im Heimatsegment). Bauer und Wetter entstehen spaeter: _process holt sie nach.
func _make_cat() -> void:
	if cat == null:
		cat = Cat.new()
		cat.name = "Cat"
		cat.notice.connect(_toast)
		add_child(cat)
	cat.player = player
	cat.tod = time_of_day
	cat.builder = builder
	cat.weather = weather
	cat.rebuild(terrain, config.world_seed, segments == null or segments.cur == Vector2i.ZERO)
## T483: Huetehund (ein Knoten fuer die Sitzung, sichtbar nur im Heimatsegment).
func _make_dog() -> void:
	if dog == null:
		dog = Dog.new()
		dog.name = "Dog"
		dog.notice.connect(_toast)
		dog.barked.connect(_bark)
		add_child(dog)
	elif dog.present:
		_dog_saved = dog.state()
	dog.player = player
	dog.builder = builder
	dog.weather = weather
	dog.vegetation = vegetation
	dog.creatures = creatures
	dog.rebuild(terrain, segments == null or segments.cur == Vector2i.ZERO, _dog_saved)
	ponies.herder = dog
	if builder != null and not builder.slept.is_connected(_dog_sleep):
		builder.slept.connect(_dog_sleep)

func _dog_sleep(_uid: int) -> void:
	dog.on_sleep.call_deferred()   # erst nach dem Zeitsprung der Welt

func _bark(pos: Vector3) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = Sfx.to_stream(Sfx.bark())
	a.finished.connect(a.queue_free)
	add_child(a)
	a.global_position = pos
	a.play()

## T485: Briefmoewe. Hub und Mitspieler kommen erst mit _setup_mp (dort nachgetragen).
func _make_mail() -> void:
	if mail == null:
		mail = Mail.new()
		mail.name = "Mail"
		mail.notice.connect(_toast)
		add_child(mail)
	mail.player = player
	mail.builder = builder
	mail.hub = hub
	mail.remote = remote
	mail.gull_parent = self
## T486: Packesel (ein Knoten fuer die Sitzung, sichtbar nur im Heimatsegment).
func _make_donkey() -> void:
	if donkey == null:
		donkey = Donkey.new()
		donkey.name = "Donkey"
		donkey.notice.connect(_toast)
		add_child(donkey)
	elif donkey.present:
		_donkey_saved = donkey.state()
	donkey.player = player
	donkey.builder = builder
	donkey.vegetation = vegetation
	donkey.inventory = inventory
	donkey.rebuild(terrain, segments == null or segments.cur == Vector2i.ZERO, _donkey_saved)

func _make_herbs() -> void:
	herbs = Herbs.new()   # T321: Kraeuter in den Blumenflaechen
	herbs.taken = _herbs_taken
	herbs.tod = time_of_day
	herbs.player = player
	herbs.season_day = Seasons.season_day(time_of_day.total_hours()) if time_of_day != null else Seasons.START_OFFSET
	herbs.avoid = wildgrain.avoid   # dieselben Sperrzonen (Ruinen)
	herbs.blocked_fn = wildgrain.blocked_fn
	add_child(herbs)
	herbs.setup(terrain, segments.cur_key() if segments != null else "0_0")
	herbs.harvested.connect(func(kind: StringName, pos: Vector3):
		var got := inventory.add(kind, 1)
		feedback.on_harvest(-1, &"fiber", 1, pos)
		_toast("%s geerntet" % Herbs.NAMES[kind] if got > 0 else "Gepaeck voll"))
	if player != null:
		herbs.update(player.global_position, true)

## T320: Fundstellen der Insel (nur Nord, Moor, Vulkan haben welche).
func _make_isle_goods() -> void:
	isle_goods = IslandGoods.new()
	isle_goods.taken = _isle_taken
	isle_goods.tod = time_of_day
	isle_goods.player = player
	isle_goods.blocked_fn = func(x: float, z: float) -> bool: return Builder.covered(builder.floor_rects(), x, z)
	add_child(isle_goods)
	isle_goods.setup(terrain, segments.cur_key() if segments != null else "0_0")
	isle_goods.harvested.connect(_on_isle_harvest)
	if player != null:
		isle_goods.update(player.global_position, true)

func _on_isle_harvest(item: StringName, pos: Vector3) -> void:
	var n := inventory.add(item, 1)
	feedback.on_harvest(-1, &"stone", 1, pos)
	_toast("+%d %s" % [n, GameUi.MAT_NAMES[item]])

## T407: E am Aehrenbuschel: 1 Korn + 1 Saatgut.
func _on_wild_harvest(pos: Vector3) -> void:
	var g := inventory.add(&"grain", 1)
	var sd := inventory.add(&"seed", 1)
	feedback.on_harvest(-1, &"fiber", 1, pos)
	_toast("Wildkorn: %d Korn, %d Saatgut" % [g, sd] if g + sd > 0 else "Gepaeck voll")

func _make_wildlife() -> void:
	wildlife = Wildlife.new()   # T58: Rehe und Hasen
	wildlife.name = "Wildlife"
	add_child(wildlife)
	wildlife.setup(terrain, vegetation, builder, ruins)
	wildlife.player = player
	if terrain.lazy:
		wildlife.generate(seg_seed, Vector2(player.position.x, player.position.z), 1500.0)   # T93: grosse Welt: Tiere nur im Umkreis des Spielers
	else:
		wildlife.generate(seg_seed)

## T419: Nutztiere dieses Segments (wilde aus dem Seed, gezaehmte aus dem Register).
func _make_livestock() -> void:
	livestock = Livestock.new()
	livestock.terrain = terrain
	livestock.builder = builder
	livestock.player = player
	livestock.objects = objects
	livestock.inventory = inventory
	livestock.tod = time_of_day
	livestock.weather = weather
	livestock.seg = segments.cur_key() if segments != null else "0_0"
	livestock.isle = terrain.config.island_type if terrain.config != null else &"heimat"
	livestock.seed_value = seg_seed
	livestock.notice.connect(_toast)
	add_child(livestock)
	livestock.load_tamed()
	livestock.refresh(player.position)
	if hub != null:
		_connect_livestock_hub()   # nach Segmentwechsel neu verdrahten

func _make_ponies() -> void:
	ponies = Ponies.new()   # T130: Pony-Herden
	ponies.name = "Ponies"
	add_child(ponies)
	ponies.setup(terrain, vegetation, builder, ruins)
	ponies.player = player
	var spawn_xz := terrain.find_spawn()
	if terrain.lazy:
		ponies.generate(seg_seed, spawn_xz, spawn_xz, 1500.0)   # T509: fester Punkt - um den Spieler herum standen nach jedem Laden andere Herden
	else:
		ponies.generate(seg_seed, spawn_xz)

# ---------------------------------------------------------------- T174: Segmentwechsel (Etappe 1)

## Warum gerade nicht gewechselt werden darf ("" = frei). Koop: die Gruppe faehrt erst mit Etappe 3; im Sattel/Flug bleibt das Segment.
func segment_block_reason() -> String:
	if player == null or player.riding_pony >= 0 or player.gliding:
		return "Erst absteigen bzw. landen"
	return ""

## T174 Etappe 3 / T193: Koop - der Hub entscheidet ueber die Ueberfahrt. Seit T193 faehrt jeder allein (Spieler duerfen auf verschiedenen Inseln sein);
## abgelehnt wird nur, wer selbst im Kampf ist. Die Zurueckbleibenden bekommen seg_left ("Anna ist nach Osten gesegelt").
func segment_group_online() -> bool:
	return hub != null and hub.online

var _seg_req_t := -100.0
func segment_group_request(to: Vector2i) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _seg_req_t < 3.0:
		return
	_seg_req_t = now
	hub.send({"t": "seg_req", "to": [to.x, to.y], "from": [segments.cur.x, segments.cur.y]})

## Antwort des Hubs: Wechsel (T193: nur fuer mich), abgelehnt (im Kampf) oder ein Mitspieler hat dieses Segment verlassen (seg_left).
var seg_left_log: Array[String] = []   ## T193: Meldungen "X ist nach ... gesegelt" (Pruefstand)
func _segment_hub_message(d: Dictionary) -> void:
	if d["t"] == "seg_left":
		var dir := str(d.get("dir", ""))
		var line := "%s ist nach %s gesegelt" % [str(d.get("by", "?")), dir] if dir != "" else "%s ist in ein anderes Archipel gesegelt" % str(d.get("by", "?"))
		seg_left_log.append(line)
		if chat != null:
			chat.add_note(line)
		_toast(line)
		return
	if d["t"] == "seg_switch":
		var frm: Array = d.get("from", [segments.cur.x, segments.cur.y])
		if Vector2i(int(frm[0]), int(frm[1])) == segments.cur:   # eine verspaetete Genehmigung aus einem anderen Segment gilt nicht mehr
			segments.force_switch(Vector2i(int(d["to"][0]), int(d["to"][1])))
	else:
		var apart: Array = d.get("apart", [])
		var fight: Array = d.get("fight", [])
		var line := "Ueberfahrt abgelehnt - nicht an Bord: %s; im Kampf: %s" % [", ".join(apart) if not apart.is_empty() else "-", ", ".join(fight) if not fight.is_empty() else "-"]
		print("UEBERFAHRT ", line)
		seg_denied_log.append(line)
		if boats != null and boats.course_active():
			boats.course_off(line)   # T452: der Hub lehnt ab - der Autopilot-Kurs endet mit dieser Meldung
		if chat != null:
			chat.add_note(line)
		_toast("Ueberfahrt nicht moeglich - Kampf" if not fight.is_empty() else "Ueberfahrt nicht moeglich", true)   # T243: deutlich melden, Autosave verdraengt es nicht
var seg_denied_log: Array[String] = []   ## T174 Etappe 3: abgelehnte Ueberfahrten mit Namen (Pruefstand)

## Zustand des aktuellen Segments fuer die Ablage (Segments.store[i_j]). Das Boot, in dem der Spieler sitzt, bleibt draussen: es faehrt mit.
func segment_stash() -> Dictionary:
	var cap := Savegame.capture(config, player, time_of_day, inventory, builder, gathering, pois, null, null, null, explore_map, boats, null)
	var bl := []
	_seg_boat = {}
	for b in cap["boats"]:
		if int(b["uid"]) == player.riding:
			_seg_boat = b
		else:
			bl.append(b)
	return {"pieces": cap["builder"]["pieces"], "regrow": gathering.regrow_state(), "map": cap["map"], "boats": bl,
		"discovered": cap["poi"]["discovered"], "gliders": cap["poi"].get("gliders", []), "ponies": ponies.to_dict() if ponies != null else {}}   # T509

## T557: Nach einem Wechsel zeichnete ein einziges Bild alles Neue der Insel zum ersten Mal (Puffer, Shader: gut 1 s auf llvmpipe). Das Gelaende mit den Seen
## haengt schon vorher als echte Kueste in der Welt und bleibt sichtbar; die uebrigen Gruppen kommen einzeln, je Bild eine (bei 60 Bildern/s in 0,2 s).
var _stage: Array[Node3D] = []
func segment_stage_in() -> void:
	_stage.clear()
	var groups: Array = [pois, creatures]
	groups.append_array(vegetation.get_children())   # T548: jede Pflanzenart fuer sich - mit dem dichteren Wald dauerte ihr gemeinsames erstes Bild 2,7x so lang
	groups.append_array([flowers, wildlife, livestock, villagers, ponies, herbs, isle_goods, wildgrain, summit, caves, smoke])
	for n in groups:
		if n is Node3D and is_instance_valid(n) and (n as Node3D).visible:
			(n as Node3D).visible = false
			_stage.append(n)

func _stage_step() -> void:
	while not _stage.is_empty():
		var n = _stage.pop_front()
		if is_instance_valid(n):
			n.visible = true
			return

## Altes Segment abbauen. Erst die Module (ihr Fussabdruck-Signal braucht noch Vegetation und Gelaende), dann alle Segmentknoten sofort freigeben.
func segment_unload() -> void:
	while not _stage.is_empty():
		_stage_step()
	seg_prof = {}
	_lap_t = Time.get_ticks_usec()
	_seg_keep_mats = []   # vor dem Abraeumen einsammeln (Ruinen, Boote, Beute, Module werden gleich frei)
	for n in get_children():   # T557: alles in der Welt - in der festen Liste fehlten die Gruppen seit T320 (Nutztiere, Kraeuter, Getreide, Hoehlen ...): 18 Shader neu uebersetzt
		if n is Node3D:
			_collect_materials(n, _seg_keep_mats)
	if pois.ruin_material != null and not _seg_keep_mats.has(pois.ruin_material):
		_seg_keep_mats.append(pois.ruin_material)
	_lap("materialien")
	objects.clear(&"creature", creatures.seg_key)   # T433
	builder.cancel_move()
	builder.restore([] as Array[Dictionary], builder._next_uid)
	boats.restore([], boats.carried)
	loot.clear_all()
	pois.clear_world()
	gathering.clear_world()
	_lap("ablegen_module")
	for n: Node in [creatures, wildlife, wildgrain, herbs, isle_goods, ponies, vegetation, flowers, lakes_node, terrain, smoke]:
		if n != null and is_instance_valid(n):
			remove_child(n)
			n.free()
	if ore != null and is_instance_valid(ore):
		remove_child(ore)
		ore.free()
	ore = null   # T418
	if livestock != null and is_instance_valid(livestock):
		remove_child(livestock)
		livestock.free()
	livestock = null   # T419
	if caves != null and is_instance_valid(caves):
		player.caves = null
		remove_child(caves)
		caves.free()
	caves = null   # T418
	smoke = null
	water_materials.erase(_lake_mat)
	_lake_mat = null
	water_materials.erase(_pond_mat)   # T547
	_pond_mat = null
	ruins = null
	_finds_summits = []
	_lap("entladen")

## T174 Etappe 2: Vorbau eines Segments im Hintergrund-Thread, ausserhalb des Szenenbaums (liest nur `cfg`, beruehrt die laufende Welt nicht):
## Hoehenfeld (mit Kacheln bzw. Mesh), Seeflaechen, Ruinen, Vegetation und Blumen, Kreaturen (alle Arten erzeugt), Gipfelfunde, Startpunkt.
func segment_prebuild_job(cfg: WorldConfig, seg_key := "0_0") -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var f := HeightField.new()
	f.name = "HeightField"
	f.generate(cfg)
	var ru := Ruins.new()
	ru.segment = seg_key   # T198
	ru.generate(f, cfg.world_seed)
	f.make_lakes(ru.lake_avoid(), ru.pond_block(f))   # T371
	var lakes := _lake_meshes(f)
	var veg := Vegetation.new()
	veg.name = "Vegetation"
	veg.avoid = ru.avoid_zones()
	veg.path_cells = Paths.clear_cells(ru.paths)   # T426
	var fl := Flowers.new()
	fl.name = "Flowers"
	fl.avoid = ru.avoid_zones()
	fl.path_cells = veg.path_cells
	if cfg.size_m >= Vegetation.TILE_MIN_WORLD or OS.get_cmdline_user_args().has("--veg-tiles"):
		fl.build_tiled(f)
		veg.build_tiled(f, fl)
	else:
		veg.build(f)
		fl.build(f)   # im Thread: auch grosse Blumenfelder gleich ganz
	var spawn := f.find_spawn()
	var cr := Creatures.new()
	cr.name = "Creatures"
	cr.setup(f, veg, null, ru, null)
	cr.generate(cfg.world_seed)
	cr.generate_runners(cfg.world_seed, spawn)
	cr.generate_guards(cfg.world_seed)
	cr.generate_beasts(cfg.world_seed, spawn)
	cr.generate_crabs(cfg.world_seed, spawn)
	cr.generate_frost(cfg.world_seed, spawn)
	cr.generate_lizards(cfg.world_seed, spawn)
	cr.generate_eagles(cfg.world_seed, spawn)
	cr.generate_embers(cfg.world_seed, spawn)
	cr.generate_dragon()   # T335
	cr.generate_extra(cfg.world_seed, spawn)
	cr.assign_variants(cfg.world_seed, spawn)
	cr.use_extras(not gegner_alt.has(seg_key))
	# T557: Kopflos baut der Wechsel diese Netze selbst: Godots Renderer-Attrappe verwaltet Netze ohne Sperre (RID_Owner<DummyMesh>), zwei Threads
	# zugleich beschaedigen ihre Liste (Absturz beim Beenden). Der echte Renderer ist dafuer gebaut.
	var meshes := {} if DisplayServer.get_name() == "headless" else Pois.prebuild_meshes(f, ru)
	return {"poi_meshes": meshes, "cfg": cfg, "terrain": f, "lakes": lakes, "ruins": ru, "veg": veg, "flowers": fl, "creatures": cr,
		"summit": SummitSecret.pick_pair(f, spawn), "ms": (Time.get_ticks_usec() - t0) / 1000.0}

## Verworfenen Vorbau freigeben (nicht im Baum oder schon ausgehaengt).
func segment_parts_free(parts: Dictionary) -> void:
	for k in ["creatures", "veg", "flowers", "lakes", "terrain"]:
		var n: Node = parts.get(k)
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()

## Vorgebautes Segment einsetzen: nur umhaengen (Gelaende kann schon als echte Kueste verschoben in der Welt gehangen haben).
func _adopt_segment(parts: Dictionary) -> void:
	var cfg: WorldConfig = parts["cfg"]
	terrain = parts["terrain"]
	if terrain.get_parent() != null:
		terrain.get_parent().remove_child(terrain)
	terrain.position = Vector3.ZERO
	add_child(terrain)
	explore_map = ExploreMap.new(cfg.size_m)
	lakes_node = parts["lakes"]
	if lakes_node.get_parent() != null:
		lakes_node.get_parent().remove_child(lakes_node)
	lakes_node.position = Vector3.ZERO
	add_child(lakes_node)
	segment_lake_material(lakes_node)
	ruins = parts["ruins"]
	vegetation = parts["veg"]
	add_child(vegetation)
	flowers = parts["flowers"]
	add_child(flowers)
	_lap("umhaengen")

## T174 Etappe 2: Materialien des alten Segments bis zum naechsten Wechsel halten. Godot behaelt den aus einem StandardMaterial3D erzeugten Shader nur, solange ein
## Material ihn benutzt; mit dem alten Segment waere das letzte frei, und das gleich eingestellte Material des neuen Segments loeste eine komplette Neu-Uebersetzung
## aus (gemessen: Ruinen ~400 ms im ersten Bild nach dem Wechsel, llvmpipe).
var _seg_keep_mats: Array = []

static func _collect_materials(n: Node, out: Array) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		for m in [g.material_override, g.material_overlay]:
			if m != null and not out.has(m):
				out.append(m)
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
			for i in (n as MeshInstance3D).get_surface_override_material_count():
				var so := (n as MeshInstance3D).get_surface_override_material(i)
				if so != null and not out.has(so):
					out.append(so)
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				var sm := mesh.surface_get_material(i)
				if sm != null and not out.has(sm):
					out.append(sm)
	for c in n.get_children():
		_collect_materials(c, out)

## Neues Segment einsetzen (Seed `seed_v`; `parts` = Vorbau, leer = hier aufbauen), Spieler um `shift` (Meter, xz) zurueck an den neuen Ursprung, alle Verweise neu.
func segment_load(seed_v: int, shift: Vector2, parts := {}) -> void:
	seg_seed = seed_v
	if parts.is_empty():
		var cfg: WorldConfig = config.duplicate()
		cfg.world_seed = seed_v
		_build_segment(cfg)
	else:
		_adopt_segment(parts)
	Recipes.set_island(segments.island_type(segments.cur))   # T323: Kosten und Sperre der Inselbauwerke
	player.position -= Vector3(shift.x, 0.0, shift.y)
	player.reset_fall()   # T218: Segmentwechsel ist kein Fall
	if not _seg_boat.is_empty():
		var bp: Array = _seg_boat["pos"]
		_seg_boat["pos"] = [float(bp[0]) - shift.x, float(bp[1]), float(bp[2]) - shift.y]
	# T186: die Meeresflaeche auf den Wasserspiegel des neuen Segments (sie entstand einmal mit dem der Heimat; Boot, Schwimmen und Ufer folgen dem
	# Gelaende - bei 0,9 m Unterschied schwebte das Boot ueber dem sichtbaren Meer oder fuhr darunter)
	if water != null:
		water.position.y = terrain.water_level
	# Spieler, Bauen, Ernten
	player.terrain = terrain
	player.vegetation = vegetation
	player.ruins = ruins
	_make_caves()   # T418
	builder.terrain = terrain
	gathering.setup(vegetation, inventory)
	vegetation.follow = player
	if terrain.lazy and terrain.chunks != null and parts.is_empty():
		terrain.chunks.update_lazy(player.position, 9)   # vorgebaut: die Kacheln laden schon mit Budget (echte Kueste), kein Nachholen in diesem Bild
	vegetation.update_tiles(player.position, true, SPAWN_SYNC_R)
	_lap("kacheln_sofort")
	pois.load_world(terrain, ruins, segments.cur_key(), [], [], parts.get("poi_meshes", {}))
	_lap("ruinen_meshes")
	# Tiere
	if parts.has("creatures"):
		creatures = parts["creatures"]   # im Vorbau erzeugt: nur noch Spiel-Verweise
		creatures.builder = builder
		creatures.vitals = vitals
		creatures.player = player
		creatures.objects = objects   # T433: im Vorbau ohne Register erzeugt - jetzt eintragen
		creatures.seg_key = segments.cur_key()
		creatures.register_all()
		add_child(creatures)
	else:
		_make_creatures()
	_lap("kreaturen")
	_make_wildlife()
	_make_livestock()   # T419
	_make_wildgrain()   # T407
	_make_herbs()   # T321
	_make_isle_goods()   # T320
	_make_villagers()   # T324
	_make_cat()   # T480
	_lap("wildtiere")
	_make_ponies()
	_make_dog()   # T483
	_make_donkey()   # T486
	_lap("ponys")
	_wire_fauna()
	# Uebrige Verweise
	for n in [bow, loot, glider, boats, sleds, feedback, remote, water_skin, fishing]:   # T371: ohne water_skin gab es nach der Reise kein Wasser am See
		if n != null:
			n.terrain = terrain
	feedback.vegetation = vegetation
	_make_smoke()   # T177: Rauchfahne ueber der Werkstatt dieses Segments
	summit.rebuild(terrain, parts.get("summit", {}))
	windstone.rebuild(terrain, parts.get("summit", {}))
	_lap("gipfel")
	weather.terrain_material = terrain.terrain_material
	weather.grass_material = vegetation.grass_material
	weather.set_island(segments.island_type(segments.cur), seg_seed)   # T301
	weather.tree_material = vegetation.tree_material
	weather.flowers = flowers
	weather.cover_ruins = ruins
	weather.terrain = terrain   # T389: Niederschlag endet an der Wasseroberflaeche
	map_view.map = explore_map
	map_view.field = terrain
	map_view.ruins = ruins
	minimap.map = explore_map
	minimap.field = terrain
	minimap.ruins = ruins

func _wire_fauna() -> void:
	if waystone != null:
		waystone.creatures = creatures   # T187: Kampf-Abfrage gegen die Kreaturen des aktuellen Segments
	if pois != null and pois.taken.has("%s:%s" % [creatures.seg_key, Dragon.DEAD_KEY]):
		creatures.bury_dragon()   # T335: auch im vorgebauten Segment
	if creatures.dragon_sign != null:
		(creatures.dragon_sign.get_node("DragonSmoke") as SmokePlume).weather = weather
	if hub != null:   # T174 Etappe 3 / T188a: Koop - neue Tiere an den Hub binden; jedes Segment ist geteilt, der Stand kommt mit seg_state
		creatures.strike_request.connect(func(i, dmg): hub.send({"t": "chit", "i": creatures.hub_of(i), "dmg": dmg, "burn": creatures.ember_blade}))
		creatures.roster_lost.connect(_on_roster_lost)   # T242
		ponies.strike_request.connect(func(i): hub.send({"t": "phit", "i": i}))
		ponies.feed_request.connect(func(i): hub.send({"t": "pfeed", "i": i}))
		ponies.nudge_request.connect(func(i, to): hub.send({"t": "pnudge", "i": i, "x": snappedf(to.x, 0.01), "z": snappedf(to.y, 0.01)}))   # T355
		creatures.hub_mode = false   # bis der Stand des Segments da ist (seg_state), laeuft die lokale KI
		ponies.hub_mode = false
		builder.net_active = hub.online
	creatures.hand = hand
	if not creatures.hit_landed.is_connected(_quest_local_hit):   # T505: im Vorbau erzeugte Tiere kommen ohne _make_creatures hierher
		creatures.hit_landed.connect(_quest_local_hit)
	creatures.hit_landed.connect(_creature_loot)
	creatures.deflected.connect(func(i): ui.flash(creatures.deflect_msg(i)))   # T201, T330
	creatures.howled.connect(func(_i): ui.flash(Creatures.HOWL_MSG, true))   # T331
	creatures.glowed.connect(func(i):   # T334: Warnung, wenn ich im Bereich stehe
		if player != null and Vector2(creatures.list[i]["pos"].x - player.position.x, creatures.list[i]["pos"].z - player.position.z).length() <= Creatures.EM_BURST_R + 1.5:
			ui.flash(Creatures.EM_HOT_MSG, true)
		)
	creatures.screeched.connect(func(i):   # T333: die Warnung nur, wenn der Adler es auf mich abgesehen haben kann
		if player != null and Vector2(creatures.list[i]["pos"].x - player.position.x, creatures.list[i]["pos"].z - player.position.z).length() <= Creatures.EA_SIGHT + 2.0:
			ui.flash(Creatures.SCREECH_MSG, true))
	creatures.hit_landed.connect(feedback.on_creature_hit)
	bow.creatures = creatures
	bow.ponies = ponies
	bow.wildlife = wildlife
	if boats != null:
		boats.creatures = creatures   # T452: der Autopilot prueft "Gegner in der Naehe" gegen die Tiere des neuen Segments
	loot.creatures = creatures
	pony_interact.ponies = ponies
	player.ponies = ponies

## Abgelegten Zustand des neuen Segments einsetzen (leer = zum ersten Mal hier: nichts gebaut, nichts aufgedeckt).
func segment_restore(st: Dictionary) -> void:
	var key := segments.cur_key()
	var nu := builder._next_uid   # T213: Zaehler hinter allen uids dieses Segments (restore) und der Boote (auch des mitfahrenden)
	for b in (st.get("boats", []) as Array) + ([_seg_boat] if not _seg_boat.is_empty() else []):
		nu = maxi(nu, int(b["uid"]) + 1)
	builder.restore(builder.heal(Savegame.pieces_of(st.get("pieces", [])), key), nu, key)   # T209; T213: Saetze tragen ihr Segment
	_refile_misfiled()
	explore_map.restore(str(st.get("map", "")))
	var bl: Array = (st.get("boats", []) as Array).duplicate()
	if not _seg_boat.is_empty():
		bl.append(_seg_boat)
	boats.restore(bl, boats.carried)
	_seg_boat = {}
	var regrow := {}
	for e in st.get("regrow", []):
		regrow[int(e[0])] = float(e[1])
	gathering.restore_keys(regrow)
	pois.discovered_ids.clear()
	for id in st.get("discovered", []):
		if not pois._site(StringName(id)).is_empty():
			pois.discovered_ids[StringName(id)] = true
	for g in st.get("gliders", []):
		pois.add_glider_entry(g)
	glider.respawn_drops()
	ponies.restore(st.get("ponies", {}))   # T509
	_wake_guards_now()
	_apply_terrain_clip()
	_lap("einsetzen")
	_toast("Archipel %s" % segments.cur_key().replace("_", " / "))

# ---------------------------------------------------------------- T175: Wintereis

var _ice_mat: ShaderMaterial
var _fall_mat: ShaderMaterial   ## T351: ein Wasserfall-Material fuer alle Segmente
var _river_mat: ShaderMaterial  ## T380: ein Fluss-Material fuer alle Segmente
var _inflow_t := 0.0   ## T365: Takt, in dem die Zufluss-Rinnen Staemmen (kachelweise geladen) und Modulen ausweichen
var _ice_on: Node3D = null   ## Seen-Knoten, auf den der aktuelle Eiszustand angewandt ist (neues Segment: neu anwenden)

## Seen zufrieren lassen (Eis-Material, Bruchlinie am Ufer, begehbar) oder auftauen (Wasser wie vorher).
func apply_ice(on: bool) -> void:
	terrain.lakes_frozen = on
	_ice_on = lakes_node
	if _ice_mat == null:
		_ice_mat = ShaderMaterial.new()
		_ice_mat.shader = load("res://shaders/ice.gdshader")
	for mi in lakes_node.get_children():
		if mi is MeshInstance3D and mi.name.begins_with("Lake"):
			(mi as MeshInstance3D).material_override = _ice_mat if on else _water_mat_of(mi)
	var edge: Node3D = lakes_node.get_node_or_null("IceEdge")
	if on and edge == null:
		edge = _ice_edge(lakes_node)
		lakes_node.add_child(edge)
	if edge != null:
		edge.visible = on
	var falls := lakes_node.get_node_or_null(Waterfalls.NODE_NAME)   # T351: zugefrorene Seen laufen nicht ueber
	if falls != null:
		falls.visible = not on
	var casc_n := lakes_node.get_node_or_null(Waterfalls.CASCADE_NODE)   # T417
	if casc_n != null:
		casc_n.visible = not on
	var streams := lakes_node.get_node_or_null(Rivers.NODE_NAME)   # T380: Fluesse zugefroren
	if streams != null:
		for mi in streams.get_children():
			(mi as MeshInstance3D).material_override = _ice_mat if on else _river_mat

## Duenne Bruchlinie (0,12 m) entlang der Uferkante jedes Sees: die Randkanten der Seeflaeche (Kanten, die nur ein Dreieck hat), knapp ueber dem Eis.
static func _ice_edge(lakes: Node3D) -> MeshInstance3D:
	var verts := PackedVector3Array()
	for mi in lakes.get_children():
		if not (mi is MeshInstance3D) or (mi as MeshInstance3D).mesh == null:
			continue
		var arr := (mi as MeshInstance3D).mesh.surface_get_arrays(0)
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		# Kanten nach Lage (1 cm), nicht nach Index: die Seeflaeche teilt keine Eckpunkte zwischen Dreiecken
		var count := {}
		var ends := {}
		for t in range(0, ix.size(), 3):
			for e in 3:
				var pa := pv[ix[t + e]]
				var pb := pv[ix[t + (e + 1) % 3]]
				var ka := Vector2i(roundi(pa.x * 100.0), roundi(pa.z * 100.0))
				var kb := Vector2i(roundi(pb.x * 100.0), roundi(pb.z * 100.0))
				var k := [ka, kb] if ka < kb else [kb, ka]
				count[k] = int(count.get(k, 0)) + 1
				ends[k] = [pa, pb]
		for k in count:
			if int(count[k]) != 1:
				continue
			var a3: Vector3 = ends[k][0] + Vector3(0, 0.02, 0)
			var b3: Vector3 = ends[k][1] + Vector3(0, 0.02, 0)
			var d := Vector2(b3.x - a3.x, b3.z - a3.z)
			if d.length() < 1e-4:
				continue
			var n := Vector2(-d.y, d.x).normalized() * 0.06
			var nn := Vector3(n.x, 0, n.y)
			verts.append_array([a3 - nn, b3 - nn, b3 + nn, a3 - nn, b3 + nn, a3 + nn])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	if not verts.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.36, 0.46, 0.58)
	var node := MeshInstance3D.new()
	node.name = "IceEdge"
	node.mesh = mesh
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

## T177: Rauchfahne ueber der Werkstatt-Ruine des geladenen Segments (nur dort; bleibt nach dem Nehmen des Plans).
var smoke: SmokePlume
func _make_smoke() -> void:
	var ws := SmokePlume.workshop_of(ruins)
	if ws.is_empty():
		return
	smoke = SmokePlume.new()
	smoke.weather = weather
	smoke.position = ws["pos"]
	add_child(smoke)

## T198: Fundstellen aller Segmente mit Fundstuecken (lokale Lage je Segment) im Hintergrund bestimmen, fuer den Quest-Hinweis ueber die
## Inselgrenze (Pois.remote). Gelaende und Ruinen je Segment werden dafuer einmal ausserhalb des Baums erzeugt.
var remote_finds_task := -1
func _start_remote_finds() -> void:
	var jobs := []
	for k: String in Funde.segments():
		var ij := Segments._ij_of(k)
		jobs.append([segments.config_of(ij), k])   # T548: mit Inseltyp, sonst liegt der Fundort auf dem falschen Gelaende
	var me := self
	remote_finds_task = BgJobs.add(func() -> void:
		var out := []
		for j in jobs:
			out.append_array(Ruins.fund_sites_in(j[0], j[1]))
		me.call_deferred("_set_remote_finds", out))

func _exit_tree() -> void:
	if remote_finds_task >= 0:   # T198: Hintergrund-Thread nicht ueber die Welt hinaus laufen lassen
		BgJobs.finish(remote_finds_task)
		remote_finds_task = -1

func _set_remote_finds(list: Array) -> void:
	if pois != null:
		pois.remote = list

## T166: Beute an der Todesstelle (lokal; im Hub-Betrieb kommt die Kennung mit der Todesmeldung chit).
func _creature_loot(i: int, killed: bool, pos: Vector3) -> void:
	if killed and Dragon.is_dragon(creatures.list[i]):
		pois.taken["%s:%s" % [creatures.seg_key, Dragon.DEAD_KEY]] = true   # T335: bleibt besiegt
	if killed and not creatures.hub_mode:
		loot.drop(Creatures.kind_of(creatures.list[i]), pos)

## HUD: Rohstoffleiste, Hotbar, Rezept-Panel (T32), alles in einer CanvasLayer, damit die Foto-Taste es ausblendet.
var ponies: Ponies
var bow: Bow   ## T152
var loot: Loot   ## T166: Beute der Gegner
var pony_interact: PonyInteract
var glider: Glider
var interact: Interact   ## T171
var finds: FindsBanner   ## T156: Hinweis-Band fuer Funde
var cold: ColdWater   ## T160
var cheat: CheatSheet   ## T157
var guard: DeviceGuard   ## T235
var _finds_t := 0.0
var _finds_summits: Array = []
var summit: SummitSecret
var windstone: SummitSecret
var waystone: Waystone   ## T187
var seat: Seat   ## T203
var water_skin: WaterSkin   ## T191
var satiety: Satiety        ## T384
var frost: Frost            ## T401
var cold_flash: ColdFlash   ## T410
var fishing: Fishing        ## T412
var catch_banner: CatchBanner   ## T498
var body_window: BodyWindow ## T412
var cooking: Cooking   ## T352
var wind_gauge: WindGauge
var scope: Scope

## T138: Fernrohr auf dem hoechsten Gipfel + Zielen mit R. Nach dem Laden des Spielstands (das Inventar entscheidet, ob es schon aufgenommen ist).
# ---------------------------------------------------------------- T132: Reiten

## Auswahl "Aufsteigen": T169 reitbar (einmal 5 Gaben) und Futterzaehler >= 3. Mit Hub exklusiv ueber pmount/pride, sonst lokal.
func _ride_request(i: int) -> void:
	if player.gliding or player.riding >= 0 or player.riding_pony >= 0:
		return
	var why := ponies.mount_block(i)   # T169: reitbar (5 Gaben einmal) und Zaehler >= 3
	if why != "":
		_toast(why)
		return
	if ponies.hub_mode:
		hub.send({"t": "pmount", "i": i})   # die Bestaetigung (pride mit meiner id) startet den Ritt
	else:
		_start_ride(i)

func _dismount_request() -> void:
	if ponies.hub_mode:
		hub.send(ponies.dismount_msg(player.riding_pony))   # T509: mit Abstellort
	else:
		_end_ride()

## T227: die Hand ist nicht mehr gesperrt - sie packt im Sattel selbst alles ausser dem Bogen weg (HandTool.advance), Schild sperrt set_shield.
func _set_ride_blocks(on: bool) -> void:
	for n in [gathering, builder, pois, summit, windstone]:
		if n != null:
			n.blocked = on or player.ui_blocked

func _start_ride(i: int) -> void:
	builder.cancel_move()
	builder.active = false
	player.mount_pony(i)
	_set_ride_blocks(true)
	_toast("Aufgestiegen - A/D lenkt, W reitet, E steigt ab")

func _end_ride() -> void:
	if player.riding_pony < 0:
		return
	player.dismount_pony()
	_set_ride_blocks(false)
	_toast(player.dismount_note if player.dismount_note != "" else "Abgestiegen - das Pony bleibt hier")

## T509: Das Pony gehoert laut Hub nicht (mehr) mir: absteigen, wo ich stehe; seine Stellung bestimmt der Hub.
func _lose_ride() -> void:
	var i := player.riding_pony
	var p := ponies.list[i]
	var keep := [p["tx"], p["tz"], p["rider"], p["state"]]
	_end_ride()
	p["tx"] = keep[0]
	p["tz"] = keep[1]
	p["rider"] = keep[2]
	p["state"] = keep[3]
	_toast("Abgestiegen - das Pony ist beim Verbindungsabriss zurueckgeblieben")

## T156: Fund-Hinweise. Nur lokale Ereignisse des eigenen Spielers loesen sie aus (im Koop sieht man fremde Funde nicht).
func _setup_finds() -> void:
	finds = FindsBanner.new()
	add_child(finds)
	catch_banner = CatchBanner.new()   # T498: grosse Meldung "Fisch gefangen!"
	catch_banner.finds = finds
	add_child(catch_banner)
	quest.completed.connect(func(): finds.announce("quest:tutorial", "Erste Schritte geschafft"))   # T468: Abschluss, egal welcher Schritt zuletzt kam
	pois.looted.connect(func(_id, fund, _pos):
		if Funde.find(fund).get("heart", false):   # T159: Bernsteinherz -> viertes Herz, sofort aufgefuellt
			_apply_hearts()
			finds.announce("fund:%s" % fund, "Bernsteinherz gefunden - ein viertes Herz")
			return
		finds.announce("fund:%s" % fund, "%s gefunden" % Funde.name_of(fund))
		if fund == &"verwitterte_karte" and not karte_alles:   # T415: einmal, danach nie wieder
			karte_alles = true
			_toast("Verwitterte Karte - Heimatinsel vollstaendig verzeichnet")
		var st := int(Funde.find(fund).get("stage", 0))
		if st > 0:
			finds.announce("stage:%d" % st, "Neue Stufe: %s" % Funde.name_of(fund)))
	pois.discovered.connect(func(id):
		var s := pois._site(id)
		if not s.is_empty() and Places.FOUND.has(s.get("kind", &"")):   # T403: jede neue Ortsart mit eigenem Text (Vorraete zaehlen, solange sie da sind)
			if pois.goods_available(id):
				finds.announce("ruine:%s" % id, Places.FOUND[s["kind"]])
		elif not s.is_empty() and s.get("fund", &"") != &"" and not pois.is_looted(id):
			finds.announce("ruine:%s" % id, "Ein Felsplateau - hier liegt etwas" if s.get("kind", &"") == &"plateau" else "Eine Ruine - hier liegt etwas"))   # T159

## Je halbe Sekunde: Gipfel erreicht, Werkbank (Stufe 1). Gipfelliste einmal berechnet.
func _poll_finds(delta: float) -> void:
	_finds_t += delta
	if _finds_t < 0.5 or finds == null or player == null:
		return
	_finds_t = 0.0
	if caves != null and is_instance_valid(caves) and player.camera != null and not finds.seen.has("cave:home") and caves.looks_into_home(player.camera):
		finds.announce("cave:home", "Dunkel da drin - ohne Fackel siehst du nichts")   # T472
	if segments != null:   # T322: Aufgabe beim ersten Betreten der Insel
		island_quests.enter(segments.cur_key(), segments.island_type(segments.cur))
	if builder != null and Unlocks.workbench_near(builder.unlock_ctx()):
		finds.announce("stage:1", "Neue Stufe: Werkbank")
	if _finds_summits.is_empty():
		_finds_summits = terrain.summits(Vegetation.TREE_MAX_H + 10.0, 150.0, 12)
		if _finds_summits.is_empty():
			_finds_summits = [{}]
	for s in _finds_summits:
		if s.is_empty():
			continue
		var sp: Vector3 = s["pos"] if s.has("pos") else Vector3(s.get("x", 0.0), 0.0, s.get("z", 0.0))
		var sh: float = s.get("h", sp.y)
		if Vector2(player.position.x - sp.x, player.position.z - sp.z).length() <= 14.0 and player.position.y >= sh - 5.0:
			finds.announce("gipfel:%d_%d" % [int(sp.x), int(sp.z)], "Gipfel erreicht: %d m" % int(sh))

## T159: hat der Spieler das Bernsteinherz (Spielstand), hat er vier Herzen.
func _apply_heart_fund() -> void:
	if island_quests.heart or pois.funde.keys().any(func(f): return Funde.find(f).get("heart", false)):
		_apply_hearts()

## Grundausstattung + Bernsteinherz + Aufgaben-Herz (T322).
func _apply_hearts() -> void:
	var amber := 1 if pois.funde.keys().any(func(f): return Funde.find(f).get("heart", false)) else 0
	vitals.set_max_hearts(Vitals.MAX_HEARTS + amber + (1 if island_quests.heart else 0))

## T322: Ereignis fuer die Aufgabe der Insel; bei Abschluss Belohnung ausgeben.
func quest_event(ev: Dictionary) -> void:
	var q := island_quests.notify(ev)
	if q.is_empty():
		return
	var had := island_quests.heart
	var got := island_quests.grant(q, hand, inventory)
	if island_quests.heart and not had:
		_apply_hearts()
	var text := "Inselaufgabe erledigt: %s - %s" % [q["title"], got]
	finds.notify(text)
	_toast(text)

func _on_island_offer(q: Dictionary) -> void:
	if finds != null:
		finds.notify("Neue Inselaufgabe: %s - Belohnung: %s" % [q["title"], IslandQuests.reward_text(q)])

## T322: erlegte Art fuer die Aufgabe (das Alphatier zaehlt zum Rudel der Frostwoelfe).
func _quest_kill(i: int) -> void:
	if i >= 0 and i < creatures.list.size():
		var k := Creatures.kind_of(creatures.list[i])
		quest_event({"on": &"kill", "kind": &"frostwolf" if k == &"alpha" else k})

## Ohne Hub zaehlt der eigene toedliche Treffer; mit Hub die Todesmeldung (chit, je Beteiligtem).
func _quest_local_hit(i: int, killed: bool, _pos: Vector3) -> void:
	if killed and not creatures.hub_mode:
		_quest_kill(i)

## T151: Waechter der Ruinen, deren Fundstueck schon genommen ist, sind wach; beim Nehmen erwachen sie (lokal und, mit Hub, fuer alle).
func _wake_looted_guards() -> void:
	_wake_guards_now()
	pois.looted.connect(func(id, _fund, _pos):
		if creatures.wake_site(id) and hub != null:
			hub.send({"t": "guard_wake", "site": str(id)}))

func _wake_guards_now() -> void:
	for sid in creatures.guard_groups.keys():
		if pois.is_looted(sid):
			creatures.wake_site(sid)

func _setup_summit() -> void:
	summit = SummitSecret.new()
	summit.name = "SummitSecret"
	add_child(summit)
	summit.setup(terrain, inventory, player)
	windstone = SummitSecret.new()   # T139
	windstone.name = "Windstone"
	add_child(windstone)
	windstone.setup(terrain, inventory, player, &"windstone")
	windstone.picked.connect(func():
		_toast("Ein Windstein. Oben rechts zeigt er Windrichtung und Staerke.")
		finds.announce("windstein", "Windstein gefunden"))
	wind_gauge = WindGauge.new()
	wind_gauge.inventory = inventory
	wind_gauge.weather = weather
	wind_gauge.player = player
	_hud_layer.add_child(wind_gauge)
	wind_gauge.position = Vector2(get_viewport().get_visible_rect().size.x - 86.0, 52.0)
	scope = Scope.new()
	scope.name = "Scope"
	scope.player = player
	scope.inventory = inventory
	scope.builder = builder
	scope.gathering = gathering
	scope.hand = hand
	scope.pois = pois
	scope.secret = summit
	scope.secret2 = windstone
	add_child(scope)
	scope.setup(_hud_layer)
	waystone = Waystone.new()   # T187: Heimkehr-Stein (Splitter, Binden, Heimsprung)
	waystone.player = player
	waystone.builder = builder
	waystone.inventory = inventory
	waystone.segments = segments
	waystone.creatures = creatures
	waystone.online = func() -> bool: return hub != null and hub.online
	waystone.notice.connect(_toast)
	waystone.before_jump = end_travel   # T506
	add_child(waystone)
	water_skin = WaterSkin.new()   # T191: Wasser als Material (Schlauch, Schoepfen, Verarbeiten), kein Durst
	water_skin.player = player
	water_skin.terrain = terrain
	water_skin.builder = builder
	water_skin.inventory = inventory
	water_skin.vitals = vitals
	water_skin.weather = weather   # T210: Zisterne sammelt Regen
	water_skin.notice.connect(_toast)
	satiety = Satiety.new()   # T384
	if pending_save.has("satt"):
		satiety.restore(pending_save["satt"])
	add_child(satiety)
	water_skin.satiety = satiety
	player.stamina = Stamina.new()   # T400: nicht im Spielstand, jeder Start ist voll
	player.stamina.satiety = satiety
	player.stamina.vitals = vitals   # T542
	player.stamina.exhausted.connect(func(): _toast("Ausser Atem"))
	frost = Frost.new()   # T401: Kaeltegrenze
	frost.player = player
	frost.vitals = vitals
	frost.weather = weather
	frost.tod = time_of_day
	frost.builder = builder
	frost.satiety = satiety
	frost.clothing = clothing
	frost.bite_started.connect(func(): _toast("Beissende Kaelte - alle %d s ein Viertel Herz" % int(Frost.BITE_S)))
	cold_flash = ColdFlash.new()   # T410: blauer Rand-Flash
	add_child(cold_flash)
	frost.flash_due.connect(cold_flash.fire)
	add_child(frost)
	water_skin.bread_eaten.connect(func():
		if hub != null and hub.online:
			hub.send({"t": "meal", "food": "bread"}))
	add_child(water_skin)
	cooking = Cooking.new()   # T352: Eintopf nur am Feuer, 8 s, Abbruch gibt Zutaten zurueck
	cooking.player = player
	cooking.builder = builder
	cooking.inventory = inventory
	cooking.vitals = vitals
	cooking.weather = weather
	cooking.water_skin = water_skin
	cooking.meal_done.connect(func(out: StringName): quest_event({"on": &"craft", "recipe": out if out == Cooking.SMOKED else (&"herb_stew" if out != &"" else &"stew")}))   # T322; T553: Räucherfisch ist kein Eintopf
	water_skin.cooking = cooking
	ui.cooking = cooking   # T373
	add_child(cooking)
	farm = Farm.new()   # T383: Feld, Muehle, Backofen
	farm.builder = builder
	farm.inventory = inventory
	farm.player = player
	farm.hand = hand   # T239
	farm.weather = weather
	farm.tod = time_of_day
	farm.notice.connect(_toast)
	Farm.river_distance = _river_distance   # T461: die Wassermuehle fragt die echten Fluesse (T380)
	builder.piece_taken.connect(farm.on_taken)
	gathering.harvested.connect(_seed_drop)
	add_child(farm)
	summit.picked.connect(func():
		_toast("Ein Fernrohr! Taste R haelt es vors Auge.")
		finds.announce("fernrohr", "Fernrohr gefunden"))
	glider = Glider.new()   # T140
	glider.name = "Glider"
	glider.player = player
	glider.inventory = inventory
	glider.weather = weather
	glider.terrain = terrain
	glider.pois = pois
	add_child(glider)
	glider.setup(_hud_layer)
	glider.notice.connect(_toast)
	glider.crashed.connect(func(): vitals.damage(Vitals.QUARTERS))   # T218: Absturz mit dem Drachen kostet 1 Herz (vorher Ohnmacht), Flash ueber hit_taken
	builder.carry_spot = glider.build_spot   # T226: gebauter Drachen liegt sichtbar vor dem Spieler
	builder.carry_built.connect(func(_id, pos, yaw): glider.place_built(pos, yaw))
	ui.waystone = waystone   # T187: Heimkehr im Gepaeck
	ui.water_skin = water_skin   # T191: Wasserschlauch, Eintopf, Verarbeiten
	ui.add_satiety(satiety)      # T384
	ui.add_stamina(player.stamina)   # T400
	ui.add_frost(frost)              # T401
	ui.glider = glider   # T173: Gepaeck im Tab-Menue   # Absturz kostet 1 Herz (T218), der Drachen bleibt an der Stelle, kein Materialverlust
	pony_interact = PonyInteract.new()   # T131: Fuettern (nach dem Glider angelegt: bekommt E zuerst)
	pony_interact.name = "PonyInteract"
	pony_interact.ponies = ponies
	pony_interact.player = player
	pony_interact.inventory = inventory
	add_child(pony_interact)
	pony_interact.setup(_hud_layer)
	pony_interact.notice.connect(_toast)
	pony_interact.mount_requested.connect(_ride_request)   # T132
	pony_interact.dismount_requested.connect(_dismount_request)
	player.ponies = ponies
	interact = Interact.new()   # T171: ein Vermittler fuer E / Shift+E (kleinster Winkel zum Fadenkreuz gewinnt, ein Hinweis, kein Doppel-Effekt)
	interact.player = player
	interact.camera = player.camera
	add_child(interact)
	interact.setup(_hud_layer)
	seat = Seat.new()   # T203: auf dem Stuhl sitzen
	seat.name = "Seat"
	seat.player = player
	seat.builder = builder
	seat.notice.connect(_toast)
	add_child(seat)
	for f in [seat.offers, pony_interact.offers, boats.offers, glider.offers, loot.offers, pois.offers, summit.offers, windstone.offers, waystone.offers, water_skin.offers, cooking.offers, farm.offers, _aim_offers, _stone_offers]:
		interact.add_provider(f)
	interact.add_provider(func(): return wildgrain.offers() if wildgrain != null else [])   # T407
	interact.add_provider(func(): return herbs.offers() if herbs != null else [])   # T321
	interact.add_provider(func(): return villagers.offers() if villagers != null else [])   # T324
	interact.add_provider(func(): return cat.offers() if cat != null else [])   # T480
	interact.add_provider(func(): return dog.offers() if dog != null else [])   # T483
	_make_mail()   # T485
	interact.add_provider(func(): return mail.offers())
	interact.add_provider(func(): return donkey.offers() if donkey != null else [])   # T486
	interact.add_provider(func(): return isle_goods.offers() if isle_goods != null else [])   # T320
	interact.add_provider(func(): return ore.offers() if ore != null else [])   # T418 Teil B
	interact.add_provider(func(): return landmarks.offers() if landmarks != null else [])   # T323
	interact.add_provider(func(): return camp.offers() if camp != null else [])   # T368
	interact.add_provider(func(): return signals.offers() if signals != null else [])   # T552
	interact.add_provider(func(): return sleds.offers() if sleds != null else [])   # T456
	interact.add_provider(func(): return livestock.offers() if livestock != null else [])   # T419
	interact.add_info(_tool_hint)   # T444
	interact.add_info(water_skin.sea_hint)   # T370: am Meer sagen, warum es hier kein Wasser gibt
	for n in [pony_interact, boats, glider, loot, pois, summit, windstone, waystone, water_skin, gathering, builder, sleds]:
		n.mediated = true   # ihre eigene E-Behandlung schweigt, E vergibt nur noch der Vermittler

## T171: Angebote unter dem Fadenkreuz (Blickstrahl wie bisher, Aim.resolve): Ernten, Bienenkorb, Tuer, Bett.
## T447: Torso-Akzent des eigenen Koerpers in der Spielerfarbe aus dem Register (nur wenn sie sich aendert).
func _sync_ego_color(players: Array) -> void:
	if player == null or player.ego_body == null or hub == null:
		return
	for p in players:
		if int(p.get("id", -1)) == hub.my_id and Color.html_is_valid(str(p.get("color", ""))):
			var col := Color.html(str(p["color"]))
			if player.ego_body.figure.color != col:
				player.ego_body.set_color(col)
				_dress_sleeve()

## T463: Aermel an der Hand in der Farbe des Mantels, sonst des Hemdes.
func _dress_sleeve() -> void:
	if hand == null:
		return
	var col: Color = HandTool.CLOTH_COL
	if player != null and player.ego_body != null:
		col = player.ego_body.figure.color
	if clothing != null and clothing.is_worn(&"wool_coat"):
		col = Clothing.PIECES[&"wool_coat"]["color"]
	hand.set_cloth(col)

func _aim_offers() -> Array:
	if player.gliding or player.riding >= 0 or player.riding_pony >= 0 or player.camera == null:
		return []
	var cam: Camera3D = player.camera
	var o := cam.global_position
	var d := -cam.global_transform.basis.z
	var tgt := Aim.resolve(o, d, gathering, builder)
	var id: int = tgt["id"]
	var near := []   # wie bisher im Spiel (der Baumodus hat keine Kamera): Bienenkorb und Tuer auch nach Naehe, dann mit der Blickfeld-Regel des Vermittlers
	if not builder.blocked:
		var hv := builder.nearest_hive(player.global_position)
		if hv >= 0 and (builder.hive_stock(hv) >= 1 or builder.hive_honey(hv) >= 1) and not (tgt["kind"] == &"hive" and id == hv):
			near.append({"text": "Bienenkorb leeren", "key": &"e", "pos": builder.piece_by_uid(hv)["pos"], "reach": Builder.HIVE_REACH, "target": "hive%d" % hv,
				"act": func(): builder.notice.emit("+%d Wachs" % builder.collect_hive(hv))})
		var dr := builder.nearest_door(player.global_position)
		if dr >= 0 and not (tgt["kind"] == &"door" and id == dr):
			near.append({"text": builder.leaf_label(dr), "key": &"e", "pos": builder.piece_by_uid(dr)["pos"], "reach": Builder.DOOR_REACH, "target": "door%d" % dr,
				"act": func(): builder.press_door(dr, player.global_position)})
	var p := o + d * minf(float(tgt["t"]), Aim.REACH)
	match tgt["kind"]:
		&"harvest":
			if gathering.blocked:
				return []
			var kind: StringName = gathering.kinds[id]
			if gathering.hand != null and not gathering.hand.can_harvest(kind):
				return near   # T444: falsches Werkzeug - kein Angebot, der Hinweis kommt aus _tool_hint (Register)
			return near + [{"text": "Ernten (%s)" % GameUi.MAT_NAMES.get(kind, str(kind)), "key": &"e", "pos": p, "reach": Aim.REACH + 0.5, "target": "harvest%d" % id,
				"act": func(): (gathering.begin_work(id) if gathering.timed and gathering.hand != null else gathering.harvest_id(id))}]
		&"hive":
			if builder.blocked:
				return []
			return near + [{"text": "Bienenkorb leeren", "key": &"e", "pos": p, "reach": Aim.REACH + 0.5, "target": "hive%d" % id, "act": func(): builder.notice.emit("+%d Wachs" % builder.collect_hive(id))}]
		&"door":
			if builder.blocked:
				return []
			return near + [{"text": builder.leaf_label(id), "key": &"e", "pos": p, "reach": Aim.REACH + 0.5, "target": "door%d" % id, "act": func(): builder.press_door(id, player.global_position)}]
		&"bed":
			if builder.blocked:
				return []
			return near + [{"text": "Schlafen", "key": &"e", "pos": p, "reach": Aim.REACH + 0.5, "target": "bed%d" % id, "act": func(): builder.sleep_in(id)}]
	return near

## T444: Hinweis, wenn unter dem Kreuz ein Erntepunkt liegt, aber das Werkzeug in der Hand nicht passt (Axt am Stein, Spitzhacke am Baum/an Faser). Register-Info (T370).
func _tool_hint() -> String:
	if player == null or player.camera == null or gathering == null or gathering.hand == null or gathering.blocked:
		return ""
	var cam: Camera3D = player.camera
	var tgt := Aim.resolve(cam.global_position, -cam.global_transform.basis.z, gathering, builder)
	if tgt["kind"] != &"harvest" or float(tgt["t"]) > Aim.REACH + 0.5:
		return ""
	return gathering.hand.wrong_tool_hint(gathering.kinds[int(tgt["id"])])

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)
	_hud_layer = layer
	_fade = ColorRect.new()   # T60: Blende bei Ohnmacht (unter der UI, ueber der Welt)
	_fade.name = "FaintFade"
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	ui = GameUi.new()
	ui.name = "GameUi"
	layer.add_child(ui)
	ui.hand = hand
	ui.clothing = clothing   # T411
	ui.vitals = vitals
	ui.setup(inventory, builder, player, gathering)
	compass = Compass.new()   # T71/T240: Kompassband immer, Karte nur mit der Verwitterten Karte
	compass.name = "Compass"
	layer.add_child(compass)
	map_view = MapView.new()
	layer.add_child(map_view)
	map_view.map = explore_map
	map_view.field = terrain
	map_view.ruins = ruins
	map_view.pois = pois
	map_view.builder = builder
	map_view.segments = segments   # T174 Etappe 3: Nachbar-Umrisse in der Uebersicht
	map_view.player = player
	minimap = Minimap.new()   # T172: Minimap am HUD (um den Spieler, 180 m Radius)
	layer.add_child(minimap)
	var fps_meter := FpsMeter.new()   # T476: FPS und Bildzeit (F4)
	fps_meter.covered = overlay_open
	layer.add_child(fps_meter)
	minimap.map = explore_map
	minimap.field = terrain
	minimap.segments = segments   # T185
	minimap.player = player
	minimap.ruins = ruins
	map_view.marks = map_marks   # T367
	minimap.marks = map_marks
	mark_dialog = MarkDialog.new()
	mark_dialog.world = self
	add_child(mark_dialog)
	mark_dialog.saved.connect(_on_mark_saved)
	map_view.mark_edit.connect(func(i: int):
		var m: Dictionary = map_marks.list[i]
		mark_dialog.open(i, int(m["sym"]), str(m["name"])))
	minimap.pois = pois
	map_view.villagers = villagers   # T324
	minimap.villagers = villagers
	minimap.builder = builder
	minimap.position = Vector2(get_viewport().get_visible_rect().size.x - Minimap.SIZE - 24.0, 140.0)
	minimap.visible = false
	var watch := OverlayWatch.new()   # T473
	watch.name = "OverlayWatch"
	watch.world = self
	add_child(watch)
	crosshair = Crosshair.new()   # T54: Fadenkreuz, Kind der HUD-Ebene (Foto blendet es aus)
	layer.add_child(crosshair)
	crosshair.setup(ui, builder, gathering, player)
	builder.notice.connect(func(t): ui.flash(t))
	boats = Boats.new()   # T74
	add_child(boats)
	boats.setup(terrain)
	boats.player = player
	boats.segments = segments   # T229: Autopilot-Ziele
	landmarks = Landmarks.new()   # T323
	landmarks.world = self
	add_child(landmarks)
	landmarks.notice.connect(_toast)
	camp = NightCamp.new()   # T368
	camp.world = self
	add_child(camp)
	camp.notice.connect(_toast)
	signals = SmokeSignal.new()   # T552
	signals.world = self
	add_child(signals)
	signals.notice.connect(_toast)
	signals.lit.connect(func(e: Dictionary):
		if hub != null and hub.online:
			var sp: Vector3 = e["pos"]
			hub.send({"t": "smoke", "seg": [e["seg"].x, e["seg"].y], "x": sp.x, "y": sp.y, "z": sp.z, "s": e["left"]}))
	map_view.signals = signals
	minimap.signals = signals
	boats.beacons = landmarks.beacons
	if hub != null:
		landmarks.hub_lights = _hub_welcome.get("lights", [])
	boats.vitals = vitals       # T376: Kurs halten schaltet bei Schaden und Gegnern ab
	boats.creatures = creatures
	time_lapse = TimeLapse.new()   # T230: Zeitraffer 3x auf offener See (allein)
	add_child(time_lapse)
	time_lapse.setup(self, layer)
	boats.setup_hud(layer)   # T376
	player.boats = boats
	builder.boats = boats
	boats.notice.connect(func(t): ui.flash(t))
	ui.boats = boats   # T105: Gepaeck im Tab-Menue
	sleds = Sleds.new()   # T456
	sleds.name = "Sleds"
	sleds.boats = boats
	sleds.player = player
	sleds.terrain = terrain
	sleds.weather = weather
	sleds.inventory = inventory
	add_child(sleds)
	player.sleds = sleds
	sleds.notice.connect(_toast)
	ui.sleds = sleds
	boats.stroke.connect(feedback.on_stroke)   # T90
	builder.vehicle_placed.connect(func(id, uid, pos, rot):
		if id == &"raft":
			boats.rafts[uid] = true   # T320
		boats.add(uid, pos, rot * PI * 0.5))
	builder.slept.connect(func(_uid):
		skip_to_morning()   # T70: Schlafen legt die Zeit auf den Morgen vor; T508: im Koop als Vorsprung vor der Hub-Uhr
		var slept_in := builder.piece_by_uid(_uid)
		if not slept_in.is_empty() and Recipes.find(slept_in["id"]).get("heals", false):
			vitals.restore()   # T76: Pilzbett fuellt die Herzen auf
		_toast("Gut geschlafen - Bett als Aufwachpunkt gemerkt"))
	gathering.inventory_full.connect(func(k): ui.flash("Inventar voll (%d) - %s: Lagerkiste bauen" % [inventory.capacity_for(k), GameUi.MAT_NAMES.get(k, str(k))]))
	ui.quest = quest
	ui.island_quests = island_quests
	ui.pois = pois
	debug_panel = DebugPanel.new()
	debug_panel.name = "DebugPanel"
	add_child(debug_panel)   # T50: eigene Ebene, F3
	debug_panel.player = player
	debug_panel.gathering = gathering
	debug_panel.builder = builder
	debug_panel.pois = pois
	debug_panel.setup(time_of_day, weather, ui)
	crosshair.debug_panel = debug_panel

## T66: Bodenplatten an den Gelaende-Shader geben (hoechstens CLIP_MAX = 128; weitere bleiben ohne Ausblendung).
const CLIP_MAX := 128

## T538: So weit ragt das Gelaende hoechstens ueber die Platte (5 x 5 Punkte; negativ: liegt darunter).
func _over_plate(c: Dictionary) -> float:
	var r: Rect2 = c["rect"]
	var h := -INF
	for i in 25:
		h = maxf(h, terrain.height_at(lerpf(r.position.x, r.end.x, (i % 5) / 4.0), lerpf(r.position.y, r.end.y, (i / 5) / 4.0)))
	return h - float(c["top"])

func _apply_terrain_clip() -> void:
	var cl := builder.floor_clips()
	if cl.size() > CLIP_MAX:   # T538: zuerst die Platten, ueber denen wirklich Gelaende liegt
		for c in cl:
			c["over"] = _over_plate(c)
		cl.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["over"] > b["over"])
	var n := mini(cl.size(), CLIP_MAX)
	var rects := PackedVector4Array()
	var tops := PackedFloat32Array()
	rects.resize(CLIP_MAX)
	tops.resize(CLIP_MAX)
	for i in n:
		var r: Rect2 = cl[i]["rect"]
		rects[i] = Vector4(r.position.x, r.position.y, r.end.x, r.end.y)
		tops[i] = cl[i]["top"]
	var m := terrain.terrain_material
	m.set_shader_parameter("clip_rect", rects)
	m.set_shader_parameter("clip_top", tops)
	var bounds := Rect2()
	for i in n:
		var r: Rect2 = cl[i]["rect"]
		bounds = r if i == 0 else bounds.merge(r)
	m.set_shader_parameter("clip_bounds", Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y))
	m.set_shader_parameter("clip_count", n)

var objects := WorldObjects.new()   ## T421: Weltobjekt-Register (spiegelt Ruinen, Orte, Fundstellen, Module, Kreaturen)

func _process(delta: float) -> void:
	_poll_finds(delta)   # T156
	objects.poll(self, delta)   # T421: alle 0,5 s Signatur pruefen, nur bei Aenderung neu spiegeln
	_inflow_t -= delta
	if _inflow_t <= 0.0 and lakes_node != null:   # T365
		_inflow_t = 0.5
		var inflows := lakes_node.get_node_or_null(Waterfalls.NODE_NAME)
		if inflows != null and inflows.visible:
			Waterfalls.refresh(inflows, terrain, vegetation, builder)
	if _fade != null:
		_fade_t = maxf(_fade_t - delta, 0.0)
		_fade.color.a = clampf(_fade_t / 1.2, 0.0, 1.0)   # Ohnmacht: schwarz, blendet in 1,2 s auf
	if builder != null and time_of_day != null:
		builder.set_daylight(time_of_day.daylight())
		if hand != null:
			hand.set_daylight(0.0 if caves != null and caves.inside else time_of_day.daylight())   # T418: im Gang ist es immer dunkel, Fackel und Laterne brennen
		if ore != null:
			ore.hub_mode = creatures != null and creatures.hub_mode   # T418 Teil B: im Koop zaehlt der Hub
		if livestock != null and is_instance_valid(livestock):
			livestock.hub_mode = creatures != null and creatures.hub_mode   # T419: im Koop fuehrt der Hub die Tiere
		if creatures != null:
			creatures.night = 1.0 - smoothstep(0.05, 0.55, time_of_day.daylight())
		if pois != null:
			pois.tod = time_of_day   # T403: Nachwachsen nach Spieltagen, Signalfeuer im Dunkeln
			pois.dark = 1.0 - smoothstep(0.05, 0.55, time_of_day.daylight())
		builder.tick_hives(time_of_day.hours_per_second * delta, Seasons.wax_factor(Seasons.season_day(time_of_day.total_hours())), Seasons.available(&"honey", Seasons.season_day(time_of_day.total_hours())))   # Wachs waechst mit der Spielzeit, im Sommer auch Honig (T76)
		gathering.season_day = Seasons.season_day(time_of_day.total_hours())   # T76: saisonale Rohstoffe
		if wildgrain != null:
			wildgrain.tod = time_of_day
			wildgrain.season_day = gathering.season_day   # T407
		if herbs != null:
			herbs.tod = time_of_day
			herbs.season_day = gathering.season_day   # T321
		if vitals != null and player != null:
			vitals.sitting = player.sitting_on >= 0   # T321: Thymian
		if isle_goods != null:
			isle_goods.tod = time_of_day   # T320
		CraftHints.season_day = gathering.season_day   # T386: Hinweise nennen die laufende Jahreszeit
	if player != null and explore_map != null:
		explore_map.reveal(player.global_position.x, player.global_position.z)   # T71: Weg aufdecken
		if karte_alles and not explore_map.all_known and segments != null and segments.cur_key() == "0_0":
			explore_map.reveal_all()   # T415: Verwitterte Karte - ganze Heimatinsel (auch nach Segmentwechsel/Laden)
		if compass != null:   # Guard: ohne HUD (Aufbau unvollstaendig, Pruefskripte) nicht jedes Bild einen Fehler werfen
			compass.set_state(player.yaw, true)   # T240: Kompassband ab dem ersten Bild, der Fund schaltet nur noch die Karte (M, Minikarte) frei
			if minimap != null:
				minimap.visible = has_map() and PlayerSettings.get_bool("minimap") and not overlay_open()   # T172/T440/T473
		player.can_climb = hand != null and hand.owned.has(&"climbing")   # T78
	if hand != null and player != null:   # T149: Schildzustand an die Kreaturen (lokal) und den Hub (pos "sh")
		creatures.shield_up = hand.shield_up
		creatures.shield_half = player.shield_half   # T239
		creatures.fire_shield = hand.mod(&"fire_shield")   # T325
		creatures.frost_cover = hand.mod(&"frost_cover")
		creatures.ember_blade = hand.mod(&"ember_blade") and hand.current == &"axe"
		creatures.raining = weather != null and weather.rain > Creatures.EM_RAIN_MIN   # T334
		creatures.player_yaw = player.yaw
	if hub != null and hub.online and player != null:
		_pos_t += delta
		if _pos_t >= 0.1:   # T110: Position 10 Hz
			_pos_t = 0.0
			var st := "sled" if player.sledding >= 0 else "sit" if player.sitting_on >= 0 else ("ride" if player.riding_pony >= 0 else "glide" if player.gliding else ("boat" if player.riding >= 0 else ("swim" if player.swimming else ("climb" if player.climbing else "walk"))))   # T203: sit
			hub.send({"t": "pos", "seg": [segments.cur.x, segments.cur.y] if segments != null else [0, 0], "x": player.position.x, "y": player.position.y, "z": player.position.z, "yaw": player.yaw, "pitch": player.pitch, "st": st, "lr": Creatures.LIGHT_R if hand != null and hand.light_energy() > 0.05 else 0.0, "sh": hand != null and hand.shield_up, "sl": hand.level(&"shield") if hand != null else 0, "sp": hand != null and hand.mod(&"armor_plating"), "fs": hand != null and hand.mod(&"fire_shield"), "dw": creatures.player_deep(player.position), "wr": clothing.wear_code() if clothing != null else "", "al": snappedf(maxf(player.position.y - terrain.height_at(player.position.x, player.position.z), 0.0), 0.1), "rf": creatures.player_roofed(player.position), "wd": snappedf(creatures.wet_depth(player.position), 0.01), "rn": weather != null and weather.rain > Creatures.EM_RAIN_MIN})   # T333: Hoehe ueber Grund, unter Dach   # T153: dw = im tiefen Wasser (Spur des Wolfs)
	if terrain != null and weather != null and lakes_node != null:
		var frozen := Seasons.lakes_frozen(weather.season_day)   # T175: Seen frieren an Jahrestag 10,5 zu, tauen bei 12,0
		if frozen != terrain.lakes_frozen or _ice_on != lakes_node:
			apply_ice(frozen)
	if player != null and segments != null and builder != null:
		if player.riding < 0 and not player.gliding and not player.swimming and terrain.height_at(player.position.x, player.position.z) > terrain.water_level + 0.2 \
				and player.position.y <= terrain.height_at(player.position.x, player.position.z) + 0.6:
			segments.visited[segments.cur_key()] = true   # T229: auf dem Land dieses Archipels gestanden - Ziel fuer den Boot-Autopiloten
		var tp := Time.get_ticks_usec()
		_stage_step()   # T557
		var sw := segments.poll(Vector2(player.position.x, player.position.z))   # T174: Silhouetten, Vorbau, echte Kueste; jenseits der Mitte + 400 m wechseln
		seg_poll_ms = (Time.get_ticks_usec() - tp) / 1000.0
		if sw:
			pass
		elif segments.blocked_reason != "":
			_seg_note_t -= delta
			if _seg_note_t <= 0.0:
				_seg_note_t = 10.0
				_toast(segments.blocked_reason)
	if player != null:
		_autosave_t += delta
		if _autosave_t >= AUTOSAVE_S:
			save_game(false)

## T476: Diagnose fuer die Abschalt-Probe (NetStats): die einzelnen Posten von _process bei einem langen Bild (delta 0,5 s) getrennt messen.
## Gibt {Posten: ms} zurueck, dazu "sig_geaendert" (Signatur des Welt-Registers weicht vom gemerkten Stand ab: dann laeuft sync) und "kreaturen" (Listenlaenge).
## Ruft die Posten wirklich auf (Spielzustand schreitet um 0,5 s fort); nur fuer die Diagnose.
func net_probe_parts(dt := 0.5) -> Dictionary:
	var out := {}
	var t := Time.get_ticks_usec()
	_poll_finds(dt)
	out["finds"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	var sig_now := objects.signature(self)
	out["objekte_signatur"] = (Time.get_ticks_usec() - t) / 1000.0
	out["sig_geaendert"] = sig_now != objects._sig
	t = Time.get_ticks_usec()
	if sig_now != objects._sig:
		objects.sync(self)
	out["objekte_sync"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	objects.tick(0.5)
	out["objekte_tick"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	if lakes_node != null:
		var inflows := lakes_node.get_node_or_null(Waterfalls.NODE_NAME)
		if inflows != null and inflows.visible:
			Waterfalls.refresh(inflows, terrain, vegetation, builder)
	out["zufluesse"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	if builder != null and time_of_day != null:
		builder.tick_hives(time_of_day.hours_per_second * dt, Seasons.wax_factor(Seasons.season_day(time_of_day.total_hours())), Seasons.available(&"honey", Seasons.season_day(time_of_day.total_hours())))
	out["bienenstoecke"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	if player != null and explore_map != null:
		explore_map.reveal(player.global_position.x, player.global_position.z)
	out["karte_aufdecken"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	if player != null and segments != null and builder != null:
		segments.poll(Vector2(player.position.x, player.position.z))
	out["segmente"] = (Time.get_ticks_usec() - t) / 1000.0
	# Positions-Versand (nur im Hub): die Posten des pos-Dictionaries einzeln. Die Schleife in _process feuert bei delta >= 0,1 s in jedem Bild.
	if player != null and creatures != null:
		t = Time.get_ticks_usec()
		creatures.player_roofed(player.position)
		out["pos_dach_strahl"] = (Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		creatures.player_deep(player.position)
		creatures.wet_depth(player.position)
		out["pos_wasser"] = (Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		if clothing != null:
			clothing.wear_code()
		if hand != null:
			hand.light_energy()
			hand.level(&"shield")
			hand.mod(&"armor_plating")
		out["pos_kleidung_hand"] = (Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		terrain.height_at(player.position.x, player.position.z)
		out["pos_gelaende"] = (Time.get_ticks_usec() - t) / 1000.0
		if builder != null:
			t = Time.get_ticks_usec()
			builder.raycast(player.position + Vector3(0, 1.7, 0), Vector3.UP)
			out["strahl_hoch_direkt"] = (Time.get_ticks_usec() - t) / 1000.0
			t = Time.get_ticks_usec()
			builder._piece_at_point(player.position + Vector3(0, 3.0, 0))
			out["ein_schritt_bauteile"] = (Time.get_ticks_usec() - t) / 1000.0
			out["bauteile"] = builder.pieces.size()
	out["kreaturen"] = creatures.list.size() if creatures != null else -1
	out["hub_online"] = hub != null and hub.online
	return out

## T506: Jede Fortbewegung beenden, bevor der Spieler versetzt wird (Ohnmacht, PvP-Niederlage, Heimstein). Boot, Schlitten, Pony und Drachen
## bleiben, wo sie sind; den neuen Ort setzt der Aufrufer danach.
func end_travel() -> void:
	if player.riding >= 0:
		player.riding = -1
		boats.auto = {}
		boats.course_off("Boot verlassen")
	if player.sledding >= 0:
		sleds.dismount()
	if player.riding_pony >= 0:
		if ponies.hub_mode:
			hub.send(ponies.dismount_msg(player.riding_pony))
		_end_ride()
	if player.gliding:
		glider.abandon()
	if player.sitting_on >= 0:
		player.stand_at(player.position)
	player.on_ladder = -1
	player.dive_t = -1.0
	player.swimming = false
	if fishing != null:
		fishing.cancel()
	if waystone != null:
		waystone.cancel_whirl()
	if caves != null and is_instance_valid(caves):
		caves.leave()

## T60: Ohnmacht: am Startpunkt aufwachen, Herzen voll, Inventar und Bauten bleiben unberuehrt.
func _on_faint() -> void:
	if pvp != null and pvp.claim_faint():
		return   # T477: Sturz durch einen Mitspieler - eigener Ablauf, Inventar bleibt
	var sp := terrain.find_spawn()
	var wp := builder.wake_point(Vector3(sp.x, 0.0, sp.y))   # T70: zuletzt benutztes Bett, sonst Startpunkt
	var at_bed := builder.spawn_bed >= 0 and not builder.piece_by_uid(builder.spawn_bed).is_empty()
	end_travel()   # T506
	player.place_at(wp.x, wp.z)
	if at_bed:
		player.position.y = wp.y
	vitals.restore()
	creatures.calm()
	_fade_t = 2.0
	_toast("Ohnmaechtig geworden - am Bett aufgewacht" if at_bed else "Ohnmaechtig geworden - am Startpunkt aufgewacht")

## T477: Aufwachen nach einem PvP-Sturz: am Startpunkt der Heimatinsel (nicht am Bett), egal in welchem Archipel der Kampf war.
func wake_home() -> void:
	end_travel()   # T506: vor dem Wechsel - sonst gilt das Boot als mitfahrend
	if segments != null and segments.cur != Vector2i.ZERO:
		segments.switch_to(Vector2i.ZERO)
	var sp := terrain.find_spawn()
	player.place_at(sp.x, sp.y)
	creatures.calm()
	_toast("Am Startpunkt aufgewacht - 3 s geschuetzt")

## T61: Hieb (Linksklick). Zuerst die Kreatur in Reichweite, sonst der Erntepunkt unter dem Kreuz (nur mit der Axt, ein Hieb).
func _on_strike(dmg: int) -> void:
	var o := player.camera.global_position
	var d := -player.camera.global_transform.basis.z
	if creatures.player_strike(o, d, dmg) < 0 and not (pvp != null and pvp.strike(o, d)) and ponies.player_strike(o, d, dmg) < 0:   # T130: Pony getroffen = Zutraulichkeit -0,50
		gathering.strike_harvest(o, d)

## T461: Abstand von `p` zum Rand des naechsten fliessenden Wassers in m (INF: kein Fluss in Reichweite, siehe Rivers.REACH).
func _river_distance(p: Vector3) -> float:
	if terrain == null or terrain.rivers == null:
		return INF
	return maxf(terrain.rivers.nearest(p.x, p.z).x - Rivers.WET_HALF, 0.0)

## T218: Sturz ab 10 m - Viertel abziehen (Flash ueber hit_taken wie beim Gegnertreffer), Hinweis mit der Hoehe.
## T383: ab Wissensstufe 1 faellt beim Ernten von Faser Saatgut mit ab.
func _seed_drop(_id: int, kind: StringName, amount: int, _pos: Vector3) -> void:
	if kind == &"fiber" and amount > 0 and knowledge != null and knowledge.level() >= 1:
		inventory.add(&"seed", 1)

func _on_fall_damage(q: int, h: float) -> void:
	if vitals.damage(q):
		_toast("Harter Sturz (%.0f m)" % h)

## T403: Vorraete eines neuen Ortes ins Gepaeck; Karte der Umgebung deckt 300 m auf, die Notiz erscheint als Meldung.
func _on_goods_taken(_id: StringName, goods: Array, pos: Vector3) -> void:
	var parts: Array[String] = []
	var notes: Array[String] = []
	for g: Dictionary in goods:
		if g.has("item"):
			var got := inventory.add(g["item"], int(g["n"]))
			parts.append("%d %s" % [got, GameUi.MAT_NAMES.get(g["item"], str(g["item"]))])
		elif g.has("reveal") and explore_map != null:
			explore_map.reveal(pos.x, pos.z, float(g["reveal"]))
			parts.append("Karte der Umgebung")
		elif g.has("note"):
			notes.append(str(g["note"]))
	feedback.on_harvest(-1, &"fund", 1, pos)
	_toast("Genommen: " + ", ".join(parts))
	for n in notes:
		_toast(n)

func _toast(msg: String, important := false) -> void:
	if ui != null:
		ui.flash(msg, important)

## Der Spielstand als Dictionary (wie ihn save_game schreibt; Pruefstaende laden ihn ueber pending_save).
func save_dict() -> Dictionary:
	var d := Savegame.capture(config, player, time_of_day, inventory, builder, gathering, pois, quest, weather, hand, explore_map, boats, ponies, clothing)
	if glider != null:
		glider.ground_save(d)   # T510: vor der Aufteilung auf die Inseln
	if segments != null:
		d = Savegame.add_segments(d, segments, pois.taken)   # T174 Etappe 3: Heimat oben, alle anderen Archipele unter "segments"
	d["announced"] = finds.to_list() if finds != null else []   # T156
	d["inselquests"] = island_quests.to_dict()   # T322
	d["marken"] = map_marks.to_dict()   # T367
	if waystone != null:
		d["waystone"] = waystone.to_dict()   # T187: Bindung und Abklingzeit
	if trade != null and is_instance_valid(trade) and not trade.escrow.is_empty():   # T507: das Pfand gehoert uns, bis der Hub den Tausch meldet
		var it := str(trade.escrow["item"])
		d["inventory"][it] = int(d["inventory"].get(it, 0)) + int(trade.escrow["n"])
	if cooking != null and not cooking.active.is_empty():   # T553: was auf dem Feuer liegt, ist beim Laden wieder im Gepaeck (Abbruch)
		for m: StringName in cooking.active["cost"]:
			d["inventory"][str(m)] = int(d["inventory"].get(str(m), 0)) + int(cooking.active["cost"][m])
	if vitals != null:
		d["heal"] = vitals.to_dict()   # T191: laufender Eintopf (Wasser, Leder, Lehm, Roestflachs, Eintopf stehen im Inventar)
	d["gegner_alt"] = gegner_alt   # T358
	if karte_alles:
		d["karte_alles"] = true   # T415 (fehlt = nicht benutzt: alte Spielstaende behalten ihren Stand)
	var kinds: Array = [&"place", &"creature"]   # T421/T433: Orte und verletzte/tote Kreaturen (Register); der alte Schluessel "orte" entfaellt
	if hub == null:
		kinds.append_array([&"tame_animal", &"ore"])   # T504: gezaehmte Tiere und Erzadern; im Koop fuehrt sie der Hub
	d["objekte"] = objects.to_save_kinds(kinds)
	d["wildkorn"] = wildgrain.state() if wildgrain != null else {}   # T407
	d["kraeuter"] = herbs.state() if herbs != null else {}   # T321
	d["bewohner"] = villagers.to_dict() if villagers != null else {}   # T324
	d["hund"] = dog.state() if dog != null and dog.present else _dog_saved   # T483
	d["esel"] = donkey.state() if donkey != null and donkey.present else _donkey_saved   # T486
	d["inselgut"] = isle_goods.state() if isle_goods != null else {}   # T320
	if knowledge != null:
		d["wissen"] = knowledge.to_list()   # T382
	if satiety != null:
		d["satt"] = satiety.to_dict()   # T384
	return d

## T358: Segmente mit der alten Gegnerdichte. Neue Welt: keine. Spielstand von vor T358 (ohne Feld): die Heimat und alle schon bekannten Archipele;
## nie besuchte bekommen die neue Dichte.
func _old_density_segments(d: Dictionary) -> Array:
	if d.is_empty():
		return []
	if d.get("gegner_alt") is Array:
		return d["gegner_alt"]
	var out := ["0_0"]
	var sg: Array = d.get("segment", [0, 0])
	for k in [Segments.key_of(Vector2i(int(sg[0]), int(sg[1])))] + (d.get("segments", {}) as Dictionary).keys():
		if not out.has(k):
			out.append(k)
	return out

## Speichert den Spielstand. Gibt true bei Erfolg zurueck. Mit Welt-Verbindung (T108) wird danach
## hochgeladen (ohne zu warten); `upload=false` (Autosave) verlaengert nur die Sperre.
func save_game(upload := true) -> bool:
	_autosave_t = 0.0
	if player == null:
		return false
	var d := save_dict()
	var ok := Savegame.write(d, _local_save_path())
	if hub != null and not builder.journal.is_empty():
		_journal_save()   # T507: das Abbild im Journal darf nie aelter sein als der Spielstand
	_toast("Gespeichert" if ok else "Speichern fehlgeschlagen")
	if link != null:
		WorldJoin.mark_dirty(link.base_url, link.welt, true, link.rev)   # T122: Basisrevision merken. T115: ungesichert, bis ein Upload geklappt hat (auch Autosave)
		if link.has_lease():
			if upload:
				_upload(d)
			else:
				_renew_lease()
	return ok

## T108: Lokaler Stand: mit Welt eigene Datei (der Einzelspieler-Stand bleibt unberuehrt).
func _local_save_path() -> String:
	if hub != null:
		return WorldJoin.cache_path("%s:%d" % [hub.host, hub.port], hub.welt)   # T110: Spielerstand (Inventar, Position) lokal; Module liefert der Hub
	if link == null:
		return solo_path if solo_path != "" else Savegame.PATH   # T350: eigene Datei je Einzelspieler-Welt
	return WorldJoin.cache_path(link.base_url, link.welt)

var link: WorldLink
var _join_note := ""
var _upload_on_start := false
var _up_busy := false
var _up_next := {}

func _upload(d: Dictionary) -> bool:
	if _up_busy:
		_up_next = d
		return false
	_up_busy = true
	var ok := false
	while true:
		var r: Dictionary = await link.upload(d)
		ok = r["ok"]
		if ok:
			_toast("Auf Server hochgeladen")
			WorldJoin.mark_dirty(link.base_url, link.welt, false)
		else:
			await _connection_lost(r)
			_up_next = {}
		if _up_next.is_empty():
			break
		d = _up_next
		_up_next = {}
	_up_busy = false
	return ok

## T116: 403 (keine Sperre), 409 (Stand veraltet), 410 (Sperre abgelaufen): die Verbindung zur Welt ist weg. Sperre freigeben (falls es noch
## geht), Token loeschen, lokal weiterspielen. Die Dirty-Marke bleibt, damit beim naechsten Verbinden nachgefragt wird.
func _connection_lost(r: Dictionary) -> void:
	var st := int(r["status"])
	if st == 403 or st == 409 or st == 410:
		var why := "Stand veraltet" if st == 409 else str(r["error"])
		_toast("Verbindung zur Welt verloren - lokal weiter (%s)" % why)
		await link.release()   # best effort; setzt token = ""
		link.token = ""
	else:
		_toast("Hochladen fehlgeschlagen: " + str(r["error"]))

func _renew_lease() -> void:
	var r: Dictionary = await link.renew()
	if not r["ok"]:
		await _connection_lost(r)

func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return   # T350: im Startbildschirm gibt es noch keine Welt (M, F5, F12 haetten nichts, worauf sie wirken)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F5:
			save_game()
		elif event.physical_keycode == KEY_L and not Modals.any_open() and not (ui != null and ui.panel_open):
			set_mark()   # T367
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_M and not (debug_panel != null and debug_panel.is_open):
			toggle_map()
		elif event.physical_keycode == KEY_V and event.shift_pressed and not Modals.any_open() and not (ui != null and ui.panel_open):
			toggle_minimap()   # T440: Shift+V blendet die Minikarte aus/ein (V allein bleibt die Bauliste)
		elif event.keycode == KEY_F4 and not event.alt_pressed:
			FpsMeter.toggle()   # T476: FPS-/Bildzeit-Anzeige
		elif event.keycode == KEY_F12:
			take_photo()

## T473: Fenster, die den Bildschirm fuellen (dazu das Rezept-/Baumenue mit Handwerk und Lagerfeuer und die Karte).
const OVERLAY_MODALS: Array[StringName] = [&"pause", &"waystone_menu", &"wissen", &"body_window", &"cheat_sheet", &"trade", &"debug", &"donkey"]

func overlay_open() -> bool:
	return (ui != null and ui.panel_open) or (map_view != null and map_view.is_open) or OVERLAY_MODALS.any(func(id): return Modals.is_open(id))

## T473: solange ein Overlay offen ist, weder Minikarte noch Kompass noch Hub-Zeile (Karte: Kompass bleibt); die Positionen folgen der Fenstergroesse.
func apply_overlay() -> void:
	var open := overlay_open()
	var width := get_viewport().get_visible_rect().size.x
	if minimap != null:
		minimap.position.x = width - Minimap.SIZE - 24.0
		minimap.visible = has_map() and PlayerSettings.get_bool("minimap") and not open
	if compass != null:
		compass.visible = compass.unlocked and (not open or (map_view != null and map_view.is_open))   # T240/T415: auf der Karte bleibt das Band
	if _net_label != null:
		_net_label.position.x = width * 0.5 - 70.0
		_net_label.visible = not open

## Laeuft auch im Pause-Menue (dort steht die Welt), nach World._process.
class OverlayWatch extends Node:
	var world: Node

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = 100

	func _process(_delta: float) -> void:
		world.apply_overlay()

## T367: Markierung an der Stelle, an der man jetzt steht; volle Liste gibt eine Meldung.
func set_mark() -> void:
	if map_marks.full():
		_toast("Markierungen voll (%d/%d) - in der Karte (M) loeschen" % [map_marks.list.size(), MapMarks.MAX])
		return
	_mark_at = player.global_position
	mark_dialog.open()

func _on_mark_saved(i: int, sym: int, title: String) -> void:
	if i >= 0:
		map_marks.edit(i, sym, title)
		return
	map_marks.add(segments.cur if segments != null else Vector2i.ZERO, _mark_at.x, _mark_at.z, sym, title)
	_toast("Markierung gesetzt: %s" % MapMarks.title_of(map_marks.list.back()))

## T367: geteilte Markierungen an den Hub. Ohne Freigabe geht nichts raus (nur einmal "leer", um eine fruehere zurueckzunehmen).
var _marks_sent := false
func _send_marks() -> void:
	if hub == null or not (map_marks.shared or _marks_sent):
		return
	hub.send({"t": "marks", "list": map_marks.pack() if map_marks.shared else []})
	_marks_sent = map_marks.shared

func _take_mate_marks(welcome: Dictionary) -> void:
	map_view.mate_marks.clear()
	for e in welcome.get("marks", []):
		map_view.mate_marks[int(e.get("id", 0))] = MapMarks.unpack(e.get("list", []))

## T440: Minikarte per Shift+V; Spieler-Einstellung "minimap" (Vorgabe an). Das Aufdecken der Karte laeuft unabhaengig weiter (explore_map.reveal im Bild).
func toggle_minimap() -> void:
	var on := not PlayerSettings.get_bool("minimap")
	PlayerSettings.set_bool("minimap", on)
	if minimap != null:
		minimap.visible = on and has_map() and not overlay_open()
	if not on:
		_toast("Minikarte aus - Shift+V holt sie zurueck")

var _photo_busy := false
var _photo_path_shown := false
var _hud_layer: CanvasLayer
var crosshair: Crosshair
var wildlife: Wildlife
var hand: HandTool
var clothing: Clothing   ## T411
var caves: CaveWorld     ## T418: Hoehlen dieser Insel
var stone: GlowStone     ## T470: nur im Heimatsegment
var ore: Ore             ## T418 Teil B: Erzadern
var livestock: Livestock ## T419: Nutztiere (Huhn, Ziege, Schaf)
var vitals: Vitals
var hit_fb: HitFeedback
var pvp: Pvp   ## T477
var creatures: Creatures
var explore_map: ExploreMap
var boats: Boats
var sleds: Sleds
var time_lapse: TimeLapse   ## T230
var compass: Compass
var map_view: MapView
var minimap: Minimap   ## T172
var segments: Segments   ## T174
var seg_seed := 0        ## T174: Seed des geladenen Segments (Heimat: config.world_seed)
var gegner_alt: Array = []   ## T358: Segmentschluessel mit der Gegnerdichte von vor T358 (steht im Spielstand)
var _lake_mat: ShaderMaterial
var _pond_mat: ShaderMaterial   ## T547: Moorwasser der Tuempel
var knowledge: Knowledge   ## T382
var dive_fx: DiveFx   ## T394
var farm: Farm   ## T383
var _seg_boat := {}      ## T174: Boot, in dem der Spieler beim Wechsel sitzt (faehrt mit)
var _seg_note_t := 0.0
var seg_poll_ms := 0.0   ## T174 Etappe 2: Zeit des Segmentcodes im letzten Bild (Silhouetten, Vorbau, Wechsel) - Pruefstand

## T415: Karte (M) und Minikarte gibt es ab dem ersten Bild; sie fuellen sich durch Laufen. Die Verwitterte Karte legt nur noch die Heimatinsel ganz auf (karte_alles).
func has_map() -> bool:
	return true

var karte_alles := false   ## T415: Verwitterte Karte benutzt - Heimatinsel (Segment 0_0) dauerhaft ganz aufgedeckt (steht im Spielstand)

## T71: Karte oeffnen/schliessen (M); ohne Verwitterte Karte nur ein Hinweis.
func toggle_map() -> void:
	if map_view.is_open:
		map_view.close()
		return
	map_view.open()

var _fade: ColorRect
var _fade_t := 0.0

## T30: Foto der Spielansicht ohne HUD. Gibt den Dateipfad oder "" (Fehler / schon eine Aufnahme aktiv).
func take_photo() -> String:
	if _photo_busy or player == null or _hud_layer == null:
		return ""
	_photo_busy = true
	_hud_layer.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_hud_layer.visible = true
	var path := Photo.save(img, Photo.dir(), Photo.filename(config.world_seed, Time.get_datetime_dict_from_system()))
	if path == "":
		_toast("Foto fehlgeschlagen")
	elif not _photo_path_shown:
		_photo_path_shown = true   # T83: den Ordner einmal nennen, damit man weiss, wo die Fotos liegen
		_toast("Foto gespeichert in " + ProjectSettings.globalize_path(path.get_base_dir()))
	else:
		_toast("Foto gespeichert")
	_photo_busy = false
	return path

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		await settle_trade()   # T507
		save_game()
		await quit_clean()
		get_tree().quit()

## T507: Vor dem letzten Speichern einen laufenden Tausch beenden. Der Hub entscheidet, ob er noch zustande kam (trade_done) oder abgebrochen ist
## (trade_end); erst ohne Antwort kommt das Pfand hier zurueck.
const TRADE_SETTLE_MS := 1500
func settle_trade() -> void:
	if trade == null or not is_instance_valid(trade) or (trade.phase == &"none" and trade.escrow.is_empty()):
		return
	trade.cancel()
	var t0 := Time.get_ticks_msec()
	while hub != null and hub.online and trade.phase != &"none" and Time.get_ticks_msec() - t0 < TRADE_SETTLE_MS:
		await get_tree().process_frame
	trade.abort_local("Tausch abgebrochen")

## T108: Beim Beenden: laufenden Upload abwarten, dann Sperre freigeben (Fehler egal, sie laeuft sonst ab).
func quit_clean() -> void:
	if hub != null:
		hub.close()
	if link == null:
		return
	var t := 0
	while _up_busy and t < 900:   # hoechstens ~15 s
		await get_tree().process_frame
		t += 1
	await link.release()

# ---------------------------------------------------------------- Zurueck ins Startmenue (T379)

var pause_menu: PauseMenu
var skip_cli := false   ## diese Instanz beginnt immer im Startmenue

## Welt geordnet verlassen (Hub trennen, Sperre freigeben) und durch eine frische Instanz im Startmenue ersetzen. Gespeichert hat der Aufrufer.
func back_to_menu() -> void:
	await quit_clean()
	var tree := get_tree()
	var parent := get_parent()
	var nw: Node = load("res://scenes/world.tscn").instantiate()
	nw.skip_cli = true
	nw.menu_quit = menu_quit
	var was_current := tree.current_scene == self
	parent.remove_child(self)
	queue_free()
	parent.add_child(nw)
	if was_current:
		tree.current_scene = nw

# ---------------------------------------------------------------- Mehrspieler Stufe 2 (T110)

var hub: HubLink
var net_stats: NetStats   ## T476: Bildzeit-/Nachrichtenmessung im Hub-Spiel (Ausgabe mit --net-stat)
var remote: RemotePlayers
var chat: ChatBox
var mail: Mail   ## T485
var _pos_t := 0.0
var _rid := 0
var _net_label: Label
var _hub_welcome := {}

## Verbinden mit dem Hub (vor dem Bau der Welt): bei Erfolg gehoert die Weltform dem Hub, der lokale Spielerstand
## (Inventar, Position) wird aus der eigenen Datei der Welt geladen, wenn er zu dessen Seed passt. {ok, msg}.
var _join_pid := ""   ## Pruefstand: --join-pid ueberschreibt die Spielerkennung (zwei Welten in einem Prozess)

func _hub_connect(host: String, port: int, who: String, welt: String, pw: String, tls := false) -> Dictionary:
	var h := HubLink.new()
	h.hold = true   # bis die Welt steht und hub.message verbunden ist (release in der Hub-Anbindung)
	add_child(h)
	h.open(host, port, who, welt, pw, {"seed": config.world_seed, "gen": Savegame.gen_of(config)}, _join_pid if _join_pid != "" else WorldJoin.player_id(), tls)
	var r: Dictionary = await h.wait_welcome(8.0 if tls else 6.0)
	if not r["ok"]:
		h.queue_free()
		var hint := Updater.protocol_hint(str(r["reason"]))
		return {"ok": false, "msg": "Hub: %s" % (hint if hint != "" else r["reason"])}
	if hub != null:
		hub.queue_free()
	hub = h
	_hub_welcome = r["welcome"]
	var hd := {"gen": _hub_welcome["gen"], "seed": _hub_welcome["seed"]}
	Savegame.adopt_gen(hd, config)
	config.world_seed = int(_hub_welcome["seed"])
	config.ridge_soft = Savegame.gen_ridge_soft(hd)
	config.peak_round = Savegame.gen_peak_round(hd)
	config.islands = Savegame.gen_islands(hd)   # T300
	config.rivers = Savegame.gen_rivers(hd)   # T380
	config.world2 = Savegame.gen_world2(hd)   # T426
	config.shapes = Savegame.gen_shapes(hd)   # T547
	pending_save = {}
	_hub_save_used = false
	var loc := Savegame.read(WorldJoin.cache_path("%s:%d" % [host, port], welt))
	if loc["ok"] and int(loc["data"]["seed"]) == config.world_seed:
		pending_save = loc["data"]
		_hub_save_used = true
	WorldJoin.save_cfg("%s:%d" % [host, port], welt, who)
	return {"ok": true, "msg": "Hub verbunden: %s (%d Mitspieler)" % [welt, (_hub_welcome["players"] as Array).size()]}

func _hub_cli(cli: PackedStringArray, hi: int) -> bool:
	var cfg := WorldJoin.load_cfg()
	_join_pid = _cli_val(cli, "--join-pid", "")
	var ep: Array
	if cli.size() > hi + 1 and not cli[hi + 1].begins_with("--"):
		ep = WorldJoin.hub_endpoint(cli[hi + 1])
	elif cli.find("--join") >= 0 and cli.size() > cli.find("--join") + 1:
		ep = WorldJoin.hub_endpoint(cli[cli.find("--join") + 1])
	else:
		ep = WorldJoin.hub_endpoint(cfg["url"])
	var welt := _cli_val(cli, "--join-welt", cfg["welt"])
	var pw := _cli_val(cli, "--join-pw", OS.get_environment("PROCWORLD_PW"))
	var who := _cli_val(cli, "--join-name", cfg["name"])
	var r: Dictionary = await _hub_connect(ep[0], ep[1], who, welt, pw, ep[2])
	_join_note = r["msg"]
	if not r["ok"]:
		_menu_msg = r["msg"]
	return r["ok"]

func _cli_val(cli: PackedStringArray, key: String, fallback: String) -> String:
	var i := cli.find(key)
	return cli[i + 1] if i >= 0 and cli.size() > i + 1 else fallback

func _stone_offers() -> Array:
	return stone.offers() if stone != null else []

## T418: Hoehlen der Insel ableiten und bauen (Hoehenkarte bleibt unberuehrt); Sonne und Mond lassen den Innenraum aus.
func _make_caves() -> void:
	if caves != null and is_instance_valid(caves):
		remove_child(caves)
		caves.free()
	caves = CaveWorld.new()
	add_child(caves)
	caves.setup(terrain, Caves.derive(terrain, segments == null or segments.cur == Vector2i.ZERO), sun, moon)   # T472: Heimatsegment bekommt die Start-Hoehle
	player.caves = caves
	if stone != null and is_instance_valid(stone):
		stone.close()
		remove_child(stone)
		stone.free()
	stone = null
	var spot := GlowStone.place(caves.caves)   # T470: nur die Start-Hoehle des Heimatsegments hat einen
	if not spot.is_empty():
		stone = GlowStone.new()
		add_child(stone)
		stone.setup(self, spot[0], spot[1])
	if ore != null and is_instance_valid(ore):
		remove_child(ore)
		ore.free()
	ore = Ore.new()   # T418 Teil B: Erzadern der Hoehlen (Zustand im Register, hub-autoritativ)
	ore.cave_world = caves
	ore.objects = objects
	ore.inventory = inventory
	ore.hand = hand
	ore.player = player
	ore.seg = segments.cur_key() if segments != null else "0_0"
	ore.notice.connect(_toast)
	ore.mine_request.connect(func(c, v):   # T418 Teil B; T508/R11: hier, denn jeder Segmentwechsel legt ein neues Ore an (vorher hing nur das erste am Hub)
		if hub != null:
			hub.send({"t": "ore_mine", "seg": _seg_arr(), "cave": c, "vein": v}))
	add_child(ore)
	ore.setup()

## Nach dem Bau der Welt: Figuren, Chat, Statusanzeige, Hub-Nachrichten, Bau-Haken.
func _setup_mp() -> void:
	remote = RemotePlayers.new()
	remote.name = "RemotePlayers"
	remote.terrain = terrain
	add_child(remote)
	map_view.remote = remote   # T238: Mitspieler auf Karte und Minimap
	minimap.remote = remote
	minimap.mate_marks = map_view.mate_marks   # T367: dieselbe Ablage
	map_marks.changed.connect(_send_marks)
	hub.welcomed.connect(func(d, _again):   # Wiederverbindung: Stand neu, eigene erneut melden
		_marks_sent = false
		_take_mate_marks(d)
		_send_marks())
	_take_mate_marks(_hub_welcome)
	_send_marks()
	chat = ChatBox.new()
	chat.player = player
	_hud_layer.add_child(chat)
	chat.submitted.connect(func(t): hub.send({"t": "chat", "text": t}))
	mail.hub = hub   # T485
	mail.boxes = _hub_welcome.get("mailboxes", [])   # T500
	mail.remote = remote
	_net_label = Label.new()
	_net_label.name = "NetStatus"
	_net_label.position = Vector2(get_viewport().get_visible_rect().size.x * 0.5 - 70.0, 40)   # mittig oben, unter den Anzeigen
	_net_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_net_label.add_theme_constant_override("outline_size", 6)
	_net_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_net_label)
	builder.net_place = func(id, pos, rot, rep):
		_rid += 1
		var cell := Builder.cell_key(id, pos, rot)
		if rep >= 0:   # T117: Ersetzen ist EINE Nachricht (Hub prueft Erbauer, Ziel, Art und Statik atomar)
			hub.send({"t": "module", "op": "replace", "seg": _seg_arr_of(builder.seg), "uid": rep, "id": str(id), "cell": cell, "rid": _rid})
		else:
			hub.send({"t": "module", "op": "place", "seg": _seg_arr_of(builder.seg), "id": str(id), "pos": [pos.x, pos.y, pos.z], "rot": rot, "cell": cell, "rid": _rid})
		return _rid   # T124: Builder reserviert das Material unter dieser rid
	builder.net_move = func(uid, pos, rot):   # T141: Verschieben ist EINE Hub-Operation
		_rid += 1
		hub.send({"t": "module", "op": "move", "seg": _seg_arr_of(builder.seg), "uid": uid, "pos": [pos.x, pos.y, pos.z], "rot": rot, "cell": Builder.cell_key(builder.piece_by_uid(uid)["id"], pos, rot), "rid": _rid})
	builder.my_by = str(_hub_welcome.get("by", ""))
	builder.net_remove = func(uid):
		_rid += 1
		hub.send({"t": "module", "op": "remove", "seg": _seg_arr_of(builder.seg), "uid": uid, "rid": _rid})
	builder.net_set_open = func(uid, open):
		_rid += 1
		hub.send({"t": "module", "op": "set", "seg": _seg_arr_of(builder.seg), "uid": uid, "open": open, "rid": _rid})
	world_vote = WorldVote.new()
	add_child(world_vote)
	world_vote.answered.connect(func(vid, yes): hub.send({"t": "world_answer", "vid": vid, "yes": yes}))
	_make_trade()   # T420
	if net_stats == null:   # T476: ein Messknoten je Welt (ueberlebt Wiederverbindungen)
		net_stats = NetStats.new()
		net_stats.enabled = NetStats.wanted(cli_args if not cli_args.is_empty() else OS.get_cmdline_user_args())
		net_stats.bisect = NetStats.wanted_bisect(cli_args if not cli_args.is_empty() else OS.get_cmdline_user_args())   # Abschalt-Probe
		net_stats.active = false   # zaehlt erst nach hub.release() (Aufbau und zurueckgehaltene Nachrichten verfaelschen sonst Alter und Bildzeit)
		add_child(net_stats)
	hub.message.connect(_on_hub_message)
	hub.welcomed.connect(_on_hub_welcomed)
	creatures.strike_request.connect(func(i, dmg): hub.send({"t": "chit", "i": creatures.hub_of(i), "dmg": dmg, "burn": creatures.ember_blade}))   # T133
	creatures.roster_lost.connect(_on_roster_lost)   # T242
	hub.online_changed.connect(_on_hub_online)
	hub.rejected.connect(func(reason: String): _toast("Verbindung zum Hub verloren: %s\nEinzelspieler, verbinde neu ..." % reason, true))   # T443
	hub.gave_up.connect(_on_hub_gave_up)   # T512
	builder.journaling = true
	_journal_load()
	_local_only_load()   # T408
	builder.journal_changed.connect(_journal_save)
	builder.local_removed.connect(func(uid: int):   # T513
		_local_only = _local_only.filter(func(e): return int(e["uid"]) != uid)
		_local_only_save()
		_toast("Abgerissen - kein Material zurueck\n(der Hub hatte dieses Modul abgelehnt)"))
	remote.my_seg = _seg_arr()
	segments.switched.connect(_on_seg_switched)   # T188a: nach jedem Wechsel den Stand des neuen Segments holen
	_apply_hub_state(_hub_welcome)
	_apply_hub_seg(_hub_welcome)
	ponies.strike_request.connect(func(i): hub.send({"t": "phit", "i": i}))   # T130
	ponies.feed_request.connect(func(i): hub.send({"t": "pfeed", "i": i}))   # T131
	ponies.nudge_request.connect(func(i, to): hub.send({"t": "pnudge", "i": i, "x": snappedf(to.x, 0.01), "z": snappedf(to.y, 0.01)}))   # T355
	_on_hub_online(hub.online)
	_replay_journal()   # Absturz in der Offline-Zeit: das Journal der letzten Sitzung geht jetzt an den Hub
	hub.release()   # Nebenbefund T156: was waehrend des Aufbaus kam (Beitritte, Module, Chat), jetzt nach dem Hub-Stand zustellen
	net_stats.start()   # T476: Messfenster beginnt hier
	if NetStats.wanted_profile(cli_args if not cli_args.is_empty() else OS.get_cmdline_user_args()) and not net_stats.profile:
		net_stats.setup_profile(self)   # T476: Knotenprofil (--net-profile)
	# T152: Pfeilflug an alle (Startpunkt + Geschwindigkeit), Treffer entscheidet der Schuetze, der Hub fuehrt die Lebenspunkte (Antwort als chit)
	bow.shot.connect(func(st: Vector3, v: Vector3):
		hub.send({"t": "arrow", "x": snappedf(st.x, 0.01), "y": snappedf(st.y, 0.01), "z": snappedf(st.z, 0.01), "vx": snappedf(v.x, 0.001), "vy": snappedf(v.y, 0.001), "vz": snappedf(v.z, 0.001)}))
	bow.hit_request.connect(func(i, dmg): hub.send({"t": "arrow_hit", "i": creatures.hub_of(i), "dmg": dmg, "slow": bow.frost}))
	loot.take_request.connect(func(id): hub.send({"t": "loot_take", "id": id}))   # T166
	_connect_livestock_hub()   # T419
	chat.add_note("Hub: T = Chat, Enter sendet, Esc schliesst")

## T419: Tiere im Koop - Anfragen an den Hub (Zaehmen, Einsammeln, Fuettern, Stand).
func _connect_livestock_hub() -> void:
	if livestock == null or not is_instance_valid(livestock) or livestock.tame_requested.is_connected(_lv_tame_send):
		return
	livestock.tame_requested.connect(_lv_tame_send)
	livestock.collect_requested.connect(func(key): hub.send({"t": "lv_collect", "key": key}))
	livestock.feed_requested.connect(func(uid, n): hub.send({"t": "lv_feed", "uid": uid, "n": n}))
	livestock.sync_requested.connect(func(): hub.send({"t": "lv_sync"}))

func _lv_tame_send(key: String, k: StringName, pos: Vector3, pen: String) -> void:
	hub.send({"t": "lv_tame", "key": key, "k": str(k), "x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01), "pen": pen})

var world_vote: WorldVote
var trade: Trade

## T420: Handelsfenster (nur mit Hub): H am Mitspieler fragt an, der Hub vermittelt, das Pfand bleibt lokal.
func _make_trade() -> void:
	if trade != null and is_instance_valid(trade):
		return
	trade = Trade.new()
	trade.inventory = inventory
	trade.remote = remote
	trade.player = player
	trade.my_id = hub.my_id
	trade.send_msg.connect(func(m): hub.send(m))
	trade.notice.connect(_toast)
	add_child(trade)
	interact.add_provider(trade.offers_for_hud)

## T512: Der Hub nimmt uns nicht wieder (falsches Passwort, andere Protokollversion, Welt weg): ehrlich sagen statt ewig "verbinde neu".
func _on_hub_gave_up(reason: String) -> void:
	_net_label.text = "Hub: getrennt (%s)" % reason
	_net_label.modulate = Color(1, 0.6, 0.5)
	_toast("Hub nimmt dich nicht mehr an: %s\nDu spielst allein weiter, kein neuer Versuch" % reason, true)

func _on_hub_online(on: bool) -> void:
	debug_panel.net_request = (func(req: Dictionary): hub.send({"t": "world_request"}.merged(req))) if on else Callable()   # T146
	if not on and trade != null and is_instance_valid(trade):
		trade.abort_local("Verbindung zum Hub verloren - Tausch abgebrochen")   # T420: Pfand zurueck
	builder.net_active = on
	if not on and builder != null:
		builder.cancel_move()   # T141: Verbindungsabbruch beim Tragen: das Modul steht am alten Platz
	if ponies != null and not on:
		ponies.hub_mode = false   # T130: Hub weg: die lokale Ponysimulation uebernimmt vom letzten Stand
	if creatures != null and not on:
		creatures.hub_mode = false   # T133: Hub weg: die lokale KI uebernimmt vom letzten Stand
	if not on and ore != null and is_instance_valid(ore):
		ore.drop_pending()   # T508
	if not on:
		builder.clear_reservations()   # T124: ohne Hub kommen keine Antworten mehr
	_net_label.text = "Hub: online (%d Spieler)" % (remote.figures.size() + 1) if on else "Hub: offline"
	_net_label.modulate = Color(0.7, 1, 0.7) if on else Color(1, 0.6, 0.5)
	if not on:
		_toast("Hub offline - Einzelspieler, verbinde neu ...\n(Kreaturen lokal, Bauen wirkt nur hier)")

func _on_hub_welcomed(d: Dictionary, again: bool) -> void:
	_hub_welcome = d
	builder.my_by = str(d.get("by", builder.my_by))
	_apply_hub_state(d)
	_apply_hub_seg(d)
	landmarks.hub_lights = d.get("lights", [])   # T323
	mail.boxes = d.get("mailboxes", [])   # T500
	_on_hub_online(true)
	if again:
		if builder.journal.is_empty():
			_toast("Wieder verbunden - Hub-Stand uebernommen")
		else:
			_toast("Wieder verbunden - %d Offline-Bauten gehen an den Hub" % builder.journal.size())
	_replay_journal()

# ---------------------------------------------------------------- T121: Offline-Journal

var _replay_pending := {}   ## rid -> Eintrag, auf dessen Antwort des Hubs gewartet wird
var _replay_ok := 0
var _replay_bad := 0
var _replay_refund := {}
var _replay_state := {}     ## T508: neue uid -> Inhalt eines offline gebauten Moduls, bis es hier steht

var _hub_save_used := false   ## T507: der lokale Spielerstand dieser Hub-Welt wurde geladen

func _journal_file() -> String:
	return WorldJoin.journal_path("%s:%d" % [hub.host, hub.port], hub.welt)

## Journal samt Inventar-Abbild in EINE Datei (Absturz in der Offline-Zeit); Delta und Inventar bleiben so immer zueinander passend.
func _journal_save() -> void:
	if hub == null:
		return
	if builder.journal.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_journal_file()))
		return
	var f := FileAccess.open(_journal_file(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"version": 2, "inventory": inventory.items, "delta": builder.journal_delta, "entries": builder.journal}))   # T213 (2): seg je Eintrag
		f.close()

func _journal_load() -> void:
	var path := _journal_file()
	if not FileAccess.file_exists(path):
		return
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(p) != TYPE_DICTIONARY or typeof(p.get("entries")) != TYPE_ARRAY:
		return
	builder.journal.clear()
	for e in p["entries"]:
		if typeof(e) == TYPE_DICTIONARY:
			if not (e as Dictionary).has("seg"):
				e["seg"] = builder.seg   # T213: Journal vor T213 (Version 1): das Segment, in dem der Spielstand steht - dort ist es meist entstanden
			builder.journal.append(e)
	builder.journal_delta = {}
	for k in p.get("delta", {}):
		builder.journal_delta[k] = int(p["delta"][k])
	var save := _local_save_path()
	if _hub_save_used and FileAccess.get_modified_time(save) > FileAccess.get_modified_time(path):
		return   # T507: der Spielstand ist juenger als das Journal (Staende von vor T507) - sein Inventar gilt, das Delta steckt schon darin
	if typeof(p.get("inventory")) == TYPE_DICTIONARY:   # Stand zum Zeitpunkt des letzten Journal-Eintrags (passt zum Delta)
		inventory.items.clear()
		for k in p["inventory"]:
			inventory.items[StringName(k)] = int(p["inventory"][k])

## Nach `welcome` (und nach einem Neustart): offline Gebautes als normale module-Nachrichten senden. Der Hub prueft jede einzeln
## (Zelle, Statik, Erbauer); bestaetigte ziehen das Material ab wie immer, abgelehnte kosten nichts (Material war zurueckgegeben).
const REPLAY_BURST := 40.0   ## T408: eigener Eimer wie der des Hubs (Spitze 50, 20/s Dauer): die ersten 40 Nachrichten sofort ...
const REPLAY_RATE := 8.0   ## ... danach 8/s - mit dem Standort (10 Hz) nebenher bleibt es unter den 20/s des Hubs; 48 Module in ~1 s, nie eine Flut
const RESYNC_ROUNDS := 4   ## T408: "ohne Halt" wird erneut versucht, solange eine Runde etwas angenommen hat (Traeger kam spaeter)
var _replay_gen := 0   ## jedes neue Nachspielen (z. B. nach erneutem welcome) beendet ein noch laufendes
var _rs := {}   ## T408: Abgleich: total, ok, bad [{e, why}], retry [e], round_ok, t0, uids
var _rs_sending := false
var _replay_tokens := REPLAY_BURST
var _replay_tick := 0
var resync_ms := -1   ## T408: Dauer des letzten Nachzugs (Welcome bis Bilanz)
var replay_sent := 0   ## T408: gesendete Nachzug-Nachrichten insgesamt (Pruefung: zweiter Nachzug schickt 0)
var resync_texts: Array[String] = []   ## T408: alle gezeigten Zeilen (Pruefung)
var _resync_label: Label
var _resync_token := 0
var _local_only: Array[Dictionary] = []   ## T408: vom Hub abgelehnte Module, die lokal bleiben (id, pos, rot, seg, uid)
var _local_uid := -1000

## T408: Hub-Grund -> Wort fuer den Spieler.
static func resync_reason(hub_reason: String) -> String:
	if hub_reason.begins_with("Statik"):
		return "ohne Halt"
	if hub_reason.begins_with("Zelle ist schon belegt"):
		return "Platz belegt"
	if hub_reason.begins_with("Unbekanntes Modul"):
		return "unbekannte id"
	return hub_reason

## T408: Reihenfolge des Nachzugs: erst Abriss/Verschiebung, dann Setzen/Ersetzen von unten nach oben (Traeger vor dem, was darauf steht), sonst stabil.
static func resync_order(list: Array) -> Array:
	var first := []
	var placers := []
	for e in list:
		if str(e["op"]) in ["place", "replace"]:
			placers.append(e)
		else:
			first.append(e)
	var idx := range(placers.size())
	idx.sort_custom(func(x: int, y: int) -> bool:
		var yx := snappedf(float(placers[x]["pos"][1]), 0.01)
		var yy := snappedf(float(placers[y]["pos"][1]), 0.01)
		return yx < yy or (yx == yy and x < y))
	var out := first
	for i in idx:
		out.append(placers[i])
	return out

var _fp_dirty := Rect2()

func _apply_footprint(dirty: Rect2) -> void:
	var rs := builder.floor_rects()
	vegetation.apply_blocked(rs, dirty)
	flowers.apply_blocked(rs, dirty)
	_apply_terrain_clip()

func _replay_journal() -> void:
	if builder.journal.is_empty() or hub == null:
		return
	for m in builder.journal_delta:   # lokale Offline-Aenderungen am Bestand zuruecknehmen: der Hub-Stand kennt die Bauten nicht
		var key := StringName(m)
		builder.inventory.items[key] = maxi(0, builder.inventory.count(key) - int(builder.journal_delta[m]))
	builder.journal_delta.clear()   # ab jetzt zaehlt nur, was ERNEUT offline geaendert wird
	_journal_save()
	_replay_pending.clear()
	_replay_ok = 0
	_replay_bad = 0
	_replay_refund.clear()
	_replay_gen += 1
	var entries := resync_order(builder.journal.duplicate())
	_replay_tokens = REPLAY_BURST
	_replay_tick = Time.get_ticks_msec()
	_rs = {"total": entries.size(), "ok": 0, "bad": [], "retry": [], "round_ok": 0, "t0": Time.get_ticks_msec(), "uids": []}
	_resync_show("Module werden abgeglichen (0/%d)" % entries.size(), 0.0)
	_replay_send(entries)

## Eine Runde senden. Eintraege, die schon lokal scheitern (unbekannte id, unter Wasser), gehen gar nicht erst an den Hub.
func _replay_send(entries: Array) -> void:
	var gen := _replay_gen
	_rs_sending = true
	var n := 0
	for e in entries:
		if hub == null or gen != _replay_gen:
			_rs_sending = false
			return   # ein neueres Nachspielen hat uebernommen; der Rest steht noch im Journal
		var op := str(e["op"])
		if op in ["place", "replace"]:
			if Recipes.find(StringName(e["id"])).is_empty():
				_rs_final_bad(e, "unbekannte id")
				continue
			if terrain != null and Builder.journal_seg(e) == builder.seg and float(e["pos"][1]) < terrain.water_level - 0.2:
				_rs_final_bad(e, "im Wasser")
				continue
		while true:   # Eimer auffuellen; ohne Platz bis zum naechsten Bild warten
			var now := Time.get_ticks_msec()
			_replay_tokens = minf(REPLAY_BURST, _replay_tokens + float(now - _replay_tick) * 0.001 * REPLAY_RATE)
			_replay_tick = now
			if _replay_tokens >= 1.0:
				break
			await get_tree().process_frame
			if hub == null or gen != _replay_gen:
				_rs_sending = false
				return
		_replay_tokens -= 1.0
		_rid += 1
		_replay_pending[_rid] = e
		var sg := _seg_arr_of(Builder.journal_seg(e))   # T213: der Eintrag gilt in SEINEM Segment, nicht im gerade geladenen
		match op:
			"place":
				hub.send({"t": "module", "op": "place", "seg": sg, "id": e["id"], "pos": e["pos"], "rot": int(e["rot"]), "cell": e["cell"], "rid": _rid})
			"replace":
				hub.send({"t": "module", "op": "replace", "seg": sg, "uid": int(e["rep"]), "id": e["id"], "cell": e["cell"], "rid": _rid})
			"remove":
				hub.send({"t": "module", "op": "remove", "seg": sg, "uid": int(e["uid"]), "rid": _rid})
			"move":   # T141
				hub.send({"t": "module", "op": "move", "seg": sg, "uid": int(e["uid"]), "pos": e["pos"], "rot": int(e["rot"]), "cell": e["cell"], "rid": _rid})
		n += 1
		replay_sent += 1
	_rs_sending = false
	print("RESYNC gesendet: %d Nachrichten in %d ms" % [n, Time.get_ticks_msec() - int(_rs.get("t0", 0))])
	_replay_finish_check()

## Endgueltig nicht uebernommen: einzeln ins Log (uid, id, Position, Grund), Material zurueck, lokal behalten.
func _rs_final_bad(e: Dictionary, why: String) -> void:
	_replay_bad += 1
	_rs["bad"].append({"e": e, "why": why})
	builder.journal.erase(e)
	var pos: Array = e.get("pos", [0.0, 0.0, 0.0])
	print("RESYNC abgelehnt: uid=%s id=%s pos=(%.2f, %.2f, %.2f) seg=%s Grund=%s" % [str(e.get("local_uid", e.get("uid", "?"))), str(e.get("id", "?")), float(pos[0]), float(pos[1]), float(pos[2]), Builder.journal_seg(e), why])
	if str(e["op"]) == "place" or str(e["op"]) == "replace":
		var r := Recipes.find(StringName(e.get("id", "")))
		if not r.is_empty() and str(e["op"]) == "place":
			for m: StringName in r["cost"]:
				_replay_refund[m] = int(_replay_refund.get(m, 0)) + int(r["cost"][m])
		_keep_local(e)
	_replay_progress()

func _replay_progress() -> void:
	var done: int = int(_rs["ok"]) + (_rs["bad"] as Array).size()
	_resync_show("Module werden abgeglichen (%d/%d)" % [done, int(_rs["total"])], 0.0)

## Antwort des Hubs auf eine nachgespielte Anfrage. true = die Antwort gehoert zum Nachzug (Meldung und Chat dann nur einmal am Ende).
func _replay_answer(d: Dictionary) -> bool:
	if not d.has("rid") or d["rid"] == null or not _replay_pending.has(int(d["rid"])):
		return false
	var ok: bool = d.get("ok", false)
	if ok and int(d.get("by_id", -1)) != hub.my_id:
		return false
	var e: Dictionary = _replay_pending[int(d["rid"])]
	_replay_pending.erase(int(d["rid"]))
	if ok:
		builder.journal.erase(e)
		_replay_ok += 1
		_rs["ok"] = int(_rs["ok"]) + 1
		_rs["round_ok"] = int(_rs["round_ok"]) + 1
		if d.get("piece") is Dictionary:
			(_rs["uids"] as Array).append(int(d["piece"].get("uid", -1)))
			if e.has("state"):
				_replay_state[int(d["piece"].get("uid", -1))] = e["state"]   # T508
		_replay_progress()
	else:
		var why := resync_reason(str(d.get("reason", "abgelehnt")))
		if why == "ohne Halt" and int(e.get("rs_round", 1)) < RESYNC_ROUNDS:
			(_rs["retry"] as Array).append(e)   # der Traeger kann noch kommen: nach der Runde nochmal
		else:
			_rs_final_bad(e, why)
	_replay_finish_check()
	return true

func _replay_finish_check() -> void:
	if _rs_sending or not _replay_pending.is_empty() or _rs.is_empty():
		return
	var retry: Array = _rs["retry"]
	if not retry.is_empty() and int(_rs["round_ok"]) > 0:
		var again := resync_order(retry.duplicate())
		retry.clear()
		for e in again:
			e["rs_round"] = int(e.get("rs_round", 1)) + 1
		_rs["round_ok"] = 0
		_replay_send(again)
		return
	for e in retry:
		_rs_final_bad(e, "ohne Halt")
	retry.clear()
	_replay_finalize()

func _replay_finalize() -> void:
	var rs := _rs
	_rs = {}
	var bad: Array = rs["bad"]
	var ms := Time.get_ticks_msec() - int(rs["t0"])
	resync_ms = ms
	builder.journal_changed.emit()   # leer: Datei weg
	var msg := "Offline-Bauten: %d uebernommen" % _replay_ok
	if _replay_bad > 0:
		var parts := []
		for m in _replay_refund:
			parts.append("%s %d" % [str(m), _replay_refund[m]])
		msg += ", %d abgelehnt - Material zurueck%s" % [_replay_bad, (" (" + ", ".join(parts) + ")") if not parts.is_empty() else ""]
	chat.add_note(msg)
	var bilanz := "%d Module abgeglichen" % _replay_ok
	if not bad.is_empty():
		var by_why := {}
		for b: Dictionary in bad:
			by_why[b["why"]] = int(by_why.get(b["why"], 0)) + 1
		var parts2 := []
		for w in by_why:
			parts2.append("%d %s" % [by_why[w], w])
		bilanz = "%d Module nicht uebernommen - %s (Positionen im Log)" % [bad.size(), ", ".join(parts2)]
		if _replay_ok > 0:
			bilanz = "%d abgeglichen, %s" % [_replay_ok, bilanz]
	print("RESYNC Bilanz: %s (%d ms, %d von %d)" % [bilanz, ms, _replay_ok, int(rs["total"])])
	_resync_show(bilanz, 8.0)
	_toast(bilanz, true)
	_journal_save()
	# Abgleich mit dem Hub-Stand: jede bestaetigte Kennung muss lokal stehen (die Bestaetigungen kommen kurz nach der Antwort)
	await get_tree().process_frame
	await get_tree().process_frame
	if _fp_dirty.size != Vector2.ZERO and _rs.is_empty():
		var d := _fp_dirty
		_fp_dirty = Rect2()
		_apply_footprint(d)
	var missing := 0
	for u: int in rs["uids"]:
		if u >= 0 and builder.piece_by_uid(u).is_empty():
			missing += 1
			print("RESYNC fehlt lokal: uid=%d (vom Hub bestaetigt, nicht im lokalen Stand)" % u)
	if missing > 0:
		_resync_show("%d Module fehlen lokal - Hub-Stand neu laden" % missing, 8.0)

## Fortschritts- und Abschlusszeile (mittig oben); `hold` > 0: so viele Sekunden stehen lassen, dann ausblenden.
func _resync_show(text: String, hold: float) -> void:
	if _hud_layer == null:
		return
	if _resync_label == null:
		_resync_label = Label.new()
		_resync_label.name = "ResyncStatus"
		_resync_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_resync_label.add_theme_font_size_override("font_size", 20)
		_resync_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
		_resync_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		_resync_label.add_theme_constant_override("outline_size", 8)
		_resync_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_resync_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # lange Bilanz bricht um statt am Rand abzuschneiden
		_resync_label.anchor_right = 1.0   # 262 px Rand beidseitig: frei von der Aufgabenliste (links), mittig im engen Fenster (1024 px) wie im breiten
		_resync_label.offset_left = 262.0
		_resync_label.offset_right = -262.0
		_resync_label.offset_top = 100.0
		_hud_layer.add_child(_resync_label)
	_resync_label.text = text
	_resync_label.visible = true
	if resync_texts.size() < 300:
		resync_texts.append(text)
	_resync_token += 1
	if hold > 0.0:
		var tok := _resync_token
		get_tree().create_timer(hold).timeout.connect(func():
			if tok == _resync_token and _resync_label != null:
				_resync_label.visible = false)

func _local_only_file() -> String:
	return _journal_file() + ".abgelehnt.json"

func _local_only_save() -> void:
	if hub == null:
		return
	if _local_only.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_local_only_file()))
		return
	var f := FileAccess.open(_local_only_file(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_local_only))
		f.close()

func _local_only_load() -> void:
	_local_only.clear()
	if hub == null or not FileAccess.file_exists(_local_only_file()):
		return
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(_local_only_file()))
	if typeof(p) == TYPE_ARRAY:
		for e in p:
			if typeof(e) == TYPE_DICTIONARY:
				_local_only.append(e)
				_local_uid = mini(_local_uid, int(e.get("uid", _local_uid)))

## Abgelehnte Module bleiben lokal (T408): nie an den Hub, aber sichtbar und im Spielstand.
func _keep_local(e: Dictionary) -> void:
	var pos: Array = e["pos"]
	_local_uid -= 1
	var item := {"id": str(e["id"]), "pos": pos, "rot": int(e.get("rot", 0)), "seg": Builder.journal_seg(e), "uid": _local_uid}
	if e.has("state"):
		item["state"] = e["state"]   # T508
	_local_only.append(item)
	_local_only_save()
	if item["seg"] == builder.seg:
		builder.add_local_only(StringName(item["id"]), Vector3(pos[0], pos[1], pos[2]), int(item["rot"]), _local_uid)
		_give_state(_local_uid, e.get("state"))   # T508

func _restore_local_only() -> void:
	for item in _local_only:
		if item["seg"] == builder.seg and builder.piece_by_uid(int(item["uid"])).is_empty():
			var pos: Array = item["pos"]
			builder.add_local_only(StringName(item["id"]), Vector3(pos[0], pos[1], pos[2]), int(item["rot"]), int(item["uid"]))
			_give_state(int(item["uid"]), item.get("state"))   # T508

## T133: Kreaturen im Hub. Kennt der Hub noch keine (None), schickt dieser Client seine (deterministisch aus dem Seed erzeugten) Kreaturen mit Begehbarkeitsraster;
## sonst wird der Stand des Hubs uebernommen. Ab dann fuehrt der Hub die Kreaturen; bei Verbindungsverlust laeuft die lokale KI weiter.
## T130/T134: Ponys im Hub. Wie bei den Kreaturen: null = dieser Client schickt pony_init (mit Zutraulichkeit/Futter aus dem lokalen Stand), sonst Hub-Stand uebernehmen.
func _apply_hub_ponies(d: Dictionary) -> void:
	if ponies == null or hub == null or ponies.list.is_empty():
		return
	var c: Variant = d.get("ponies")
	if c == null:
		hub.send({"t": "pony_init", "list": ponies.export_for_hub(), "seg": _seg_arr()})   # T188a: fuer dieses Segment
		ponies.hub_mode = false
	else:
		ponies.hub_mode = true
		ponies.apply_hub(c, true)
		if player.riding_pony >= 0 and int(ponies.list[player.riding_pony]["rider"]) != hub.my_id:
			# T509: Der Hub hat das Pony beim Abriss freigegeben. Ist es noch frei, wieder in den Sattel (Antwort pride), sonst absteigen.
			if int(ponies.list[player.riding_pony]["rider"]) == 0:
				hub.send({"t": "pmount", "i": player.riding_pony, "resume": true})
			else:
				_lose_ride()
				ponies.apply_hub(c, true)

var _roster_resend_ms := -100000

## T242: Hub-Eintrag ohne lokales Tier: Liste erneut schicken (der Hub gleicht ab und antwortet mit dem vollen Stand samt Zuordnung). Hoechstens alle 5 s.
func _on_roster_lost(_info: String) -> void:
	if hub == null or creatures == null or Time.get_ticks_msec() - _roster_resend_ms < 5000:
		return
	_roster_resend_ms = Time.get_ticks_msec()
	hub.send({"t": "creature_init", "list": creatures.export_for_hub(), "seg": _seg_arr()})

func _apply_hub_creatures(d: Dictionary) -> void:
	if creatures == null or hub == null:
		return
	var c: Variant = d.get("creatures")
	if c == null:
		creatures.use_extras(true)   # T358: der Hub kennt das Segment noch nicht - neu
		hub.send({"t": "creature_init", "list": creatures.export_for_hub(), "seg": _seg_arr()})   # T188a: fuer dieses Segment
		creatures.hub_mode = false   # bis der Hub den Stand bestaetigt (creatures full)
	else:
		creatures.hub_mode = true
		creatures.match_density(d.get("roster", []) if d.get("roster") is Array else [])   # T358
		creatures.apply_hub(c, true, d.get("roster", []) if d.get("roster") is Array else [])   # T234: Zuordnung ueber Art + Heimat
		# T234: der Hub gleicht seine Liste mit der des Clients ab (Spielstand-Liste: er uebernimmt unsere; schon bestaetigte: Meldung und Hub-Stand)
		hub.send({"t": "creature_init", "list": creatures.export_for_hub(), "seg": _seg_arr()})

## Hub ist massgeblich: Mitspieler und Uhr uebernehmen (die Module des Segments: _apply_hub_seg).
func _apply_hub_state(d: Dictionary) -> void:
	remote.set_roster(d["players"], hub.my_id)
	pvp.on_welcome(d)   # T477
	_sync_ego_color(d["players"])
	_sync_time(d["time"], true)

## T188a: Segment als [i, j] (so spricht der Hub).
func _seg_arr() -> Array:
	return [segments.cur.x, segments.cur.y] if segments != null else [0, 0]

## T213: Segmentschluessel "i_j" als [i, j] fuer den Hub.
static func _seg_arr_of(key: String) -> Array:
	var ij := Segments._ij_of(key)
	return [ij.x, ij.y]

## T213: Schluessel "i_j" einer Hub-Nachricht (ohne seg: Heimat, aeltere Hubs).
static func _seg_key_of(d: Dictionary) -> String:
	var s: Variant = d.get("seg", [0, 0])
	return "%d_%d" % [int(s[0]), int(s[1])] if s is Array and (s as Array).size() == 2 else "0_0"

## T213: Falsch einsortierte Saetze, die heal beim Laden erkannt hat (eigenes Segment != Ablage), in IHR Segment zuruecklegen.
var refiled := 0   ## Pruefstand
func _refile_misfiled() -> void:
	for p: Dictionary in builder.last_heal.get("misfiled", []):
		var key := str(p["seg"])
		if key == builder.seg or segments == null:
			continue
		var st: Dictionary = segments.store.get(key, {})
		var pl: Array = (st.get("pieces", []) as Array).duplicate()
		pl.append(Savegame.record_of(p, key))
		st["pieces"] = pl
		segments.store[key] = st
		refiled += 1
	if builder.last_heal.has("misfiled"):
		builder.last_heal["misfiled"] = []

## T188a: Gilt die Hub-Nachricht fuer das Segment, in dem dieser Client steht? Ohne Angabe: Heimat (aeltere Hubs).
func _for_my_seg(d: Dictionary) -> bool:
	var s: Variant = d.get("seg", [0, 0])
	return s is Array and (s as Array).size() == 2 and Vector2i(int(s[0]), int(s[1])) == (segments.cur if segments != null else Vector2i.ZERO)

## T188a: Stand eines Segments vom Hub (welcome, seg_state): Module, Kreaturen, Ponys, liegende Beute. Gilt er fuer ein anderes Segment
## (welcome nach dem Laden eines Spielstands in einem fremden Archipel), fragt der Client nach dem eigenen (seg_enter).
## T508: Was die Module nur hier wissen - der Hub fuehrt diese Felder nicht und schickt sie nie (richtig) mit.
const LOCAL_FIELDS: Array[String] = ["grow", "fert", "in", "out", "work", "heat", "heat_e", "wood_in", "ember_in", "wax", "honey", "stock", "stew"]

static func local_state_of(p: Dictionary) -> Dictionary:
	var st := {}
	for k in LOCAL_FIELDS:
		if p.has(k):
			st[k] = p[k]
	return st

## T508: Module aus dem Hub-Stand laden; der Inhalt von Feld, Muehle, Ofen, Korb, Brunnen und Topf bleibt. Offline Gebautes traegt ihn im Journal
## (es bekommt beim Nachzug eine neue Kennung), ein inzwischen verschwundenes Modul gibt ihn ins Gepaeck zurueck.
func _restore_from_hub(d: Dictionary) -> void:
	var key := _seg_key_of(d)
	var fresh := Savegame.pieces_of(d["modules"])
	if key == builder.seg:
		var by_uid := {}
		for q in fresh:
			by_uid[int(q["uid"])] = q
		for p in builder.pieces:
			var st := local_state_of(p)
			if st.is_empty():
				continue
			var uid := int(p["uid"])
			var j := builder._journal_entry_of(uid, key)
			var own := _local_only.filter(func(e): return e["seg"] == key and int(e["uid"]) == uid)
			if j >= 0:
				builder.journal[j]["state"] = st
			elif not own.is_empty():
				own[0]["state"] = st
			elif by_uid.has(uid) and by_uid[uid]["id"] == p["id"]:
				(by_uid[uid] as Dictionary).merge(st, true)
			else:
				if farm != null:
					farm.on_taken(p)
				for k: StringName in [&"stew", &"wax", &"honey"]:
					inventory.add(k, int(st.get(str(k), 0)))
	builder.restore(fresh, int(d["next_uid"]), key)   # T213: Module dieses Segments
	_restore_local_only()   # T408
	if farm != null:
		farm.refresh_crops()

func _give_state(uid: int, st: Variant) -> void:
	var p := builder.piece_by_uid(uid)
	if st is Dictionary and not p.is_empty():
		p.merge(st as Dictionary, true)

var hub_seg_states := 0   ## Pruefstand: angewandte Segmentstaende
func _apply_hub_seg(d: Dictionary) -> void:
	if not _for_my_seg(d):
		_hub_seg_enter()
		return
	_restore_from_hub(d)
	_apply_hub_creatures(d)
	_apply_hub_ponies(d)
	if ore != null and d.get("ore") is Array:
		ore.on_hub_state(d["ore"])   # T418: Stand der Adern dieses Segments
	if livestock != null and is_instance_valid(livestock) and d.get("lv") is Array:
		livestock.hub_mode = creatures != null and creatures.hub_mode
		livestock.on_hub_list(d["lv"], d.get("trough", {}))   # T419: gezaehmte Tiere und Troege (der Hub ist massgeblich)
	if loot != null and d.get("loot") is Array:   # T166/T188a: liegende Beute des Segments (Kennung des Hubs)
		loot.clear_all()
		for e in d["loot"]:
			var i := int(e.get("i", -1))
			if e.has("owner") and int(e["owner"]) != hub.my_id:   # T314: Beute eines anderen Beteiligten
				continue
			if i >= 0 and i < creatures.list.size():
				loot.drop(Creatures.kind_of(creatures.list[i]), Vector3(float(e["x"]), 0.0, float(e["z"])), str(e["id"]), 0.0)
	hub_seg_states += 1

## T188a: Segment betreten (Start in einem fremden Archipel oder nach einem Wechsel): beim Hub melden, bis zum Stand laufen die Tiere lokal.
func _hub_seg_enter() -> void:
	if hub == null:
		return
	hub.seg = _seg_arr()
	remote.my_seg = _seg_arr()
	creatures.hub_mode = false
	ponies.hub_mode = false
	hub.send({"t": "seg_enter", "seg": _seg_arr()})

func _on_seg_switched(_from: Vector2i, _to: Vector2i) -> void:
	_hub_seg_enter()

func _sync_time(t: Dictionary, force := false) -> void:
	if time_of_day == null:
		return
	var server := float(t["day"]) * 24.0 + float(t["hour"])
	# T368: neu beigetreten oder die Weltzeit wurde verstellt (Sprung > 1 h): der eigene Vorsprung verfaellt
	if force or (_server_hours >= 0.0 and absf(server - _server_hours) > 1.0):
		sleep_ahead = 0.0
	_server_hours = server
	var target := server + sleep_ahead
	if force or absf(target - time_of_day.total_hours()) > 0.01:
		time_of_day.day = int(floor(target / 24.0))
		time_of_day.hour = fposmod(target, 24.0)

## T368: fuer diesen Spieler auf den naechsten Morgen (06:00). Am Hub laeuft die Weltzeit weiter; der Vorsprung bleibt bis zum naechsten Beitritt.
func skip_to_morning() -> void:
	var before := time_of_day.total_hours()
	var m := Builder.morning_after(time_of_day.day, time_of_day.hour)
	time_of_day.day = m["day"]
	time_of_day.hour = m["hour"]
	if hub != null:
		sleep_ahead += time_of_day.total_hours() - before
	_fade_t = 2.0

## T476: Zeit je Hub-Nachricht messen (Hauptthread); die Arbeit selbst steht in _on_hub_message_inner.
func _on_hub_message(d: Dictionary) -> void:
	if net_stats == null:
		_on_hub_message_inner(d)
		return
	var t0 := Time.get_ticks_usec()
	_on_hub_message_inner(d)
	net_stats.note_msg(str(d.get("t", "?")), Time.get_ticks_usec() - t0, float(d.get("_rx_ms", 0.0)))

func _on_hub_message_inner(d: Dictionary) -> void:
	var my := hub.my_id
	if d.get("t", "") in ["seg_switch", "seg_denied", "seg_left"]:
		_segment_hub_message(d)
		return
	if d.get("t", "") == "module" and d.has("seg") and _seg_key_of(d) != builder.seg:
		_module_elsewhere(d)   # T213: Antwort auf eine eigene Operation in einem anderen Segment (Journal, Wechsel unterwegs)
		return
	if d.get("t", "") in ["creatures", "ponies", "pride", "pfeed", "phit", "chit", "cdamage", "loot", "loot_gone", "arrow", "blast", "seg_state", "ore", "ore_state", "lv_list", "lv_state", "lv_trough_state"] and d.has("seg") and not _for_my_seg(d):
		return   # T188a: verspaetet aus einem anderen Segment (der Hub schickt sonst nur, was zum eigenen Segment gehoert)
	match d.get("t", ""):
		"pos":
			for p in d["players"]:
				remote.apply_pos(p)
		"meal":   # T384: geteiltes Brot (der Hub hat die 6 m schon geprueft)
			if water_skin != null and str(d.get("food", "")) == "bread":
				water_skin.shared_bread(str(d.get("name", "Jemand")))
		"pvp_state", "pvp_ok", "pvp_dmg":
			pvp.on_msg(d)
		"players":
			remote.set_roster(d["players"], my)
			pvp.on_roster(d["players"])
			var who := str(d["player"]["name"])
			if int(d["player"]["id"]) != my:
				if d["event"] == "seg":   # T188a: Mitspieler hat das Segment gewechselt
					var ps: Array = RemotePlayers._seg_of(d["player"])
					chat.add_note("%s ist jetzt im Archipel %d / %d" % [who, ps[0], ps[1]])
				else:
					chat.add_note("%s %s" % [who, "ist beigetreten" if d["event"] == "join" else "ging"])
			_on_hub_online(true)
		"marks":   # T367: geteilte Markierungen eines Mitspielers
			map_view.mate_marks[int(d.get("id", 0))] = MapMarks.unpack(d.get("list", []))
		"smoke":   # T552: Rauchzeichen eines Mitspielers
			if signals != null:
				signals.on_hub(d)
		"chat":
			chat.add_line(str(d["name"]), str(d["text"]))
		"mail", "mail_sent", "mail_no", "mailboxes":   # T485/T500: Briefmoewe
			mail.on_hub(d)
		"creatures":   # T133: Stand der Kreaturen vom Hub (nur die geweckten Reviere in der Naehe)
			creatures.hub_mode = true
			creatures.apply_hub(d["list"], bool(d.get("full", false)), d.get("roster", []) if d.get("roster") is Array else [])
		"ponies":   # T130: Stand der Ponys vom Hub
			ponies.hub_mode = true
			ponies.apply_hub(d["list"], bool(d.get("full", false)))
		"pride":   # T132: Reiter eines Ponys hat gewechselt (an alle)
			var ri := int(d["i"])
			if ri >= 0 and ri < ponies.list.size():
				ponies.list[ri]["rider"] = int(d["rider"])
				if int(d["rider"]) == my and player.riding_pony < 0:
					_start_ride(ri)
				elif int(d["rider"]) == 0 and player.riding_pony == ri:
					_end_ride()
				elif int(d["rider"]) != my and player.riding_pony == ri:
					_lose_ride()   # T509: jemand anderes sitzt darauf
		"pmount", "pdismount", "pnudge":   # abgelehnt (nur an mich)
			if not d.get("ok", true):
				ui.flash(str(d.get("reason", "Aufsteigen abgelehnt")))
				if d["t"] == "pmount" and player.riding_pony >= 0 and int(d.get("i", -1)) == player.riding_pony:
					_lose_ride()   # T509: Weiterreiten nach dem Wiederverbinden abgelehnt
		"pfeed":   # T131: Gabe bestaetigt (an alle in der Naehe) oder abgelehnt (nur an mich)
			if d.get("ok", false):
				ponies.on_hub_feed(int(d["i"]), int(d["feeds"]), float(d["trust"]), bool(d.get("rideable", false)))
				if int(d.get("by_id", -1)) == my:
					pony_interact.on_my_feed_confirmed(int(d["i"]), int(d["feeds"]))   # das Flachs wird NUR hier abgezogen
			else:
				ui.flash(str(d.get("reason", "Gabe abgelehnt")))
		"phit":
			if not d.get("ok", false):
				ui.flash(str(d.get("reason", "Treffer abgelehnt")))
		"arrow":   # T152: Pfeil eines anderen Spielers (nur Anzeige)
			if int(d.get("by_id", -1)) != my:
				bow.spawn_remote(Vector3(float(d["x"]), float(d["y"]), float(d["z"])), Vector3(float(d["vx"]), float(d["vy"]), float(d["vz"])))
		"blast":
			if bow != null:
				bow.show_blast(Vector3(float(d["x"]), float(d["y"]), float(d["z"])))   # T241: Explosion eines Mitspielers
		"chit":
			if d.get("ok", false):
				creatures.on_hub_hit(int(d["i"]), float(d["hp"]), bool(d["killed"]), float(d["x"]), float(d["z"]), bool(d.get("dodged", false)))
				var li := creatures.local_of(int(d["i"]))   # T234
				var lid := str(d.get("loot", ""))
				if d.get("loot_for") is Dictionary:   # T314: Beute je Beteiligtem - nur die eigene (keine, wenn ich nicht getroffen habe)
					lid = str(d["loot_for"].get(str(my), ""))
				if bool(d["killed"]) and lid != "":
					_quest_kill(li)   # T322: wer getroffen hat, dem zaehlt der Abschuss
				if bool(d["killed"]) and lid != "" and li >= 0 and li < creatures.list.size():   # T166: Beute mit der Kennung des Hubs
					loot.drop(Creatures.kind_of(creatures.list[li]), Vector3(float(d["x"]), 0.0, float(d["z"])), lid)
			else:
				if bool(d.get("dead", false)):
					creatures.on_hub_already_dead(int(d.get("i", -1)))   # T242: Logzeile, lokal tot
				ui.flash(str(d.get("reason", "Treffer abgelehnt")))
		"loot":   # T166: Antwort auf loot_take
			loot.on_hub_loot(d)
		"ore":   # T418: Antwort auf ore_mine (Ernte gebucht oder abgelehnt)
			if ore != null:
				ore.on_hub_ore(d)
		"trade_ask", "trade_wait", "trade_open", "trade_state", "trade_nak", "trade_done", "trade_end":   # T420
			if trade != null:
				trade.my_id = hub.my_id
				trade.on_message(d)
		"lv_tamed":
			if livestock != null: livestock.on_hub_tamed(d)
		"lv_collected":
			if livestock != null: livestock.on_hub_collected(d)
		"lv_trough":
			if livestock != null: livestock.on_hub_trough(d)
		"lv_trough_state":
			if livestock != null: livestock.on_hub_trough_state(int(d.get("uid", -1)), int(d.get("korn", 0)))
		"lv_state":
			if livestock != null and d.get("st") is Dictionary: livestock.on_hub_state(d["st"])
		"lv_list":
			if livestock != null: livestock.on_hub_list(d.get("animals", []), d.get("trough", {}))
		"ore_state":   # T418: ein anderer Spieler hat an einer Ader geerntet
			if ore != null:
				ore.on_hub_state([d])
		"loot_gone":
			loot.on_hub_gone(str(d.get("id", "")))
		"cdamage":
			creatures.on_hub_damage(int(d["i"]), player.global_position, bool(d.get("rock", false)))
		"time":
			_sync_time(d)
		"world_vote":   # T146: jemand beantragt eine Aenderung der Weltzeit/-jahreszeit/-wetters: alle werden gefragt
			world_vote.open(str(d["vid"]), str(d["by"]), str(d["text"]), float(d.get("secs", 30.0)))
		"world_wait":
			ui.flash("Antrag gestellt - warte auf Zustimmung (%d s)" % int(d.get("secs", 30)))
		"world_result":
			world_vote.close()
			if d.get("ok", false):
				if d.get("vid") != null:
					ui.flash("Angenommen: %s moechte %s" % [d.get("by", "?"), d.get("text", "")])
			else:
				ui.flash("Abgelehnt: %s" % str(d.get("reason", "")))
		"world_set":
			if str(d.get("what", "")) == "weather":
				debug_panel.apply_weather(str(d["kind"]))
			elif str(d.get("what", "")) == "season" and weather != null:
				weather.force_season(float(DebugPanel.SEASON_MID[int(d["i"])]))
			chat.add_note("(Weltregie) %s: %s" % [d.get("by", "?"), d.get("text", "")])
		"lights":   # T323: Leuchttuerme der ganzen Welt
			landmarks.hub_lights = d.get("list", [])
		"seg_state":   # T188a: Stand des betretenen Segments
			_apply_hub_seg(d)
		"resync":   # T114: der Hub hat save.json neu gelesen (externe Aenderung) und schickt den gueltigen Stand
			_apply_hub_state(d)
			if _for_my_seg(d):
				_restore_from_hub(d)
			_toast("Hub-Stand wurde neu geladen")
		"module":
			if d.get("rid") != null and (not d.get("ok", false) or int(d.get("by_id", -1)) == my):
				builder.release_reservation(int(d["rid"]))   # T124: Antwort auf EINE meiner Anfragen (Bestaetigungen anderer tragen deren rid)
			var replayed := _replay_answer(d)
			if not d.get("ok", false):
				var why := str(d.get("reason", "abgelehnt"))
				if d.get("retracted", false):   # T118: bestaetigtes Modul kollidierte nach einem Konflikt: zurueck, Material zurueck ins Inventar
					builder.apply_net_remove(int(d["uid"]), true)
				if replayed:
					return   # T408: Nachzug: einzeln ins Log, einmal gemeldet (Bilanz)
				ui.flash(why)
				chat.add_note("(Bauen) " + why)
				return
			var mine := int(d.get("by_id", -1)) == my
			match d["op"]:
				"place":
					var pc: Dictionary = (d["piece"] as Dictionary).duplicate()
					pc["pos"] = Vector3(pc["pos"][0], pc["pos"][1], pc["pos"][2])
					builder.apply_net_place(pc, mine)
					_give_state(int(pc["uid"]), _replay_state.get(int(pc["uid"])))   # T508
					_replay_state.erase(int(pc["uid"]))
				"replace":
					var rp: Dictionary = (d["piece"] as Dictionary).duplicate()
					rp["pos"] = Vector3(rp["pos"][0], rp["pos"][1], rp["pos"][2])
					builder.apply_net_remove(int(d["uid"]), mine)
					builder.apply_net_place(rp, mine)
					_give_state(int(rp["uid"]), _replay_state.get(int(rp["uid"])))   # T508
					_replay_state.erase(int(rp["uid"]))
				"move":   # T141: dieselbe uid, nur die Stelle (und Drehung) aendert sich
					var mp: Dictionary = (d["piece"] as Dictionary).duplicate()
					mp["pos"] = Vector3(mp["pos"][0], mp["pos"][1], mp["pos"][2])
					builder.apply_net_move(mp)
				"remove":
					var burnt_at: Vector3 = builder.piece_by_uid(int(d["uid"])).get("pos", Vector3.INF)
					builder.apply_net_remove(int(d["uid"]), mine)
					if d.get("burnt", false) and burnt_at != Vector3.INF:   # T353: Lagerfeuer am Hub verloschen - Asche, nichts zurueck
						builder.spawn_ash(burnt_at)
					elif mine and d.get("community", false):
						ui.flash("Gemeinschaftsbau abgerissen (ohne Erbauer) - kein Material zurueck")
				"set":
					builder.apply_net_set(int(d["uid"]), d["set"])
		"error":
			if str(d.get("reason", "")) == "Unbekannter Typ":
				print("Hub kennt eine Nachricht dieses Spiels nicht (aelterer Hub)")   # T552: keine Meldung im Bild, das Spiel laeuft weiter
			else:
				ui.flash(str(d.get("reason", "Fehler")))

## T213: Modul-Nachricht fuer ein Segment, dessen Module nicht geladen sind. Die Module dieses Segments bleiben unberuehrt (der Hub fuehrt sie,
## beim Betreten kommt sein Stand); fuer eine EIGENE Operation zaehlen Antwort (Journal, Reservierung) und Bestand wie im eigenen Segment.
func _module_elsewhere(d: Dictionary) -> void:
	var my := hub.my_id
	if d.get("rid") != null and (not d.get("ok", false) or int(d.get("by_id", -1)) == my):
		builder.release_reservation(int(d["rid"]))
	var replayed := _replay_answer(d)
	if not d.get("ok", false):
		if d.get("retracted", false):   # T118: bestaetigt, dann im Konflikt zurueckgezogen - Material zurueck wie im eigenen Segment
			builder.apply_cost_elsewhere({"op": "remove", "id": str(d.get("id", "")), "community": false})
		if replayed:
			return
		chat.add_note("(Bauen, Archipel %s) %s" % [_seg_key_of(d).replace("_", " / "), str(d.get("reason", "abgelehnt"))])
		return
	if int(d.get("by_id", -1)) == my:
		builder.apply_cost_elsewhere(d)

## T108: Verbinden: meta -> Sperre -> Stand laden. Gibt {ok, data, msg}; bei ok ist `link` gesetzt und
## haelt die Sperre (data leer = Welt noch ohne Stand). `ask` (Callable -> bool, awaitbar) beantwortet
## "lokalen Stand hochladen?" (nur gefragt, wenn der letzte Upload fehlschlug oder der Server weg war).
func _join_connect(url: String, welt: String, pw: String, who: String, ask: Callable) -> Dictionary:
	var l := WorldLink.new()
	l.configure(url, welt, pw, who)
	add_child(l)
	var m: Dictionary = await l.meta()
	if not m["ok"]:
		l.queue_free()
		return {"ok": false, "data": {}, "msg": WorldJoin.describe(m)}
	if m["data"].get("gesperrt", false):
		l.queue_free()
		return {"ok": false, "data": {}, "msg": WorldJoin.describe(m)}
	var a: Dictionary = await l.acquire()
	if not a["ok"]:
		l.queue_free()
		return {"ok": false, "data": {}, "msg": WorldJoin.describe(a) if int(a["status"]) != 409 else WorldJoin.describe({"status": 409, "data": a["data"], "error": ""})}
	var data := {}
	var use_local := false
	var note := ""
	var server_data := {}
	if m["data"].get("hat_stand", false):
		var g: Dictionary = await l.download()
		if not g["ok"]:
			await l.release()
			l.queue_free()
			return {"ok": false, "data": {}, "msg": "Serverstand nicht lesbar: %s" % str(g["error"])}
		server_data = g["data"]
	if WorldJoin.is_dirty(l.base_url, welt):
		# T115: nur die Datei DIESER Welt (nie der Einzelspieler-Stand) und nur, wenn Seed und Weltform zum Server passen
		var loc := Savegame.read(WorldJoin.cache_path(l.base_url, welt))
		if loc["ok"]:
			var why := WorldJoin.world_differs(loc["data"], server_data) if not server_data.is_empty() else ""
			if why != "":
				note = "Lokaler Stand wird nicht hochgeladen: " + why
			else:
				_ask_ctx = WorldJoin.ask_text(WorldJoin.dirty_base(l.base_url, welt), l.rev if not server_data.is_empty() else int(m["data"].get("rev", 0)))
				if await ask.call():
					use_local = true
					data = loc["data"]
	if not use_local:
		data = server_data
	if link != null:
		link.queue_free()
	link = l
	_upload_on_start = use_local
	if not use_local:
		WorldJoin.mark_dirty(l.base_url, welt, false)
	WorldJoin.save_cfg(l.base_url, welt, who)
	if not data.is_empty():
		_adopt_save(data)
	if note != "":
		_join_note = note
	return {"ok": true, "data": data, "msg": "Verbunden mit %s" % welt if note == "" else "Verbunden mit %s. %s" % [welt, note], "note": note}

var _ask_ctx := {}   ## T122: Text und Vorgabe der Nachfrage "lokalen Stand hochladen?" (WorldJoin.ask_text)

func _adopt_save(d: Dictionary) -> void:
	pending_save = d
	Savegame.adopt_gen(pending_save, config)   # T88
	config.world_seed = int(pending_save["seed"])
	config.ridge_soft = Savegame.gen_ridge_soft(pending_save)   # T77: alte Spielstaende behalten ihr Gelaende
	config.peak_round = Savegame.gen_peak_round(pending_save)   # T103: ebenso die Gipfelform
	config.islands = Savegame.gen_islands(pending_save)   # T300: alte Welten bleiben ueberall Heimat-Typ
	config.rivers = Savegame.gen_rivers(pending_save)   # T380: alte Welten bekommen keine Flussrinnen
	config.world2 = Savegame.gen_world2(pending_save)   # T426: alte Welten bekommen keinen Kleinkram
	config.shapes = Savegame.gen_shapes(pending_save)   # T547: alte Welten behalten ihr Gelaende

var _menu_msg := ""

## --join <url>: ohne Menue verbinden. false = nicht verbunden (Hinweis steht in _menu_msg / _join_note).
func _join_cli(cli: PackedStringArray, ji: int) -> bool:
	var cfg := WorldJoin.load_cfg()
	var welt: String = cli[cli.find("--join-welt") + 1] if cli.find("--join-welt") >= 0 and cli.size() > cli.find("--join-welt") + 1 else cfg["welt"]
	var pw: String = cli[cli.find("--join-pw") + 1] if cli.find("--join-pw") >= 0 and cli.size() > cli.find("--join-pw") + 1 else OS.get_environment("PROCWORLD_PW")
	var who: String = cli[cli.find("--join-name") + 1] if cli.find("--join-name") >= 0 and cli.size() > cli.find("--join-name") + 1 else cfg["name"]
	var local := cli.has("--join-local")
	var r: Dictionary = await _join_connect(cli[ji + 1], welt, pw, who, func(): return local)
	if r["ok"]:
		_join_note = r["msg"]
	else:
		_menu_msg = r["msg"]
		_join_note = r["msg"]
	return r["ok"]

## T350: Startbildschirm (ui/start_screen.gd): Weiterspielen, Welt waehlen, Neue Welt (Einzelspieler oder im Hub), Optionen, Beenden.
## Die Tafel meldet eine Wahl (`action`), hier wird sie ausgefuehrt. Kehrt zurueck, sobald eine Welt feststeht (config, pending_save, hub/link).
var start_screen: StartScreen
var solo_path := ""   ## T350: Spielstand der laufenden Einzelspieler-Welt ("" = user://savegame.json wie bisher)
var menu_quit := func(): get_tree().quit()   ## Pruefungen ersetzen das Beenden

func _start_menu() -> void:
	var sc := StartScreen.new()
	start_screen = sc
	add_child(sc)
	menu_nodes = sc.nodes
	var cfg := WorldJoin.load_cfg()
	var pwcfg := WorldJoin.load_pw()   # T145
	(sc.nodes["welt"] as LineEdit).text = cfg["welt"]
	(sc.nodes["pw"] as LineEdit).text = pwcfg["pw"]
	(sc.nodes["pw_keep"] as CheckBox).button_pressed = pwcfg["remember"]
	if _menu_msg != "":
		sc.show_info("info", _menu_msg, true)
		sc.show_info("main_info", _menu_msg, true)
	sc.fill_solo(SoloWorlds.list())
	var cont := _continue_target()
	sc.set_continue(cont["text"], cont["ok"])
	while true:
		await get_tree().process_frame
		var a := sc.take_action()
		if a.is_empty():
			continue
		var done := false
		match str(a["do"]):
			"quit":
				menu_quit.call()
			"continue":
				done = await _menu_continue(sc, cont)
			"solo":
				done = _menu_solo(a["entry"], sc)
			"new":
				done = await _menu_new(sc)
			"hub_list":
				await _menu_hub_list(sc)
			"join":
				done = await _menu_join(sc)
			"delete_ask":
				_menu_delete_ask(sc, a)
			"delete_do":
				await _menu_delete_do(sc, a)
				cont = _continue_target()
				sc.set_continue(cont["text"], cont["ok"])
			"trash_open":
				sc.open_trash(SoloWorlds.trash_list())
			"trash_restore":
				var rr := SoloWorlds.restore(str(a["folder"]))
				sc.fill_trash(SoloWorlds.trash_list())
				sc.show_info("trash_info", ("Welt '%s' wiederhergestellt" % rr["entry"]["name"]) if rr["ok"] else str(rr["error"]), not rr["ok"])
				sc.fill_solo(SoloWorlds.list())
				cont = _continue_target()
				sc.set_continue(cont["text"], cont["ok"])
			"trash_empty_ask":
				sc.ask_delete("trash_empty", "", SoloWorlds.trash_list().size())
		if done:
			break
	start_screen = null
	sc.queue_free()

## T404: Loeschen anfragen (Knopf oder Entf). Vorabpruefungen mit klarer Meldung, erst dann die Rueckfrage mit Namen.
func _menu_delete_ask(sc: StartScreen, a: Dictionary) -> void:
	var nm := str(a.get("name", ""))
	if str(a["mode"]) == "solo":
		var err := SoloWorlds.delete_error(nm)
		if err != "":
			sc.show_info("solo_info", err, true)
			return
		sc.ask_delete("solo", nm)
		return
	var names := sc.hub_names()
	if nm == "" or not names.has(nm):
		sc.show_info("info", "Welt aus der Liste waehlen (Name im Feld 'Welt'), dann loeschen", true)
		return
	if names.size() <= 1:
		sc.show_info("info", "Das ist die letzte Welt", true)
		return
	var n := sc.hub_players(nm)
	if n > 0:
		sc.show_info("info", "Es spielen noch %d Mitspieler - erst rausgehen lassen" % n, true)
		return
	sc.ask_delete("hub", nm)

## T404: Loeschen ausfuehren, nachdem der Name getippt wurde. Falscher Name: nichts passiert.
func _menu_delete_do(sc: StartScreen, a: Dictionary) -> void:
	var mode := str(a["mode"])
	if mode == "trash_empty":
		var k := SoloWorlds.empty_trash()
		sc.close_delete()
		sc.fill_trash([])
		sc.show_info("trash_info", "Papierkorb geleert (%d Welt(en) endgueltig geloescht)" % k)
		return
	var nm := str(a["name"])
	if str(a["typed"]) != nm:
		sc.show_info("del_info", "Der Name stimmt nicht - es wurde nichts geloescht", true)
		return
	if mode == "solo":
		var r := SoloWorlds.trash(nm)
		sc.close_delete()
		if not r["ok"]:
			sc.show_info("solo_info", str(r["error"]), true)
			return
		sc.fill_solo(SoloWorlds.list())
		sc.show_info("solo_info", "Welt '%s' geloescht (im Papierkorb: %s/%s)" % [nm, SoloWorlds.TRASH, str(r["path"]).get_file()])
		return
	var ep := WorldJoin.hub_endpoint((sc.nodes["url"] as LineEdit).text)
	sc.show_info("del_info", "Frage den Hub ...")
	var r: Dictionary = await HubQuery.ask(get_tree(), ep[0], ep[1], ep[2], {"t": "world_delete", "welt": nm, "anlege_pw": str(a["pw"]),
		"name": (sc.nodes["name"] as LineEdit).text.strip_edges(), "protocol": Updater.proto()}, "world_delete")
	if not r["ok"]:
		sc.show_info("del_info", str(r["error"]), true)
		return
	var d: Dictionary = r["data"]
	if not d.get("ok", false):
		sc.show_info("del_info", str(d.get("reason", "abgelehnt")), true)
		return
	sc.close_delete()
	sc.fill_hub(d.get("worlds", []))
	if (sc.nodes["welt"] as LineEdit).text.strip_edges() == nm:
		(sc.nodes["welt"] as LineEdit).text = ""
	sc.show_info("info", "Welt '%s' auf dem Hub geloescht (endgueltig, nicht im Papierkorb)" % nm)

## Was "Weiterspielen" startet: die zuletzt gespielte Welt (join.cfg [start]), sonst der bisherige Einzelspieler-Stand. {ok, text, mode, entry}.
func _continue_target() -> Dictionary:
	var last := WorldJoin.load_last()
	if last["mode"] == "solo":
		var e := SoloWorlds.find(last["welt"])
		if not e.is_empty():
			return {"ok": true, "text": "Einzelspieler: %s" % e["name"], "mode": "solo", "entry": e}
	elif last["mode"] == "hub" and last["welt"] != "":
		return {"ok": true, "text": "Im Hub: %s" % last["welt"], "mode": "hub", "entry": last}
	var saved := Savegame.read()
	if saved["ok"] and Savegame.adopt_gen(saved["data"], WorldConfig.new()):
		return {"ok": true, "text": "Einzelspieler: bisherige Welt (Seed %d)" % int(saved["data"]["seed"]), "mode": "solo", "entry": SoloWorlds.find(SoloWorlds.LEGACY_NAME)}
	if FileAccess.file_exists(Savegame.PATH):
		return {"ok": false, "text": "Spielstand nicht lesbar: %s" % (saved["error"] if not saved["ok"] else "ohne Welt-Parameter"), "mode": ""}
	return {"ok": false, "text": "Noch kein Spielstand - leg unter 'Neue Welt' eine an", "mode": ""}

func _menu_continue(sc: StartScreen, cont: Dictionary) -> bool:
	if not cont["ok"]:
		return false
	if cont["mode"] == "solo":
		return _menu_solo(cont["entry"], sc)
	# Hub: mit gemerktem Passwort direkt, sonst auf der Seite "Welt waehlen" nach dem Passwort fragen
	(sc.nodes["welt"] as LineEdit).text = str(cont["entry"]["welt"])
	if WorldJoin.load_pw()["remember"]:
		sc.show_info("main_info", "Verbinde mit %s ..." % cont["entry"]["welt"])
		var ok: bool = await _menu_join(sc)
		if not ok:
			sc.show_info("main_info", str((sc.nodes["info"] as Label).text), true)
		return ok
	sc.open("waehlen", sc.nodes["continue"])
	sc.set_mode("waehlen", false)
	(sc.nodes["pw"] as LineEdit).grab_focus()
	sc.show_info("info", "Passwort fuer %s eingeben, dann Beitreten." % cont["entry"]["welt"])
	return false

## Einzelspieler-Welt starten: vorhandener Stand wird geladen, sonst entsteht sie neu aus Seed und Weltform der Liste.
func _menu_solo(e: Dictionary, sc: StartScreen) -> bool:
	if e.is_empty():
		return false
	var path := str(e["file"])
	var saved := Savegame.read(path)
	if saved["ok"]:
		var probe := WorldConfig.new()
		if not Savegame.adopt_gen(saved["data"], probe):
			sc.show_info("solo_info", "Spielstand ohne Welt-Parameter - nicht fortsetzbar", true)
			return false
		_adopt_save(saved["data"])
	elif FileAccess.file_exists(path):
		sc.show_info("solo_info", "Spielstand nicht lesbar: %s" % str(saved["error"]), true)
		return false
	else:
		config.apply_preset(StringName(str(e.get("preset", "archipel_gross"))))
		config.world_seed = int(e.get("seed", 1337))
	solo_path = "" if e.get("legacy", false) else path
	if not e.get("legacy", false):
		SoloWorlds.touch(str(e["name"]))
	WorldJoin.save_last("solo", str(e["name"]))
	return true

func _menu_new(sc: StartScreen) -> bool:
	var nm := (sc.nodes["new_name"] as LineEdit).text.strip_edges()
	var seed_text := (sc.nodes["seed"] as LineEdit).text
	if sc.solo_mode["neu"]:
		var r := SoloWorlds.add(nm, Savegame.parse_seed(seed_text), sc.preset_id())
		if not r["ok"]:
			sc.show_info("new_info", r["error"], true)
			return false
		return _menu_solo(r["entry"], sc)
	# Im Hub: Vorpruefung hier (gleiche Regeln), entscheiden tut der Hub
	var err := SoloWorlds.name_error(nm)
	var pw := (sc.nodes["new_pw"] as LineEdit).text
	if err == "" and pw.length() < 6:
		err = "Passwort zu kurz (mindestens 6 Zeichen)"
	if err == "" and pw != (sc.nodes["new_pw2"] as LineEdit).text:
		err = "Die beiden Passwoerter sind verschieden"
	if err != "":
		sc.show_info("new_info", err, true)
		return false
	config.apply_preset(sc.preset_id())
	config.world_seed = Savegame.parse_seed(seed_text)
	var ep := WorldJoin.hub_endpoint((sc.nodes["url"] as LineEdit).text)
	sc.show_info("new_info", "Frage den Hub ...")
	(sc.nodes["new"] as Button).disabled = true
	var r: Dictionary = await HubQuery.ask(get_tree(), ep[0], ep[1], ep[2], {"t": "world_create", "welt": nm, "passwort": pw, "anlege_pw": (sc.nodes["create_pw"] as LineEdit).text,
		"seed": config.world_seed, "gen": Savegame.gen_of(config), "name": (sc.nodes["name"] as LineEdit).text.strip_edges(), "protocol": Updater.proto()}, "world_create")
	(sc.nodes["new"] as Button).disabled = false
	if not r["ok"]:
		sc.show_info("new_info", r["error"], true)
		return false
	if not r["data"].get("ok", false):
		sc.show_info("new_info", str(r["data"].get("reason", "abgelehnt")), true)
		sc.fill_hub(r["data"].get("worlds", []))
		return false
	sc.fill_hub(r["data"].get("worlds", []))
	(sc.nodes["welt"] as LineEdit).text = nm
	(sc.nodes["pw"] as LineEdit).text = pw
	sc.show_info("new_info", "Welt '%s' im Hub angelegt - trete bei ..." % nm)
	var ok: bool = await _menu_join(sc, true)
	if not ok:
		sc.show_info("new_info", str((sc.nodes["info"] as Label).text), true)
	return ok

## Weltliste vom Hub holen. Fehlschlag: Meldung, Liste bleibt wie vorher.
func _menu_hub_list(sc: StartScreen) -> void:
	var ep := WorldJoin.hub_endpoint((sc.nodes["url"] as LineEdit).text)
	sc.show_info("info", "Hole die Liste vom Hub ...")
	var r: Dictionary = await HubQuery.ask(get_tree(), ep[0], ep[1], ep[2], {"t": "worlds", "protocol": Updater.proto()}, "worlds", 5.0)
	if not r["ok"]:
		sc.show_info("info", r["error"], true)
		return
	sc.fill_hub(r["data"].get("worlds", []))
	sc.show_info("info", "%d Welten im Hub - Welt anklicken, Passwort eingeben, Beitreten." % (r["data"].get("worlds", []) as Array).size())

## Beitreten (Hub oder, unter Optionen > Erweitert, Stufe 1). true = verbunden, die Welt kann entstehen.
func _menu_join(sc: StartScreen, fresh := false) -> bool:
	var n := sc.nodes
	var join_btn: Button = n["join"]
	var info_key := "info"
	join_btn.disabled = true
	sc.show_info(info_key, "Verbinde ...")
	var ask := func() -> bool:
		if _ask_ctx.get("load_default", false):   # T122: fremde Arbeit auf dem Server -> "Serverstand laden" ist der erste, vorgewaehlte Knopf
			return not await _menu_ask(n["choose_hub_box"], _ask_ctx["text"], "Serverstand laden", "Trotzdem hochladen (ueberschreibt)")
		return await _menu_ask(n["choose_hub_box"], _ask_ctx["text"], "Lokalen Stand hochladen", "Serverstand laden")
	var r: Dictionary
	var welt := (n["welt"] as LineEdit).text.strip_edges()
	var who := (n["name"] as LineEdit).text.strip_edges()
	if (n["hub"] as CheckBox).button_pressed:
		if not fresh:
			config.apply_preset(sc.preset_id())   # falls die Hub-Welt noch leer ist: diese Form und dieser Seed
			config.world_seed = Savegame.parse_seed((n["seed"] as LineEdit).text)
		var ep := WorldJoin.hub_endpoint((n["url"] as LineEdit).text)
		r = await _hub_connect(ep[0], ep[1], who, welt, (n["pw"] as LineEdit).text, ep[2])
	else:
		r = await _join_connect((n["url"] as LineEdit).text, welt, (n["pw"] as LineEdit).text, who, ask)
	join_btn.disabled = false
	sc.show_info(info_key, r["msg"], not r["ok"])
	if not r["ok"]:
		return false
	WorldJoin.save_pw((n["pw_keep"] as CheckBox).button_pressed, (n["pw"] as LineEdit).text)   # T145: nur nach gelungenem Verbinden
	if hub != null:
		WorldJoin.save_last("hub", welt, (n["url"] as LineEdit).text.strip_edges())
		if not pending_save.is_empty():
			_adopt_save(pending_save)   # eigener Spielerstand dieser Hub-Welt (Seed passt)
	elif pending_save.is_empty():
		config.apply_preset(sc.preset_id())   # leere Welt auf dem Server: neue Welt, Upload beim ersten Speichern
		config.world_seed = Savegame.parse_seed((n["seed"] as LineEdit).text)
	return true

## T350: Seite des Startbildschirms oeffnen (Pruefungen und Render).
func menu_show(pg: String) -> void:
	if start_screen != null:
		if pg.begins_with("hub_"):
			start_screen.open(pg.substr(4))
			start_screen.set_mode(pg.substr(4), false)
			(start_screen.nodes["%s_tab_hub" % pg.substr(4)] as Button).grab_focus()
		else:
			start_screen.open(pg)

var cli_args := PackedStringArray()   # T108: ersetzt die Kommandozeile (nur Tests)
var menu_nodes := {}   # T108: fuer Tests/Render

## T127: Voreinstellung des gewaehlten Menueeintrags ueber den Namen (Metadaten), nie ueber die Listenposition.
static func _preset_of(opt: OptionButton) -> StringName:
	return StringName(opt.get_item_metadata(opt.selected))

## Zwei-Knopf-Frage im Menue; true = erster Knopf.
func _menu_ask(box: Control, text: String, yes: String, no: String) -> bool:
	var lab := Label.new()
	lab.text = text
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD
	var b1 := Button.new()
	b1.text = yes
	var b2 := Button.new()
	b2.text = no
	for n in [lab, b1, b2]:
		box.add_child(n)
	var res := [0]
	b1.grab_focus()   # erster Knopf ist die Vorgabe (Enter)
	b1.pressed.connect(func(): res[0] = 1)
	b2.pressed.connect(func(): res[0] = 2)
	while res[0] == 0:
		await get_tree().process_frame
	for n in [lab, b1, b2]:
		n.queue_free()
	return res[0] == 1

func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(config.size_m * 14.0, config.size_m * 14.0)  # T24: bis zum Dunsthorizont, keine sichtbare Kante
	var mat := _water_material()
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = mat
	water.position = Vector3(0, terrain.water_level, 0)
	add_child(water)

## T26: Meer und Seen teilen shaders/water.gdshader; je Flaeche eine Materialinstanz, gleiche Uniforms.
var water_materials: Array[ShaderMaterial] = []

func _water_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	water_materials.append(m)
	return m

## Je See eine eigene Fläche auf dessen Überlaufhöhe, an der Uferlinie ans Gelände geschnitten (T99, vorher ein Quad pro Seezelle).
func _build_lakes() -> void:
	lakes_node = _lake_meshes(terrain)
	add_child(lakes_node)
	segment_lake_material(lakes_node)

## T174: Seeflaechen ohne Material (auch im Vorbau-Thread). Das Material setzt segment_lake_material() im Hauptthread.
static func _lake_meshes(field: HeightField) -> Node3D:
	var node := Node3D.new()
	node.name = "Lakes"
	for k in field.lake_map.lakes.size():
		var surf := field.lake_map.surface_arrays(k, field.heights)
		if (surf["idxs"] as PackedInt32Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surf["verts"]
		arrays[Mesh.ARRAY_NORMAL] = surf["norms"]
		arrays[Mesh.ARRAY_INDEX] = surf["idxs"]
		TerrainChunks.clean_surface(arrays, "See %d" % k)   # T475
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "Lake%d" % k
		mi.mesh = mesh
		node.add_child(mi)
	var falls := Waterfalls.build(field)   # T351: Wasserfaelle an steilen Seeueberlaeufen (reine Ableitung aus dem Gelaende)
	if falls != null:
		node.add_child(falls)
	var cascades := Waterfalls.build_cascades(field)   # T417: kleine Ueberlaeufe als Kaskaden
	if cascades != null:
		node.add_child(cascades)
	if field.rivers != null:
		node.add_child(field.rivers.mesh_node(field))   # T380
		if field.rivers.ponds != null:
			field.rivers.ponds.add_meshes(node)   # T547
	return node

## Ein Wassermaterial fuer alle Seen eines Segments (in water_materials, damit Zeit/Wetter-Uniforms es erreichen).
## T547: Tuempel stehen still, Wasser je Inseltyp (Ponds.WATERS); alle anderen Seen wie bisher.
func _water_mat_of(mi: Node) -> ShaderMaterial:
	if not mi.name.begins_with("LakePond"):
		return _lake_mat
	if _pond_mat == null:
		_pond_mat = _water_material()
		var water: Dictionary = Ponds.WATERS[IslandShapes.of(terrain.config).get("water", &"moor")]
		for u: String in water:
			_pond_mat.set_shader_parameter(u, water[u])
	return _pond_mat

func segment_lake_material(node: Node3D) -> void:
	if _lake_mat == null:
		_lake_mat = _water_material()
	for mi in node.get_children():
		if mi is MeshInstance3D and mi.name.begins_with("Lake"):   # nicht die Bruchlinie des Eises (T175)
			(mi as MeshInstance3D).material_override = _water_mat_of(mi)
	var falls := node.get_node_or_null(Waterfalls.NODE_NAME)   # T351
	if falls != null:
		if _fall_mat == null:
			_fall_mat = Waterfalls.make_material()   # nicht in water_materials (T26-Selbstpruefung erwartet dort Meer + Seen); Zeit ueber _set_water
		Waterfalls.apply_material(falls, _fall_mat)
	var casc := node.get_node_or_null(Waterfalls.CASCADE_NODE)   # T417
	if casc != null:
		if _fall_mat == null:
			_fall_mat = Waterfalls.make_material()
		Waterfalls.apply_material(casc, _fall_mat)
	var streams := node.get_node_or_null(Rivers.NODE_NAME)   # T380
	if streams != null:
		if _river_mat == null:
			_river_mat = ShaderMaterial.new()
			_river_mat.shader = load("res://shaders/river.gdshader")
		for mi in streams.get_children():
			(mi as MeshInstance3D).material_override = _river_mat

func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.45, 0.75)
	sky_mat.sky_horizon_color = Color(0.70, 0.78, 0.86)
	sky_mat.ground_horizon_color = Color(0.62, 0.66, 0.70)
	sky_mat.sun_angle_max = SUN_GLOW_DEG
	sky_mat.sun_curve = SUN_CURVE
	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# T24: Distanzdunst. Exponentialer Nebel (Dichte je Meter), Himmelsfarbe am Horizont mischt
	# sich mit ein (aerial perspective), Sonnenseite hellt auf (sun scatter).
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = FOG_BEGIN
	env.fog_depth_end = FOG_END
	env.fog_depth_curve = FOG_CURVE
	env.fog_light_color = Color(0.70, 0.76, 0.84)
	env.fog_density = FOG_MAX
	env.fog_aerial_perspective = FOG_AERIAL
	env.fog_sun_scatter = FOG_SUN_SCATTER
	env.fog_sky_affect = FOG_SKY_AFFECT
	env.ssao_enabled = true
	Graphics.soften_env(env)   # T256: weicheres Licht (Kontaktschatten, sanfter Glanz)

	var node := WorldEnvironment.new()
	node.name = "Environment"
	node.environment = env
	add_child(node)

func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-32, -125, 0)
	sun.light_energy = 1.2
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.light_angular_distance = SUN_DISC_DEG
	Graphics.soften_sun(sun)   # T256
	add_child(sun)

func _build_moon() -> void:
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_energy = 0.0
	moon.light_color = Color(0.55, 0.68, 1.0)
	add_child(moon)

func _build_time_of_day() -> void:
	time_of_day = TimeOfDay.new()
	time_of_day.name = "TimeOfDay"
	add_child(time_of_day)
	time_of_day.setup(sun, env, sky_mat, moon)
	weather = Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(config.world_seed, time_of_day, env, terrain.terrain_material, vegetation.grass_material, flowers, vegetation.tree_material)
	weather.cover_ruins = ruins
	weather.terrain = terrain   # T389
	if pois != null:
		pois.weather = weather   # T426: Rauchsaeulen ziehen mit dem Wind

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 58.0
	camera.far = 8000.0
	add_child(camera)
	camera.position = _overview_position()
	camera.look_at(Vector3(0, 40, 0))
	camera.current = true

func _overview_position() -> Vector3:
	var s := config.size_m
	return Vector3(0.39 * s, 0.24 * s, 0.43 * s)

## Sucht eine flache Stelle knapp über dem Wasser — für eine Küstenansicht.
func _coast_point() -> Vector3:
	var n := config.resolution
	var best := Vector3.ZERO
	var best_score := 1e9
	for j in range(4, n - 4, 3):
		for i in range(4, n - 4, 3):
			var h := terrain.heights[j * n + i]
			if h < terrain.water_level + 2.0 or h > terrain.water_level + 14.0:
				continue
			var x := (i - n * 0.5) * terrain.cell
			var z := (j - n * 0.5) * terrain.cell
			var slope := absf(terrain.heights[j * n + i + 1] - terrain.heights[j * n + i - 1])
			var score := slope + absf(h - (terrain.water_level + 6.0)) * 0.1
			if score < best_score:
				best_score = score
				best = Vector3(x, h, z)
	return best

## Echte Seezelle nahe dem Schwerpunkt (Schwerpunkt kann bei Ringseen an Land liegen).
func _lake_anchor(lake: Dictionary) -> Vector3:
	var n := config.resolution
	var sum := Vector2.ZERO
	for c: int in lake["cells"]:
		sum += Vector2((c % n) - n * 0.5, (c / n) - n * 0.5)
	sum /= float(lake["cells"].size())
	var best := Vector2.ZERO
	var best_d := 1e18
	for c: int in lake["cells"]:
		var p := Vector2((c % n) - n * 0.5, (c / n) - n * 0.5)
		var d := p.distance_squared_to(sum)
		if d < best_d:
			best_d = d
			best = p
	return Vector3(best.x * terrain.cell, lake["level"], best.y * terrain.cell)

## Größter See (>2000 m²) mit freier Kamerasicht: [Ziel, Kamera].
func _lake_shot() -> Array:
	var order: Array = terrain.lake_map.lakes.duplicate()
	order.sort_custom(func(a, b): return a["area"] > b["area"])
	for lake in order:
		if lake["area"] < 2000.0:
			break
		var anchor := _lake_anchor(lake)
		var cam := _lake_camera(anchor)
		if cam.y < anchor.y + 250.0:
			return [anchor, cam]
	var fallback := _lake_anchor(order[0])
	return [fallback, fallback + Vector3(0, 300, 1)]

## Kamera über dem See: probiert Richtung/Abstand/Höhe durch und nimmt die
## erste Pose mit freier Sichtlinie zum Seezentrum (Gelände immer darunter).
func _lake_camera(lake: Vector3) -> Vector3:
	for dist in [90.0, 140.0, 200.0]:
		for up in [45.0, 80.0, 120.0]:
			for a in 16:
				var ang := float(a) / 16.0 * TAU
				var p := lake + Vector3(cos(ang) * dist, up, sin(ang) * dist)
				if p.y < terrain.height_at(p.x, p.z) + 15.0:
					continue
				var clear := true
				for k in range(1, 20):
					var q := p.lerp(lake + Vector3(0, 2, 0), float(k) / 20.0)
					if q.y < terrain.height_at(q.x, q.z) + 3.0:
						clear = false
						break
				if clear:
					return p
	return lake + Vector3(0, 300, 1)

## Baumgruppe mit den meisten Nachbarn im Umkreis: [Ziel, Kamera].
func _forest_shot() -> Array:
	var xf := vegetation.tree_xf
	if xf.is_empty():
		return [Vector3.ZERO, Vector3(0, 100, 100)]
	var best := 0
	var best_n := -1
	for k in range(0, xf.size(), maxi(1, xf.size() / 300)):
		var c := 0
		for t in xf:
			if t.origin.distance_squared_to(xf[k].origin) < 1600.0:
				c += 1
		if c > best_n:
			best_n = c
			best = k
	var target: Vector3 = xf[best].origin + Vector3(0, 5, 0)
	for a in 16:
		var ang := float(a) / 16.0 * TAU
		var p := target + Vector3(cos(ang) * 55.0, 0, sin(ang) * 55.0)
		p.y = terrain.height_at(p.x, p.z) + 14.0
		if p.y > terrain.height_at(p.x, p.z) + 8.0 and terrain.height_at(p.x, p.z) > terrain.water_level:
			return [target, p]
	return [target, target + Vector3(40, 25, 40)]

## Wiese mit viel Nah-Gras: [Kamera auf Augenhöhe, Ziel].
func _meadow_shot() -> Array:
	var best := Vector2.ZERO
	var best_n := -1
	var tries := 0
	for j in range(-400, 401, 50):
		for i in range(-400, 401, 50):
			var h := terrain.height_at(i, j)
			if h < terrain.water_level + 3.0 or h > 60.0 or vegetation.slope_at(i, j) > 0.15:
				continue
			var n := 0
			for k in range(0, 10):
				var a := float(k) / 10.0 * TAU
				var x := i + cos(a) * 12.0
				var z := j + sin(a) * 12.0
				if terrain.moisture_at(x, z) > 0.6 and vegetation.slope_at(x, z) < 0.3:
					n += 1
			if n > best_n:
				best_n = n
				best = Vector2(i, j)
	var cam := Vector3(best.x, terrain.height_at(best.x, best.y) + 1.7, best.y)
	var tgt := Vector3(best.x + 30.0, cam.y - 3.5, best.y + 10.0)
	return [cam, tgt]

## Mittlere Grünigkeit g - (r+b)/2 im unteren Bilddrittel (0..1). Ein reiner
## Grün-Anteil sättigt auf Wiesen bei 1,0 (das Gelände ist selbst grün) und
## unterscheidet nicht; die mittlere Grünigkeit steigt mit sattem Gras.
func _greenness_lower_third(img: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(img.get_height() * 2 / 3, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			sum += c.g - (c.r + c.b) * 0.5
			n += 1
	return sum / float(n)

## Hütte im Render: meldet jedes abgelehnte Modul samt Grund.
func _hut_place(bld: Builder, id: StringName, aim: Vector3, rotation: int = 0) -> void:
	var uid := bld.place(id, aim, rotation)
	if uid < 0:
		print("HUT_REJECT ", id, " aim ", aim, " grund ", bld.message, " snap ", bld.snap(id, aim, 0))
	else:
		print("HUT_OK ", id, " ", bld.piece_by_uid(uid)["pos"], " rot ", bld.piece_by_uid(uid)["rot"])

func _render_extra(out_dir: String) -> void:
	# T7: Wiese auf Augenhöhe, mit und ohne Gras.
	var meadow := _meadow_shot()
	camera.position = meadow[0]
	camera.look_at(meadow[1])
	vegetation.update_near_grass(meadow[0])
	var shares := []
	for with_grass in [true, false]:
		vegetation.grass.visible = with_grass
		vegetation.grass_near.visible = with_grass
		for i in 8:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		shares.append(_greenness_lower_third(img))
		if with_grass:
			img.save_png(out_dir.path_join("10_meadow_grass.png"))
			print("DRAWCALLS 10_meadow_grass ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		else:
			img.save_png(out_dir.path_join("10_meadow_nograss.png"))
			print("DRAWCALLS 10_meadow_nograss ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	vegetation.grass.visible = true
	vegetation.grass_near.visible = true
	print("GREENNESS_LOWER_THIRD mit_gras %.4f ohne_gras %.4f" % [shares[0], shares[1]])
	print("GRASS_INSTANCES fern ", vegetation.grass_xf.size(), " nah ", vegetation.near_xf.size(), " gesamt ", vegetation.grass_total())
	# T11: Schwimm-Augenposition.
	var sw := _swim_shot()
	camera.position = sw[0]
	camera.look_at(sw[1])
	for i in 8:
		await RenderingServer.frame_post_draw
	var img3 := get_viewport().get_texture().get_image()
	img3.save_png(out_dir.path_join("12_swim.png"))
	print("RENDER ", out_dir.path_join("12_swim.png"), " Auge ueber Wasser ", swim_eye())
	# T26: Schwimmansicht gegen den Wert vor dem Wasser-Shader (Render nach T25: Luma 0,452).
	var swim_l := _rect_luma(img3, Rect2i(0, 0, 1280, 720))
	_check("T26 Schwimmansicht Luma +-15 %", absf(swim_l - 0.452) / 0.452 <= 0.15, "Luma %.3f (vorher 0.452)" % swim_l)
	# Felsendichte: Hang mit den meisten Felsbrocken.
	var rs := _rock_shot()
	camera.position = rs[0]
	camera.look_at(rs[1])
	for i in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("13_rocks.png"))
	print("RENDER ", out_dir.path_join("13_rocks.png"), " Felsen in 40 m: ", rs[2], " gesamt ", vegetation.rock_xf.size())
	# T13: kleine Hütte aus Bau-Modulen (Boden 2x2, Wände, Tür, Dach), Blick von schräg vorn.
	var inv := Inventory.new()
	for m in [&"wood", &"stone", &"fiber"]:
		inv.add(m, 100)
	var bld := Builder.new()
	add_child(bld)
	bld.setup(terrain, inv)
	bld.active = true
	var base: Vector3 = meadow[0]
	# Flachste 8x8-Fläche in der Nähe der Wiese suchen.
	var bx := snappedf(base.x, 2.0)
	var bz := snappedf(base.z, 2.0)
	var flat_best := 1e9
	for oz in range(-40, 41, 4):
		for ox in range(-40, 41, 4):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.z + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-2, 11, 2):
				for qx in range(-2, 11, 2):
					var hh := terrain.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < flat_best and lo > terrain.water_level + 2.0:
				flat_best = hi - lo
				bx = px
				bz = pz
	var by := terrain.height_at(bx, bz)
	for dx in [0.0, 4.0]:
		for dz in [0.0, 4.0]:
			_hut_place(bld, &"floor", Vector3(bx + dx, by, bz + dz))
	var fy: float = bld.pieces[0]["pos"].y + 0.25
	for dx in [0.0, 4.0]:
		_hut_place(bld, &"wall", Vector3(bx + dx, fy, bz + 6.0))
		# Dach: auf die Wandoberkante zielen, Innenseite der Hütte.
		_hut_place(bld, &"roof", Vector3(bx + dx, fy + 3.0, bz + 5.7))
	_hut_place(bld, &"wall", Vector3(bx - 2.0, fy, bz + 2.0))
	_hut_place(bld, &"wall", Vector3(bx + 6.0, fy, bz))
	_hut_place(bld, &"door", Vector3(bx + 6.0, fy + 1.0, bz))
	camera.position = Vector3(bx - 9.0, terrain.height_at(bx - 9.0, bz - 9.0) + 4.0, bz - 9.0)
	camera.look_at(Vector3(bx + 2.0, by + 1.5, bz + 2.0))
	for i in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("14_build.png"))
	print("RENDER ", out_dir.path_join("14_build.png"), " Module ", bld.pieces.size())
	# T23: vier Daecher in vier Ausrichtungen (Drehung 0..3) nebeneinander, Boden darunter.
	var rx := bx + 14.0
	var rz := bz + 2.0
	for k in 4:
		bld.rot = k
		bld.select(&"floor")
		var fx := rx + 8.0 * k
		_hut_place(bld, &"floor", Vector3(fx, terrain.height_at(fx, rz), rz))
		var fl := bld.pieces[bld.pieces.size() - 1]
		bld.select(&"roof")
		_hut_place(bld, &"roof", Vector3(fx, fl["pos"].y + 0.25, rz), k)
		print("ROOF Drehung ", k, " rot ", bld.pieces[bld.pieces.size() - 1]["rot"], " pos ", bld.pieces[bld.pieces.size() - 1]["pos"])
	bld.rot = 0
	vegetation.grass.visible = false  # Gras verdeckt die Dachkanten
	vegetation.grass_near.visible = false
	camera.position = Vector3(rx + 12.0, terrain.height_at(rx + 12.0, rz - 24.0) + 12.0, rz - 24.0)
	camera.look_at(Vector3(rx + 12.0, terrain.height_at(rx + 12.0, rz) + 1.0, rz))
	for i in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("15_roof.png"))
	print("RENDER ", out_dir.path_join("15_roof.png"))
	vegetation.grass.visible = true
	vegetation.grass_near.visible = true
	# T10: Baum von unten.
	if not vegetation.tree_xf.is_empty():
		var t: Vector3 = vegetation.tree_xf[vegetation.tree_xf.size() / 2].origin
		camera.position = t + Vector3(2.5, 0.3, 2.5)
		camera.look_at(t + Vector3(0, 6.0, 0))
		vegetation.update_near_grass(t)
		for i in 8:
			await RenderingServer.frame_post_draw
		var img2 := get_viewport().get_texture().get_image()
		img2.save_png(out_dir.path_join("11_tree_below.png"))
		print("RENDER ", out_dir.path_join("11_tree_below.png"))

## Schwimm-Pose: Auge auf Schwimmhöhe im tiefsten Punkt des grössten Sees,
## Blick in die Richtung mit dem höchsten Gelände (Ufer/Berge über der Wasserlinie).
func _swim_shot() -> Array:
	var order: Array = terrain.lake_map.lakes.duplicate()
	order.sort_custom(func(a, b): return a["area"] > b["area"])
	var anchor := _lake_anchor(order[0])
	var surface := terrain.water_surface_at(anchor.x, anchor.z)
	var eye := Vector3(anchor.x, surface + swim_eye(), anchor.z)
	var best_dir := Vector3.FORWARD
	var best_score := -1e9
	for a in 36:
		var ang := float(a) / 36.0 * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var shore := 400.0
		var h := 0.0
		for d in range(10, 600, 10):
			var g := terrain.height_at(eye.x + dir.x * d, eye.z + dir.z * d) - surface
			if g > 0.0 and shore > 399.0:
				shore = float(d)
			h = maxf(h, g)
		# Freies Wasser davor (>= 60 m bis zum Ufer), dahinter möglichst hohes Gelände.
		var score := h - (1000.0 if shore < 60.0 else 0.0) - shore * 0.2
		if score > best_score:
			best_score = score
			best_dir = dir
	return [eye, eye + best_dir * 100.0 + Vector3(0, 8.0, 0)]

func swim_eye() -> float:
	return clampf(config.swim_eye_above_water, 0.02, 0.12)

## Hang mit den meisten Felsbrocken im Umkreis: [Kamera auf Augenhöhe, Ziel].
func _rock_shot() -> Array:
	var xf := vegetation.rock_xf
	var best := 0
	var best_n := -1
	for k in range(0, xf.size(), maxi(1, xf.size() / 400)):
		var c := 0
		for t in xf:
			if t.origin.distance_squared_to(xf[k].origin) < 1600.0:
				c += 1
		if c > best_n:
			best_n = c
			best = k
	var tgt: Vector3 = xf[best].origin
	for a in 16:
		var ang := float(a) / 16.0 * TAU
		var p := tgt + Vector3(cos(ang) * 30.0, 0, sin(ang) * 30.0)
		var h := terrain.height_at(p.x, p.z)
		if h > terrain.water_level + 2.0 and h < tgt.y + 6.0:
			return [Vector3(p.x, h + 1.7, p.z), tgt + Vector3(0, 1, 0), best_n]
	return [tgt + Vector3(20, 8, 20), tgt, best_n]

## Kennzahlen-Abnahme im Render: "CHECK <name> OK|FAIL <wert>"; ein FAIL gibt Exit-Code 1.
var _render_failures := 0

func _check(check_name: String, ok: bool, value: String) -> void:
	print("CHECK ", check_name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		_render_failures += 1

func _shot(pos: Vector3, target: Vector3, frames := 10) -> Image:
	camera.position = pos
	camera.look_at(target)
	for i in frames:
		await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

static func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

## Mittlere Luma eines Rechtecks (Pixel).
static func _rect_luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			sum += _luma(img.get_pixel(x, y))
			n += 1
	return sum / float(maxi(n, 1))

## Luma-Spanne (95. minus 5. Perzentil) eines Rechtecks.
static func _rect_span(img: Image, r: Rect2i) -> float:
	var v: Array[float] = []
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			v.append(_luma(img.get_pixel(x, y)))
	v.sort()
	return v[int(v.size() * 0.95)] - v[int(v.size() * 0.05)]

## Einzelne Abnahmeserien: `godot ... -- --render <ordner> --only <name>`.
func _render_only(out_dir: String, which: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	time_of_day.hours_per_second = 0.0
	match which:
		"t24":
			await _render_t24(out_dir)
		"t25":
			await _render_t25(out_dir)
		"t26":
			await _render_t26(out_dir)
		"t27":
			await _render_t27(out_dir)
		"t29":
			await _render_t29(out_dir)
		"t33":
			await _render_t33(out_dir)
		"t34":
			await _render_t34(out_dir)
		"t39":
			await _render_t39(out_dir)
		"rund":
			await RenderRound.run(self, out_dir)   # T255
		"licht":
			_render_failures += await RenderRound.light_check(self, out_dir)   # T256
		"formen":
			await RenderRound.form_shots(self, out_dir, "formen")   # T341
		"kreaturen":
			await RenderRound.creature_shots(self, out_dir, "kr")   # T342
		"formzeit":
			await RenderRound.form_time(self, out_dir)   # T346
		"kreaturzeit":
			await RenderRound.creature_time(self, out_dir)   # T342
		_:
			printerr("unbekannte Serie: ", which)
			_render_failures += 1
	get_tree().quit(1 if _render_failures > 0 else 0)

func _render_all(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var s := config.size_m
	var coast := _coast_point()
	var shot := _lake_shot()
	var forest := _forest_shot()
	time_of_day.hours_per_second = 0.0
	time_of_day.hour = 9.0
	var poses := [
		["01_overview", _overview_position(), Vector3(0, 40, 0)],
		["02_summit", terrain.peak + Vector3(0.14 * s, 25.0, 0.14 * s),
			Vector3(terrain.peak.x * 0.15, 25.0, terrain.peak.z * 0.15)],
		["03_coast", coast + Vector3(55, 30, 70), coast + Vector3(0, 12, 0)],
		["04_lakes", shot[1], shot[0]],
		["08_forest", forest[1], forest[0]],
	]
	for pose in poses:
		camera.position = pose[1]
		camera.look_at(pose[2])
		for i in 10:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		print("POSE ", pose[0], " cam ", pose[1], " ziel ", pose[2], " gelaende_unter_ziel ", terrain.height_at(pose[2].x, pose[2].z))
		print("DRAWCALLS ", pose[0], " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		vegetation.visible = false
		for i in 3:
			await RenderingServer.frame_post_draw
		print("DRAWCALLS_OHNE_VEGETATION ", pose[0], " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		vegetation.visible = true
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := out_dir.path_join(pose[0] + ".png")
		img.save_png(path)
		print("RENDER ", path, " ", img.get_size())
	# T3: gleiche Pose, drei Tageszeiten. Mittlere Pixelhelligkeit je Bild als Zahl.
	time_of_day.hours_per_second = 0.0
	camera.position = _overview_position()
	camera.look_at(Vector3(0, 40, 0))
	var lumas := {}
	for t in [[8.0, "05_time_0800"], [13.0, "06_time_1300"], [21.0, "07_time_2100"], [2.0, "09_night_0200"]]:
		time_of_day.hour = t[0]
		for i in 10:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var luma := _mean_luma(img)
		lumas[t[1]] = luma
		print("TIME ", t[1], " stunde ", t[0], " sonnenfarbe ", time_of_day.sun_color(), " energie ", time_of_day.sun_energy(), " MEAN_LUMA ", "%.4f" % luma)
		var path := out_dir.path_join(t[1] + ".png")
		img.save_png(path)
		print("RENDER ", path, " ", img.get_size())
	time_of_day.hour = 12.0
	await _render_extra(out_dir)
	await _render_t24(out_dir)
	await _render_t25(out_dir)
	await _render_t26(out_dir)
	await _render_t27(out_dir)
	await _render_t29(out_dir)
	await _render_t33(out_dir)
	await _render_t34(out_dir)
	await _render_t39(out_dir, false)   # kurz: nur Randpunkt-Checks (volle Messung: --only t39)
	get_tree().quit(1 if _render_failures > 0 else 0)

func _mean_luma(img: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(n)


## Sicht ueber dem Land: Kamerapunkt mit freier Sonnenlinie bei Sonnenhoehe `sun_dir` (Einheitsvektor).
func _sun_view_point(sun_dir: Vector3) -> Vector3:
	var best := Vector3(0, 0, 0)
	var best_h := -1e9
	for j in range(-400, 401, 50):
		for i in range(-400, 401, 50):
			var h := terrain.height_at(i, j)
			if h < terrain.water_level + 3.0 or h > 60.0:
				continue
			var p := Vector3(i, h + 4.0, j)
			var clear := true
			for d in range(20, 1500, 20):
				var q := p + sun_dir * float(d)
				if absf(q.x) < 550.0 and absf(q.z) < 550.0 and q.y < terrain.height_at(q.x, q.z) + 5.0:
					clear = false
					break
			if clear and h > best_h:
				best_h = h
				best = p
	return best

## Blick ueber das Land auf die Berge (Cam auf einer Seite des Gipfels, 400-500 m Abstand).
func _haze_shot() -> Array:
	var peak := terrain.peak
	var best := [peak + Vector3(450, 30, 0), peak]
	var best_d := -1.0
	for a in 24:
		var ang := float(a) / 24.0 * TAU
		var d := 520.0
		while d >= 250.0:
			var p := peak + Vector3(cos(ang) * d, 0, sin(ang) * d)
			if absf(p.x) < 540.0 and absf(p.z) < 540.0 and terrain.height_at(p.x, p.z) > terrain.water_level + 3.0:
				if d > best_d:
					best_d = d
					best = [Vector3(p.x, terrain.height_at(p.x, p.z) + 25.0, p.z), Vector3(peak.x, peak.y * 0.55, peak.z)]
				break
			d -= 30.0
	return best

## T24: Distanzdunst (mit/ohne Nebel) und Sonnenscheibe (Tag/Nacht).
func _render_t24(out_dir: String) -> void:
	time_of_day.hour = 9.0
	var hz := _haze_shot()
	var fog_on := await _shot(hz[0], hz[1])
	fog_on.save_png(out_dir.path_join("16_haze.png"))
	env.fog_enabled = false
	var fog_off := await _shot(hz[0], hz[1])
	fog_off.save_png(out_dir.path_join("16_haze_nofog.png"))
	env.fog_enabled = true
	var far := Rect2i(440, 230, 400, 120)
	var near := Rect2i(0, 540, 1280, 180)  # untere 25 % des ganzen Bildes, volle Breite
	var span_on := _rect_span(fog_on, far)
	var span_off := _rect_span(fog_off, far)
	var ratio := span_on / maxf(span_off, 1e-4)
	_check("T24 Fernkontrast (mit/ohne Nebel)", ratio <= 0.70, "%.3f (Spanne %.3f / %.3f, Grenze 0.70)" % [ratio, span_on, span_off])
	var nl_on := _rect_luma(fog_on, near)
	var nl_off := _rect_luma(fog_off, near)
	var dn := absf(nl_on - nl_off) / maxf(nl_off, 1e-4)
	_check("T24 Nahbereich unveraendert (unteres Viertel)", dn < 0.03, "%.1f %% (Luma %.3f / %.3f)" % [dn * 100.0, nl_on, nl_off])
	# Sonne: Stunde 17, Kamera mit freier Sonnenlinie, Sonne im oberen Bilddrittel.
	time_of_day.hour = 17.0
	var sd := time_of_day.sun_direction()
	var cp := _sun_view_point(sd)
	var flat := Vector3(sd.x, 0, sd.z).normalized()
	# Blickrichtung 10 Grad unter der Sonne: Sonne liegt im oberen Bilddrittel.
	var sun_elev := asin(sd.y)
	var look_dir := (flat * cos(sun_elev - deg_to_rad(10.0)) + Vector3.UP * sin(sun_elev - deg_to_rad(10.0))).normalized()
	var sun_img := await _shot(cp, cp + look_dir * 100.0)
	sun_img.save_png(out_dir.path_join("17_sun.png"))
	var sun_px := camera.unproject_position(cp + sd * 1000.0)
	var off_dir := sd.rotated(Vector3.UP, deg_to_rad(12.0))
	var off_px := camera.unproject_position(cp + off_dir * 1000.0)
	var inside := Rect2(Vector2.ZERO, Vector2(sun_img.get_size())).has_point(sun_px) and Rect2(Vector2.ZERO, Vector2(sun_img.get_size())).has_point(off_px)
	_check("T24 Sonne im Bild", inside, "Pixel %s, Vergleich %s" % [sun_px, off_px])
	if inside:
		var c_sun := sun_img.get_pixelv(Vector2i(sun_px))
		var c_off := sun_img.get_pixelv(Vector2i(off_px))
		var dist := Vector3(c_sun.r - c_off.r, c_sun.g - c_off.g, c_sun.b - c_off.b).length()
		_check("T24 Sonnenzentrum hebt sich ab", dist >= 0.12, "Farbabstand %.3f zu 12 Grad daneben (Zentrum %s, daneben %s)" % [dist, c_sun, c_off])
		# Scheibenradius: Pixel nach rechts, solange die Farbe dem Zentrum nahe bleibt (< 0,05).
		var rad := 0
		for dx in range(0, 200):
			var x := int(sun_px.x) + dx
			if x >= sun_img.get_width():
				break
			var cx := sun_img.get_pixel(x, int(sun_px.y))
			if Vector3(cx.r - c_sun.r, cx.g - c_sun.g, cx.b - c_sun.b).length() > 0.05:
				break
			rad = dx
		var deg_per_px := camera.fov / float(sun_img.get_height())
		print("INFO Sonnenscheibe: Halbmesser ", rad, " px = ", "%.2f" % (rad * deg_per_px), " Grad")
		_check("T24 Scheibenradius 1-4 Grad", rad * deg_per_px >= 1.0 and rad * deg_per_px <= 4.0, "%.2f Grad" % (rad * deg_per_px))
		time_of_day.hour = 2.0
		var night := await _shot(cp, cp + look_dir * 100.0)
		night.save_png(out_dir.path_join("17_sun_night.png"))
		var l_night := _rect_luma(night, Rect2i(Vector2i(sun_px) - Vector2i(2, 2), Vector2i(5, 5)))
		_check("T24 Nachts keine Scheibe", l_night < 0.2, "Luma %.3f an der Stelle der 17-Uhr-Sonne" % l_night)
	time_of_day.hour = 12.0


## Mittlere lokale Luma-Streuung: Standardabweichung in 8x8-Fenstern, gemittelt ueber das Rechteck.
static func _local_std(img: Image, r: Rect2i, w: int = 8) -> float:
	var sum := 0.0
	var cnt := 0
	var area := float(w * w)
	for y0 in range(r.position.y, r.end.y - w, w):
		for x0 in range(r.position.x, r.end.x - w, w):
			var m := 0.0
			var m2 := 0.0
			for y in range(y0, y0 + w, 2):
				for x in range(x0, x0 + w, 2):
					var l := _luma(img.get_pixel(x, y))
					m += l
					m2 += l * l
			m /= area / 4.0
			sum += sqrt(maxf(m2 / (area / 4.0) - m * m, 0.0))
			cnt += 1
	return sum / float(maxi(cnt, 1))

## Muss zum Standardwert in shaders/grass.gdshader passen (Render stellt ihn nach dem Nulltest wieder her).
const WIND_STRENGTH := 0.22
const TOP_SIZE := 40.0  # Senkrechtbild: 40 m Bildhoehe (Ortho), ~71 m Breite

## Fenster (Mittelpunkt) mit moeglichst gleich vielen Probepunkten in drei Wertebereichen.
## `kind` 0 = Hangneigung (1-ny), 1 = Hoehe ueber dem Bezugswasser. Gibt [Mitte, Score].
func _pick_window(kind: int) -> Array:
	var best := Vector2.ZERO
	var best_score := -1
	for cz in range(-440, 441, 40):
		for cx in range(-440, 441, 40):
			var lo := 0
			var mid := 0
			var hi := 0
			for dz in range(-18, 19, 3):
				for dx in range(-32, 33, 4):
					var x := cx + dx
					var z := cz + dz
					if kind == 0:
						var g := vegetation.slope_at(x, z)
						var steep := 1.0 - 1.0 / sqrt(1.0 + g * g)
						if terrain.height_at(x, z) < terrain.water_level + 1.0:
							continue
						if steep < 0.08:
							lo += 1
						elif steep >= 0.22 and steep <= 0.5:
							mid += 1
						elif steep > 0.55:
							hi += 1
					else:
						var a := terrain.above_water_at(x, z)
						if a >= -0.5 and a <= 0.25:
							lo += 1
						elif a >= 1.0 and a <= 3.8:
							mid += 1
						elif a > 4.8 and a < 12.0:
							hi += 1
			var score := mini(lo, mini(mid, hi))
			if score > best_score:
				best_score = score
				best = Vector2(cx, cz)
	return [best, best_score]

## Senkrechtbild (Ortho) ueber `c`; Debug-Maske als Emission, linearer Tonemapper, kein Nebel.
func _top_shot(c: Vector2, debug_mode: int) -> Image:
	var mat := terrain.terrain_material
	mat.set_shader_parameter("debug_mode", debug_mode)
	var old_tm := env.tonemap_mode
	var old_fog := env.fog_enabled
	env.fog_enabled = false  # 400 m Abstand: Nebel waere sonst ein Schleier ueber dem Bild
	if debug_mode > 0:
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		water.visible = false  # Wasser wuerde das Gelaende darunter verdecken
		lakes_node.visible = false
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = TOP_SIZE
	var h := terrain.height_at(c.x, c.y)
	var img := await _shot(Vector3(c.x, h + 400.0, c.y), Vector3(c.x, h, c.y))
	# Kamera bleibt orthogonal, bis der Aufrufer sie zuruecksetzt (unproject_position braucht sie).
	env.tonemap_mode = old_tm
	env.fog_enabled = old_fog
	water.visible = true
	lakes_node.visible = true
	mat.set_shader_parameter("debug_mode", 0)
	return img

## Maske (0..1) am Weltpunkt aus einem Senkrechtbild; -1 = ausserhalb des Bildes.
func _mask_at(img: Image, x: float, z: float) -> float:
	var px := camera.unproject_position(Vector3(x, terrain.height_at(x, z), z))
	if px.x < 1 or px.y < 1 or px.x > img.get_width() - 2 or px.y > img.get_height() - 2:
		return -1.0
	return img.get_pixelv(Vector2i(px)).srgb_to_linear().r

func _std(v: Array) -> float:
	if v.size() < 2:
		return 0.0
	var m := 0.0
	for x in v:
		m += x
	m /= v.size()
	var s := 0.0
	for x in v:
		s += (x - m) * (x - m)
	return sqrt(s / v.size())

## Mittel der Streuung innerhalb schmaler Wertebins: ~0 bei sauberer Kante, gross bei verrauschter.
func _within_bin_std(vals: Array, masks: Array, lo: float, hi: float, width: float) -> float:
	var bins := {}
	for k in vals.size():
		if vals[k] < lo or vals[k] > hi:
			continue
		var b := int((vals[k] - lo) / width)
		if not bins.has(b):
			bins[b] = []
		bins[b].append(masks[k])
	var total := 0.0
	var cnt := 0
	for b in bins:
		if bins[b].size() >= 8:
			total += _std(bins[b])
			cnt += 1
	return total / float(maxi(cnt, 1))

## T25: Gelaende-Shader. Rauschen (lokale Streuung), Fels- und Sandmaske gegen die echten Gelaendewerte.
func _render_t25(out_dir: String) -> void:
	time_of_day.hour = 9.0
	var mat := terrain.terrain_material
	var meadow := _meadow_shot()
	vegetation.visible = false
	var ground := Rect2i(0, 360, 1280, 360)
	mat.set_shader_parameter("detail_on", 1.0)
	var on := await _shot(meadow[0], meadow[1])
	on.save_png(out_dir.path_join("18_terrain.png"))
	mat.set_shader_parameter("detail_on", 0.0)
	var off := await _shot(meadow[0], meadow[1])
	off.save_png(out_dir.path_join("18_terrain_old.png"))
	mat.set_shader_parameter("detail_on", 1.0)
	var s_on := _local_std(on, ground, 32)
	var s_off := _local_std(off, ground, 32)
	print("INFO Streuung 8x8: %.4f / %.4f" % [_local_std(on, ground), _local_std(off, ground)])
	_check("T25 Rauschen >= 1,5x altes Material", s_on >= 1.5 * s_off, "Streuung in 32x32-Fenstern %.4f / %.4f = %.1fx" % [s_on, s_off, s_on / maxf(s_off, 1e-5)])
	var l_on := _rect_luma(on, ground)
	var l_off := _rect_luma(off, ground)
	_check("T25 Helligkeit +-10 %", absf(l_on - l_off) / l_off <= 0.10, "Luma %.3f / %.3f" % [l_on, l_off])
	var darkest := 1.0
	for y in range(360, 720, 4):
		for x in range(0, 1280, 4):
			darkest = minf(darkest, _luma(on.get_pixel(x, y)))
	_check("T25 kein schwarzer Pixel", darkest > 0.03, "dunkelster Luma %.3f" % darkest)
	# Fels: Maske gegen Hangneigung
	var wr := _pick_window(0)
	var c: Vector2 = wr[0]
	print("INFO Felsfenster ", c, " Score ", wr[1])
	(await _top_shot(c, 0)).save_png(out_dir.path_join("18_slope_top.png"))
	var mimg := await _top_shot(c, 1)
	mimg.save_png(out_dir.path_join("18_slope_rockmask.png"))
	var steeps: Array = []
	var masks: Array = []
	for z in range(int(c.y) - 18, int(c.y) + 19):
		for x in range(int(c.x) - 30, int(c.x) + 31):
			var m := _mask_at(mimg, x, z)
			if m < 0.0 or terrain.height_at(x, z) < terrain.water_level + 1.0:
				continue
			var g := vegetation.slope_at(x, z)
			steeps.append(1.0 - 1.0 / sqrt(1.0 + g * g))
			masks.append(m)
	var flat_m: Array = []
	var steep_m: Array = []
	for k in steeps.size():
		if steeps[k] < 0.08:
			flat_m.append(masks[k])
		elif steeps[k] > 0.55:
			steep_m.append(masks[k])
	var mf := 0.0
	for v in flat_m:
		mf += v
	mf /= maxf(flat_m.size(), 1)
	var ms := 0.0
	for v in steep_m:
		ms += v
	ms /= maxf(steep_m.size(), 1)
	var rag := _within_bin_std(steeps, masks, 0.22, 0.50, 0.02)
	_check("T25 Fels: flach ohne Fels", flat_m.size() > 50 and mf <= 0.05, "Mittel %.3f (n %d)" % [mf, flat_m.size()])
	_check("T25 Fels: steil mit Fels", steep_m.size() > 50 and ms >= 0.90, "Mittel %.3f (n %d)" % [ms, steep_m.size()])
	_check("T25 Fels: Kante unruhig", rag >= 0.12, "Streuung innerhalb Neigungsbins %.3f" % rag)
	# Sand: Maske gegen Hoehe ueber dem Bezugswasser
	var sr := _pick_window(1)
	var sc: Vector2 = sr[0]
	print("INFO Sandfenster ", sc, " Score ", sr[1])
	(await _top_shot(sc, 0)).save_png(out_dir.path_join("18_coast_top.png"))
	var simg := await _top_shot(sc, 2)
	simg.save_png(out_dir.path_join("18_coast_sandmask.png"))
	var aboves: Array = []
	var smasks: Array = []
	for z in range(int(sc.y) - 18, int(sc.y) + 19):
		for x in range(int(sc.x) - 30, int(sc.x) + 31):
			var m := _mask_at(simg, x, z)
			if m < 0.0:
				continue
			aboves.append(terrain.above_water_at(x, z))
			smasks.append(m)
	var low_m: Array = []
	var high_m: Array = []
	for k in aboves.size():
		if aboves[k] >= -0.5 and aboves[k] <= 0.25:
			low_m.append(smasks[k])
		elif aboves[k] > 4.8:
			high_m.append(smasks[k])
	var sl := 0.0
	for v in low_m:
		sl += v
	sl /= maxf(low_m.size(), 1)
	var sh := 0.0
	for v in high_m:
		sh += v
	sh /= maxf(high_m.size(), 1)
	var srag := _within_bin_std(aboves, smasks, 1.0, 3.8, 0.2)
	_check("T25 Sand: am Wasser", low_m.size() > 50 and sl >= 0.95, "Mittel %.3f (n %d)" % [sl, low_m.size()])
	_check("T25 Sand: oben keiner", high_m.size() > 20 and sh <= 0.02, "Mittel %.3f (n %d)" % [sh, high_m.size()])
	_check("T25 Sand: Grenze ungleichmaessig", srag >= 0.20, "Streuung innerhalb Hoehenbins %.3f" % srag)
	vegetation.visible = true
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE


## Fenster am Meer mit flachem (0,7-1,3 m), tiefem (> 8 m) Wasser und Land (> 0,5 m ueber dem Wasser). Gibt [Mitte, Score].
func _pick_water_window() -> Array:
	var best := Vector2.ZERO
	var best_score := -1
	for cz in range(-500, 501, 30):
		for cx in range(-500, 501, 30):
			var shallow := 0
			var deep := 0
			var land := 0
			for dz in range(-16, 17, 4):
				for dx in range(-28, 29, 4):
					var x := cx + dx
					var z := cz + dz
					if terrain.water_surface_at(x, z) != terrain.water_level:
						continue
					var d := terrain.water_level - terrain.height_at(x, z)
					if d >= 0.7 and d <= 1.3:
						shallow += 1
					elif d > 8.0:
						deep += 1
					elif d < -0.5:
						land += 1
			var score := mini(shallow, mini(deep, land))
			if score > best_score:
				best_score = score
				best = Vector2(cx, cz)
	return [best, best_score]

func _set_water(param: String, value: Variant) -> void:
	for m in water_materials:
		m.set_shader_parameter(param, value)
	if _fall_mat != null and param == "time_override":   # T351: Wasserfall-Textur steht mit dem Wasser still (Render/Pruefungen)
		_fall_mat.set_shader_parameter(param, value)
	if _river_mat != null and param == "time_override":   # T380
		_river_mat.set_shader_parameter(param, value)

## Mittel einer Maske ueber Probepunkte einer Tiefenspanne [lo, hi); gibt [Mittel, Anteil > 0.5, n].
func _water_bin(img: Image, c: Vector2, lo: float, hi: float, channel: int = 0) -> Array:
	var sum := 0.0
	var above := 0
	var n := 0
	for z in range(int(c.y) - 18, int(c.y) + 19):
		for x in range(int(c.x) - 30, int(c.x) + 31):
			if terrain.water_surface_at(x, z) != terrain.water_level:
				continue
			var d := terrain.water_level - terrain.height_at(x, z)
			if d < lo or d >= hi:
				continue
			var px := camera.unproject_position(Vector3(x, terrain.height_at(x, z), z))
			if px.x < 1 or px.y < 1 or px.x > img.get_width() - 2 or px.y > img.get_height() - 2:
				continue
			var col := img.get_pixelv(Vector2i(px)).srgb_to_linear()
			var v := col.r if channel == 0 else (col.g if channel == 1 else col.b)
			sum += v
			above += 1 if v > 0.5 else 0
			n += 1
	return [sum / float(maxi(n, 1)), float(above) / float(maxi(n, 1)), n]

## T26: Wasser-Shader. Tiefenfarbe, Deckkraft, Schaum, Wellen (Zeit), gemeinsame Shaderdatei.
func _render_t26(out_dir: String) -> void:
	time_of_day.hour = 12.0
	_set_water("time_override", 0.8)
	var wr := _pick_water_window()
	var c: Vector2 = wr[0]
	print("INFO Wasserfenster ", c, " Score ", wr[1])
	_check("T26 Fenster mit flachem und tiefem Wasser", wr[1] >= 5, "Score %d" % wr[1])
	# Debug-Masken (Emission, linearer Tonemapper, kein Nebel), Senkrechtblick
	var shots := {}
	for mode in [1, 2, 3]:
		_set_water("debug_mode", mode)
		shots[mode] = await _top_shot(c, 0)
		# _top_shot stellt Tonemapper/Nebel nach der Aufnahme zurueck; fuer die Maske linear nachstellen
	_set_water("debug_mode", 0)
	# Erneut mit linearem Tonemapper aufnehmen (Maskenwerte muessen linear lesbar sein).
	var old_tm := env.tonemap_mode
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = false
	for mode in [1, 2, 3]:
		_set_water("debug_mode", mode)
		shots[mode] = await _top_shot(c, 0)
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_set_water("debug_mode", 0)
	env.tonemap_mode = old_tm
	shots[1].save_png(out_dir.path_join("19_shore_foam.png"))
	shots[2].save_png(out_dir.path_join("19_shore_alpha.png"))
	shots[3].save_png(out_dir.path_join("19_shore_color.png"))
	var col_sh := [_water_bin(shots[3], c, 0.7, 1.3, 0), _water_bin(shots[3], c, 0.7, 1.3, 1), _water_bin(shots[3], c, 0.7, 1.3, 2)]
	var col_dp := [_water_bin(shots[3], c, 8.0, 1000.0, 0), _water_bin(shots[3], c, 8.0, 1000.0, 1), _water_bin(shots[3], c, 8.0, 1000.0, 2)]
	var l_sh: float = 0.2126 * col_sh[0][0] + 0.7152 * col_sh[1][0] + 0.0722 * col_sh[2][0]
	var l_dp: float = 0.2126 * col_dp[0][0] + 0.7152 * col_dp[1][0] + 0.0722 * col_dp[2][0]
	var g_sh: float = col_sh[1][0] / maxf(col_sh[0][0] + col_sh[1][0] + col_sh[2][0], 1e-5)
	var g_dp: float = col_dp[1][0] / maxf(col_dp[0][0] + col_dp[1][0] + col_dp[2][0], 1e-5)
	_check("T26 Flachwasser heller", l_sh - l_dp >= 0.05, "Luma (linear) 1 m %.3f, >8 m %.3f (n %d / %d)" % [l_sh, l_dp, col_sh[0][2], col_dp[0][2]])
	_check("T26 Flachwasser gruener", g_sh > g_dp, "Gruenanteil 1 m %.3f, >8 m %.3f" % [g_sh, g_dp])
	var a_sh := _water_bin(shots[2], c, 0.7, 1.3)
	var a_dp := _water_bin(shots[2], c, 8.0, 1000.0)
	_check("T26 Deckkraft waechst mit Tiefe", a_dp[0] - a_sh[0] >= 0.2, "Alpha 1 m %.3f, >8 m %.3f" % [a_sh[0], a_dp[0]])
	var f_band := _water_bin(shots[1], c, 0.0, 1.0)
	var f_deep := _water_bin(shots[1], c, 8.0, 1000.0)
	_check("T26 Schaum im 1-m-Band", f_band[1] >= 0.10, "%.1f %% der Pixel (n %d)" % [f_band[1] * 100.0, f_band[2]])
	_check("T26 kein Schaum im Tiefwasser", f_deep[1] < 0.01, "%.2f %% (n %d)" % [f_deep[1] * 100.0, f_deep[2]])
	# Wellen: gleiche Pose zu zwei Zeiten, normale Darstellung
	_set_water("time_override", 0.0)
	var wa := await _top_shot(c, 0)
	_set_water("time_override", 1.7)
	var wb := await _top_shot(c, 0)
	wa.save_png(out_dir.path_join("19_shore_t0.png"))
	wb.save_png(out_dir.path_join("19_shore_t17.png"))
	var dw := 0.0
	var nw := 0
	var dl := 0.0
	var nl := 0
	for z in range(int(c.y) - 18, int(c.y) + 19):
		for x in range(int(c.x) - 30, int(c.x) + 31):
			var h := terrain.height_at(x, z)
			var surf := terrain.water_surface_at(x, z)
			var px := camera.unproject_position(Vector3(x, h, z))
			if px.x < 1 or px.y < 1 or px.x > wa.get_width() - 2 or px.y > wa.get_height() - 2:
				continue
			var a := wa.get_pixelv(Vector2i(px))
			var b := wb.get_pixelv(Vector2i(px))
			var diff := (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0
			if surf - h > 0.2:
				dw += diff
				nw += 1
			elif h - surf > 0.5:
				dl += diff
				nl += 1
	dw /= maxf(nw, 1)
	dl /= maxf(nl, 1)
	_check("T26 Wellen: Wasser aendert sich mit der Zeit", dw >= 0.01, "mittlere Pixeldifferenz %.4f (n %d)" % [dw, nw])
	_check("T26 Wellen: Land bleibt gleich", dl == 0.0 and nl > 50, "Differenz %.6f (n %d)" % [dl, nl])
	_set_water("time_override", -1.0)
	# Gleiche Shaderdatei, gleiche Uniforms
	var same := water_materials.size() == 2 and water_materials[0].shader == water_materials[1].shader
	for u in ["shallow_color", "deep_color", "depth_max", "alpha_shallow", "alpha_deep", "foam_width", "wave_normal"]:
		if water_materials.size() == 2 and water_materials[0].get_shader_parameter(u) != water_materials[1].get_shader_parameter(u):
			same = false
	_check("T26 Meer und Seen: eine Shaderdatei, gleiche Uniforms", same, "%d Materialinstanzen" % water_materials.size())
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	# Evidenz: normaler Blick aufs Ufer (Perspektive), von der Seeseite zum hoechsten Land im Fenster.
	var land_pt := Vector3(c.x, 0, c.y)
	var best_h := -1e9
	for a in 16:
		var ang := float(a) / 16.0 * TAU
		var q := Vector3(c.x + cos(ang) * 30.0, 0, c.y + sin(ang) * 30.0)
		q.y = terrain.height_at(q.x, q.z)
		if q.y > best_h:
			best_h = q.y
			land_pt = q
	var out_dir_v := Vector3(c.x - land_pt.x, 0, c.y - land_pt.z).normalized()
	var cam_p := Vector3(c.x, 0, c.y) + out_dir_v * 25.0
	cam_p.y = terrain.water_level + 9.0
	(await _shot(cam_p, Vector3(land_pt.x, terrain.water_level + 1.0, land_pt.z))).save_png(out_dir.path_join("19_shore.png"))


## Anzahl Pixel, die sich zwischen zwei Bildern unterscheiden (jede Farbkomponente exakt verglichen).
static func _count_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				n += 1
	return n

## T27: Wind im Gras. Nur das Gras bewegt sich, nur mit Wind, Fuss/Ruhe, Material geteilt, Draw-Calls gleich.
func _render_t27(out_dir: String) -> void:
	time_of_day.hour = 9.0
	_set_water("time_override", 0.0)  # Wasser soll im Vergleich nicht mitlaufen
	var meadow := _meadow_shot()
	vegetation.visible = true
	vegetation.grass.visible = true
	vegetation.grass_near.visible = true
	vegetation.update_near_grass(meadow[0])
	var gm := vegetation.grass_material
	gm.set_shader_parameter("time_override", 0.0)
	var a := await _shot(meadow[0], meadow[1])
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	gm.set_shader_parameter("time_override", 1.5)
	var b := await _shot(meadow[0], meadow[1])
	a.save_png(out_dir.path_join("20_wind_a.png"))
	b.save_png(out_dir.path_join("20_wind_b.png"))
	# Ohne Gras zu beiden Zeiten: Welt ausser dem Gras darf sich nicht veraendern.
	vegetation.grass.visible = false
	vegetation.grass_near.visible = false
	var c0 := await _shot(meadow[0], meadow[1])
	var calls_nograss := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	gm.set_shader_parameter("time_override", 0.0)
	var c1 := await _shot(meadow[0], meadow[1])
	vegetation.grass.visible = true
	vegetation.grass_near.visible = true
	var changed := _count_diff(c0, c1)
	_check("T27 Ohne Gras bitgleich (nur Gras bewegt sich)", changed == 0, "%d abweichende Pixel" % changed)
	# Gras-Pixel: unterscheiden sich vom Bild ohne Gras (in a oder b); dort misst man die Bewegung.
	var dsum := 0.0
	var n := 0
	var moved := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var pa := a.get_pixel(x, y)
			var pb := b.get_pixel(x, y)
			var pc := c0.get_pixel(x, y)
			if pa != pc or pb != pc:
				var dd := (absf(pa.r - pb.r) + absf(pa.g - pb.g) + absf(pa.b - pb.b)) / 3.0
				dsum += dd
				n += 1
				if dd > 0.05:
					moved += 1
	var dgrass := dsum / float(maxi(n, 1))
	var move_share := float(moved) / float(maxi(n, 1))
	_check("T27 Gras bewegt sich (Zeit 0 gegen 1,5 s)", move_share >= 0.05 and n > 2000, "%.1f %% der %d Grasflaechen-Pixel aendern sich um > 0,05 (mittlere Differenz %.4f)" % [move_share * 100.0, n, dgrass])
	var la := _rect_luma(a, Rect2i(0, 0, 1280, 720))
	var lb := _rect_luma(b, Rect2i(0, 0, 1280, 720))
	_check("T27 Helligkeit +-2 %", absf(la - lb) / la <= 0.02, "Luma %.4f / %.4f" % [la, lb])
	# Windstaerke 0: beide Zeiten bitgleich
	gm.set_shader_parameter("wind_strength", 0.0)
	gm.set_shader_parameter("time_override", 0.0)
	var z0 := await _shot(meadow[0], meadow[1])
	gm.set_shader_parameter("time_override", 1.5)
	var z1 := await _shot(meadow[0], meadow[1])
	var still := _count_diff(z0, z1)
	_check("T27 wind_strength 0: Bilder bitgleich", still == 0, "%d abweichende Pixel" % still)
	gm.set_shader_parameter("wind_strength", WIND_STRENGTH)
	gm.set_shader_parameter("time_override", -1.0)
	var tip := WIND_STRENGTH * 1.35
	_check("T27 Spitzenauslenkung <= 0,3 m (rechnerisch)", tip <= 0.3, "%.3f m" % tip)
	var shared := vegetation.grass.multimesh.mesh.surface_get_material(0) == gm and vegetation.grass_near.multimesh.mesh.surface_get_material(0) == gm
	_check("T27 Fern- und Nah-Gras teilen ein Material", shared, "ShaderMaterial")
	# Vorher (StandardMaterial): mit Gras 45, ohne 43 -> Gras kostet genau zwei Draw-Calls (fern + nah).
	_check("T27 Gras kostet unveraendert 2 Draw-Calls", calls - calls_nograss == 2, "%d mit, %d ohne Gras (Differenz %d, vorher 2)" % [calls, calls_nograss, calls - calls_nograss])
	_set_water("time_override", -1.0)

static func _count_diff_in(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				n += 1
	return n

## T29: Ernte-Ausbruch und Popup im Bild, danach Aufraeumen.
func _render_t29(out_dir: String) -> void:
	time_of_day.hour = 9.0
	_set_water("time_override", 0.0)
	var meadow := _meadow_shot()
	var fb := Feedback.new()
	add_child(fb)
	vegetation.grass_material.set_shader_parameter("time_override", 0.0)  # Kontrolle soll nicht vom Wind rauschen
	var before := await _shot(meadow[0], meadow[1])
	var control := await _shot(meadow[0], meadow[1])
	# Ausbruch 4 m vor der Kamera in Blickrichtung; gemessen wird nur im Bildausschnitt darum.
	var at: Vector3 = meadow[0] + (meadow[1] - meadow[0]).normalized() * 4.0
	var spot := camera.unproject_position(at + Vector3(0, 1.0, 0))
	var box := Rect2i(int(spot.x) - 200, int(spot.y) - 160, 400, 320).intersection(Rect2i(0, 0, 1280, 720))
	# Zeit bremsen: Frames sind auf dem Server langsam, sonst ist der Ausbruch beim Foto schon vorbei.
	Engine.time_scale = 0.05
	fb.on_harvest(0, &"wood", 3, at)
	for i in 6:
		await RenderingServer.frame_post_draw
	var during := await _shot(meadow[0], meadow[1], 2)
	Engine.time_scale = 1.0
	during.save_png(out_dir.path_join("21_harvest.png"))
	before.save_png(out_dir.path_join("21_harvest_before.png"))
	var changed := _count_diff_in(before, during, box)
	# Nur Partikel: Popup vor dem Foto entfernen. Zeitfaktoren durchprobieren (Frames sind auf dem Server langsam).
	await get_tree().create_timer(2.5).timeout  # erster Ausbruch (mit Popup) muss vorbei sein
	var pchanged := 0
	var tried := ""
	for pspeed in [0.05]:
		fb.particle_speed = pspeed
		fb.on_harvest(0, &"wood", 3, at)
		for c in fb.get_children():
			if c is Label3D:
				c.visible = false
		var ms := []
		var t0 := Time.get_ticks_msec()
		for i in 3:
			await RenderingServer.frame_post_draw
			ms.append(Time.get_ticks_msec() - t0)
			t0 = Time.get_ticks_msec()
		var parts := await _shot(meadow[0], meadow[1], 1)
		var dd := _count_diff_in(before, parts, box)
		tried += " speed %.3f=%d px (Frames ms %s)" % [pspeed, dd, str(ms)]
		if dd > pchanged:
			pchanged = dd
			parts.save_png(out_dir.path_join("21_harvest_particles.png"))
		await get_tree().create_timer(1.5).timeout
	fb.particle_speed = 1.0
	_check("T29 Partikel allein sichtbar", pchanged >= 100, "%d veraenderte Pixel (ohne Popup);%s" % [pchanged, tried])
	var noise := _count_diff_in(before, control, box)
	_check("T29 Ausbruch und Popup sichtbar", changed >= 400 and noise < 40, "%d veraenderte Pixel im Ausschnitt %s, Kontrolle ohne Ausbruch %d" % [changed, str(box), noise])
	# Aufraeumen mit normaler Zeit: neuer Ausbruch, nach der Lebensdauer ist nichts mehr da.
	fb.particle_speed = 1.0
	for c in fb.get_children():
		c.queue_free()
	await get_tree().process_frame
	fb.on_harvest(0, &"stone", 3, at)
	var kids_during := fb.get_child_count()
	await get_tree().create_timer(3.0).timeout
	_check("T29 Partikel und Popup raeumen sich auf", kids_during >= 2 and fb.get_child_count() == 0, "Kinder waehrend %d, danach %d" % [kids_during, fb.get_child_count()])
	fb.queue_free()

## T33: Ruine im Bild (gegen das Bild ohne POIs), Fundstueck sichtbar, Draw-Calls, Mauern auf dem Gelaende.
func _render_t33(out_dir: String) -> void:
	flowers.visible = false  # gelbe Blumen (T34) wuerden die Fundstueck-Messung (goldene Pixel) verfaelschen
	time_of_day.hour = 10.0
	_set_water("time_override", 0.0)
	vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	var s: Dictionary = ruins.sites[0]
	var c: Vector3 = s["pos"]
	var away := Vector2(c.x, c.z).normalized()
	if away.length() < 0.5:
		away = Vector2(0, 1)
	var cam := Vector3(c.x - away.x * 15.0, 0.0, c.z - away.y * 15.0)
	cam.y = maxf(terrain.height_at(cam.x, cam.z) + 3.0, c.y + 4.5)
	var look := c + Vector3(0, 1.0, 0)
	var with_ruin := await _shot(cam, look)
	var calls_with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	with_ruin.save_png(out_dir.path_join("23_ruin.png"))
	pois.visible = false
	var without := await _shot(cam, look)
	var calls_without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	without.save_png(out_dir.path_join("23_ruin_none.png"))
	pois.visible = true
	var box := Rect2i(240, 120, 800, 480)
	var changed := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if with_ruin.get_pixel(x, y) != without.get_pixel(x, y):
				changed += 1
	_check("T33 Ruine im Bild", changed >= 8000, "%d veraenderte Pixel gegen das Bild ohne POIs (Ausschnitt %s)" % [changed, str(box)])
	# Fundstueck: goldene Pixel nur mit POIs
	var gold_with := _gold_pixels(with_ruin)
	var gold_without := _gold_pixels(without)
	_check("T33 Fundstueck sichtbar", gold_with >= 15 and gold_without < 5, "%d goldene Pixel mit, %d ohne" % [gold_with, gold_without])
	# Aufschluesselung: ohne Sonnenschatten bleibt nur der Hauptdurchgang (Ruinen-Mesh + Fundstueck = 2)
	var shadow_was := sun.shadow_enabled
	var moon_shadow_was := moon.shadow_enabled
	var ssao_was := env.ssao_enabled
	sun.shadow_enabled = false
	moon.shadow_enabled = false
	env.ssao_enabled = false  # SSAO zeichnet die Geometrie zusaetzlich in einen Tiefendurchgang
	var _a := await _shot(cam, look, 4)
	var nos_with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	pois.visible = false
	var _b := await _shot(cam, look, 4)
	var nos_without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	# je Objektart einzeln (pois muss dafuer sichtbar sein)
	pois.visible = true
	for n in pois.get_children():
		n.visible = not str(n.name).ends_with("_relic")
	var _c := await _shot(cam, look, 4)
	var nos_norelic := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	for n in pois.get_children():
		n.visible = str(n.name).ends_with("_relic")
	var _d := await _shot(cam, look, 4)
	var nos_nomesh := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	for n in pois.get_children():
		n.visible = true
	print("INFO Draw-Calls ohne Schatten/SSAO: alles %d, ohne Fundstuecke %d (Ruinen-Meshes kosten %d), ohne Ruinen-Meshes %d (Fundstuecke kosten %d), ohne POIs %d" % [nos_with, nos_norelic, nos_with - nos_norelic, nos_nomesh, nos_with - nos_nomesh, nos_without])
	pois.visible = true
	sun.shadow_enabled = shadow_was
	moon.shadow_enabled = moon_shadow_was
	env.ssao_enabled = ssao_was
	_check("T33 Draw-Calls der Ruine (Hauptdurchgang)", nos_with - nos_without >= 2 and nos_with - nos_without <= 4, "ohne Schatten/SSAO mit %d, ohne %d (Differenz %d fuer Ruinen-Mesh + Fundstueck; schwankt zwischen Laeufen um 1, je Objekt 1-2, Ursache nicht geklaert)" % [nos_with, nos_without, nos_with - nos_without])
	_check("T33 Draw-Calls der Ruine (mit Sonnenschatten)", calls_with - calls_without >= 2 and calls_with - calls_without <= 12, "mit %d, ohne %d (Differenz %d inkl. Schattenkaskaden)" % [calls_with, calls_without, calls_with - calls_without])
	# Mauern stehen auf dem Gelaende (Zahlen, nicht nur Bild)
	var worst := 1e9
	for w: Dictionary in s["walls"]:
		var lo: float = w["c"].y - w["s"].y * 0.5
		worst = minf(worst, terrain.height_at(w["c"].x, w["c"].z) - lo)
	_check("T33 Mauern ohne Spalt zum Gelaende", worst > 0.0, "kleinste Einbindung %.2f m unter dem Gelaende am Mauerstueck" % worst)
	flowers.visible = true

static func _gold_pixels(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 1):
		for x in range(0, img.get_width(), 1):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.6 and c.b < 0.4 and c.r - c.b > 0.5:
				n += 1
	return n

## T34: Blumen aus Bodennaehe: Farbtupfer gegen das Bild ohne Blumen, vier Farben, kein Teppich, Draw-Calls.
func _render_t34(out_dir: String) -> void:
	time_of_day.hour = 10.0
	_set_water("time_override", 0.0)
	vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	# dichteste 6-m-Zelle
	var bins := {}
	for t in flowers.xf:
		var k := Vector2i(floori(t.origin.x / 6.0), floori(t.origin.z / 6.0))
		bins[k] = bins.get(k, 0) + 1
	var best := Vector2i.ZERO
	var best_n := -1
	for k in bins:
		if bins[k] > best_n or (bins[k] == best_n and (k.x < best.x or (k.x == best.x and k.y < best.y))):
			best_n = bins[k]
			best = k
	var c := Vector3((best.x + 0.5) * 6.0, 0.0, (best.y + 0.5) * 6.0)
	c.y = terrain.height_at(c.x, c.z)
	var cam := Vector3(c.x + 5.0, 0.0, c.z + 3.0)
	cam.y = terrain.height_at(cam.x, cam.z) + 1.1
	var look := c + Vector3(0, 0.3, 0)
	var with_f := await _shot(cam, look)
	var calls_with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	with_f.save_png(out_dir.path_join("22_flowers.png"))
	flowers.visible = false
	var without := await _shot(cam, look)
	var calls_without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	flowers.visible = true
	without.save_png(out_dir.path_join("22_flowers_none.png"))
	var changed := 0
	var tally := {"weiss": 0, "gelb": 0, "rot": 0, "blau": 0}
	for y in with_f.get_height():
		for x in with_f.get_width():
			var p := with_f.get_pixel(x, y)
			if p == without.get_pixel(x, y):
				continue
			changed += 1
			if p.r > 0.75 and p.g > 0.75 and p.b > 0.65 and p.b > p.r - 0.15:
				tally["weiss"] += 1
			elif p.r > 0.75 and p.g > 0.6 and p.b < 0.4:
				tally["gelb"] += 1
			elif p.r > 0.65 and p.g < 0.45 and p.b > 0.2 and p.b < 0.7 and p.r - p.g > 0.3:
				tally["rot"] += 1
			elif p.b > 0.6 and p.r < 0.7 and p.b - p.g > 0.12:
				tally["blau"] += 1
	var share := float(changed) / float(with_f.get_width() * with_f.get_height())
	_check("T34 Blumen als Farbtupfer im Bild", share >= 0.003 and share <= 0.08, "%.2f %% der Pixel aendern sich gegen das Bild ohne Blumen (%d Pixel; Zelle mit %d Blumen)" % [share * 100.0, changed, best_n])
	var colors_seen := 0
	for k in tally:
		if tally[k] >= 10:
			colors_seen += 1
	_check("T34 mehrere Farben sichtbar", colors_seen >= 2, "%s (>= 10 Pixel je Farbe: %d von 4; vier Farben insgesamt siehe Test)" % [str(tally), colors_seen])
	_check("T34 Draw-Calls der Blumen", calls_with - calls_without >= 1 and calls_with - calls_without <= 3, "mit %d, ohne %d (Differenz %d, Grenze 3)" % [calls_with, calls_without, calls_with - calls_without])

# ---------------------------------------------------------------- T39: Knoten in der Ferne

func _info_calls() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)

func _info_prims() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)

func _info_objs() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)

## Mittlere Bildzeit in ms ueber n Bilder (nach 5 Aufwaermbildern). Software-Renderer (llvmpipe): nur relativ vergleichbar.
func _frame_ms(n: int) -> float:
	for i in 5:
		await RenderingServer.frame_post_draw
	var t0 := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
	return float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)

func _median(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2]

func _nodes_of(kind: StringName) -> Array:
	match kind:
		&"stone":
			return vegetation.variant_nodes[&"stone"]
		&"fiber":
			return vegetation.variant_nodes[&"fiber"]
		&"wood":
			return vegetation.variant_nodes[&"wood"]
	return [vegetation.grass]

## Randpunkt weit von den AABB-Mitten der MultiMeshes, mit Felsen UND Buschwerk in der Naehe.
func _far_shot() -> Dictionary:
	var rock_c := (vegetation.variant_nodes[&"stone"][0] as MultiMeshInstance3D).get_aabb().get_center()
	var bush_c := (vegetation.variant_nodes[&"fiber"][0] as MultiMeshInstance3D).get_aabb().get_center()
	var best := {}
	var best_score := -1
	for bx in vegetation.bush_xf:
		var o: Vector3 = bx.origin
		if Vector2(o.x - rock_c.x, o.z - rock_c.z).length() < 430.0 or Vector2(o.x - bush_c.x, o.z - bush_c.z).length() < 330.0:
			continue
		var rocks := 0
		var bushes := 0
		var cx := 0.0
		var cz := 0.0
		for r in vegetation.rock_xf:
			if Vector2(r.origin.x - o.x, r.origin.z - o.z).length() < 70.0:
				rocks += 1
				cx += r.origin.x
				cz += r.origin.z
		for b in vegetation.bush_xf:
			if Vector2(b.origin.x - o.x, b.origin.z - o.z).length() < 70.0:
				bushes += 1
				cx += b.origin.x
				cz += b.origin.z
		var score := mini(rocks, bushes)
		if score > best_score:
			best_score = score
			var n := float(rocks + bushes)
			best = {"target": Vector3(cx / n, 0.0, cz / n), "rocks": rocks, "bushes": bushes, "near": o}
	if best.is_empty():
		return {}
	var t: Vector3 = best["target"]
	t.y = terrain.height_at(t.x, t.z) + 1.0
	var toward := Vector2(-t.x, -t.z).normalized()
	var cam := Vector3(t.x + toward.x * 28.0, 0.0, t.z + toward.y * 28.0)
	cam.y = terrain.height_at(cam.x, cam.z) + 4.0
	best["cam"] = cam
	best["look"] = t
	return best

## Kosten und Sichtbarkeit je Gruppe an einem Punkt: Draw-Calls/Primitive mit allem, dann je Gruppe ausgeblendet (Engine-Zaehler).
func _t39_probe(label: String, cam: Vector3, look: Vector3, timing := true) -> Dictionary:
	camera.position = cam
	camera.look_at(look)
	for i in 8:
		await RenderingServer.frame_post_draw
	var all_calls := _info_calls()
	var all_prims := _info_prims()
	var all_objs := _info_objs()
	var out := {"calls": all_calls, "prims": all_prims, "objs": all_objs}
	for kind in [&"stone", &"fiber", &"grass", &"wood"]:
		var nodes := _nodes_of(kind)
		for n in nodes:
			(n as Node3D).visible = false
		for i in 4:
			await RenderingServer.frame_post_draw
		out[kind] = {"calls": all_calls - _info_calls(), "prims": all_prims - _info_prims()}
		for n in nodes:
			(n as Node3D).visible = true
	await RenderingServer.frame_post_draw
	var times := []
	for rep in (3 if timing else 0):
		times.append(await _frame_ms(15))
	out["ms"] = _median(times) if timing else -1.0
	print("INFO T39 %s: Draw-Calls %d, Objekte %d, Primitive %d, Bildzeit %.0f ms (Median aus 3x15 Bildern, llvmpipe; -1 = nicht gemessen) | Anteil je Gruppe (Calls/Primitive): Felsen %d/%d, Buesche %d/%d, Fern-Gras %d/%d, Baeume %d/%d" % [label, all_calls, all_objs, all_prims, out["ms"],
			out[&"stone"]["calls"], out[&"stone"]["prims"], out[&"fiber"]["calls"], out[&"fiber"]["prims"], out[&"grass"]["calls"], out[&"grass"]["prims"], out[&"wood"]["calls"], out[&"wood"]["prims"]])
	return out

## full = false: nur Randpunkt-Checks (fuer den Vollrender); true: zusaetzlich Bildzeit und Vergleichspunkte (Messung).
func _render_t39(out_dir: String, full := true) -> void:
	time_of_day.hour = 10.0
	_set_water("time_override", 0.0)
	vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	flowers.visible = false
	var inst := {}
	for kind in [&"stone", &"fiber", &"wood"]:
		var c := 0
		var ranges := []
		for n in _nodes_of(kind):
			c += (n as MultiMeshInstance3D).multimesh.instance_count
			ranges.append((n as MultiMeshInstance3D).visibility_range_end)
		inst[kind] = c
		print("INFO T39 Instanzen %s: %d, visibility_range_end je Variante %s" % [kind, c, str(ranges)])
	print("INFO T39 Instanzen Fern-Gras: %d (visibility_range_end %s), Nah-Gras max %d (visibility_range_end %s), Gesamt Instanzen sammelbar+Gras: %d" % [vegetation.grass.multimesh.instance_count, str(vegetation.grass.visibility_range_end), Vegetation.NEAR_MAX, str(vegetation.grass_near.visibility_range_end), inst[&"stone"] + inst[&"fiber"] + inst[&"wood"] + vegetation.grass.multimesh.instance_count])
	var far := _far_shot()
	if far.is_empty():
		_check("T39 Randpunkt gefunden", false, "kein Punkt >= 430 m von den AABB-Mitten mit Felsen und Buschwerk")
		return
	var rock_c := (vegetation.variant_nodes[&"stone"][0] as MultiMeshInstance3D).get_aabb().get_center()
	var bush_c := (vegetation.variant_nodes[&"fiber"][0] as MultiMeshInstance3D).get_aabb().get_center()
	var grass_c := vegetation.grass.get_aabb().get_center()
	var cam: Vector3 = far["cam"]
	print("INFO T39 Randpunkt: Kamera %s, Felsen im 70-m-Umkreis %d, Buesche %d; Kamera-Abstand zur AABB-Mitte: Felsen %.0f m, Buesche %.0f m, Fern-Gras %.0f m" % [str(cam), far["rocks"], far["bushes"], cam.distance_to(rock_c), cam.distance_to(bush_c), cam.distance_to(grass_c)])
	var edge := await _t39_probe("Randpunkt", cam, far["look"], full)
	var with_all := get_viewport().get_texture().get_image()
	# Bild mit allem und ohne Felsen/Buesche/Fern-Gras
	var img_all := await _shot(cam, far["look"])
	img_all.save_png(out_dir.path_join("24_far_nodes.png"))
	for kind in [&"stone", &"fiber", &"grass"]:
		for n in _nodes_of(kind):
			(n as Node3D).visible = false
	var img_none := await _shot(cam, far["look"])
	img_none.save_png(out_dir.path_join("24_far_nodes_none.png"))
	for kind in [&"stone", &"fiber", &"grass"]:
		for n in _nodes_of(kind):
			(n as Node3D).visible = true
	var changed := _count_diff(img_all, img_none)
	_check("T39 Felsen am Rand gezeichnet (Draw-Calls der Gruppe)", edge[&"stone"]["calls"] >= 1, "%d Draw-Calls / %d Primitive gehen auf die Felsen (%d im 70-m-Umkreis)" % [edge[&"stone"]["calls"], edge[&"stone"]["prims"], far["rocks"]])
	_check("T39 Buesche am Rand gezeichnet (Draw-Calls der Gruppe)", edge[&"fiber"]["calls"] >= 1, "%d Draw-Calls / %d Primitive gehen auf die Buesche (%d im 70-m-Umkreis)" % [edge[&"fiber"]["calls"], edge[&"fiber"]["prims"], far["bushes"]])
	_check("T39 Fern-Gras am Rand gezeichnet (Draw-Calls der Gruppe)", edge[&"grass"]["calls"] >= 1, "%d Draw-Calls / %d Primitive gehen auf das Fern-Gras" % [edge[&"grass"]["calls"], edge[&"grass"]["prims"]])
	_check("T39 Bild: Felsen, Buesche, Fern-Gras veraendern das Randbild", changed >= 3000, "%d abweichende Pixel gegen das Bild ohne die drei Gruppen" % changed)
	# Vergleichspunkte: Kartenmitte (Wiese) und Uebersicht
	if full:
		var meadow := _meadow_shot()
		await _t39_probe("Wiese nahe der Mitte", meadow[0], meadow[1])
		await _t39_probe("Uebersicht (01_overview)", _overview_position(), Vector3(0, 40, 0))
	flowers.visible = true
