extends SceneTree

## T420: Koop-Handel im Spiel. ECHTER Hub (tools/trade_ui_check.sh startet ihn), Anna = die ganze Welt mit echten Tasten (H, Pfeile, Enter, Esc), Bert = zweiter Client
## (eigene Verbindung, eigenes Inventar, Trade-Knoten ohne eigene Tastaturabfrage). Alle Mengen werden gezaehlt, die Bilder gemessen. Zugriffe untypisiert: im alten Stand rot.
var fails := 0
var w: Node
var bert_link: HubLink
var bert: Node   # Trade
var bert_inv := Inventory.new()
var bert_pos := Vector3.ZERO

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "), "  [t=%d s]" % (Time.get_ticks_msec() / 1000))
	if not ok:
		fails += 1

var _bert_t := 0

## Bert meldet sich wie ein echter Client regelmaessig (der Hub trennt Angemeldete nach IDLE_S = 60 s ohne Nachricht).
func _bert_alive() -> void:
	var now := Time.get_ticks_msec()
	if bert_link != null and now - _bert_t > 2000:
		_bert_t = now
		bert_link.send({"t": "pos", "x": bert_pos.x, "y": bert_pos.y, "z": bert_pos.z, "yaw": 0.0, "pitch": 0.0, "st": "walk", "lr": 0.0, "sh": false, "dw": false})

func frames(n: int) -> void:
	for i in n:
		_bert_alive()
		await process_frame

func tap(k: Key, shift := false) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.shift_pressed = shift
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(1)

func wait_until(cond: Callable, timeout_s := 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		_bert_alive()
		await process_frame
	return cond.call()

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Pixel im Rechteck, die vom Hintergrund (Pixel in der Ecke) deutlich abweichen: die Schrift.
static func text_px(img: Image, r: Rect2) -> int:
	var rr := Rect2i(r).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if rr.size.x < 4 or rr.size.y < 4:
		return 0
	var bg := img.get_pixel(rr.position.x + 2, rr.position.y + 2)
	var n := 0
	for y in range(rr.position.y, rr.end.y):
		for x in range(rr.position.x, rr.end.x):
			var c := img.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.45:
				n += 1
	return n

func inv(i: Inventory, m: StringName) -> int:
	return i.count(m)

func total(m: StringName) -> int:
	var t: int = w.inventory.count(m) + bert_inv.count(m)
	if w.trade != null and not w.trade.escrow.is_empty() and StringName(str(w.trade.escrow["item"])) == m:
		t += int(w.trade.escrow["n"])
	if bert != null and not bert.escrow.is_empty() and StringName(str(bert.escrow["item"])) == m:
		t += int(bert.escrow["n"])
	return t

func bert_pose(p: Vector3) -> void:
	bert_pos = p
	bert_link.send({"t": "pos", "x": p.x, "y": p.y, "z": p.z, "yaw": 0.0, "pitch": 0.0, "st": "walk", "lr": 0.0, "sh": false, "dw": false})

func face(target: Vector3) -> void:
	var p = w.player
	var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
	var d: Vector3 = (target + Vector3(0, 1.0, 0) - eye).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

func open_trade() -> bool:
	# Anna fragt mit H (echte Taste) an, Bert nimmt an
	w.trade.notes.clear()
	var bid2: int = w.remote.id_by_name("Bert")
	face(w.remote.position_of(bid2))
	await frames(4)
	await tap(KEY_H)
	var ok1: bool = await wait_until(func(): return bert.phase == &"ask")
	bert.accept()
	var ok2: bool = await wait_until(func(): return bert.phase == &"open" and w.trade.phase == &"open")
	return ok1 and ok2

func _initialize() -> void:
	ToolGuard.watch(self, 800.0)   # T511: 350 s allein, unter Last ueber 400
	await process_frame
	var a := OS.get_cmdline_user_args()
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	check("Anna ist mit dem Hub verbunden", w.hub != null and w.hub.online, w._join_note)
	if w.hub == null or w.get("trade") == null:
		check("Handel vorhanden (Gegenprobe: der alte Stand hat keinen)", false, "w.trade fehlt")
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.weather.force(&"clear", 1.0)
	# Bert: zweiter Client
	var port: int = w.hub.port
	bert_link = HubLink.new()
	root.add_child(bert_link)
	bert_link.open("127.0.0.1", port, "Bert", "testwelt", "test", {}, "bbbb2222")
	var r2: Dictionary = await bert_link.wait_welcome(6.0)
	check("Bert (zweiter Client) ist verbunden", r2["ok"], str(r2["reason"]))
	var trade_script = load("res://scripts/trade.gd")
	bert = trade_script.new()
	bert.inventory = bert_inv
	bert.my_id = bert_link.my_id
	root.add_child(bert)
	bert.set_process_input(false)   # Bert wird ueber seine Methoden bedient; die Tasten gehoeren Anna
	bert.send_msg.connect(func(m): bert_link.send(m))
	bert_link.message.connect(func(d): bert.on_message(d))
	# Anna an einen ebenen Ort, Bert 3 m daneben
	var ap: Vector3 = w.player.global_position
	await frames(10)
	ap = w.player.global_position
	bert_pose(ap + Vector3(3.0, 0.0, 0.0))
	await wait_until(func(): return w.remote.figures.size() > 0 and w.remote.same_seg(w.remote.id_by_name("Bert")), 6.0)
	var bid: int = w.remote.id_by_name("Bert")
	await frames(8)   # die Figur gleitet an ihren Platz
	w.inventory.items = {&"wood": 12, &"bread": 1}
	bert_inv.items = {&"wood": 3, &"bread": 7}
	var t_wood0 := total(&"wood")
	var t_bread0 := total(&"bread")
	# ---------------------------------------------------------------- Anfrage: H in 3 m, nicht in 5 m
	var bp: Vector3 = w.remote.position_of(bid)
	face(bp)
	await frames(3)
	var lines3: String = str(w.interact._label.text)
	var off3: int = w.trade.offers_for_hud().size()
	bert_pose(ap + Vector3(5.2, 0.0, 0.0))
	await wait_until(func(): return absf(w.remote.position_of(bid).x - (ap.x + 5.2)) < 0.3, 6.0)
	await frames(6)
	var off5: int = w.trade.offers_for_hud().size()
	var lines5: String = str(w.interact._label.text)
	check("H-Angebot: in 3 m 'Tauschen mit Bert' im HUD, in 5,2 m kein Angebot (Reichweite 4 m)", off3 == 1 and lines3.contains("Tauschen") and off5 == 0 and not lines5.contains("Tauschen"), "3 m: %d Angebot, HUD '%s'; 5,2 m: %d Angebote" % [off3, lines3.replace("\n", "/"), off5])
	await tap(KEY_H)
	await frames(5)
	check("H in 5,2 m: Bert bekommt keine Anfrage, Anna bleibt frei", bert.phase == &"none" and w.trade.phase == &"none", "Bert %s, Anna %s" % [bert.phase, w.trade.phase])
	bert_pose(ap + Vector3(3.0, 0.0, 0.0))
	await wait_until(func(): return absf(w.remote.position_of(bid).x - (ap.x + 3.0)) < 0.3, 6.0)
	face(w.remote.position_of(bid))
	await frames(6)
	# ---------------------------------------------------------------- Anfrage in 3 m, Bert lehnt ab (Esc)
	await tap(KEY_H)
	var asked: bool = await wait_until(func(): return bert.phase == &"ask" and w.trade.phase == &"wait")
	var img_wait := await shot()
	var ttl: Control = w.trade._title
	var wait_px := text_px(img_wait, ttl.get_global_rect())
	check("H in 3 m: Bert bekommt die Anfrage ('Anna moechte tauschen'), Anna sieht 'Warte auf Bert' (Titel mindestens 200 Schriftpixel im Bild)", asked and bert._title.text.contains("Anna") and ttl.text.contains("Warte auf Bert") and wait_px >= 200, "Bert '%s', Anna '%s', %d Pixel" % [bert._title.text, ttl.text, wait_px])
	bert.cancel()   # Esc des Gegenuebers
	var closed: bool = await wait_until(func(): return bert.phase == &"none" and w.trade.phase == &"none")
	check("Bert lehnt ab: beide Fenster zu, nichts bewegt sich (Holz %d/%d, Brot %d/%d)" % [w.inventory.count(&"wood"), bert_inv.count(&"wood"), w.inventory.count(&"bread"), bert_inv.count(&"bread")], closed and w.inventory.count(&"wood") == 12 and w.inventory.count(&"bread") == 1 and bert_inv.count(&"wood") == 3 and bert_inv.count(&"bread") == 7, "Meldung: %s" % str(w.trade.notes))
	# ---------------------------------------------------------------- Tausch: Anna 5 Holz gegen Berts 2 Brot
	var opened: bool = await open_trade()
	check("Bert nimmt an: beide Fenster offen", opened, "Anna %s, Bert %s" % [w.trade.phase, bert.phase])
	var img_empty := await shot()
	var btn: Button = w.trade._btn
	check("'Tauschen' ist gesperrt, solange nichts angeboten wird", btn.disabled, "disabled %s" % str(btn.disabled))
	await tap(KEY_RIGHT)   # erste Ware (alphabetisch: Brot), noch Menge 1
	await tap(KEY_RIGHT)   # naechste: Holz (Menge bleibt 1)
	for i in 4:
		await tap(KEY_UP)
	check("Anna waehlt mit den Pfeiltasten 5 Holz (2 x Rechts = Holz, 5 x Hoch)", w.trade.sel_item == &"wood" and w.trade.sel_n == 5 and str(w.trade._mine.text) != "", "Ware %s, Menge %d" % [w.trade.sel_item, w.trade.sel_n])
	await wait_until(func(): return not w.trade.my_offer().is_empty())
	check("'Tauschen' bleibt gesperrt, solange nur Anna anbietet (nichts bewegt: Holz %d)" % w.inventory.count(&"wood"), btn.disabled and w.inventory.count(&"wood") == 12 and w.trade.escrow.is_empty(), "Holz %d" % w.inventory.count(&"wood"))
	bert.choose_item(1)   # Bert: Brot (alphabetisch erstes), Menge 1
	bert.change_n(1)   # 2
	await wait_until(func(): return not w.trade.their_offer().is_empty() and not bert.my_offer().is_empty())
	await frames(4)
	var img_both := await shot()
	check("beide bieten an: 'Tauschen' ist aktiv", not btn.disabled and w.trade.both_offer(), "Anna bietet %s, Bert bietet %s" % [str(w.trade.my_offer()), str(w.trade.their_offer())])
	# Bild: zwei Spalten, Mengen, Tauschen, beide Zustaende lesbar
	var lm: Rect2 = (w.trade._mine as Control).get_global_rect()
	var rt: Rect2 = (w.trade._theirs as Control).get_global_rect()
	var tm := text_px(img_both, lm)
	var tt := text_px(img_both, rt)
	var tb := text_px(img_both, btn.get_global_rect())
	var sm := text_px(img_both, (w.trade._st_mine as Control).get_global_rect())
	var st := text_px(img_both, (w.trade._st_theirs as Control).get_global_rect())
	var tb_off := text_px(img_empty, btn.get_global_rect())
	check("Bild: zwei Spalten nebeneinander (links '5 Holz', rechts '2 Brot'), Menge und Ware lesbar, 'Tauschen' >= 200 Schriftpixel, beide Zustaende lesbar", lm.end.x <= rt.position.x and w.trade._mine.text == "5 Holz" and w.trade._theirs.text == "2 Brot" and tm >= 200 and tt >= 200 and tb >= 200 and sm >= 60 and st >= 60, "links %d px '%s', rechts %d px '%s', Tauschen %d px (gesperrt: %d px), Zustaende %d/%d px" % [tm, w.trade._mine.text, tt, w.trade._theirs.text, tb, tb_off, sm, st])
	# Anna bestaetigt (Enter), Bert noch nicht: Pfand, nichts getauscht
	await tap(KEY_ENTER)
	await wait_until(func(): return w.trade.ok_ids.has(w.trade.my_id))
	check("Anna bestaetigt (Enter): 5 Holz liegen im Pfand (Bestand 7), Bert hat noch nichts bekommen, Zustand 'bereit'", w.inventory.count(&"wood") == 7 and int(w.trade.escrow.get("n", 0)) == 5 and bert_inv.count(&"wood") == 3 and w.trade._st_mine.text == "bereit" and w.trade._st_theirs.text == "wartet", "Holz %d, Pfand %s, Bert Holz %d, '%s'/'%s'" % [w.inventory.count(&"wood"), str(w.trade.escrow), bert_inv.count(&"wood"), w.trade._st_mine.text, w.trade._st_theirs.text])
	bert.confirm()
	var done: bool = await wait_until(func(): return w.trade.phase == &"none" and bert.phase == &"none")
	await frames(15)   # weiterspielen: danach darf sich nichts mehr aendern
	check("Tausch: Anna -5 Holz +2 Brot (7 / 3), Bert +5 Holz -2 Brot (8 / 5) - exakt, Pfand weg", done and w.inventory.count(&"wood") == 7 and w.inventory.count(&"bread") == 3 and bert_inv.count(&"wood") == 8 and bert_inv.count(&"bread") == 5 and w.trade.escrow.is_empty() and bert.escrow.is_empty(), "Anna Holz %d Brot %d, Bert Holz %d Brot %d" % [w.inventory.count(&"wood"), w.inventory.count(&"bread"), bert_inv.count(&"wood"), bert_inv.count(&"bread")])
	check("Summen vorher/nachher identisch (Holz %d, Brot %d): keine Duplikate" % [t_wood0, t_bread0], total(&"wood") == t_wood0 and total(&"bread") == t_bread0, "Holz %d -> %d, Brot %d -> %d" % [t_wood0, total(&"wood"), t_bread0, total(&"bread")])
	check("Meldung 'Getauscht: 5 Holz gegen 2 Brot'", w.trade.notes.has("Getauscht: 5 Holz gegen 2 Brot") and bert.notes.has("Getauscht: 2 Brot gegen 5 Holz"), "Anna %s, Bert %s" % [str(w.trade.notes), str(bert.notes)])
	# ---------------------------------------------------------------- Abbruch nach Bestaetigung: Anna Esc (echte Taste)
	var s_wood: int = w.inventory.count(&"wood")
	var s_bread: int = w.inventory.count(&"bread")
	var b_wood: int = bert_inv.count(&"wood")
	var b_bread: int = bert_inv.count(&"bread")
	opened = await open_trade()
	await tap(KEY_RIGHT)
	await tap(KEY_RIGHT)
	await tap(KEY_UP)
	await tap(KEY_UP)
	bert.choose_item(1)
	bert.change_n(1)
	await wait_until(func(): return w.trade.both_offer())
	await tap(KEY_ENTER)
	await wait_until(func(): return not w.trade.escrow.is_empty())
	var held: int = int(w.trade.escrow.get("n", 0))
	await tap(KEY_ESCAPE)
	await wait_until(func(): return w.trade.phase == &"none" and bert.phase == &"none")
	await frames(10)
	check("Abbruch nach der Bestaetigung (Anna Esc): Pfand (%d) zurueck, 0 Aenderung bei beiden" % held, held > 0 and w.inventory.count(&"wood") == s_wood and w.inventory.count(&"bread") == s_bread and bert_inv.count(&"wood") == b_wood and bert_inv.count(&"bread") == b_bread and w.trade.escrow.is_empty(), "Anna %d/%d, Bert %d/%d, Meldung %s" % [w.inventory.count(&"wood"), w.inventory.count(&"bread"), bert_inv.count(&"wood"), bert_inv.count(&"bread"), str(w.trade.notes)])
	# ---------------------------------------------------------------- Abbruch: Bert geht auf 5,5 m
	opened = await open_trade()
	await tap(KEY_RIGHT)
	await tap(KEY_RIGHT)
	await tap(KEY_UP)
	bert.choose_item(1)
	bert.change_n(1)
	await wait_until(func(): return w.trade.both_offer())
	await tap(KEY_ENTER)
	await wait_until(func(): return not w.trade.escrow.is_empty())
	bert_pose(ap + Vector3(5.5, 0.0, 0.0))
	var ended: bool = await wait_until(func(): return w.trade.phase == &"none", 8.0)
	await frames(6)
	check("Abbruch (Bert geht auf 5,5 m): Fenster zu, Pfand zurueck, 0 Aenderung, Meldung nennt den Grund", ended and w.inventory.count(&"wood") == s_wood and w.inventory.count(&"bread") == s_bread and bert_inv.count(&"wood") == b_wood and w.trade.escrow.is_empty() and str(w.trade.notes).contains("weit"), "Anna %d/%d, Meldung %s" % [w.inventory.count(&"wood"), w.inventory.count(&"bread"), str(w.trade.notes)])
	bert_pose(ap + Vector3(3.0, 0.0, 0.0))
	await wait_until(func(): return absf(w.remote.position_of(bid).x - (ap.x + 3.0)) < 0.3, 6.0)
	# ---------------------------------------------------------------- Bestand: Menge ist durch den Bestand begrenzt; Bestand aendert sich nach dem Angebot
	opened = await open_trade()
	await tap(KEY_RIGHT)
	await tap(KEY_RIGHT)
	for i in 30:
		await tap(KEY_UP, true)
	var capped: int = w.trade.sel_n
	check("Bestand: 30 x Umschalt+Hoch bleibt bei dem, was Anna hat (%d Holz)" % s_wood, capped == s_wood, "Menge %d, Bestand %d" % [capped, s_wood])
	bert.choose_item(-1)
	bert.change_n(1)
	await wait_until(func(): return w.trade.both_offer() and int(w.trade.my_offer().get("n", 0)) == capped)
	w.inventory.items[&"wood"] = 2   # Anna gibt das Holz zwischendurch anders aus
	await tap(KEY_ENTER)
	await frames(10)
	check("Bestand stimmt nicht mehr (Angebot %d Holz, im Gepaeck 2): Tausch abgebrochen, Meldung, kein Pfand, nichts gebucht" % capped, w.trade.escrow.is_empty() and w.inventory.count(&"wood") == 2 and bert_inv.count(&"wood") == b_wood and w.trade.notes.has("Tausch abgebrochen: Bestand stimmt nicht"), "Holz %d, Meldung %s" % [w.inventory.count(&"wood"), str(w.trade.notes)])
	await tap(KEY_ESCAPE)
	await wait_until(func(): return w.trade.phase == &"none")
	w.inventory.items[&"wood"] = s_wood
	# ---------------------------------------------------------------- Verboten: Werkzeug in der Hand, Kleidung, Fundstuecke
	w.inventory.add(&"pickaxe", 1)   # Werkzeuge gehen an den Handplatz, nie ins Inventar
	var goods: Array = w.trade.my_goods()
	var forbidden := [&"pickaxe", &"axe", &"wool_coat", &"fur_cap", &"wool_gloves"]
	var offered_bad := 0
	for g in goods:
		if g in forbidden or not Trade.tradable(g):
			offered_bad += 1
	var tradable_bad := 0
	for id in forbidden:
		if Trade.tradable(id):
			tradable_bad += 1
	for f in Funde.ALL:
		if Trade.tradable(StringName(str(f["id"]))):
			tradable_bad += 1
	opened = await open_trade()
	var seen := {}
	for i in goods.size() + 3:
		await tap(KEY_RIGHT)
		seen[w.trade.sel_item] = true
	check("Verboten: Werkzeug in der Hand, Kleidung und alle %d Fundstuecke sind nicht handelbar, tauchen im Gepaeck-Angebot nicht auf (0 von %d Waren; durchgeschaltet: %s)" % [Funde.ALL.size(), goods.size(), str(seen.keys())], offered_bad == 0 and tradable_bad == 0 and not seen.has(&"pickaxe"), "%d verbotene Waren im Angebot, %d verbotene handelbar" % [offered_bad, tradable_bad])
	# Meldung bei leerem Gepaeck
	w.inventory.items = {}
	w.trade.notes.clear()
	await tap(KEY_UP)
	check("leeres Gepaeck: 0 Angebote, Meldung 'Nichts zum Tauschen im Gepaeck'", w.trade.my_goods().is_empty() and w.trade.notes.has("Nichts zum Tauschen im Gepaeck"), str(w.trade.notes))
	await tap(KEY_ESCAPE)
	await wait_until(func(): return w.trade.phase == &"none")
	# ---------------------------------------------------------------- Verbindungsverlust: Hub weg waehrend das Pfand liegt
	w.inventory.items = {&"wood": 9}
	opened = await open_trade()
	await tap(KEY_UP)
	await tap(KEY_UP)
	bert_inv.items = {&"bread": 4}
	bert.choose_item(0)
	bert.change_n(1)
	await wait_until(func(): return w.trade.both_offer())
	await tap(KEY_ENTER)
	await wait_until(func(): return not w.trade.escrow.is_empty())
	var wood_held: int = w.inventory.count(&"wood")
	w.trade.abort_local("Verbindung zum Hub verloren - Tausch abgebrochen")   # das macht _on_hub_online(false)
	check("Verbindungsverlust waehrend des Pfands: Pfand zurueck (Holz 9), Fenster zu", w.inventory.count(&"wood") == 9 and wood_held == 7 and w.trade.phase == &"none" and w.trade.escrow.is_empty(), "Holz %d (vorher im Pfand: %d)" % [w.inventory.count(&"wood"), 9 - wood_held])
	bert.cancel()
	bert_link.close()
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
