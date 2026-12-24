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
	## T481: Floete, getragen; "in die Hand" ueber Tab - Gepaeck (flute_out), dann spielen die Ziffern 1-8.
	&"flute": {"name": "Floete", "cost": {&"wood": 2, &"fiber": 1}, "unlock": {"art": &"werkbank"}, "carry": true},
}
const ORDER: Array[StringName] = [&"axe", &"torch", &"bow", &"fishnet", &"pickaxe"]
const PANEL_ORDER: Array[StringName] = [&"axe", &"bow", &"pickaxe", &"fishnet", &"shield", &"lantern", &"climbing", &"flute"]   ## T62: im Werkzeug-Block des Panels nur Werkzeuge mit eigenem Rezept; die Fackel steht dort nicht (ein Rezept)
const DAMAGE := {&"axe": 2, &"torch": 1, &"pickaxe": 2}   ## T61: Schaden je Hieb (Kreatur: 6 Trefferpunkte); T441: die Spitzhacke schlaegt wie die Axt (keine Aufruestung)
## T239: Aufwertung am Schmelzofen (Shift+E), je Spieler: Stufe 0 heute, 1 Eisen, 2 Stahl. Axt = Schaden je Hieb, Bogen = Schaden beim vollen Zug,
## Schild = halber Winkel (Grad) des geblockten Kegels. Kosten je naechste Stufe.
const UPGRADES := {&"axe": [2, 3, 4], &"bow": [3.0, 4.0, 5.0], &"shield": [15.0, 20.0, 25.0]}
const UPGRADE_COST := [{&"barren": 2}, {&"barren": 4, &"iron_ore": 2}]
const LEVEL_NAMES := ["", "Eisen", "Stahl"]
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
## T543: voll gespannt liegen Bogen, Sehne und Pfeil in einer Flucht (Variante C, Dennis 24.12.): der Pfeil laeuft von BOW_REAR (hinteres Ende im
## Kameraraum, an der Zughand) zur Spitze auf ARROW_TIP_RAY, der Bogen steht quer dazu, kippt um den Pfeil um BOW_CANT (oberes Ende nach links) und
## weicht um BOW_OFF aus, damit der Schaft neben dem Griff liegt statt darin.
const BOW_REAR := Vector3(0.0095, -0.1628, -0.4184)
const BOW_CANT := 0.45
const BOW_OFF := 0.06   ## 3,4 Grad
const BACK_ROLL := 0.33   ## Bogenhand: etwas weniger gekippt als der Stab, sonst beruehrt ihr Unterarm in kleinen Fenstern die Zughand
const STRING_ROLL := 0.55   ## Zughand: der Unterarm laeuft zum rechten Bildrand statt nach unten aus dem Bild
const ARROW_LEN := 0.545   ## T537: hinteres Ende bis Spitze des aufgelegten Pfeils (Modellmass)
const ARROW_TIP_RAY := Vector3(0.017, -0.041, -1.0)   ## T537: Sehstrahl der Spitze bei vollem Zug: knapp unter dem Fadenkreuz (8/19 px bei 720 Zeilen), das frei bleibt
const REST_ROT := Vector3(-0.35, 0.25, 0.0)
## T516: im Sattel ruht der Bogen in der linken Hand links der Bildmitte (rechts haelt die Faust die Maehne). Die Hand ist zur Kamera hin gedreht, damit
## man wie zu Fuss ihren Ruecken sieht; der Bogen selbst dreht um BOW_SADDLE_YAW zurueck und zeigt nach vorn, leicht nach links.
const BOW_SADDLE_POS := Vector3(-0.32, -0.30, -0.6)
const BOW_SADDLE_ROT := Vector3(-0.35, 1.05, 0.0)
const BOW_SADDLE_YAW := -0.75
## T357: in Ruhe um den Stiel gedreht (rad), damit man das Profil sieht statt des Nackens; bis zum Treffpunkt dreht die Schneide in die Hiebebene.
const AXE_TURN := 0.8
## T451/T463/T465: Hand mit Unterarm: EIN Mesh mit Vertexfarben (vier Finger, Daumen, Handgelenk, Aermel), hoechstens 120 Dreiecke, ein Draw Call je Hand.
## Alpha der Vertexfarbe: 1 = Haut, 0 = Stoff (cloth_color), 0,5 = Aermelrand (Stoff dunkel) - siehe hand_view.gdshader.
const HAND_COL := Color(0.85, 0.68, 0.55)
const CLOTH_COL := Color(0.80, 0.30, 0.25)   ## ohne Mantel: Hemd in Spielerfarbe
static var _hand_meshes := {}   ## Haltung -> ArrayMesh
const WRIST_BACK := 0.16   ## T465: Handgelenk beim Ausholen (rad)
const WRIST_HIT := 0.34    ## ... und im Treffer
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
var levels := {}                     ## T239: id -> Stufe (fehlt = 0)
var built := {}                      ## T325: gebaute Veredelungen id -> true
var fitted := {}                     ## T325: eingesetzte Veredelungen id -> true

func mod(id: StringName) -> bool:
	return fitted.has(id)

func fitted_of(tool: StringName) -> Array:
	return fitted.keys().filter(func(id): return Veredelung.TABLE[id]["tool"] == tool)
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
## T471: Schwimmen (Hand ganz aus dem Bild), Schwingen beim Gehen und Reiten, Faust an der Maehne.
var _water := 0.0            ## 0 = an Land, 1 = im Wasser ganz abgesenkt und unsichtbar
var _mane: Node3D
var _bob_phase := 0.0        ## ueber die gelaufene Strecke getaktet
var _bob_env := 0.0          ## Huellkurve (Anlaufen, Auslaufen)
var _bob_time := 0.0         ## Sekunden in Bewegung
var _bob_still := 1.0        ## Sekunden seit der letzten Ortsaenderung (Bildtakt und Physiktakt laufen nicht gleich)
var _bob := Vector3.ZERO
var _last_pos := Vector3.INF
const BOB_WALK := Vector2(0.018, 0.006)   ## Ausschlag entlang der Blickachse / hoch-runter (m)
const BOB_PONY := Vector2(0.015, 0.010)
const BOB_WALK_M := 3.75     ## Weg je Periode (zwei Schritte): 0,75 s bei Gehtempo
const BOB_RUN_M := 5.6       ## Sprint: 1,2x so schnell
const BOB_PONY_M := 4.2
const MANE_POS := Vector3(0.08, -0.30, -0.62)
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
	var n := tool_name(current)
	return n if level(current) == 0 else "%s (%s)" % [n, LEVEL_NAMES[level(current)]]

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
	flute_out = false   # T481: ein anderes Werkzeug (oder Q) steckt die Floete weg
	_apply()
	changed.emit()
	return true

# ---------------------------------------------------------------- T481: Floete

## T490: Die Faust greift das Rohr (Griffmuster wie Axt). FLUTE_AT = Griffmitte, FLUTE_UP = Rohrachse zum Daumen (Mundstueck gegenueber: links unten vorn).
const FLUTE_AT := Vector3(0.30, -0.24, -0.6)
const FLUTE_UP := Vector3(0.50, 0.75, 0.43)
const BREATH_S := 0.15   ## Heben des Rohrs beim Ton
var _breath := 0.0

static func flute_frame() -> Basis:
	var y := FLUTE_UP.normalized()
	var z := (Vector3.BACK - y * y.dot(Vector3.BACK)).normalized()
	return Basis(y.cross(z), y, z)

const RAIN_GAIN := 0.6
const NOTE_DB := -6.0
signal note_played(i: int)
var flute_out := false
var weather: Node          ## Regen macht den Ton leiser (von der Welt gesetzt)
var _flute: Node3D
var _note_players: Array[AudioStreamPlayer] = []
var _note_streams: Array[AudioStreamWAV] = []
var _note_next := 0

## Floete in die Hand nehmen / wegstecken. Die Hand ist dabei sonst leer.
func toggle_flute() -> bool:
	if not owned.has(&"flute") or swimming_now:
		return false
	var on := not flute_out
	select(&"")
	flute_out = on
	_apply()
	changed.emit()
	return on

## Ton i (0..7, C4..C5). false: keine Floete in der Hand.
func play_note(i: int) -> bool:
	if not flute_out or swimming_now or i < 0 or i >= Sfx.NOTES.size():
		return false
	if _note_streams.is_empty():
		for k in Sfx.NOTES.size():
			_note_streams.append(Sfx.to_stream(Sfx.flute(k)))
		for k in 3:
			var p := AudioStreamPlayer.new()
			add_child(p)
			_note_players.append(p)
	var pl := _note_players[_note_next]
	_note_next = (_note_next + 1) % _note_players.size()
	pl.stream = _note_streams[i]
	pl.volume_db = NOTE_DB + (linear_to_db(RAIN_GAIN) if weather != null and float(weather.get("rain")) > 0.05 else 0.0)
	pl.play()
	_breath = BREATH_S
	note_played.emit(i)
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

# ---------------------------------------------------------------- Aufwertung (T239)

func level(id: StringName) -> int:
	return clampi(int(levels.get(id, 0)), 0, LEVEL_NAMES.size() - 1) if UPGRADES.has(id) else 0

## Was am Ofen aufgewertet wuerde: Axt oder Bogen in der Hand, bei leerer Hand das Schild; &"" = nichts.
func upgrade_target() -> StringName:
	if (current == &"axe" or current == &"bow") and owned.has(current):
		return current
	return &"shield" if current == &"" and owned.has(&"shield") else &""

## {ok, text}: Hinweis am Ofen. ok = jetzt aufwertbar.
func upgrade_state(id: StringName) -> Dictionary:
	if not UPGRADES.has(id) or not owned.has(id):
		return {"ok": false, "text": "Zum Aufwerten Axt oder Bogen in die Hand (leere Hand: Schild)"}
	var l := level(id)
	if l >= UPGRADE_COST.size():
		return {"ok": false, "text": "%s ist schon Stahl" % tool_name(id)}
	var head := "%s auf %s aufwerten (%s)" % [tool_name(id), LEVEL_NAMES[l + 1], _upgrade_cost_text(UPGRADE_COST[l])]
	var miss := {}
	for m: StringName in UPGRADE_COST[l]:
		var lack: int = UPGRADE_COST[l][m] - inventory.count(m)
		if lack > 0:
			miss[m] = lack
	if not miss.is_empty():
		return {"ok": false, "text": "%s - fehlt: %s" % [head, _upgrade_cost_text(miss)]}
	return {"ok": true, "text": head}

static func _upgrade_cost_text(c: Dictionary) -> String:
	var parts: Array[String] = []
	for m: StringName in c:
		parts.append("%d %s" % [c[m], GameUi.MAT_NAMES[m]])
	return ", ".join(parts)

## Eine Stufe hoeher; ohne Material passiert nichts (Meldung). Liefert die Meldung.
func upgrade(id: StringName) -> String:
	var st := upgrade_state(id)
	if not st["ok"]:
		message = st["text"]
	else:
		var l := level(id)
		for m: StringName in UPGRADE_COST[l]:
			inventory.items[m] = inventory.count(m) - UPGRADE_COST[l][m]
		levels[id] = l + 1
		sync_levels()
		message = "%s ist jetzt %s" % [tool_name(id), LEVEL_NAMES[l + 1]]
		changed.emit()
	notice.emit(message)
	return message

## Stufen an Bogen (Pfeilschaden) und Spieler (Schildkegel) weitergeben - nach Aufwertung und Laden.
func sync_levels() -> void:
	if bow != null:
		bow.dmg_full = UPGRADES[&"bow"][level(&"bow")]
		bow.speed_full = Veredelung.SPEED_FLETCH if mod(&"fletching") else Bow.SPEED   # T325
		bow.draw_s = Veredelung.DRAW_GRIP_S if mod(&"lizard_grip") else Bow.DRAW_S
		bow.iron_tips = mod(&"iron_tips")
		bow.frost = mod(&"frost_string")
		bow.feathers = mod(&"fletching")   # T540
	if player != null:
		player.shield_half = UPGRADES[&"shield"][level(&"shield")] + (Veredelung.PLATE_DEG if mod(&"armor_plating") else 0.0)
	_sync_look()

# ---------------------------------------------------------------- Hieb

## Schaden eines Hiebs mit dem Werkzeug in der Hand (leere Hand: 0).
func attack_damage() -> int:
	if current == &"axe":
		return UPGRADES[&"axe"][level(&"axe")] + (1 if mod(&"obsidian_edge") else 0)   # T239; T325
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
		_water = move_toward(_water, 1.0 if player.swimming else 0.0, dt / STOW_S)   # T471: auch die leere Hand
		_step_bob(dt)
	_breath = maxf(0.0, _breath - dt)
	if _swing_t >= 0.0:
		_swing_t += dt
		if _strike and not _struck and _swing_t >= SWING_S * 0.5:
			_struck = true
			struck.emit(attack_damage())
		if _swing_t >= SWING_S:
			_swing_t = -1.0
	_pose()

## T471: Versatz der Hand beim Gehen und Reiten. Der Takt kommt aus der Ortsaenderung: steht man, steht auch die Hand.
func _step_bob(dt: float) -> void:
	var pos := player.position
	var d := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z) if _last_pos.is_finite() else Vector2.ZERO
	_last_pos = pos
	var len := d.length()
	if len > 2.0:   # Sprung (Heimstein, Segmentwechsel)
		len = 0.0
		d = Vector2.ZERO
	var riding := player.riding_pony >= 0
	var free := not player.swimming and not player.gliding and player.riding < 0 and player.sitting_on < 0 and player.on_ladder < 0 and (riding or player.on_ground)
	if not free:
		len = 0.0
	_bob_still = 0.0 if len > 0.001 else _bob_still + dt
	var moving := free and _bob_still < 0.08
	_bob_time = _bob_time + dt if moving else 0.0
	_bob_env = move_toward(_bob_env, (0.5 if _bob_time < 0.4 else 1.0) if moving else 0.0, dt / (0.15 if moving else 0.25))
	var speed := len / maxf(dt, 0.001)
	var amp := BOB_PONY if riding else BOB_WALK
	var way := BOB_PONY_M if riding else BOB_WALK_M
	if riding and absf(player.ride_speed) > PlayerController.PONY_SPEED * 0.8:
		amp *= 1.3
	elif not riding and speed > PlayerController.WALK_SPEED * 1.3:
		amp *= 1.2
		way = BOB_RUN_M
	var back := d.dot(Vector2(-sin(player.yaw), -cos(player.yaw))) < -0.5 * len
	_bob_phase = wrapf(_bob_phase + (-1.0 if back else 1.0) * len / way * TAU, 0.0, TAU)
	var wave := sin(_bob_phase) * _bob_env
	_bob = Vector3(0.0, -amp.y * wave, amp.x * wave) if _swing_t < 0.0 else Vector3.ZERO

func _process(delta: float) -> void:
	advance(delta)
	if _ember_mat != null and current == &"axe":   # T540: die Glut atmet
		_ember_t = fposmod(_ember_t + delta, 1.6)
		_ember_mat.set_shader_parameter("emission_energy", 1.2 + 0.35 * sin(_ember_t / 1.6 * TAU))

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
	if current == &"bow" and bow != null and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F \
			and not (builder != null and builder.active):   # T241: im Baumodus gehoert F dem Verschieben
		bow.toggle_ammo()
		changed.emit()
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

## T463/T465: Hand-Meshes. Entworfen in Kameraachsen (x rechts, y oben, z zum Auge) und in den Hand-Raum zurueckgedreht. "empty" = locker halb
## geschlossen; sonst eine Faust um einen Stiel: Achse = +Y des Werkzeugmodells durch den Griffpunkt, Finger hinten herum, Kuppen auf der Gegenseite,
## Daumen vorn quer. UV.x = 1: Unterarm (dreht im Shader ums Handgelenk).
## r = Huellradius des Stiels, frame = Modell -> Kamera (Ruhe), at = Griffpunkt in Kameraachsen, arm = Richtung des Unterarms.
static func grip_spec(pose: StringName) -> Dictionary:
	var rest := Basis.from_euler(REST_ROT)
	var bowf := rest * Basis(Vector3(0, 0, 1), BOW_TILT)
	var arm := Vector3(0.60, -0.72, 0.30)
	var at_tool := func(id: StringName) -> Vector3: return REST_POS + rest * (GRIP[id] * 0.75)
	match pose:
		&"flute":
			return {"r": 0.022, "frame": flute_frame(), "at": FLUTE_AT, "arm": arm, "off": [0.058, 0.031, 0.004, -0.023]}
		&"axe", &"pickaxe":   # die Faust sitzt etwas ueber dem Griffpunkt (er liegt in ihr), sonst schneidet der Bildrand die Finger ab
			return {"r": 0.031, "frame": rest, "at": at_tool.call(pose), "arm": arm, "off": [0.058, 0.031, 0.004, -0.023]}
		&"fishnet":
			return {"r": 0.031, "frame": rest, "at": at_tool.call(pose), "arm": arm, "off": [0.082, 0.055, 0.028, 0.001]}
		&"torch":
			return {"r": 0.039, "frame": rest, "at": at_tool.call(pose), "arm": arm, "off": [0.076, 0.049, 0.022, -0.005]}
		&"bow":
			return {"r": 0.018, "frame": bowf, "at": REST_POS + bowf * Vector3(0, 0.045, 0), "arm": Vector3(-0.14, -0.95, 0.28), "wrist_deg": 84.0, "off": [0.039, 0.012, -0.015, -0.042], "left": true}
		&"string":   # Zughand: die Sehne laeuft zwischen den Kuppen durch, der Pfeil zwischen Zeige- und Mittelfinger
			return {"r": 0.004, "frame": bowf, "at": Vector3(0.12, -0.16, -0.40), "arm": Vector3(0.96, -0.02, 0.28), "off": [0.010, -0.007, -0.033, -0.056]}
	return {}

static func hand_mesh(pose: StringName = &"empty") -> ArrayMesh:
	if _hand_meshes.has(pose):
		return _hand_meshes[pose]
	var spec := grip_spec(pose)
	var frame: Basis = spec.get("frame", Basis.from_euler(REST_ROT))
	var inv := frame.inverse()
	var back := HAND_COL.lightened(0.12).srgb_to_linear()
	var inner := HAND_COL.darkened(0.25).srgb_to_linear()
	var side_c := HAND_COL.srgb_to_linear()
	var cuff := Color(0, 0, 0, 0.5)
	var cloth := Color(0, 0, 0, 0.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, mid: Vector3, col: Color, wa: float = 0.0, wb: float = 0.0, wc: float = 0.0) -> void:
		var nrm := (b - a).cross(c - a)
		if nrm.dot((a + b + c) / 3.0 - mid) > 0.0:   # Vorderseite = im Uhrzeigersinn
			var t := b
			b = c
			c = t
			var tw := wb
			wb = wc
			wc = tw
		else:
			nrm = -nrm
		var vs := [a, b, c]
		var ws := [wa, wb, wc]
		for i in 3:
			st.set_color(col)
			st.set_uv(Vector2(ws[i], 0.0))
			st.set_normal((inv * nrm).normalized())
			st.add_vertex(inv * (vs[i] as Vector3))
	## Roehre zwischen zwei Ringen; cols je Seite, w0/w1 = Unterarm-Gewicht der Ringe
	var tube := func(r0: Array, r1: Array, cols: Array, w0: float = 0.0, w1: float = 0.0) -> void:
		var mid := Vector3.ZERO
		for v: Vector3 in r0 + r1:
			mid += v / float(r0.size() * 2)
		for i in r0.size():
			var j := (i + 1) % r0.size()
			tri.call(r0[i], r0[j], r1[j], mid, cols[i], w0, w0, w1)
			tri.call(r0[i], r1[j], r1[i], mid, cols[i], w0, w1, w1)
	var ring := func(c: Vector3, x: Vector3, y: Vector3, w: float, h: float) -> Array:
		return [c + x * w + y * h, c + x * w - y * h, c - x * w - y * h, c - x * w + y * h]
	var wrist := Vector3.ZERO
	var arm := Vector3.ZERO
	var palm_end: Array = []   # letzter Hand-Ring vor dem Handgelenk
	if spec.is_empty():
		var f := Vector3(-0.22, 0.80, -0.55).normalized()     # Fingerrichtung
		var n := Vector3(-0.20, 0.50, 0.84)                    # Handruecken (zum Auge)
		n = (n - f * n.dot(f)).normalized()
		var s := f.cross(n).normalized()                       # quer, nach rechts
		arm = Vector3(0.60, -0.72, 0.30).normalized()
		wrist = -f * 0.048
		var front: Array = ring.call(f * 0.038, s, n, 0.036, 0.015)
		palm_end = ring.call(wrist, s, n, 0.033, 0.019)
		tube.call(front, palm_end, [side_c, inner, side_c, back])
		# Finger: Dreikant (Grat oben), Grund-, Mittel- und Endglied, halb eingerollt
		var finger := func(root: Vector3, d: Vector3, lens: Array, w: float, bend: float) -> void:
			var x := d.cross(n).normalized()
			var y := x.cross(d).normalized()
			var p := root
			var prev: Array = [p + y * w, p + x * w - y * w * 0.7, p - x * w - y * w * 0.7]
			var dir := d
			for k in lens.size():
				p += dir * float(lens[k])
				var q := w * (1.0 - 0.14 * (k + 1))
				var cur: Array = [p + y * q, p + x * q - y * q * 0.7, p - x * q - y * q * 0.7]
				tube.call(prev, cur, [back, inner, back])
				prev = cur
				dir = (dir * cos(bend) - y * sin(bend)).normalized()
				y = x.cross(dir).normalized()
			tri.call(prev[0], prev[1], prev[2], p - dir * 0.02, side_c)
		var lengths := [0.029, 0.037, 0.039, 0.033]
		for k in 4:
			var off := float(k) - 1.5
			finger.call(f * 0.032 - s * off * 0.0154, (f - s * off * 0.05).normalized(), [lengths[k], lengths[k] * 0.75, lengths[k] * 0.55] if k > 0 else [lengths[k], lengths[k] * 0.9], 0.0086, 1.05)   # T467: etwas breiter, weniger gespreizt
		finger.call(-f * 0.012 - s * 0.032, (f * 0.75 - s * 0.45 - n * 0.35).normalized(), [0.034, 0.026], 0.0135, 0.65)
	else:
		var r: float = spec["r"]
		var at: Vector3 = spec["at"]
		var a := (frame * Vector3.UP).normalized()             # Stielachse
		var e := (-at - a * (-at).dot(a)).normalized()         # quer zum Stiel, zum Auge
		var q := a.cross(e).normalized()                       # quer, nach rechts
		if q.x < 0.0:
			q = -q
		if spec.get("left", false):
			q = -q   # T478: linke Hand = gespiegelt an der Ebene Stiel/Blick: Handruecken links, Finger rechts, Daumen bleibt oben
		arm = (spec["arm"] as Vector3).normalized()
		var around := func(deg: float) -> Vector3: return e * cos(deg_to_rad(deg)) + q * sin(deg_to_rad(deg))
		## Ring des Handtellers bei Winkel deg: von h_top bis h_low entlang des Stiels, radial von r_in bis r_out
		var slab := func(deg: float, h_top: float, h_low: float, r_in: float, r_out: float) -> Array:
			var d: Vector3 = around.call(deg)
			return [a * h_top + d * r_out, a * h_top + d * r_in, a * h_low + d * r_in, a * h_low + d * r_out]
		var off: Array = spec["off"]
		var top: float = float(off[0]) + 0.011
		var low: float = float(off[3]) - 0.009
		var knuckle: Array = slab.call(118.0, top, low, r * 0.8, r + 0.034)   # T467: Innenkante im Stiel, kein Ringspalt am Fingeransatz
		var heel: Array = slab.call(46.0, top - 0.008, low + 0.008, r / cos(deg_to_rad(40.0)), r + 0.038)
		tube.call(knuckle, heel, [side_c, inner, side_c, back])
		# T467: Handballen bis an den Stiel (Innenkante steckt im Holz) - sonst sieht man zwischen Handteller und Stiel hindurch
		var web: Array = slab.call(16.0, top - 0.012, low + 0.012, r * 0.5, r + 0.006)
		tube.call(heel, web, [side_c, inner, side_c, back])
		for cap: Array in [web, knuckle]:   # offene Roehrenenden schliessen
			var mid: Vector3 = (heel[0] + heel[1] + heel[2] + heel[3]) * 0.25
			tri.call(cap[0], cap[1], cap[2], mid, side_c)
			tri.call(cap[0], cap[2], cap[3], mid, side_c)
		palm_end = heel
		wrist = (around.call(float(spec.get("wrist_deg", 52.0))) as Vector3) * (r + 0.020) + arm * 0.042 + a * (float(off[1]) - 0.020)
		# Finger: Dreikant (Grat aussen), Glieder als Sehnen um den Stiel, Innenseite liegt an; 120 -> 318 Grad (Kuppe wieder auf der Augenseite)
		var w := 0.0100
		for k in 4:
			var segs := 3
			var from := 118.0
			var to := 338.0
			var step := (to - from) / float(segs)
			var rc := r + 0.011   # T467: Finger eng am Stiel (die Sehnen tauchen ins Holz), sonst sieht man zwischen Finger und Stiel hindurch
			var h := a * float(off[k])
			# T467: am Ballen stossen die Finger aneinander (Hoehe hk fast = Fingerabstand, sonst Durchsicht); ab dem zweiten Gelenk schlank und getrennt (T465)
			var cross := func(deg: float, wk: float, hk: float, rad: float = rc) -> Array:
				var d: Vector3 = around.call(deg)
				var c := h + d * rad
				return [c + d * wk * 0.55, c + a * hk - d * wk * 0.7, c - a * hk - d * wk * 0.7]
			var prev: Array = cross.call(from, w, 0.0146, r)   # T467: Wurzel im Stiel, sonst Spalt zwischen Ballen, Stiel und Finger
			var tone := back if k % 2 == 0 else side_c
			for seg in segs:
				var cur: Array = cross.call(from + step * (seg + 1), w * (1.0 - 0.15 * (seg + 1)), 0.0142 if seg == 0 else w * (1.0 - 0.15 * (seg + 1)))
				tube.call(prev, cur, [tone, inner, tone])
				prev = cur
			tri.call(prev[0], prev[1], prev[2], h + (around.call(to - 30.0) as Vector3) * rc, side_c)
		# Daumen: vom Ballen vorn quer ueber den Stiel auf die Gegenseite, ueber dem Zeigefinger
		var tw := 0.0138
		var trc := (r + 0.7 * tw) / cos(deg_to_rad(34.0))
		var tcross := func(deg: float, h: float, wk: float, rad: float = trc) -> Array:
			var d: Vector3 = around.call(deg)
			var c := a * h + d * rad
			return [c + d * wk * 0.6, c + a * wk - d * wk * 0.7, c - a * wk - d * wk * 0.7]
		var t0: Array = tcross.call(68.0, top + 0.006, tw)
		var t1: Array = tcross.call(8.0, top - 0.002, tw * 0.92)
		var tip_deg := -84.0 if spec.get("left", false) else -56.0   # T478: links weiter ueber den Stab, sonst verschwindet die Kuppe dahinter
		var t2: Array = tcross.call(tip_deg, top - (0.012 if spec.get("left", false) else 0.020), tw * 0.78, r + 0.008)   # T467: die Kuppe liegt am Stiel an (sonst Spalt Daumen/Stiel/Zeigefinger)
		tube.call(t0, t1, [back, inner, back])
		tube.call(t1, t2, [back, inner, back])
		tri.call(t2[0], t2[1], t2[2], a * top, side_c)
	var ax := arm.cross(Vector3.BACK).normalized()
	var ay := ax.cross(arm).normalized()
	if ay.z < 0.0:
		ay = -ay
	ax = arm.cross(ay).normalized()
	# Ringfolge an den Hand-Ring angleichen (sonst verdreht sich die Roehre)
	var cands := []
	for flip in [1.0, -1.0]:
		var base: Array = ring.call(wrist, ax * flip, ay, 0.031, 0.022)
		for shift in 4:
			cands.append([flip, shift, base])
	var best: Array = cands[0]
	var best_d := INF
	for c in cands:
		var d := 0.0
		var centre := Vector3.ZERO
		for v: Vector3 in palm_end:
			centre += v * 0.25
		for i in 4:
			d += ((palm_end[i] as Vector3) - centre).normalized().distance_squared_to(((c[2][(i + int(c[1])) % 4] as Vector3) - wrist).normalized())
		if d < best_d:
			best_d = d
			best = c
	var rings := []
	for part in [[0.0, 0.031, 0.022], [0.040, 0.046, 0.036], [0.95, 0.062, 0.050]]:
		var base: Array = ring.call(wrist + arm * float(part[0]), ax * float(best[0]), ay, part[1], part[2])
		rings.append([base[int(best[1]) % 4], base[(int(best[1]) + 1) % 4], base[(int(best[1]) + 2) % 4], base[(int(best[1]) + 3) % 4]])
	tube.call(palm_end, rings[0], [side_c, side_c, side_c, side_c])
	tube.call(rings[0], rings[1], [cuff, cuff, cuff, cuff], 0.0, 1.0)
	tube.call(rings[1], rings[2], [cloth, cloth, cloth, cloth], 1.0, 1.0)
	var mesh := st.commit()
	mesh.surface_set_material(0, null)
	mesh.set_meta("wrist", inv * wrist)
	_hand_meshes[pose] = mesh
	return mesh

## T465: Handgelenkwinkel (rad) im Hieb: nach 0,10 s nach hinten (Ausholen), nach 0,20 s nach vorn (Treffer), bis 0,40 s zurueck. In Ruhe 0.
func wrist_angle() -> float:
	if _swing_t < 0.0 or current == &"":
		return 0.0
	var keys := [[0.0, 0.0], [0.10, -WRIST_BACK], [0.20, WRIST_HIT], [SWING_S, 0.0]]
	for i in 3:
		if _swing_t <= keys[i + 1][0]:
			var u := smoothstep(0.0, 1.0, (_swing_t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]))
			return lerpf(keys[i][1], keys[i + 1][1], u)
	return 0.0

## Der Unterarm bleibt gegen die Hand zurueck: Drehung um die Querachse des Pivots, um den Handgelenkpunkt.
func _bend_wrist(h: MeshInstance3D, angle: float) -> void:
	if h == null:
		return
	var model := h.get_parent() as Node3D
	var axis := ((model.basis * h.basis).orthonormalized().inverse() * Vector3.RIGHT).normalized()
	var m := h.material_override as ShaderMaterial
	m.set_shader_parameter("wrist_center", h.mesh.get_meta("wrist"))
	m.set_shader_parameter("wrist_axis", axis)
	m.set_shader_parameter("wrist_angle", angle)

## Haende: das Netz waehlt die Haltung; `turn` dreht gegen die Eigendrehung des Werkzeugmodells.
func _hand(parent: Node3D, nm: String, pos: Vector3, pose: StringName = &"empty", turn: Basis = Basis.IDENTITY) -> MeshInstance3D:
	var h := _view_part(parent, hand_mesh(pose), HAND_COL)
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
	_hand(axe, "Hand", GRIP[&"axe"], &"axe", Basis(Vector3.UP, -AXE_TURN))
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
	_hand(torch, "Hand", GRIP[&"torch"], &"torch")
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
	_hand(netm, "Hand", GRIP[&"fishnet"], &"fishnet")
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
	_hand(pick, "Hand", GRIP[&"pickaxe"], &"pickaxe")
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
	_hand(bowm, "HandBack", Vector3(0, 0.045, 0.0), &"bow")     # T451/T465: Bogenhand als Faust um den Griff
	_hand(bowm, "HandString", Vector3.ZERO, &"string").scale = Vector3.ONE * 0.7   # Zughand an der Sehne (naeher an der Kamera, daher kleiner), nur beim Spannen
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
	_mane = Node3D.new()   # T471: im Sattel haelt die Faust die Maehne (Griffnetz der Axt, ohne neues Netz)
	_mane.name = "ManeHand"
	_mane.rotation = REST_ROT
	_mane.scale = Vector3.ONE * 0.75
	_mane.visible = false
	_hand(_mane, "Hand", Vector3.ZERO, &"axe")
	add_child(_mane)
	_flute = Node3D.new()   # T481/T490: Holzrohr mit Grifflochern in der Faust, unten rechts
	_flute.name = "Flute"
	_flute.position = FLUTE_AT
	_flute.basis = flute_frame().scaled(Vector3.ONE * 0.75)
	var eye := flute_frame().inverse() * (-FLUTE_AT)   # Richtung zum Auge: dort liegen die Grifflocher
	eye = Vector3(eye.x, 0.0, eye.z).normalized()
	_box(_flute, Vector3(0, -0.09, 0), Vector3(0.035, 0.36, 0.035), Color(0.72, 0.50, 0.24))
	_box(_flute, Vector3(0, -0.25, 0), Vector3(0.044, 0.035, 0.044), Color(0.40, 0.26, 0.12))   # Mundstueck
	for k in 6:
		_box(_flute, eye * 0.018 + Vector3(0, -0.05 - 0.034 * k, 0), Vector3(0.012, 0.014, 0.012), Color(0.10, 0.06, 0.03))
	_hand(_flute, "Hand", Vector3.ZERO, &"flute")
	_flute.visible = false
	add_child(_flute)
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
	_sync_look()
	_pose()

# ---------------------------------------------------------------- Veredelungen am Modell (T540)

const FEATHER_A := Color(0.95, 0.95, 0.90)
const FEATHER_B := Color(0.80, 0.16, 0.12)
const FROST_COL := Color(0.45, 0.80, 1.0)
const IRON_COL := Color(0.24, 0.28, 0.36)
const SCALE_COLS := [Color(0.20, 0.50, 0.20), Color(0.32, 0.64, 0.24)]
const EMBER_COL := Color(1.0, 0.42, 0.08)
const FIRE_COLS := [Color(0.50, 0.06, 0.05), Color(0.66, 0.12, 0.07)]
var _look := {}                      ## Veredelung -> ihre Zusatzteile am Modell (nur solange eingesetzt)
var _look_col := {}                  ## umgefaerbtes Netz -> Farbe ohne Veredelung
var _ember_mat: ShaderMaterial
var _ember_t := 0.0

func _tint(mi: MeshInstance3D, col: Color, rough := 0.9, glow := 0.0) -> void:
	var m := mi.material_override as ShaderMaterial
	if not _look_col.has(mi):
		_look_col[mi] = m.get_shader_parameter("albedo_color")
	m.set_shader_parameter("albedo_color", col)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("emission_color", col)
	m.set_shader_parameter("emission_energy", glow)

func _untint(mi: MeshInstance3D) -> void:
	if _look_col.has(mi):
		_tint(mi, _look_col[mi])
		_look_col.erase(mi)

## Eingesetzte Veredelungen am Ansichtsmodell zeigen, abgenommene wieder entfernen. Ohne Veredelung steht genau das Modell aus _build_models.
func _sync_look() -> void:
	if _pivot == null:
		return
	for id: StringName in Veredelung.TABLE:
		if fitted.has(id) == _look.has(id):
			continue
		if fitted.has(id):
			_look[id] = _add_look(id)
		else:
			for n: Node3D in _look[id]:
				n.get_parent().remove_child(n)
				n.queue_free()
			_look.erase(id)
			if id == &"ember_blade":
				_ember_mat = null
	var bm: Node3D = _models[&"bow"]
	for nm in ["StringTop", "StringBottom"]:
		if mod(&"frost_string"):
			_tint(bm.get_node(nm), FROST_COL, 0.3, 0.35)
		else:
			_untint(bm.get_node(nm))
	var blade: MeshInstance3D = _models[&"axe"].get_node("Blade")
	if mod(&"obsidian_edge"):
		_tint(blade, Color(0.10, 0.05, 0.16), 0.12)
	else:
		_untint(blade)
	_pose()

func _part(out: Array, parent: Node3D, c: Vector3, s: Vector3, col: Color, rough := 0.9, rot := Vector3.ZERO, glow := 0.0) -> void:
	var bx := BoxMesh.new()
	bx.size = s
	var mi := _view_part(parent, bx, col)
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("emission_color", col)
	m.set_shader_parameter("emission_energy", glow)
	mi.position = c
	mi.rotation = rot
	out.append(mi)

## Punkt und Neigung des Bogenstabs beim Winkel `a` (wie in _build_models).
static func _bow_at(a: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, atan2(BOW_ARC_Z * sin(a), cos(a))), Vector3(0, sin(a) * BOW_ARC_R, (1.0 - cos(a)) * BOW_ARC_R * BOW_ARC_Z))

func _add_look(id: StringName) -> Array:
	var out := []
	var bm: Node3D = _models[&"bow"]
	var arrow: Node3D = bm.get_node("NockedArrow")
	match id:
		&"fletching":
			for k in 3:   # drei Fahnen am hinteren Schaft, je zur Haelfte weiss und rot
				var rot := Vector3(0, 0, k * TAU / 3.0)
				var up := Basis.from_euler(rot) * Vector3(0, 0.022, 0)
				_part(out, arrow, up + Vector3(0, 0, -0.16), Vector3(0.005, 0.034, 0.09), FEATHER_A, 0.9, rot)
				_part(out, arrow, up + Vector3(0, 0, -0.23), Vector3(0.005, 0.030, 0.05), FEATHER_B, 0.9, rot)
			var at := _bow_at(2.3 * BOW_SEG_A)   # zwei Federn am oberen Wurfarm: auch ohne aufgelegten Pfeil zu sehen; T543: nach links, weg vom Fadenkreuz
			for k in 2:
				var tilt := Vector3(0.0, 0.0, -0.5 - 0.45 * k)
				var dir := Basis.from_euler(tilt) * Vector3.DOWN
				_part(out, bm, at.origin + Vector3(-0.016, 0, 0) + dir * 0.05, Vector3(0.024, 0.09, 0.005), FEATHER_A, 0.9, tilt)
				_part(out, bm, at.origin + Vector3(-0.016, 0, 0) + dir * 0.11, Vector3(0.018, 0.035, 0.005), FEATHER_B, 0.9, tilt)
		&"lizard_grip":
			for k in 13:   # Schuppenwicklung um das Griffstueck, ober- und unterhalb der Faust zu sehen
				var a := (float(k) - 6.0) * 0.26 * BOW_SEG_A
				var t := _bow_at(a)
				_part(out, bm, t.origin, Vector3(0.036 + 0.004 * (k % 2), 0.024, 0.041 + 0.004 * (k % 2)), SCALE_COLS[k % 2], 0.6, t.basis.get_euler())
		&"iron_tips":
			_part(out, arrow, Vector3(0, 0, -0.522), Vector3(0.034, 0.034, 0.056), IRON_COL, 0.25)
			_part(out, arrow, Vector3(0, 0, -0.485), Vector3(0.050, 0.010, 0.024), IRON_COL, 0.25)
			for sg in [-1.0, 1.0]:   # Eisenkappen an den Bogenenden: auch ohne aufgelegten Pfeil zu sehen
				var t := _bow_at(sg * 3.0 * BOW_SEG_A)
				_part(out, bm, t * Vector3(0, sg * 0.028, 0), Vector3(0.034, 0.050, 0.040), IRON_COL, 0.25, t.basis.get_euler())
		&"ember_blade":
			var edge := _view_part(_models[&"axe"], axe_mesh("z", [[-0.216, 0.031, 0.140, 0.400], [-0.155, 0.033, 0.166, 0.374]], 0), EMBER_COL)
			_ember_mat = edge.material_override
			_ember_mat.set_shader_parameter("emission_color", EMBER_COL)
			_ember_mat.set_shader_parameter("emission_energy", 1.2)
			out.append(edge)
		&"armor_plating":
			_part(out, _shield, Vector3(0, 0, 0.026), Vector3(0.27, 0.34, 0.022), Color(0.46, 0.50, 0.56), 0.25)
			for q in [Vector2(-0.115, -0.15), Vector2(0.115, -0.15), Vector2(-0.115, 0.15), Vector2(0.115, 0.15)]:
				_part(out, _shield, Vector3(q.x, q.y, 0.04), Vector3(0.022, 0.022, 0.01), Color(0.78, 0.80, 0.84), 0.25)
		&"frost_cover":
			for k in 72:   # schmale Fellzotteln in zwei Lagen rund um den Rand, nach aussen gerichtet; hell auch im Gegenlicht
				var t := (float(k) + 0.5) / 72.0 * 4.0
				var q: Vector2 = [Vector2(t - 0.5, 0.5), Vector2(0.5, 1.5 - t), Vector2(2.5 - t, -0.5), Vector2(-0.5, t - 3.5)][int(t)]
				var lay := float(k % 2)
				var turn: float = [0.0, -PI * 0.5, PI, PI * 0.5][int(t)] + 0.28 * sin(k * 2.4)
				_part(out, _shield, Vector3(q.x * (0.42 - 0.05 * lay), q.y * (0.50 - 0.05 * lay), 0.020 + 0.012 * lay), Vector3(0.020, 0.075 + 0.012 * (k % 3), 0.012), Color(0.93, 0.95, 0.98).darkened(0.10 * (k % 3)), 1.0, Vector3(0, 0, turn), 0.45)
		&"fire_shield":
			for j in 6:
				for i in 5:
					var x := (float(i) - 2.0) * 0.082 + (0.02 if j % 2 == 1 else -0.02)
					_part(out, _shield, Vector3(x, (float(j) - 2.5) * 0.078, 0.021), Vector3(0.06, 0.06, 0.012), FIRE_COLS[(i + j) % 2], 0.5, Vector3(0, 0, PI * 0.25), 0.5)
	return out

func _apply() -> void:
	for id in _models:
		(_models[id] as Node3D).visible = id == current and not (id == &"fishnet" and fishing != null and not fishing.in_hand())
	if _flame_light != null:
		var lit := current == &"torch" and not swimming_now   # T81: im Wasser brennt die Fackel nicht
		_flame_light.light_energy = TORCH_ENERGY * _night if lit else 0.0
		_flame_light.visible = lit and _night > 0.01
	if _flute != null:
		_flute.visible = flute_out and not swimming_now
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
		hs.position = mid

## T499: Bogen um die Stabachse drehen, die Haende gegenlaeufig (sie behalten ihre Haltung zur Kamera).
func _turn_bow(bm: Node3D, yaw: float) -> void:
	bm.basis = Basis(Vector3(0, 0, 1), BOW_TILT) * Basis(Vector3.UP, yaw)
	for nm in ["HandBack", "HandString"]:
		var h := bm.get_node_or_null(nm) as Node3D
		if h != null:
			h.basis = Basis(Vector3.UP, -yaw).scaled(Vector3.ONE * (0.7 if nm == "HandString" else 1.0))

## T537: Der aufgelegte Pfeil zeigt in Schussrichtung, nicht mit dem gedrehten Bogen nach links: hinteres Ende auf der Sehne, anfangs gleichlaufend
## zur Blickachse, mit `turn` = 1 liegt die Spitze auf ARROW_TIP_RAY (unabhaengig vom Zug).
func _aim_arrow(bm: Node3D, turn: float) -> void:
	var na: Node3D = bm.get_node("NockedArrow")
	var to_cam := _pivot.transform * bm.transform
	var rear := to_cam * na.position
	var u := ARROW_TIP_RAY.normalized()
	var l := ARROW_LEN * _pivot.scale.x
	var along := rear.dot(u)
	var tip := u * (along + sqrt(maxf(along * along - rear.length_squared() + l * l, 0.0)))
	var dir := Vector3.FORWARD.lerp((tip - rear).normalized(), turn).normalized()
	na.basis = to_cam.basis.orthonormalized().inverse() * Basis.looking_at(dir)

## T543: Lage des Bogenmodells im Kameraraum bei vollem Zug.
static func drawn_bow() -> Transform3D:
	var u := ARROW_TIP_RAY.normalized()
	var k := BOW_REAR.dot(u)
	var l := ARROW_LEN * 0.75
	var tip := u * (k + sqrt(maxf(k * k - BOW_REAR.length_squared() + l * l, 0.0)))
	var b := Basis.looking_at(tip - BOW_REAR) * Basis(Vector3(0, 0, 1), BOW_CANT) * Basis(Vector3.UP, BOW_OFF)
	return Transform3D(b, BOW_REAR - b * Vector3(0, 0, (bow_nock().z + DRAW_PULL) * 0.75))

func _pose() -> void:
	if _pivot == null:
		return
	if _models.has(&"fishnet"):   # T412: waehrend Wurf, Warten und Einholen ist das Netz nicht in der Hand
		(_models[&"fishnet"] as Node3D).visible = current == &"fishnet" and (fishing == null or fishing.in_hand())
	var wet := smoothstep(0.0, 1.0, _water)
	var saddle_bow := saddle_now and current == &"bow"   # T516
	var home := BOW_SADDLE_POS if saddle_bow else REST_POS
	_pivot.position = home + Vector3(0.0, -STOW_DROP * maxf(smoothstep(0.0, 1.0, _stow_phase), wet), 0.0) + _bob
	_pivot.visible = _water < 1.0
	var drawing := bow != null and bow.drawing
	if _empty_hand != null:
		_empty_hand.visible = current == &"" and _water < 1.0 and not saddle_now and not flute_out
		_empty_hand.position = REST_POS + Vector3(0.0, -STOW_DROP * wet, 0.0) + _bob
	if _mane != null:
		_mane.visible = saddle_now and _water < 1.0 and not drawing and (current == &"" or current == &"bow") and not flute_out   # T490: keine zweite rechte Hand
		_mane.position = MANE_POS + _bob
	if _flute != null:
		var lift := sin(PI * _breath / BREATH_S) * 0.012 if _breath > 0.0 else 0.0
		_flute.position = FLUTE_AT + Vector3(0.0, -STOW_DROP * wet + lift, 0.0) + _bob
	_pivot.scale = Vector3.ONE * 0.75
	_pivot.rotation = (BOW_SADDLE_ROT if saddle_bow else REST_ROT) + Vector3(-swing_angle(), 0.0, 0.0)
	var model: Node3D = _models.get(current)
	if model != null and current != &"bow":
		_bend_wrist(model.get_node_or_null("Hand") as MeshInstance3D, wrist_angle())   # T465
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
			var turn := smoothstep(0.0, 1.0, minf(dfrac * 4.5, 1.0))   # T543: steht nach gut 0,2 s, sonst zeigt der Pfeil unterwegs nach links
			var full := drawn_bow()
			_pivot.position = home.lerp(full.origin, turn)
			_pivot.rotation = BOW_SADDLE_ROT * (1.0 - turn) if saddle_bow else Vector3.ZERO
			var from := Basis(Vector3(0, 0, 1), BOW_TILT) * Basis(Vector3.UP, BOW_SADDLE_YAW if saddle_bow else 0.0)
			bm.basis = from.slerp(full.basis, turn)
			for nm in ["HandBack", "HandString"]:   # die Bogenhand kippt mit dem Stab, die Zughand behaelt ihre Haltung zur Kamera
				var h := bm.get_node_or_null(nm) as Node3D
				if h == null:   # Pruefstand ohne Haende
					continue
				var roll := lerpf(BOW_TILT, BACK_ROLL, turn) if nm == "HandBack" else lerpf(BOW_TILT, STRING_ROLL, turn)
				h.basis = (bm.basis.inverse() * Basis(Vector3(0, 0, 1), roll)).scaled(Vector3.ONE * (0.7 if nm == "HandString" else 1.0))
			_aim_arrow(bm, turn)
		else:
			_turn_bow(bm, BOW_SADDLE_YAW if saddle_bow else 0.0)
