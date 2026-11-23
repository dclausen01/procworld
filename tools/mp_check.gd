extends SceneTree

## T110/T111: ein Mitspieler-Client (Rolle a oder b) gegen den ECHTEN Hub. Gesteuert von tools/mp_check.sh.
## Argumente: -- --seed 1337 --role a|b --hub host:port --join-welt testwelt --join-pw test --join-name Name --sync <ordner>
## Die Rollen verstaendigen sich ueber Marken-Dateien im Sync-Ordner; Messwerte erscheinen als "METRIC <name> <wert>".
var fails := 0
var sync := ""
var role := ""
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK [", role, "] ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func metric(name: String, v: float) -> void:
	print("METRIC ", name, " ", "%.3f" % v)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func now_ms() -> float:
	return Time.get_unix_time_from_system() * 1000.0

func touch(name: String, text := "1") -> void:
	var f := FileAccess.open(sync.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()

func wait_file(name: String, timeout_s := 60.0) -> String:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(sync.path_join(name)):
			await process_frame
			return FileAccess.get_file_as_string(sync.path_join(name))
		await process_frame
	return ""

func wait_until(cond: Callable, timeout_s := 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func key(code: Key, physical := true) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		if physical:
			ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await process_frame
	await frames(2)

func chat_has(text: String) -> bool:
	for l in w.chat.lines:
		if text in l:
			return true
	return false

## Mittlere Hangneigung-Maximum (Grad) im Quadrat +-half um (x, z).
func patch_slope_deg(x: float, z: float, half: float) -> float:
	var worst := 0.0
	var f: HeightField = w.terrain
	var gx := -half
	while gx <= half:
		var gz := -half
		while gz <= half:
			var dx := (f.height_at(x + gx + 1.0, z + gz) - f.height_at(x + gx - 1.0, z + gz)) * 0.5
			var dz := (f.height_at(x + gx, z + gz + 1.0) - f.height_at(x + gx, z + gz - 1.0)) * 0.5
			worst = maxf(worst, rad_to_deg(atan(sqrt(dx * dx + dz * dz))))
			gz += 2.0
		gx += 2.0
	return worst

## Naechster ebener Grund (Quadrat 24 x 24 m, Neigung < 15 Grad, ueber dem Wasser) um `from`.
func flat_site(from: Vector2) -> Vector3:
	var r := 0.0
	while r <= 400.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var ang := TAU * k / steps
			var x := from.x + cos(ang) * r
			var z := from.y + sin(ang) * r
			if w.terrain.height_at(x, z) > w.terrain.water_level + 1.5 and patch_slope_deg(x, z, 12.0) < 15.0:
				return Vector3(x, 0.0, z)
		r += 6.0
	return Vector3(from.x, 0.0, from.y)

func shot() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Sichtbarkeit einer Figur ueber ihre FARBPIXEL: Bild mit allen Figuren ausgeblendet gegen Bild mit nur dieser Figur (ohne Namensschild);
## gezaehlt wird die groesste zusammenhaengende Flaeche geaenderter Pixel, deren Farbton zur Spielerfarbe passt. {px, hue_ok, hue}
func figure_pixels(id: int) -> Dictionary:
	var rp: RemotePlayers = w.remote
	var tags := {}
	for fid in rp.figures:
		tags[fid] = rp.figures[fid]["tag"].visible
		rp.figures[fid]["tag"].visible = false
		rp.figures[fid]["node"].visible = false
	await shot()
	var base: Image = await shot()
	rp.figures[id]["node"].visible = true
	var with: Image = await shot()
	with = await shot()
	for fid in rp.figures:
		rp.figures[fid]["node"].visible = true
		rp.figures[fid]["tag"].visible = tags[fid]
	var cam: Camera3D = w.player.camera
	var res := {"px": 0, "hue_ok": false, "hue": -1.0}
	var fp: Vector3 = rp.position_of(id) + Vector3(0, 0.9, 0)
	if cam.is_position_behind(fp):
		return res
	var c := cam.unproject_position(fp)
	var W := with.get_width()
	var H := with.get_height()
	var x0 := clampi(int(c.x) - 220, 0, W - 1)
	var x1 := clampi(int(c.x) + 220, 1, W)
	var y0 := clampi(int(c.y) - 220, 0, H - 1)
	var y1 := clampi(int(c.y) + 220, 1, H)
	var bw := x1 - x0
	var mask := PackedByteArray()
	mask.resize(bw * (y1 - y0))
	for y in range(y0, y1):
		for x in range(x0, x1):
			var a := base.get_pixel(x, y)
			var b := with.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.18:
				mask[(y - y0) * bw + (x - x0)] = 1
	var best: Array[int] = []
	for i in mask.size():
		if mask[i] != 1:
			continue
		var comp: Array[int] = []
		var stack: Array[int] = [i]
		mask[i] = 2
		while not stack.is_empty():
			var cur: int = stack.pop_back()
			comp.append(cur)
			var cx := cur % bw
			var cy := cur / bw
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var nx: int = cx + d[0]
				var ny: int = cy + d[1]
				if nx >= 0 and nx < bw and ny >= 0 and ny < (y1 - y0) and mask[ny * bw + nx] == 1:
					mask[ny * bw + nx] = 2
					stack.append(ny * bw + nx)
		if comp.size() > best.size():
			best = comp
	res["px"] = best.size()
	if best.size() > 0:
		var sum := Vector3.ZERO
		for i in best:
			var px := with.get_pixel(x0 + i % bw, y0 + i / bw)
			sum += Vector3(px.r, px.g, px.b)
		sum /= best.size()
		var avg := Color(sum.x, sum.y, sum.z)
		var want := Color.html(rp.figures[id]["color"])
		var dh := absf(avg.h - want.h)
		dh = minf(dh, 1.0 - dh)
		res["hue"] = avg.h
		res["hue_ok"] = dh < 0.08
	return res

func bury(id: int, on: bool) -> void:
	var rp: RemotePlayers = w.remote
	rp.frozen = on
	rp.figures[id]["node"].position.y += -8.0 if on else 8.0

func find_piece(uid: int) -> Dictionary:
	return w.builder.piece_by_uid(uid)

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	role = a[a.find("--role") + 1]
	sync = a[a.find("--sync") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	var t := 0
	while w.player == null and t < 3000:
		await process_frame
		t += 1
	await frames(5)
	metric("bereit_nach_s", Time.get_ticks_msec() / 1000.0)
	check("mit Hub verbunden", w.hub != null and w.hub.online and w.remote != null, w._join_note)
	if w.hub == null:
		quit(1)
		return
	if role == "a":
		await run_a()
	else:
		await run_b()
	print("ALLES OK" if fails == 0 else "FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- Rolle A: laufen, bauen

func run_a() -> void:
	var sp: Vector2 = w.terrain.find_spawn()
	var site := flat_site(sp)
	w.player.place_at(site.x, site.z)
	await frames(20)   # landen
	metric("hang_max_grad", patch_slope_deg(site.x, site.z, 12.0))
	var p0: Vector3 = w.player.position
	touch("a_pos", "%f %f %f" % [p0.x, p0.y, p0.z])
	# gehen: A laeuft langsam in x, die Position muss bei B ankommen
	touch("a_ready")
	check("B und Bot sichtbar bei A", await wait_until(func(): return w.remote.figures.size() >= 2, 20.0), "%d Mitspieler" % w.remote.figures.size())
	check("Chat von B angekommen", await wait_until(func(): return chat_has("Ben: hallo von Ben"), 30.0), str(w.chat.lines))
	w.hub.send({"t": "chat", "text": "Hallo Ben, ich baue jetzt"})
	# bauen (der Hub entscheidet; gesetzt wird bei der Bestaetigung)
	w.inventory.add(&"wood", 20)
	var before: int = w.builder.pieces.size()
	var bp := Vector3(p0.x + 6.0, w.terrain.height_at(p0.x + 6.0, p0.z), p0.z)
	var t_call := now_ms()
	var r: int = w.builder.place(&"floor", bp, 1)
	check("Bauen geht an den Hub (nicht lokal)", r == 0 and w.builder.pieces.size() == before, "place -> %d" % r)
	check("Modul bei A nach Bestaetigung da", await wait_until(func(): return w.builder.pieces.size() == before + 1, 5.0), "")
	var pc: Dictionary = w.builder.pieces[w.builder.pieces.size() - 1]
	check("eigenes Modul mit Erbauer, Kosten abgezogen", pc.get("by", "").begins_with("Anna#") and w.inventory.count(&"wood") < 20, "by=%s, Holz %d" % [pc.get("by", ""), w.inventory.count(&"wood")])
	touch("a_module", "%d %f %f %f %d %f" % [pc["uid"], pc["pos"].x, pc["pos"].y, pc["pos"].z, pc["rot"], t_call])
	await wait_file("b_saw_module", 30.0)   # B soll das Modul erst sehen, dann reisse ich es ab
	var wood_before: int = w.inventory.count(&"wood")
	w.builder.remove(pc["uid"])
	check("A reisst eigenes Modul ab", await wait_until(func(): return w.builder.pieces.size() == before, 5.0) and w.inventory.count(&"wood") > wood_before, "Holz %d -> %d" % [wood_before, w.inventory.count(&"wood")])
	var bp2 := Vector3(p0.x - 6.0, w.terrain.height_at(p0.x - 6.0, p0.z), p0.z)
	w.builder.place(&"floor", bp2, 0)
	await wait_until(func(): return w.builder.pieces.size() == before + 1, 5.0)
	var final_piece: Dictionary = w.builder.pieces[w.builder.pieces.size() - 1]
	touch("a_final", "%d" % final_piece["uid"])
	# Wand setzen und per Tuer-Rahmen ersetzen: EINE replace-Nachricht (T117)
	w.inventory.add(&"wood", 30)
	w.inventory.add(&"fiber", 5)   # Tuer-Rahmen kostet 3 Holz + 1 Faser
	var wp := Vector3(p0.x, w.terrain.height_at(p0.x, p0.z - 8.0), p0.z - 8.0)
	var n_before: int = w.builder.pieces.size()
	w.builder.place(&"wall", wp, 0)
	await wait_until(func(): return w.builder.pieces.size() == n_before + 1, 5.0)
	var wall_pc: Dictionary = w.builder.pieces[w.builder.pieces.size() - 1]
	var t_rep := now_ms()
	var door_r: int = w.builder.place(&"door", wall_pc["pos"] + Vector3(0, 1.0, 0), wall_pc["rot"])
	var replaced: bool = await wait_until(func(): return w.builder.piece_by_uid(wall_pc["uid"]).is_empty() and _count_id(&"door") == 1, 5.0)
	check("A: Wand durch Tuer-Rahmen ersetzt (eine Nachricht, Wand weg, Rahmen da)", replaced and w.builder.pieces.size() == n_before + 1, "Module %d (erwartet %d), place -> %d, Baumeldung '%s'" % [w.builder.pieces.size(), n_before + 1, door_r, w.builder.message])
	touch("a_replace", "%f %f %f %d" % [wall_pc["pos"].x, wall_pc["pos"].y, wall_pc["pos"].z, wall_pc["uid"]])
	await wait_file("b_done", 60.0)
	check("A: Modul am Ende noch da", not find_piece(final_piece["uid"]).is_empty(), "uid %d" % final_piece["uid"])
	touch("a_quit")
	await wait_file("all_done", 60.0)
	await w.quit_clean()

# ---------------------------------------------------------------- Rolle B: beobachten, schreiben

func run_b() -> void:
	await wait_file("a_ready", 60.0)
	var ap := (await wait_file("a_pos")).split(" ")
	var apos := Vector3(float(ap[0]), float(ap[1]), float(ap[2]))
	w.player.place_at(apos.x, apos.z + 6.0)
	w.player.yaw = 0.0
	w.player.pitch = -0.05
	w.player.camera.rotation.x = w.player.pitch
	var base: int = w.builder.pieces.size()
	var t_arrive := [0.0]
	var rx := [0.0, 0.0]   # Ankunft der ersten place-Bestaetigung, Zeit bis zur Anwendung
	w.hub.message.connect(func(d: Dictionary):
		if d.get("t") == "module" and d.get("op") == "place" and d.get("ok", false) and rx[0] == 0.0:
			rx[0] = d["_rx_ms"]
			rx[1] = now_ms() - d["_rx_ms"])   # dieser Handler laeuft nach dem der Welt: alles angewendet
	var gap := [0.0]
	var watch := func():
		var last := Time.get_ticks_msec()
		while t_arrive[0] == 0.0:
			await process_frame
			gap[0] = maxf(gap[0], float(Time.get_ticks_msec() - last))
			last = Time.get_ticks_msec()
			if w.builder.pieces.size() > base:
				t_arrive[0] = now_ms()
	watch.call()
	check("A's Figur ist da", await wait_until(func(): return w.remote.id_by_name("Anna") >= 0, 10.0), str(w.remote.figures.keys()))
	var aid: int = w.remote.id_by_name("Anna")
	check("Position +-0,3 m (Figur gegen A)", await wait_until(func(): return w.remote.position_of(aid).distance_to(apos) <= 0.3, 5.0), "Abstand %.3f m" % w.remote.position_of(aid).distance_to(apos))
	metric("figur_abweichung_m", w.remote.position_of(aid).distance_to(apos))
	var tag: Label3D = w.remote.figures[aid]["node"].get_node("Nametag")
	check("Namensschild", tag.text == "Anna" and tag.visible, tag.text)
	# Chat per echten Tasten: T oeffnet, Esc schliesst ohne zu senden, T + Enter sendet
	await key(KEY_T)
	check("T oeffnet die Chat-Eingabe", w.chat.is_typing and w.player.ui_blocked, "")
	await key(KEY_ESCAPE, false)
	check("Esc schliesst die Eingabe", not w.chat.is_typing and not w.player.ui_blocked, "")
	await key(KEY_T)
	w.chat._edit.text = "hallo von Ben"
	await key(KEY_ENTER, false)
	check("Enter sendet und schliesst", not w.chat.is_typing, "")
	check("eigene Zeile erscheint unten links", await wait_until(func(): return chat_has("Ben: hallo von Ben"), 3.0), str(w.chat.lines))
	check("Chat von A angekommen", await wait_until(func(): return chat_has("Anna: Hallo Ben"), 30.0), str(w.chat.lines))
	# Modul von A
	var mod := (await wait_file("a_module", 30.0)).split(" ")
	var uid := int(mod[0])
	await wait_until(func(): return t_arrive[0] > 0.0, 5.0)
	check("Modul von A bei B da (richtige Zelle, Ausrichtung)", not find_piece(uid).is_empty() and find_piece(uid)["pos"].distance_to(Vector3(float(mod[1]), float(mod[2]), float(mod[3]))) < 0.01 and find_piece(uid)["rot"] == int(mod[4]), str(find_piece(uid)))
	var lat: float = rx[0] - float(mod[5])   # Hub -> Netz -> B (bis zum Eintreffen der Nachricht)
	metric("modul_latenz_ms", lat)
	metric("modul_anwenden_ms", rx[1])
	metric("laengste_bildpause_ms", gap[0])
	# Die 300 ms (Anfrage -> Ankunft) misst mp_check.sh am Hilfsspieler Cleo, ohne Bildabhaengigkeit. B liest nur einmal je Bild:
	# hier auf Software-Rendering (llvmpipe) gilt nur die Grobgrenze.
	check("Modul bei B (Bild-gebunden, Grobgrenze 2 s)", lat <= 2000.0 and lat > -50.0, "%.0f ms, Anwenden %.0f ms, laengste Bildpause %.0f ms" % [lat, rx[1], gap[0]])
	# A reisst sein erstes Modul erst ab, wenn B es gesehen hat; die Probe "fremd" ist das zweite (a_final).
	touch("b_saw_module")
	var fin := int(await wait_file("a_final", 30.0))
	check("zweites Modul von A bei B", await wait_until(func(): return not find_piece(fin).is_empty(), 5.0), "uid %d" % fin)
	check("Modul gilt als fremd (Erbauer Anna#kurzid)", find_piece(fin).get("by", "").begins_with("Anna#"), str(find_piece(fin).get("by", "")))
	w.ui.flash("")
	var ok_rm: bool = w.builder.remove(fin)
	check("B: Abriss wird gesendet", ok_rm, "")
	check("Abriss abgelehnt, Meldung im HUD", await wait_until(func(): return "Fremdes Modul" in w.ui._flash, 3.0) and not find_piece(fin).is_empty(), w.ui._flash)
	# Ersetzen bei A (Wand -> Tuer-Rahmen): bei B gleiche Stelle, Wand weg
	var rp := (await wait_file("a_replace", 30.0)).split(" ")
	var rpos := Vector3(float(rp[0]), float(rp[1]), float(rp[2]))
	var seen_door: bool = await wait_until(func(): return _door_at(rpos) and w.builder.piece_by_uid(int(rp[3])).is_empty(), 5.0)
	check("Ersetzen bei B angekommen: Tuer-Rahmen an der Stelle, Wand weg", seen_door, "Stelle %s" % str(rpos))
	# Render zwei Figuren + Chatzeile (A im Bild, Bot Cleo daneben)
	await wait_until(func(): return w.remote.figures.size() >= 2, 10.0)
	var cid: int = w.remote.id_by_name("Cleo")
	var mid: Vector3 = (w.remote.position_of(aid) + w.remote.position_of(cid)) * 0.5
	w.player.place_at(mid.x - 1.0, mid.z + 4.5)   # 4,5 m vor den beiden, Blick auf die Mitte
	await frames(15)
	var dv: Vector3 = mid + Vector3(0, 1.0, 0) - w.player.camera.global_position
	w.player.yaw = atan2(-dv.x, -dv.z)
	w.player.pitch = clampf(atan2(dv.y, Vector2(dv.x, dv.z).length()), -1.0, 1.0)
	w.player.camera.rotation.x = w.player.pitch
	await frames(20)
	w.player.set_physics_process(false)
	if OS.get_environment("MP_HIDE") == "1":
		bury(cid, true)   # Gegenprobe von aussen: der Lauf muss rot werden
	for who in [["Anna", aid], ["Cleo", cid]]:
		var r: Dictionary = await figure_pixels(who[1])
		check("Figur %s im Bild: Farbpixel (>= 300 zusammenhaengend, passender Farbton)" % who[0], r["px"] >= 300 and r["hue_ok"], "%d Pixel, Farbton %.2f" % [r["px"], r["hue"]])
		metric("figur_pixel_" + who[0].to_lower(), r["px"])
	if OS.get_environment("MP_HIDE") == "1":
		bury(cid, false)
	# Gegenprobe im Lauf: Figur hinter dem Hang (8 m im Boden) darf NICHT als sichtbar zaehlen
	bury(aid, true)
	var rg: Dictionary = await figure_pixels(aid)
	check("Gegenprobe: verdeckte Figur zaehlt nicht als sichtbar", rg["px"] < 300, "%d Pixel" % rg["px"])
	bury(aid, false)
	w.player.set_physics_process(true)
	w.hub.send({"t": "chat", "text": "Schoen hier!"})   # frische Chatzeile fuer das Bild
	await wait_until(func(): return chat_has("Ben: Schoen hier!"), 5.0)
	await frames(10)
	var img: Image = await shot()
	img.save_png("res://renders/85_multiplayer_zwei_spieler.png")
	print("RENDER 85_multiplayer_zwei_spieler ", img.get_size(), " Figuren ", w.remote.figures.size())
	check("Chatzeile im Bild", w.chat.lines.size() > 0 and w.chat._label.visible, str(w.chat.lines.size()))
	touch("b_phase1")
	# --- Hub faellt aus: nach 5 s offline, Spiel laeuft weiter ---
	var t_kill := float(await wait_file("hub_killed", 60.0))
	var p_before: Vector3 = w.player.position
	var went_off: bool = await wait_until(func(): return not w.hub.online, 12.0)
	var off_s: float = (now_ms() - t_kill) / 1000.0
	check("Hub weg: HUD zeigt offline", went_off and "offline" in w._net_label.text, "%.1f s nach dem Ausfall" % off_s)
	metric("offline_nach_s", off_s)
	check("offline erst nach ~5 s (nicht sofort)", off_s >= 4.0, "%.1f s" % off_s)
	var f0 := Engine.get_process_frames()
	w.player.place_at(w.player.position.x + 1.0, w.player.position.z)
	await frames(10)
	check("Spiel laeuft offline weiter", Engine.get_process_frames() > f0 + 5 and w.player.position.distance_to(p_before) > 0.5, "")
	w.inventory.add(&"wood", 20)
	var n_off: int = w.builder.pieces.size()
	w.builder.place(&"floor", Vector3(apos.x + 12.0, w.terrain.height_at(apos.x + 12.0, apos.z + 6.0), apos.z + 6.0), 0)
	check("offline wird lokal gebaut", w.builder.pieces.size() == n_off + 1, "")
	touch("b_offline")
	# --- Hub wieder da, im Stand hat sich etwas geaendert (Bot Zoe) ---
	await wait_file("hub_back", 60.0)
	check("Wiederverbinden: online", await wait_until(func(): return w.hub.online, 20.0), w._net_label.text)
	var zoe: bool = await wait_until(func(): return _has_by("Zoe"), 5.0)
	check("Hub-Stand uebernommen (neues Modul von Zoe da)", zoe, "")
	var local_left := 0
	for p in w.builder.pieces:
		if p.get("by", "") == "":
			local_left += 1   # nur das Offline-Modul hat keinen Erbauer
	check("lokales Offline-Modul ist weg (alle Module stammen vom Hub)", local_left == 0 and w.builder.pieces.size() >= 2, "%d Module, ohne Erbauer %d" % [w.builder.pieces.size(), local_left])
	touch("b_done")
	await wait_file("all_done", 60.0)
	await w.quit_clean()

func _door_at(pos: Vector3) -> bool:
	for p in w.builder.pieces:
		if p["id"] == &"door" and p["pos"].distance_to(pos) < 0.05:
			return true
	return false

func _count_id(id: StringName) -> int:
	var n := 0
	for p in w.builder.pieces:
		if p["id"] == id:
			n += 1
	return n

func _has_by(who: String) -> bool:
	for p in w.builder.pieces:
		if str(p.get("by", "")).begins_with(who + "#"):
			return true
	return false
