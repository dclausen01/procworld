class_name SmokeSignal
extends Node3D

## T552: Rauchzeichen. 1 Torf auf ein brennendes Feuer (Kamin, Lagerfeuer) gibt DURATION Sekunden lang eine hohe, dunkle Rauchsaeule; das Feuer brennt
## solange dunkler, Karte und Minikarte zeigen ein Rauch-Symbol. Im Koop reicht der Hub die Nachricht `smoke` {seg, x, y, z, s} nur weiter: wer spaeter
## kommt, sieht sie nicht. Nicht im Spielstand. Geht das Feuer aus oder verschwindet es, endet das Zeichen nach GONE_S.

signal notice(text: String)
signal lit(e: Dictionary)          ## eigenes Zeichen: an den Hub

const DURATION := 120.0
const REACH := NightCamp.REACH
const GONE_S := 3.0                ## so lange darf das Feuer fehlen (Module laden nach einem Segmentwechsel erst nach)
const SAME_R := 0.5
const MAX := 16                    ## Zeichen zugleich (fremde Nachrichten koennen die Liste nicht fluten)
const TITLE := "Rauchzeichen"
const COL := Color(0.62, 0.62, 0.66)
const FLAME_DIM := 0.35            ## Helligkeit von Flamme und Licht unter dem Torf

var world: Node
var list: Array[Dictionary] = []   ## {seg: Vector2i, pos: Vector3, left: s, gone: s, plume: SmokePlume oder null, uid: int}

func _init() -> void:
	name = "SmokeSignal"

func _cur() -> Vector2i:
	return world.segments.cur if world.segments != null else Vector2i.ZERO

func at(seg: Vector2i, pos: Vector3) -> Dictionary:
	for e in list:
		if e["seg"] == seg and (e["pos"] as Vector3).distance_to(pos) <= SAME_R:
			return e
	return {}

## Neues Zeichen (eigenes oder vom Hub). false, wenn dort schon eines brennt oder die Liste voll ist.
func add(seg: Vector2i, pos: Vector3, left: float) -> bool:
	if left <= 0.0 or list.size() >= MAX or not at(seg, pos).is_empty():
		return false
	list.append({"seg": seg, "pos": pos, "left": minf(left, DURATION), "gone": 0.0, "plume": null, "uid": -1})
	_tick(0.0)
	return true

## Nachricht des Hubs. Unbrauchbares wird still verworfen.
func on_hub(d: Dictionary) -> void:
	var s: Variant = d.get("seg")
	if not (s is Array and s.size() == 2):
		return
	var p := Vector3(float(d.get("x", INF)), float(d.get("y", INF)), float(d.get("z", INF)))
	if p.is_finite():
		add(Vector2i(int(s[0]), int(s[1])), p, float(d.get("s", 0.0)))

func light_up(uid: int) -> void:
	var pc: Dictionary = world.builder.piece_by_uid(uid)
	if pc.is_empty() or not Cooking.is_burning(pc, world.builder, world.weather):
		notice.emit("Feuer ist aus")
		return
	var e := at(_cur(), pc["pos"])
	if not e.is_empty():
		notice.emit("%s brennt schon (noch %d s)" % [TITLE, ceili(float(e["left"]))])
		return
	if world.inventory.count(&"peat") < 1:
		notice.emit("Kein Torf im Gepaeck")
		return
	if not add(_cur(), pc["pos"], DURATION):
		return
	world.inventory.items[&"peat"] = world.inventory.count(&"peat") - 1
	notice.emit("%s brennt (%d s)" % [TITLE, int(DURATION)])
	lit.emit(at(_cur(), pc["pos"]))

## Angebot am Feuer, nur mit Torf. Nachts gehoert E dem Schlafen (T368): dann Shift+E. Steht ein Topf am Feuer, gilt dessen Ziel (Shift+E nimmt den Topf);
## sind durch Eintopf oder Schlafen beide Tasten vergeben, erscheint das Zeichen nur als zweites Angebot.
func offers() -> Array:
	if world == null or world.player == null or world.builder == null or world.inventory == null or world.inventory.count(&"peat") < 1:
		return []
	if world.camp == null or not world.camp._on_foot():
		return []
	var fire: Dictionary = world.camp.fire_near(world.player.global_position)
	if fire.is_empty():
		return []
	var uid := int(fire["uid"])
	var e := at(_cur(), fire["pos"])
	var text := "%s (1 Torf)" % TITLE if e.is_empty() else "%s brennt (%d s)" % [TITLE, ceili(float(e["left"]))]
	var night: bool = NightCamp.is_night(world.time_of_day.hour)
	var o := {"id": "smoke", "text": text, "key": &"shift_e" if night else &"e", "pos": (fire["pos"] as Vector3) + Vector3(0, 0.3, 0), "reach": REACH,
		"target": "camp%d" % uid, "act": func(): light_up(uid)}
	for pc: Dictionary in world.builder.pieces:
		if StringName(pc["id"]) == Cooking.POT_ID and (pc["pos"] as Vector3).distance_to(fire["pos"]) <= Cooking.REACH:
			o["key"] = &"e"
			o["pos"] = (pc["pos"] as Vector3) + Vector3(0, 0.3, 0)
			o["target"] = "pot%d" % int(pc["uid"])
			if night or world.cooking.content(pc) > 0:
				o["weak"] = true   # Schlafen und "Eintopf nehmen" gehen vor
			break
	return [o]

func _process(delta: float) -> void:
	if not list.is_empty():
		_tick(delta)

func _tick(dt: float) -> void:
	var cur := _cur()
	for i in range(list.size() - 1, -1, -1):
		var e := list[i]
		e["left"] = float(e["left"]) - dt
		var here: bool = e["seg"] == cur
		if here:
			var pc := _fire_at(e)
			e["uid"] = int(pc.get("uid", -1))
			e["gone"] = 0.0 if not pc.is_empty() else float(e["gone"]) + dt
		if float(e["left"]) <= 0.0 or float(e["gone"]) > GONE_S:
			if e["plume"] != null:
				e["plume"].queue_free()
			list.remove_at(i)
			continue
		if here and e["plume"] == null:
			var sp := SmokePlume.signal_column()
			sp.weather = world.weather
			sp.position = (e["pos"] as Vector3) + Vector3(0, 1.0, 0)
			add_child(sp)
			e["plume"] = sp
		elif not here and e["plume"] != null:
			e["plume"].queue_free()
			e["plume"] = null
	var dark := {}
	for e in list:
		if int(e["uid"]) >= 0 and e["seg"] == cur:
			dark[int(e["uid"])] = true
	world.builder.smoky = dark

func _fire_at(e: Dictionary) -> Dictionary:
	var known: Dictionary = world.builder.piece_by_uid(int(e["uid"])) if int(e["uid"]) >= 0 else {}
	if known.is_empty() or (known["pos"] as Vector3).distance_to(e["pos"]) > SAME_R:
		known = {}
		for pc: Dictionary in world.builder.pieces:
			if StringName(pc["id"]) in Cooking.FIRE_IDS and (pc["pos"] as Vector3).distance_to(e["pos"]) <= SAME_R:
				known = pc
				break
	return known if Cooking.is_burning(known, world.builder, world.weather) else {}

## Fluechtige Markierungen fuer Karte und Minikarte (Form wie MapMarks).
func marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in list:
		out.append({"seg": e["seg"], "x": (e["pos"] as Vector3).x, "z": (e["pos"] as Vector3).z, "sym": MapMarks.SMOKE, "name": TITLE})
	return out
