class_name HandTool
extends Node3D

## T59: Werkzeug in der Hand. Handplatz mit Q: leer -> Axt -> Fackel (nur, was hergestellt wurde). Das Werkzeug haengt als Ansichtsmodell an der
## Kamera (rechts unten); Hieb (Ernten, LMB ausserhalb des Baumodus) bewegt es kurz und kehrt zurueck. Axt und Fackel sind Rezepte der
## Werkzeugstufe (= Stufe 1, Werkbank in der Naehe); ohne Werkzeug bleibt Ernten moeglich, dauert aber laenger. Die Fackel in der Hand
## leuchtet nachts (gleiche Dunkelheitskurve wie gebaute Lampen), tags nicht.

signal changed
signal notice(msg: String)   ## T62: Meldung (z. B. Fackel beim Wechsel hergestellt / fehlt)
signal struck(damage: int)   ## Mitte eines Schlags (LMB): der Hieb trifft jetzt, damage 0 = nichts in der Hand

const TOOLS := {
	&"axe": {"name": "Axt", "cost": {&"wood": 3, &"stone": 2}, "unlock": {"art": &"werkbank"}},
	&"torch": {"name": "Fackel", "recipe": &"torch"},
	## T152: Bogen. In der Hand: linke Maustaste halten spannt, loslassen schiesst (Bow). Pfeile stellt das Panel her (Bow.CRAFT_COST).
	&"bow": {"name": "Bogen", "cost": {&"wood": 4, &"fiber": 2}, "unlock": {"art": &"werkbank"}},
	## T72: Handlaterne. `carry`: wird getragen, nicht in die Hand genommen (kein Handplatz, nicht im Q-Wechsel); die Hand bleibt frei fuer die Axt.
	## T78: Kletterausruestung (Steigeisen + Seil), getragen wie die Laterne: Flanken bis 65 Grad langsam erklimmbar (PlayerController.can_climb).
	&"climbing": {"name": "Kletterausruestung", "cost": {&"stone": 3, &"fiber": 4, &"wood": 1}, "unlock": {"art": &"fundstueck", "id": &"verwitterte_karte"}, "carry": true},
	## T149: Schild. Getragen (kein Handplatz); mit der rechten Maustaste gehalten, steht es vor dem Koerper (blockt nur den Kegel von vorn).
	&"shield": {"name": "Schild", "cost": {&"wood": 3, &"fiber": 1}, "unlock": {"art": &"start"}, "carry": true},
	## T412: Fischernetz als Werkzeug im Handplatz (Pilotfall des Gegenstands-Systems): Q waehlt es, am Wasser LMB wirft es aus (Fishing).
	## T418: Spitzhacke fuer Erzadern in Hoehlen (E an der Ader). Kein Stufensystem; wie beim Faellen kostet das Ernten keine Ausdauer, nur Zeit (MINE_S).
	&"pickaxe": {"name": "Spitzhacke", "cost": {&"wood": 2, &"stone": 3}, "unlock": {"art": &"werkbank"}},
	&"fishnet": {"name": "Fischernetz", "cost": {&"fiber": 3, &"wood": 1}, "unlock": {"art": &"start"}},
	&"lantern": {"name": "Handlaterne", "cost": {&"wood": 2, &"fiber": 1, &"wax": 1}, "unlock": {"art": &"fundstueck", "id": &"verwitterte_karte"}, "carry": true},   ## T62: kein eigenes Rezept, Kosten/Freischaltung kommen vom Bau-Rezept `torch` (data/recipes.gd)
}
const ORDER: Array[StringName] = [&"axe", &"torch", &"bow", &"fishnet", &"pickaxe"]
const PANEL_ORDER: Array[StringName] = [&"axe", &"bow", &"pickaxe", &"fishnet", &"shield", &"lantern", &"climbing"]   ## T62: im Werkzeug-Block des Panels nur Werkzeuge mit eigenem Rezept; die Fackel steht dort nicht (ein Rezept)
const DAMAGE := {&"axe": 2, &"torch": 1, &"pickaxe": 2}   ## T61: Schaden je Hieb (Kreatur: 6 Trefferpunkte); T441: die Spitzhacke schlaegt wie die Axt (keine Aufruestung)
const SWING_S := 0.4                 ## Dauer eines Hiebs
const SWING_PEAK := {&"axe": 1.2, &"torch": 0.5, &"bow": 0.3, &"fishnet": 0.3, &"pickaxe": 1.1}   ## groesster Ausschlag (rad) um die Querachse
const MINE_S := 0.9                  ## T418: ein Hieb an der Erzader (wie die Steinernte mit der Axt)
const HARVEST_BARE_S := 1.2          ## Ernten ohne Werkzeug (und mit der Fackel in der Hand)
const HARVEST_AXE_S := {&"wood": 0.4, &"fiber": 0.6}   ## mit Axt je Art (T444: Stein nicht mehr - das ist die Spitzhacke)
const HARVEST_PICK_S := {&"stone": 0.9}                 ## T444: mit der Spitzhacke (so schnell wie bisher die Axt am Stein)
const TORCH_ENERGY := 1.4
const LANTERN_ENERGY := 0.9      ## T72: schwaecher als die Fackel (1,4)
const LANTERN_RANGE := 6.0       ## ... und kleinere Reichweite (Fackel 9 m)
const REST_POS := Vector3(0.34, -0.32, -0.6)
## T164: Bogen-Ansichtsmodell. Stab aus 7 Teilen auf einem Kreisbogen (Radius BOW_ARC_R, in z um BOW_ARC_Z gestreckt), Sehne STRING_W dick,
## voll gespannt wandert ihre Mitte DRAW_PULL m zum Schuetzen.
const BOW_TILT := 0.35
const BOW_ARM_TURN := -0.7   ## T463: Unterarm der Bogenhand nach unten statt quer zur Zughand
const BOW_ARC_R := 0.55
const BOW_ARC_Z := 1.6
const BOW_SEG_A := 0.16
const BOW_SEG_L := 0.1
const STRING_W := 0.006
const DRAW_PULL := 0.22
const REST_ROT := Vector3(-0.35, 0.25, 0.0)
## T357: in Ruhe um den Stiel gedreht (rad), damit man das Profil sieht statt des Nackens; bis zum Treffpunkt dreht die Schneide in die Hiebebene.
const AXE_TURN := 0.8
## T451/T463: Hand mit Unterarm: EIN Mesh mit Vertexfarben (vier zweigliedrige Finger, Daumen, Handgelenk, Aermel), 93 Dreiecke, ein Draw Call je Hand.
## Alpha der Vertexfarbe: 1 = Haut, 0 = Stoff (cloth_color), 0,5 = Aermelrand (Stoff dunkel) - siehe hand_view.gdshader.
const HAND_COL := Color(0.85, 0.68, 0.55)
const CLOTH_COL := Color(0.80, 0.30, 0.25)   ## ohne Mantel: Hemd in Spielerfarbe
static var _hand_mesh: ArrayMesh
## Griffpunkt (im Modellraum) je Werkzeug: dort sitzt die Hand am Stiel
const GRIP := {&"axe": Vector3(0, -0.06, 0), &"torch": Vector3(0, -0.12, 0), &"fishnet": Vector3(0, -0.14, 0), &"pickaxe": Vector3(0, -0.06, 0)}
## T357: Axt aus Querschnitten. Je Teil: Name, Farbe, Laengsachse ("y" oder "z") und Schnitte [Lage, halbe Breite x, von, bis der anderen Achse].
## Schneide nach -Z (Hiebrichtung). Gleich gerichtete Flaechen ueberlappender Teile liegen mindestens 2 mm auseinander (kein Z-Fighting);
## vorher waren Stiel und Klinge beide genau 5 cm breit, die Seitenflaechen flimmerten.
const AXE_PARTS := [
	["Handle", Color(0.45, 0.30, 0.16), "y", [[-0.31, 0.025, -0.025, 0.025], [0.31, 0.025, -0.025, 0.025]]],
	["Blade", Color(0.55, 0.57, 0.60), "z", [[-0.21, 0.029, 0.145, 0.395], [-0.025, 0.036, 0.212, 0.328]]],
	["Eye", Color(0.46, 0.48, 0.52), "y", [[0.20, 0.047, -0.052, 0.052], [0.34, 0.047, -0.052, 0.052]]],
	["Poll", Color(0.40, 0.42, 0.46), "z", [[0.02, 0.035, 0.22, 0.32], [0.078, 0.035, 0.22, 0.32]]],
	["Collar", Color(0.30, 0.30, 0.32), "y", [[0.184, 0.031, -0.031, 0.031], [0.213, 0.031, -0.031, 0.031]]],
]

var inventory: Inventory
var builder: Builder
var owned := {}                      ## id -> true
var current: StringName = &""        ## "" = leere Hand
var blocked := false
var force_captured := false          ## nur fuer Tests (headless haelt keinen Mausmodus)
var message := ""
var _swing_t := -1.0
var _strike := false
var _struck := false
var _night := 1.0
var _pivot: Node3D
var _empty_hand: Node3D   ## T451
var _cloth := CLOTH_COL   ## T463
var view_hidden := false   ## T464
var _hand_mats: Array[ShaderMaterial] = []
var _models := {}
var _flame_light: OmniLight3D
## T81: Im tiefen Wasser wird das Werkzeug in ~0,3 s weggesteckt (Hand leer) und beim Verlassen wieder hervorgeholt. `stowed` merkt das Werkzeug.
const STOW_S := 0.3
const STOW_DROP := 0.55   ## so weit sinkt das Ansichtsmodell beim Wegstecken (m)
var player: PlayerController
var stowed: StringName = &""
var swimming_now := false   ## Hand weggepackt (Wasser; Sattel ausser mit dem Bogen)
var saddle_now := false     ## T227: im Sattel (Pony)
var _stow_phase := 0.0
var _lantern: Node3D
var _lantern_light: OmniLight3D
## T149: Schild oben (RMB gehalten). Gesperrt: Werkzeugbenutzung, Rennen; Gehtempo SHIELD_SPEED (PlayerController).
var shield_up := false
var _shield: Node3D
var bow: Bow   ## T152: von der Welt gesetzt
var fishing   ## T412: Fishing (untypisiert: Skript-Abhaengigkeit), von der Welt gesetzt

## T412: Werkzeug aus dem Inventar-Weg (Rezept, Fund) in den Handplatz legen; ein zweites derselben Art gibt es nicht (Stapel 1).
func grant(id: StringName, _n: int = 1) -> int:
	if not TOOLS.has(id) or owned.has(id):
		return 0
	owned[id] = true
	changed.emit()
	return 1

func setup(inv: Inventory, b: Builder, cam: Camera3D) -> void:
	inventory = inv
	builder = b
	name = "HandTool"
	if cam != null:
		cam.add_child(self)
	_build_models()
	_apply()

# ---------------------------------------------------------------- Zustand

static func tool_name(id: StringName) -> String:
	return TOOLS[id]["name"] if TOOLS.has(id) else "leer"

func current_name() -> String:
	return tool_name(current)

## Naechstes Werkzeug im Handplatz: leer, dann die hergestellten in ORDER, dann wieder leer.
## T62: Die Fackel gibt es nur als ein Rezept: beim ersten Q wird sie dazu hergestellt (Kosten des Rezepts `torch`), falls moeglich.
func cycle() -> StringName:
	if saddle_now:   # T227: im Sattel nur der Bogen (Axt und Schild bleiben weggepackt, T132)
		if not owned.has(&"bow"):
			notice.emit("Im Sattel nur der Bogen")
			return current
		select(&"" if current == &"bow" else &"bow")
		return current
	if swimming_now:
		notice.emit("Im Wasser bleibt die Hand leer")
		return current
	var seq: Array[StringName] = [&""]
	for id in ORDER:
		if owned.has(id) or id == &"torch":   # die Fackel immer: sie wird beim Wechsel hergestellt
			seq.append(id)
	var i := seq.find(current)
	var nxt := seq[(i + 1) % seq.size()]
	if nxt != &"" and not owned.has(nxt):
		if not craft(nxt):
			notice.emit("%s: %s" % [tool_name(nxt), message])
			nxt = seq[(i + 2) % seq.size()] if seq.size() > 2 else &""
			if nxt != &"" and not owned.has(nxt):
				nxt = &""
			select(nxt)
		else:
			notice.emit("%s hergestellt (Kosten wie beim Bauen, B setzt sie)" % tool_name(nxt))
		return current
	select(nxt)
	return current

func select(id: StringName) -> bool:
	if id != &"" and not owned.has(id):
		return false
	if id != &"bow" and bow != null:
		bow.cancel()
	current = id
	_apply()
	changed.emit()
	return true

## Rezept der Werkzeugstufe in Rezeptform (fuer Unlocks.check): Kosten, Freischaltung.
static func recipe(id: StringName) -> Dictionary:
	if TOOLS[id].has("recipe"):
		var r := Recipes.find(TOOLS[id]["recipe"])
		return {"id": id, "name": TOOLS[id]["name"], "cost": r["cost"], "unlock": r["unlock"]}
	return {"id": id, "name": TOOLS[id]["name"], "cost": TOOLS[id]["cost"], "unlock": TOOLS[id]["unlock"]}

## Zustand der Herstellung: {ok, reason}. reason: "" / "Werkbank noetig" / "Fehlt: Holz 2" / "Schon hergestellt".
func craft_state(id: StringName) -> Dictionary:
	if not TOOLS.has(id):
		return {"ok": false, "reason": "unbekannt"}
	if owned.has(id):
		return {"ok": false, "reason": "Schon hergestellt"}
	var ctx: Dictionary = builder.unlock_ctx() if builder != null else {}
	var lock := Unlocks.check(recipe(id), ctx)
	if not lock["ok"]:
		return {"ok": false, "reason": lock["reason"]}
	var miss := {}
	var cost: Dictionary = recipe(id)["cost"]
	for m: StringName in cost:
		var lack: int = cost[m] - inventory.count(m)
		if lack > 0:
			miss[m] = lack
	if not miss.is_empty():
		return {"ok": false, "reason": "Fehlt: " + builder._cost_text(miss)}
	return {"ok": true, "reason": ""}

## Stellt das Werkzeug her (zieht die Kosten ab, nie teilweise) und nimmt es in die Hand.
func craft(id: StringName) -> bool:
	var st := craft_state(id)
	message = st["reason"]
	if not st["ok"]:
		return false
	var pay: Dictionary = recipe(id)["cost"]
	for m: StringName in pay:
		inventory.items[m] = inventory.count(m) - pay[m]
	owned[id] = true
	message = "%s hergestellt" % TOOLS[id]["name"]
	if TOOLS[id].get("carry", false):
		_apply()   # getragen: die Hand bleibt, wie sie ist
		changed.emit()
	else:
		select(id)
	return true

## Dauer des Erntens einer Art (s) mit dem Werkzeug in der Hand.
func harvest_time(kind: StringName) -> float:
	if current == &"axe":
		return HARVEST_AXE_S.get(kind, HARVEST_BARE_S)
	if current == &"pickaxe":
		return HARVEST_PICK_S.get(kind, HARVEST_BARE_S)
	return HARVEST_BARE_S

## T444: Geht diese Art mit dem Werkzeug in der Hand? Axt: Holz und Faser, kein Stein; Spitzhacke: nur Stein; leere Hand und Fackel: alles (1,2 s) - so bleibt der
## Start moeglich (die Spitzhacke kostet 3 Stein und eine Werkbank).
func can_harvest(kind: StringName) -> bool:
	if current == &"axe":
		return kind != &"stone"
	if current == &"pickaxe":
		return kind == &"stone"
	return true

## T444: Hinweis fuer das Interaktions-Register, wenn das Werkzeug in der Hand nicht passt ("" = passt).
func wrong_tool_hint(kind: StringName) -> String:
	if can_harvest(kind):
		return ""
	if kind == &"stone":
		return "Stein - Spitzhacke in die Hand (Q)"
	return "%s - Axt in die Hand (Q)" % ("Holz" if kind == &"wood" else "Faser")

# ---------------------------------------------------------------- Hieb

## Schaden eines Hiebs mit dem Werkzeug in der Hand (leere Hand: 0).
func attack_damage() -> int:
	return DAMAGE.get(current, 0)

## Hieb beginnen. `strike`: ein Schlag (LMB), der in der Mitte `struck` ausloest; Ernte-Hiebe tun das nicht.
func swing(strike: bool = false) -> void:
	if shield_up:
		notice.emit("Schild oben - Werkzeug gesperrt")
		return
	if current == &"" or _swing_t >= 0.0:
		return
	_swing_t = 0.0
	if player != null and player.ego_body != null:
		player.ego_body.figure.swing()   # T447: der Koerper schwingt den rechten Arm mit (in der Ego-Sicht ohne Arme unsichtbar, fuer die Pose der Figur)
	_strike = strike
	_struck = false

## T149: Schild heben/senken. Nur mit Schild im Besitz; nicht im Wasser, nicht im Sattel, nicht im Baumodus.
func set_shield(on: bool) -> void:
	if on and (not owned.has(&"shield") or swimming_now or blocked or (builder != null and builder.active) \
			or (player != null and (player.riding_pony >= 0 or player.gliding or player.riding >= 0))):
		on = false
	if on == shield_up:
		return
	shield_up = on
	if on and bow != null:
		bow.cancel()   # T152: Schild hoch bricht das Spannen ab
	if _shield != null:
		_shield.visible = on
	if player != null:
		player.shielding = on
	changed.emit()

func is_swinging() -> bool:
	return _swing_t >= 0.0

## Aktueller Ausschlag (rad), 0 in Ruhe; waehrend des Hiebs sin-foermig bis SWING_PEAK und zurueck auf 0.
func swing_angle() -> float:
	if _swing_t < 0.0 or current == &"":
		return 0.0
	return SWING_PEAK[current] * sin(PI * clampf(_swing_t / SWING_S, 0.0, 1.0))

## T81: Schwimmzustand melden (von der Welt je Bild). Beim Schwimmen sinkt das Modell ueber STOW_S, danach ist die Hand leer (Werkzeug in `stowed`);
## an Land kommt dasselbe Werkzeug sofort wieder in die Hand und hebt sich ueber STOW_S.
func update_water(swimming: bool, dt: float) -> void:
	if swimming != swimming_now:
		swimming_now = swimming
		_apply()   # Fackellicht aus/an
	if swimming:
		if current != &"" and stowed == &"":
			stowed = current   # Wegstecken beginnt; die Hand bleibt waehrend des Absenkens belegt
		if stowed != &"":
			_stow_phase = minf(_stow_phase + dt / STOW_S, 1.0)
			if _stow_phase >= 1.0 and current != &"":
				current = &""
				_apply()
				changed.emit()
	else:
		if stowed != &"":
			var back := stowed
			stowed = &""
			if current == &"" and owned.has(back):
				current = back
				_apply()
				changed.emit()
		_stow_phase = maxf(_stow_phase - dt / STOW_S, 0.0)
	_pose()

## Werkzeug fuer den Spielstand: das weggesteckte zaehlt als in der Hand.
func current_or_stowed() -> StringName:
	return stowed if stowed != &"" else current

func advance(dt: float) -> void:
	if shield_up and (swimming_now or blocked or (player != null and (player.riding_pony >= 0 or player.gliding or player.riding >= 0))):
		set_shield(false)
	if bow != null and bow.drawing and (current != &"bow" or blocked):
		bow.cancel()   # T152: weggesteckt (Wasser, Sattel) oder Dialog: kein Spannen
	if player != null:
		var riding: bool = player.get("riding_pony") != null and player.riding_pony >= 0
		if riding != saddle_now:
			saddle_now = riding
			if bow != null:
				bow.cancel()   # T227: Auf-/Absitzen beendet eine laufende Spannung ohne Schuss
		# T132: im Sattel sind die Werkzeuge weggepackt wie beim Schwimmen - T227: ausser dem Bogen (spannen, zielen, schiessen vom Pony)
		update_water(player.swimming or (riding and current != &"bow"), dt)
	if _swing_t >= 0.0:
		_swing_t += dt
		if _strike and not _struck and _swing_t >= SWING_S * 0.5:
			_struck = true
			struck.emit(attack_damage())
		if _swing_t >= SWING_S:
			_swing_t = -1.0
	_pose()

func _process(delta: float) -> void:
	advance(delta)

func _unhandled_input(event: InputEvent) -> void:
	if blocked:
		if shield_up:
			set_shield(false)
		if bow != null:
			bow.cancel()   # T152: ein Dialog bricht das Spannen ab (kein Schuss beim Schliessen)
		return
	if event is InputEventMouseButton and player != null and player.get("sitting_on") != null and int(player.sitting_on) >= 0:
		return   # T203: im Sitzen kein Schlag, kein Bogen, kein Schild
	if current == &"fishnet" and fishing != null and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not (builder != null and builder.active) and not shield_up and (force_captured or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
			fishing.press()   # T412: auswerfen / einholen
			get_viewport().set_input_as_handled()
		return
	if current == &"bow" and bow != null and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if bow.release():   # T152: Loslassen schiesst
				get_viewport().set_input_as_handled()
			return
		if not (builder != null and builder.active) and not shield_up and not swimming_now and (force_captured or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
			bow.press()   # Spannen (ohne Pfeile: Meldung)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q:
		cycle()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if not event.pressed:
			set_shield(false)
		elif owned.has(&"shield") and not (builder != null and builder.active) and (force_captured or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
			set_shield(true)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and not (builder != null and builder.active) and (force_captured or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		swing(true)

# ---------------------------------------------------------------- Licht

func set_daylight(daylight: float) -> void:
	_night = 1.0 - smoothstep(0.05, 0.55, daylight)
	_apply()

## T72: Lichtstaerke der getragenen Laterne (0 = nicht im Besitz oder Tag).
func lantern_energy() -> float:
	return _lantern_light.light_energy if _lantern_light != null and owned.has(&"lantern") and _lantern_light.visible else 0.0

## Lichtstaerke der Fackel in der Hand (0 = aus oder keine Fackel gehalten).
func light_energy() -> float:
	return _flame_light.light_energy if _flame_light != null and current == &"torch" and not swimming_now else 0.0

# ---------------------------------------------------------------- Ansichtsmodell

## T463: Hand-Mesh. Entworfen in Kameraachsen (x rechts, y oben, z zum Auge) fuer die Ruhelage und in den Hand-Raum zurueckgedreht:
## Finger nach oben-vorn (vom Auge aus nebeneinander zaehlbar), Handruecken zum Auge, Unterarm nach rechts unten aus dem Bild.
static func hand_mesh() -> ArrayMesh:
	if _hand_mesh != null:
		return _hand_mesh
	var inv := Basis.from_euler(REST_ROT).inverse()
	var f := Vector3(-0.22, 0.80, -0.55).normalized()     # Fingerrichtung
	var n := Vector3(-0.20, 0.50, 0.84)                    # Handruecken (zum Auge)
	n = (n - f * n.dot(f)).normalized()
	var s := f.cross(n).normalized()                       # quer, nach rechts
	var arm := Vector3(0.60, -0.72, 0.30).normalized()     # Unterarm
	var back := HAND_COL.lightened(0.12).srgb_to_linear()
	var inner := HAND_COL.darkened(0.25).srgb_to_linear()
	var side_c := HAND_COL.srgb_to_linear()
	var cuff := Color(0, 0, 0, 0.5)
	var cloth := Color(0, 0, 0, 0.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, mid: Vector3, col: Color) -> void:
		var nrm := (b - a).cross(c - a)
		if nrm.dot((a + b + c) / 3.0 - mid) > 0.0:   # Vorderseite = im Uhrzeigersinn
			var t := b
			b = c
			c = t
		else:
			nrm = -nrm
		for v in [a, b, c]:
			st.set_color(col)
			st.set_normal((inv * nrm).normalized())
			st.add_vertex(inv * v)
	## Roehre zwischen zwei Ringen; cols je Seite
	var tube := func(r0: Array, r1: Array, cols: Array) -> void:
		var mid := Vector3.ZERO
		for v: Vector3 in r0 + r1:
			mid += v / float(r0.size() * 2)
		for i in r0.size():
			var j := (i + 1) % r0.size()
			tri.call(r0[i], r0[j], r1[j], mid, cols[i])
			tri.call(r0[i], r1[j], r1[i], mid, cols[i])
	# Handteller, Handgelenk, Aermelrand, Unterarm: Vierkant-Ringe [oben links, oben rechts, unten rechts, unten links]
	var ring := func(c: Vector3, x: Vector3, y: Vector3, w: float, h: float) -> Array:
		return [c - x * w + y * h, c + x * w + y * h, c + x * w - y * h, c - x * w - y * h]
	var ax := arm.cross(n).normalized()
	if ax.dot(s) < 0.0:
		ax = -ax
	var ay := (n - arm * n.dot(arm)).normalized()
	var wrist := -f * 0.048
	var rings := [
		ring.call(f * 0.038, s, n, 0.056, 0.015),
		ring.call(wrist, s, n, 0.033, 0.019),
		ring.call(wrist - f * 0.018, ax, ay, 0.028, 0.019),
		ring.call(wrist - f * 0.018 + arm * 0.035, ax, ay, 0.047, 0.036),
		ring.call(wrist + arm * 0.95, ax, ay, 0.062, 0.050)]
	tube.call(rings[0], rings[1], [back, side_c, inner, side_c])
	tube.call(rings[1], rings[2], [side_c, side_c, inner, side_c])
	tube.call(rings[2], rings[3], [cuff, cuff, cuff, cuff])
	tube.call(rings[3], rings[4], [cloth, cloth, cloth, cloth])
	var front: Array = rings[0]
	var fm := f * 0.0
	tri.call(front[0], front[1], front[2], fm, side_c)
	tri.call(front[0], front[2], front[3], fm, side_c)
	# Finger: Dreikant (Grat oben), Grundglied und Endglied, nach vorn gekruemmt und leicht gespreizt
	var finger := func(root: Vector3, d: Vector3, lens: Array, w: float, bend: float) -> void:
		var x := d.cross(n).normalized()
		var y := x.cross(d).normalized()
		var p := root
		var prev: Array = [p + y * w, p + x * w - y * w * 0.7, p - x * w - y * w * 0.7]
		var dir := d
		for k in lens.size():
			p += dir * float(lens[k])
			var q := w * (1.0 - 0.18 * (k + 1))
			var cur: Array = [p + y * q, p + x * q - y * q * 0.7, p - x * q - y * q * 0.7]
			tube.call(prev, cur, [back, inner, back])
			prev = cur
			dir = (dir - y * sin(bend)).normalized()
		tri.call(prev[0], prev[1], prev[2], p - dir * 0.02, side_c)
	var lengths := [0.040, 0.052, 0.054, 0.046]   # kleiner Finger aussen, Zeigefinger innen
	for k in 4:
		var off := float(k) - 1.5
		finger.call(f * 0.032 - s * off * 0.031, (f - s * off * 0.11).normalized(), [lengths[k], lengths[k] * 0.8], 0.0105, 0.42)
	finger.call(-f * 0.012 - s * 0.046, (f * 0.55 - s * 0.85).normalized(), [0.058], 0.015, 0.0)
	_hand_mesh = st.commit()
	_hand_mesh.surface_set_material(0, null)
	return _hand_mesh

## Haende ohne Drehung des Werkzeugmodells: alle liegen in Ruhe gleich im Bild (ein Mesh, eine Armrichtung).
func _hand(parent: Node3D, nm: String, pos: Vector3, turn: Basis = Basis.IDENTITY) -> MeshInstance3D:
	var h := _view_part(parent, hand_mesh(), HAND_COL)
	h.name = nm
	h.position = pos
	h.basis = turn
	var m := h.material_override as ShaderMaterial
	m.set_shader_parameter("use_vertex_color", true)
	m.set_shader_parameter("cloth_color", _cloth)
	_hand_mats.append(m)
	return h

## T464: Ansichtsmodelle aus dem Bild nehmen (Menue offen), ohne ihren Zustand zu aendern: nur die Sichtebene der Netze, Lichter bleiben.
func set_view_hidden(h: bool) -> void:
	if h == view_hidden:
		return
	view_hidden = h
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.layers = 0 if h else 1

## T463: Stofffarbe des Aermels (Mantel, sonst Hemd in Spielerfarbe).
func set_cloth(col: Color) -> void:
	_cloth = col
	for m in _hand_mats:
		m.set_shader_parameter("cloth_color", col)

func _box(parent: Node3D, c: Vector3, s: Vector3, col: Color, emit: bool = false) -> void:
	var bm := BoxMesh.new()
	bm.size = s
	_view_part(parent, bm, col, emit).position = c

func _view_part(parent: Node3D, mesh: Mesh, col: Color, emit: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()   # T101: Tiefe an die Kamera gedrueckt, Modell nie im Fels
	m.shader = load("res://shaders/hand_view.gdshader")
	m.set_shader_parameter("albedo_color", col)
	m.set_shader_parameter("roughness", 0.9)
	if emit:
		m.set_shader_parameter("emission_color", Color(1.0, 0.6, 0.2))
		m.set_shader_parameter("emission_energy", 2.0)
		m.set_meta("flame", true)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## T357: Umriss eines Querschnitts (halbe Breite a, halbe Hoehe b) mit abgerundeten Ecken: Stufe 0 eckig, 1 eine Fase je Kante, 2 rund.
static func _ring(a: float, b: float, level: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var steps: int = [0, 1, 5][level]
	var r: float = [0.0, 0.45, 0.8][level] * minf(a, b)
	for q in 4:
		var corner := Vector2((a - r) * (1.0 if q == 0 or q == 3 else -1.0), (b - r) * (1.0 if q < 2 else -1.0))
		for k in steps + 1:
			var t := (q + (float(k) / steps if steps > 0 else 0.5)) * PI * 0.5
			out.append(corner + Vector2(cos(t), sin(t)) * r)
	return out

## T357: konvexer Koerper aus zwei Querschnitten. Facettiert (Stufe 0/1) mit Flaechennormalen, glatt (2) mit weichen Mantelnormalen.
static func axe_mesh(axis: String, sections: Array, level: int) -> ArrayMesh:
	var rings := []
	var mid := Vector3.ZERO
	for sec in sections:
		var half_v: float = (sec[3] - sec[2]) * 0.5
		var mid_v: float = (sec[3] + sec[2]) * 0.5
		var ring := PackedVector3Array()
		for p in _ring(sec[1], half_v, level):
			ring.append(Vector3(p.x, sec[0], mid_v + p.y) if axis == "y" else Vector3(p.x, mid_v + p.y, sec[0]))
		rings.append(ring)
		mid += (Vector3(0, sec[0], mid_v) if axis == "y" else Vector3(0, mid_v, sec[0])) / sections.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, group: int) -> void:
		if (b - a).cross(c - a).dot((a + b + c) / 3.0 - mid) > 0.0:   # Vorderseite = im Uhrzeigersinn
			var t := b
			b = c
			c = t
		st.set_smooth_group(group)
		for v in [a, b, c]:
			st.add_vertex(v)
	var n: int = rings[0].size()
	var side := 0 if level == 2 else -1
	for i in n:
		var j := (i + 1) % n
		tri.call(rings[0][i], rings[0][j], rings[1][j], side)
		tri.call(rings[0][i], rings[1][j], rings[1][i], side)
	for ring: PackedVector3Array in rings:
		for i in range(1, n - 1):
			tri.call(ring[0], ring[i], ring[i + 1], -1)
	st.generate_normals()
	return st.commit()

## T357: Formstufe der Kreaturen gilt auch fuer die Axt (F1 > Grafik).
func apply_form_style() -> void:
	var axe: Node3D = _models.get(&"axe")
	if axe == null:
		return
	for part in AXE_PARTS:
		(axe.get_node(part[0]) as MeshInstance3D).mesh = axe_mesh(part[2], part[3], FormStyle.of(FormStyle.CREATURES))

func _build_models() -> void:
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	var axe := Node3D.new()
	axe.name = "Axe"
	for part in AXE_PARTS:
		_view_part(axe, axe_mesh(part[2], part[3], FormStyle.of(FormStyle.CREATURES)), part[1]).name = part[0]
	_hand(axe, "Hand", GRIP[&"axe"], Basis(Vector3.UP, -AXE_TURN))
	_pivot.add_child(axe)
	_models[&"axe"] = axe
	var torch := Node3D.new()
	torch.name = "Torch"
	_box(torch, Vector3(0, 0.0, 0), Vector3(0.06, 0.56, 0.06), Color(0.42, 0.30, 0.18))
	_box(torch, Vector3(0, 0.34, 0), Vector3(0.12, 0.16, 0.12), Color(1.0, 0.75, 0.35), true)
	_flame_light = OmniLight3D.new()
	_flame_light.name = "Light"
	_flame_light.position = Vector3(0, 0.45, 0)
	_flame_light.omni_range = 9.0
	_flame_light.light_color = Color(1.0, 0.72, 0.38)
	_flame_light.shadow_enabled = false
	_flame_light.light_energy = 0.0
	torch.add_child(_flame_light)
	_hand(torch, "Hand", GRIP[&"torch"])
	_pivot.add_child(torch)
	_models[&"torch"] = torch
	# T152: Bogen: gebogener Stab (Teile entlang eines Kreisbogens gedreht). T164: Bogenruecken zum Ziel (-Z), die Enden biegen zum Schuetzen (+Z);
	# die Sehne spannt gerade zwischen den Nocken (zwei Haelften, gespannt ein V mit der Mitte zum Schuetzen), der Pfeil liegt auf der Sehnenmitte.
	# T412: Fischernetz in der Hand: zusammengelegtes Netz (Buendel aus Teal-Platten) an einem Holzgriff
	var netm := Node3D.new()
	netm.name = "NetModel"
	_box(netm, Vector3(0, -0.05, 0), Vector3(0.05, 0.42, 0.05), Color(0.50, 0.34, 0.18))
	for k in 4:
		_box(netm, Vector3(0.0, 0.17 + 0.035 * k, 0.0), Vector3(0.30 - 0.03 * k, 0.04, 0.26 - 0.03 * k), Color(0.45, 0.78, 0.80).darkened(0.08 * k))
	_hand(netm, "Hand", GRIP[&"fishnet"])
	_pivot.add_child(netm)
	_models[&"fishnet"] = netm
	# T418: Spitzhacke: Holzstiel, quer eine Eisenspitze (beidseitig) mit Hammerseite. T441: der Kopf liegt wie bei der Axt in Hiebrichtung (-Z), nicht quer (X):
	# Laengsachse nach vorn/hinten, die beiden Spitzen bei z = -0,21 / +0,21.
	var pick := Node3D.new()
	pick.name = "PickModel"
	_box(pick, Vector3(0, -0.02, 0), Vector3(0.05, 0.54, 0.05), Color(0.50, 0.34, 0.18))
	_box(pick, Vector3(0, 0.26, 0), Vector3(0.07, 0.06, 0.40), Color(0.62, 0.64, 0.68))
	_box(pick, Vector3(0, 0.24, -0.21), Vector3(0.05, 0.06, 0.07), Color(0.72, 0.74, 0.78))
	_box(pick, Vector3(0, 0.24, 0.21), Vector3(0.05, 0.06, 0.07), Color(0.72, 0.74, 0.78))
	_hand(pick, "Hand", GRIP[&"pickaxe"])
	_pivot.add_child(pick)
	_models[&"pickaxe"] = pick
	var bowm := Node3D.new()
	bowm.name = "BowModel"
	var wood := Color(0.50, 0.33, 0.18)
	for k in 7:
		var a := (float(k) - 3.0) * BOW_SEG_A
		_box(bowm, Vector3(0, sin(a) * BOW_ARC_R, (1.0 - cos(a)) * BOW_ARC_R * BOW_ARC_Z), Vector3(0.025, BOW_SEG_L, 0.03), wood if k != 3 else wood.darkened(0.3))
		(bowm.get_child(bowm.get_child_count() - 1) as Node3D).rotation.x = atan2(BOW_ARC_Z * sin(a), cos(a))
	for half in ["StringTop", "StringBottom"]:
		_box(bowm, Vector3.ZERO, Vector3(STRING_W, 1.0, STRING_W), Color(0.92, 0.92, 0.86))
		bowm.get_child(bowm.get_child_count() - 1).name = half
	var nock := Node3D.new()
	nock.name = "NockedArrow"
	_box(nock, Vector3(0, 0.0, -0.25), Vector3(0.015, 0.015, 0.5), Color(0.55, 0.40, 0.22))   # hinteres Ende bei z = 0 (auf der Sehne)
	_box(nock, Vector3(0, 0.0, -0.52), Vector3(0.03, 0.03, 0.05), Color(0.6, 0.62, 0.66))
	nock.visible = false
	bowm.add_child(nock)
	_update_string(bowm, 0.0)
	var untilt := Basis(Vector3(0, 0, 1), -BOW_TILT)
	_hand(bowm, "HandBack", Vector3(0, 0.06, 0.0), untilt * Basis(Vector3(0, 0, 1), BOW_ARM_TURN))     # T451: Bogenhand am Ruecken (Griff)
	_hand(bowm, "HandString", Vector3.ZERO, untilt).scale = Vector3.ONE * 0.55   # Zughand an der Sehne (naeher an der Kamera, daher kleiner), nur beim Spannen
	bowm.rotation.z = BOW_TILT   # schraeg gehalten
	_pivot.add_child(bowm)
	_models[&"bow"] = bowm
	# T72: Handlaterne am Guertel (links unten im Bild), unabhaengig vom Handplatz
	_empty_hand = Node3D.new()   # T451: leere Hand (ohne Werkzeug und beim Schwimmen); folgt dem Wegstecken nicht, sie bleibt im Bild
	_empty_hand.name = "EmptyHand"
	_empty_hand.position = REST_POS
	_empty_hand.rotation = REST_ROT
	_empty_hand.scale = Vector3.ONE * 0.75
	_hand(_empty_hand, "Hand", Vector3.ZERO)
	add_child(_empty_hand)
	_lantern = Node3D.new()
	_lantern.name = "Lantern"
	_lantern.position = Vector3(-0.30, -0.30, -0.55)
	_lantern.scale = Vector3.ONE * 0.5
	_box(_lantern, Vector3(0, 0, 0), Vector3(0.12, 0.16, 0.12), Color(0.30, 0.30, 0.32))
	_box(_lantern, Vector3(0, 0.0, 0), Vector3(0.09, 0.13, 0.09), Color(1.0, 0.80, 0.45), true)
	_box(_lantern, Vector3(0, 0.12, 0), Vector3(0.03, 0.08, 0.03), Color(0.30, 0.30, 0.32))
	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "Light"
	_lantern_light.position = Vector3(0, 0.05, 0.05)
	_lantern_light.omni_range = LANTERN_RANGE
	_lantern_light.light_color = Color(1.0, 0.80, 0.50)
	_lantern_light.shadow_enabled = false
	_lantern_light.light_energy = 0.0
	_lantern.add_child(_lantern_light)
	add_child(_lantern)
	# T149: Schild vor dem Koerper (Mitte unten im Bild), nur sichtbar, solange es gehalten wird
	_shield = Node3D.new()
	_shield.name = "Shield"
	_shield.position = Vector3(0.0, -0.30, -0.7)
	_shield.rotation = Vector3(0.18, 0.0, 0.0)
	_box(_shield, Vector3(0, 0, 0), Vector3(0.42, 0.50, 0.04), Color(0.78, 0.56, 0.32))
	_box(_shield, Vector3(0, 0, 0.03), Vector3(0.12, 0.12, 0.04), Color(0.75, 0.77, 0.80))
	_box(_shield, Vector3(0, 0.0, 0.025), Vector3(0.44, 0.05, 0.03), Color(0.50, 0.50, 0.54))
	_box(_shield, Vector3(0, 0.0, 0.025), Vector3(0.05, 0.52, 0.03), Color(0.50, 0.50, 0.54))
	_shield.visible = false
	add_child(_shield)
	_pose()

func _apply() -> void:
	if _empty_hand != null:
		_empty_hand.visible = current == &""
	for id in _models:
		(_models[id] as Node3D).visible = id == current and not (id == &"fishnet" and fishing != null and not fishing.in_hand())
	if _flame_light != null:
		var lit := current == &"torch" and not swimming_now   # T81: im Wasser brennt die Fackel nicht
		_flame_light.light_energy = TORCH_ENERGY * _night if lit else 0.0
		_flame_light.visible = lit and _night > 0.01
	if _lantern != null:
		var has := owned.has(&"lantern")
		_lantern.visible = has
		_lantern_light.light_energy = LANTERN_ENERGY * _night if has else 0.0
		_lantern_light.visible = has and _night > 0.01
	_pose()

## T164: Nocke (Sehnenende) am oberen Bogenende (unten gespiegelt): Ende des aeussersten Teils entlang seiner Richtung.
static func bow_nock() -> Vector3:
	var a := 3.0 * BOW_SEG_A
	var th := atan2(BOW_ARC_Z * sin(a), cos(a))
	return Vector3(0, sin(a) * BOW_ARC_R + cos(th) * BOW_SEG_L * 0.5, (1.0 - cos(a)) * BOW_ARC_R * BOW_ARC_Z + sin(th) * BOW_SEG_L * 0.5)

## T164: Sehne fuer die Spannung dfrac (0..1): Mitte bei der Nocken-Tiefe + DRAW_PULL * dfrac zum Schuetzen, je Haelfte ein Stab von der Nocke zur Mitte;
## der aufgelegte Pfeil sitzt mit dem hinteren Ende auf der Mitte.
func _update_string(bm: Node3D, dfrac: float) -> void:
	var n := bow_nock()
	var mid := Vector3(0, 0, n.z + DRAW_PULL * clampf(dfrac, 0.0, 1.0))
	for pair in [["StringTop", Vector3(0, n.y, n.z)], ["StringBottom", Vector3(0, -n.y, n.z)]]:
		var s: MeshInstance3D = bm.get_node(pair[0])
		var end: Vector3 = pair[1]
		var d := end - mid
		s.position = (end + mid) * 0.5
		s.rotation = Vector3(atan2(d.z, d.y), 0, 0)
		s.scale = Vector3(1, d.length(), 1)
	(bm.get_node("NockedArrow") as Node3D).position = mid
	var hs := bm.get_node_or_null("HandString") as Node3D   # T451: die Zughand haelt die Sehnenmitte
	if hs != null:
		hs.position = mid + Vector3(0, 0, 0.045)

func _pose() -> void:
	if _pivot == null:
		return
	if _models.has(&"fishnet"):   # T412: waehrend Wurf, Warten und Einholen ist das Netz nicht in der Hand
		(_models[&"fishnet"] as Node3D).visible = current == &"fishnet" and (fishing == null or fishing.in_hand())
	_pivot.position = REST_POS + Vector3(0.0, -STOW_DROP * smoothstep(0.0, 1.0, _stow_phase), 0.0)
	_pivot.scale = Vector3.ONE * 0.75
	_pivot.rotation = REST_ROT + Vector3(-swing_angle(), 0.0, 0.0)
	if _models.has(&"axe"):
		var hit := sin(PI * clampf(_swing_t / SWING_S, 0.0, 1.0)) if _swing_t >= 0.0 else 0.0
		(_models[&"axe"] as Node3D).rotation.y = AXE_TURN * (1.0 - hit)
	if _models.has(&"bow"):   # T152: Spannen zieht den Bogen zur Bildmitte und den Pfeil zurueck
		var dfrac := bow.draw_frac() if bow != null and current == &"bow" else 0.0
		var bm: Node3D = _models[&"bow"]
		bm.get_node("NockedArrow").visible = bow != null and bow.drawing
		var hs2 := bm.get_node_or_null("HandString") as Node3D
		if hs2 != null:
			hs2.visible = bow != null and bow.drawing
		_update_string(bm, dfrac)
		if current == &"bow" and bow != null and bow.drawing:
			_pivot.position = REST_POS.lerp(Vector3(0.12, -0.16, -0.62), smoothstep(0.0, 1.0, minf(dfrac * 3.0, 1.0)))
			_pivot.rotation = Vector3(0.0, 0.0, 0.0)
