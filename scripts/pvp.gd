class_name Pvp
extends CanvasLayer

## T477: Optionaler PvP-Modus (nur im Hub). Einwilligung = Einstellung "PvP erlauben" (PlayerSettings "pvp"); Schaden nur, wenn BEIDE sie an haben.
## Der Client sucht nur das Ziel (gleiche Sicht-Regel wie bei Kreaturen) und meldet den Treffer; ob er zaehlt, entscheidet der Hub. Die Herzen
## fuehrt wie bisher der Client (Vitals). Hier: Ziele, Meldungen, roter Bildrand, Sturz (2 s dunkel, dann Start der Heimatinsel, 3 s geschuetzt).

const DOWN_S := 2.0
const SAFE_S := 3.0
const FLASH_S := 0.25
const EDGE := 0.06          ## Breite des roten Randes (Anteil der Bildschirmseite)
const HIT_R := 0.6          ## Pfeil: Abstand zur Koerperachse

var world: Node             ## World
var supported := false      ## Hub kennt PvP (welcome.pvp)
var flags := {}             ## id -> bool (Register des Hubs)
var down_t := -1.0          ## > 0: bewusstlos, Restzeit
var _sent := false
var _by := ""               ## waehrend eines gezaehlten Spielertreffers: Name des Angreifers
var _flash_t := 0.0
var _drawn := false         ## roter Rand mindestens einmal gezeichnet (auch bei sehr langsamen Bildern)
var _edges: Array[ColorRect] = []
var _dark: ColorRect
var _text: Label

func _init() -> void:
	name = "Pvp"
	layer = 9   # ueber HUD und HitFeedback, unter Fund-Hinweis und Spickzettel
	for i in 4:
		var r := ColorRect.new()
		r.name = "Edge%d" % i
		r.color = Color(0.9, 0.0, 0.0, 0.75)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_right = EDGE if i == 2 else 1.0
		r.anchor_bottom = EDGE if i == 0 else 1.0
		r.anchor_top = 1.0 - EDGE if i == 1 else 0.0
		r.anchor_left = 1.0 - EDGE if i == 3 else 0.0
		r.visible = false
		_edges.append(r)
		add_child(r)
	_dark = ColorRect.new()
	_dark.name = "Down"
	_dark.color = Color(0.0, 0.0, 0.0, 0.94)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.visible = false
	add_child(_dark)
	_text = Label.new()
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 30)
	_dark.add_child(_text)

func enabled() -> bool:
	return supported and world.hub != null and world.hub.online and PlayerSettings.get_bool("pvp")

## welcome bzw. Neuverbindung: Faehigkeit und Register uebernehmen; der eigene Stand wird im naechsten Schritt gemeldet.
func on_welcome(d: Dictionary) -> void:
	supported = d.get("pvp", false) == true
	_sent = false   # der Hub fuehrt einen neuen Spieler immer mit "aus"
	on_roster(d.get("players", []))

func on_roster(players: Array) -> void:
	flags.clear()
	for p in players:
		flags[int(p["id"])] = p.get("pvp", false) == true

func _process(delta: float) -> void:
	if supported and world.hub != null and world.hub.online:
		var on := PlayerSettings.get_bool("pvp")
		if on != _sent:
			_sent = on
			world.hub.send({"t": "pvp", "on": on})
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0 and not _drawn:
			_flash_t = 0.001   # noch kein Bild damit gezeichnet: stehen lassen
		elif _flash_t <= 0.0:
			for r in _edges:
				r.visible = false
	if down_t >= 0.0:
		down_t -= delta
		if down_t <= 0.0:
			_wake()

## Mitspieler, die ich treffen darf: [{id, pos (Fuesse)}]. Leer, wenn mein PvP aus ist.
func targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not enabled() or down_t >= 0.0 or world.remote == null:
		return out
	for id in world.remote.figures:
		var f: Dictionary = world.remote.figures[id]
		if flags.get(id, false) and f["seen"] and world.remote.same_seg(id):
			out.append({"id": id, "pos": (f["node"] as Node3D).position})
	return out

## Freie Sicht vom Auge bzw. Abschusspunkt auf die Figur (T223/T457: Wand, Scheibe, Tuer, Erde).
func _sees(from: Vector3, feet: Vector3) -> bool:
	return world.builder == null or world.builder.sees_body(from, feet, 1.0)

## Axt-Hieb: naechster Mitspieler vor mir in Reichweite. true = gemeldet (dann wird nichts anderes mehr geschlagen).
func strike(origin: Vector3, dir: Vector3) -> bool:
	if world.hand == null or world.hand.current != &"axe":
		return false
	var best := -1
	var best_d := Creatures.REACH
	for t in targets():
		var to: Vector3 = t["pos"] + Vector3(0, 1.0, 0) - origin
		var d := to.length()
		if d > best_d or d < 0.01 or to.normalized().dot(dir) < Creatures.REACH_COS or not _sees(origin, t["pos"]):
			continue
		best = t["id"]
		best_d = d
	if best < 0:
		return false
	world.hub.send({"t": "pvp_hit", "to": best, "kind": "axe"})
	return true

## Pfeil: erster Mitspieler auf der Strecke p0 -> p1, vom Abschuss `start` aus sichtbar. {id, u, pos} oder {}.
func arrow_test(p0: Vector3, p1: Vector3, start: Vector3) -> Dictionary:
	var best := {}
	for t in targets():
		for h: float in [0.6, 1.3]:
			var sd := Bow._seg_dist(p0, p1, t["pos"] + Vector3(0, h, 0))
			if sd[0] <= HIT_R and (best.is_empty() or sd[1] < best["u"]) and _sees(start, t["pos"]):
				best = {"id": t["id"], "u": sd[1], "pos": p0.lerp(p1, sd[1])}
	return best

func arrow_hit(id: int) -> void:
	if enabled():
		world.hub.send({"t": "pvp_hit", "to": id, "kind": "arrow"})

## Explosion am Punkt `pos`: alle Mitspieler im Radius (die Deckung prueft zusaetzlich der Hub).
func blast(pos: Vector3) -> void:
	for t in targets():
		if pos.distance_to(Geometry3D.get_closest_point_to_segment(pos, t["pos"], t["pos"] + Vector3(0, 1.8, 0))) <= Bow.EXPL_R and _sees(pos, t["pos"]):
			world.hub.send({"t": "pvp_hit", "to": t["id"], "kind": "blast", "x": pos.x, "z": pos.z})

func on_msg(d: Dictionary) -> void:
	match d.get("t", ""):
		"pvp_state":
			on_roster(d["players"])
		"pvp_ok":
			world.feedback.on_creature_hit(-1, false, Vector3.ZERO)   # dieselbe Treffermarke wie bei Kreaturen
		"pvp_dmg":
			take_hit(str(d.get("by", "Jemand")))

## Der Hub sagt: ich bin getroffen. Ist mein PvP inzwischen aus, passiert nichts.
func take_hit(by: String) -> void:
	if not PlayerSettings.get_bool("pvp") or down_t >= 0.0:
		return
	_by = by
	var counted: bool = world.vitals.damage(Vitals.QUARTERS)   # bei 0 Herzen ruft die Welt claim_faint()
	_by = ""
	if not counted:
		return
	_flash_t = FLASH_S
	_drawn = false
	if DisplayServer.get_name() == "headless":
		_drawn = true   # dort wird nie gezeichnet
	else:
		RenderingServer.frame_post_draw.connect(func(): _drawn = true, CONNECT_ONE_SHOT)
	for r in _edges:
		r.visible = true
	if down_t < 0.0:
		world._toast("Getroffen von %s" % by)

## Ohnmacht durch einen Spielertreffer? Dann uebernimmt PvP den Ablauf (true), sonst die uebliche Ohnmacht.
func claim_faint() -> bool:
	if _by == "":
		return false
	down_t = DOWN_S
	_text.text = "Du wurdest von %s erledigt" % _by
	_dark.visible = true
	Modals.open(&"pvp_down")
	world.player.ui_blocked = true
	if world.bow != null:
		world.bow.cancel()
	world.hub.send({"t": "pvp_down"})
	return true

func _wake() -> void:
	down_t = -1.0
	_dark.visible = false
	Modals.close(&"pvp_down")
	world.player.ui_blocked = Modals.any_open()
	world.wake_home()
	world.vitals.restore()
	world.vitals.invuln = SAFE_S

func _exit_tree() -> void:
	Modals.close(&"pvp_down")
