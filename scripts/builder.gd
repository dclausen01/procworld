class_name Builder
extends Node3D
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## Bau-Modul-Snap (docs/building.md). Keine Voxel, keine Physik-Nodes: die
## Module sind Datensätze (Rezept, Position, Drehung); Raster- und Snap-Logik
## stecken in snap() und lassen sich ohne Maus/Kamera testen.
## Fußpunkt-Mitte eines Moduls liegt in XZ immer auf dem 2-m-Raster, in Y auf
## dem 0,25-m-Raster.

const GRID := 2.0
const GRID_Y := 0.25
const SNAP_DIST := 0.6
const REACH := 12.0
## Wand gilt als auf dem Erdboden, wenn ihr Fuß höchstens so weit über dem Gelände in der Wandmitte steht.
const GROUND_TOL := 0.2
const FLUSH := 4.0  # Modulbreite: angrenzende Böden haben genau diesen Mittenabstand

signal piece_placed(id: StringName, uid: int)
signal piece_taken(piece: Dictionary)   ## T373: ein Modul wurde abgebaut und sein Material an diesen Spieler erstattet
var last_place_mine := true   ## T353: kam das zuletzt gemeldete Modul (piece_placed) vom eigenen Spieler?
signal door_toggled(uid: int, open: bool)
signal vehicle_placed(id: StringName, uid: int, pos: Vector3, rot: int)   ## T74: Boot abgesetzt
signal carry_built(id: StringName, pos: Vector3, yaw: float)   ## T226: Gepaeckstueck (Flugdrachen) gebaut: liegt sichtbar an pos, Nase nach yaw
## T226: Callable() -> {pos, yaw} oder {msg}: wohin ein gebautes Gepaeckstueck kommt (Welt: Glider.build_spot). Ohne: altes Verhalten (still ins Gepaeck).
var carry_spot := Callable()
signal footprint_changed(dirty: Rect2)   ## T43: Grundflaeche gebauter Boeden geaendert (dirty = betroffener xz-Bereich); Gras/Blumen ziehen nach
signal restored   ## T363: Modulliste wurde ersetzt (Spielstand, Segmentwechsel, Hub)
signal notice(text: String)   ## kurze Rueckmeldung ausserhalb des Baumodus (z. B. "Tuer klemmt")

## T38: Tuerblatt. E in DOOR_REACH schaltet das naechste Blatt; das Blatt dreht sich in DOOR_SWING_S, die Kollision
## wechselt sofort (geschlossen = Wand, offen = Fluegel an der Seite, Mitte frei).
const DOOR_REACH := 3.0
const DOOR_SWING_S := 0.2
const BODY_RADIUS := 0.3
const FOOTPRINT_MARGIN := 0.3   ## Rand um eine Bodenplatte, in dem kein Gras/keine Blume steht (T43)

var terrain: HeightField
var inventory: Inventory
var camera: Camera3D
var player: Node3D
var gathering: Gathering   ## optional (T54-Nachtrag): damit das naechste Ziel unter dem Kreuz gewinnt
## Gefundene Fundstuecke (T36): dasselbe Dictionary wie Pois.funde, vom World gesetzt. Fuer Unlocks.
var funde := {}
var knowledge: Knowledge   ## T382: Erkenntnisstufe fuer Unlocks (null: Stufe 0)
## UI offen: E schaltet keine Tuer.
var blocked := false
## Tests/Render koennen die Tuer-Animation selbst mit advance_doors() steuern.
var auto_animate := true
var active := false
var selected: StringName = &"floor"
var rot := 0
var rot_manual := false   ## T55: R gedrueckt -> `rot` gilt auch fuer Daecher
## Gesetzte Module: {uid, seg, id, pos: Vector3, rot: int}. T434: Die Module leben im Weltobjekt-Register (Art `module`, Schluessel = uid); jeder Eintrag ist
## derselbe Dictionary wie hier. `pieces` ist nur die geordnete Sicht darauf fuer die vielen Leser; geschrieben wird ausschliesslich ueber _reg_add/_reg_del/_reg_set.
var pieces: Array[Dictionary] = []
## Das Register. Die Welt setzt das gemeinsame; ein Builder ohne Welt (Pruefungen) hat sein eigenes.
var objects := WorldObjects.new()
var message := ""
var _next_uid := 1
## T213: Segment ("i_j"), dem die geladenen Module gehoeren. Ein Modul ist (Segment, uid): uids sind JE SEGMENT vergeben (uid 3 in 0_0 und uid 3
## in 1_0 sind verschiedene Module). Jede Operation (lokal, Hub, Journal) traegt dieses Segment - das, in dem sie entstanden ist.
var seg := "0_0"
var revision := 0   ## T53: zaehlt jede Aenderung der Modulmenge (Weather baut die Abdeckungskarte neu)
var _nodes := {}
var _ghost: Node3D
var _ghost_key := ""

func setup(field: HeightField, inv: Inventory, cam: Camera3D = null) -> void:
	terrain = field
	inventory = inv
	camera = cam

# ---------------------------------------------------------------- Zustand

## Ersetzt alle Module durch einen gespeicherten Satz (Savegame). Stützstatus wird neu berechnet. T213: `seg_key` = Segment des Satzes ("" = bleibt);
## jedes Modul traegt danach dieses Segment, der Zaehler steht hinter der hoechsten uid DIESES Segments (uid je Segment).
func restore(saved: Array[Dictionary], next_uid: int, seg_key := "") -> void:
	if seg_key != "":
		seg = seg_key
	for p in saved:
		p["seg"] = seg
		next_uid = maxi(next_uid, int(p["uid"]) + 1)
	for uid in _nodes:
		_nodes[uid].queue_free()
	_nodes.clear()
	_leaves.clear()
	var old := floor_rects(0.0)
	_reg_set(saved)
	revision += 1
	_next_uid = next_uid
	_burn_any = false
	_filling = true
	for p in pieces:
		_spawn_node(p)
		_burn_any = _burn_any or p.has("burn")   # T353
	_filling = false
	_refresh_support()
	_refresh_storage()
	var dirty := Rect2(-1e5, -1e5, 2e5, 2e5)   # Spielstand laden: ganze Karte neu bewerten
	if not old.is_empty() or not floor_rects(0.0).is_empty():
		footprint_changed.emit(dirty)
	restored.emit()

## T210: Schnee auf begehbaren Decks (Rezeptfeld "snow": Belag-Box). Regel wie T200 (Blumen) fuer eine waagerechte Flaeche: Jahreszeit-Schneegrenze
## (season_snow_line) oder Schneedecke des Wetters (snow_cover) ergeben einen Anteil 0..1; ab 0,5 liegt Schnee. Ohne Rauschen (ein Deck ist klein).
var _snow_t := 0.0
static var _snow_mat: StandardMaterial3D
static func _snow_material() -> StandardMaterial3D:
	if _snow_mat == null:
		_snow_mat = StandardMaterial3D.new()
		_snow_mat.albedo_color = Color(0.93, 0.95, 0.98)
		_snow_mat.roughness = 0.95
		_snow_mat.set_meta("keep", true)
	return _snow_mat

func deck_snow(y: float) -> float:
	if weather == null:
		return 0.0
	var line := weather.snow_line_now()   # T301: Schneegrenze des Inseltyps
	var s := 0.0
	if line < 164.0:
		s = smoothstep(line - 8.0, line + 14.0, y) * 0.92
	var cover := weather.snow_cover
	if cover > 0.001:
		var f2 := 0.70 + 0.15 + clampf(y / 400.0, 0.0, 0.1)
		var thr2 := lerpf(1.04, 0.35, cover)
		s = maxf(s, smoothstep(thr2, thr2 + 0.30, f2) * 0.96)
	return s

## Schneebelag aller Decks nachfuehren. Gibt die Zahl der verschneiten Decks zurueck (Pruefstand).
func update_snow() -> int:
	var n := 0
	for p in pieces:
		var node: Node = _nodes.get(p["uid"])
		if node == null:
			continue
		var sn := node.get_node_or_null("Snow") as Node3D
		if sn == null:
			continue
		sn.visible = deck_snow(p["pos"].y + sn.position.y) > 0.5
		if sn.visible:
			n += 1
	return n

## T209: Alte Spielstaende heilen (vor T188a wurden fremde Module mitgespeichert: Schaechte und 21 m tiefe Schnittwaende). Laeuft beim lokalen Laden
## (Spielstand, Segmentwechsel), nicht auf Hub-Staende (die heilt der Hub per tools/seg_modules.py --heal). Regeln, in dieser Reihenfolge:
## 1. unbekannte id -> entfernen; 2. doppelte uid -> das zweite entfernen; 3. Modul ganz in der Erde: Oberkante mehr als HEAL_M unter dem niedrigsten
## Gelaendepunkt seiner Grundflaeche (eine Bodenplatte existiert dann nur durch ihre Schnittwand, Waende darauf sind unsichtbar) -> entfernen; 4. Bodenplatte, deren Oberkante mehr als HEAL_M ueber dem
## hoechsten Gelaendepunkt ihrer Flaeche liegt (Schacht), einzeln: auf keinem Modul aufliegend, keine gleich hohe Nachbarplatte, nichts steht darauf
## -> auf das Gelaende setzen (Hoehe wie beim Bauen). Eine waagerechte Plattenreihe am Hang hat nach T82 gewollt einen hohen Sockel und bleibt.
## Gueltige Platten am Hang (teils eingegraben, teils schwebend) beruehren beide Regeln nicht. Sonst wird nichts angefasst (Kisten, Funde, Karte).
signal healed(text: String)
const HEAL_M := 2.0
var last_heal := {}   ## Pruefstand: Zahlen des letzten Heilens

## T213: `into` = Segment, in das der Satz geladen wird. Ein Satz mit eigenem Segment (Feld seg) != `into` ist falsch einsortiert: er wird hier nicht
## geladen, sondern in last_heal["misfiled"] zurueckgegeben (die Welt legt ihn in SEIN Segment). Saetze ohne seg (vor T213) gelten fuer die Ablage.
func heal(saved: Array[Dictionary], into := "") -> Array[Dictionary]:
	var rep := {"unknown": 0, "dup": 0, "buried": 0, "lowered": 0, "raised": 0, "misfiled": [], "uids": [], "lowered_info": [], "raised_info": []}
	var out: Array[Dictionary] = []
	var seen := {}
	for p in saved:
		if into != "" and str(p.get("seg", into)) != into:
			rep["misfiled"].append(p)
			continue
		if Recipes.find(p["id"]).is_empty():
			rep["unknown"] += 1
			rep["uids"].append(int(p["uid"]))
			continue
		if seen.has(int(p["uid"])):
			rep["dup"] += 1
			rep["uids"].append(int(p["uid"]))
			continue
		seen[int(p["uid"])] = true
		out.append(p)
	if terrain != null:
		var keep: Array[Dictionary] = []
		for p in out:
			var g := _heal_ground(p, true)
			if not g.is_empty() and float(g["tmin"]) - float(g["top"]) > HEAL_M:
				rep["buried"] += 1
				rep["uids"].append(int(p["uid"]))
				continue
			keep.append(p)
		out = keep
		for p in out:
			var g := _heal_ground(p)
			if g.is_empty() or _rests_on_other(p, out) or _part_of_building(p, out):
				continue
			if float(g["tmax"]) - float(g["top"]) > HEAL_M and absf(float(p["pos"].y) - _floor_height_at(p["pos"].x, p["pos"].z)) > 0.5:
				# T233: teilweise vergraben (Gelaende von knapp unter bis weit ueber der Oberkante): nicht tief genug fuer Regel 3, aber mit
				# mehreren Metern Schnittwand. Einzelne Platte, die NICHT auf der Hoehe steht, die b.place am Gelaende ergibt (> 0,5 m daneben; sonst ist die
				# Schnittwand vom Spieler gebaut, T82) -> so weit anheben, dass das Gelaende nirgends mehr ueber ihr liegt (Schnittwand 0).
				var pb: Array = _world_boxes({"boxes": [Recipes.find(p["id"])["boxes"][0]]}, p["pos"], p["rot"])[0]
				var emax := float(g["tmax"])
				for i in 17:   # wie cut_mesh_of: die Schnittwand steht am Rand, dort in 17 Schritten je Kante pruefen
					var t := i / 16.0
					var xx := lerpf(pb[0].x, pb[1].x, t)
					var zz := lerpf(pb[0].z, pb[1].z, t)
					emax = maxf(emax, maxf(terrain.plan_height_at(xx, pb[0].z), maxf(terrain.plan_height_at(xx, pb[1].z), maxf(terrain.plan_height_at(pb[0].x, zz), terrain.plan_height_at(pb[1].x, zz)))))
				var up := ceilf((emax - float(g["top"])) / GRID_Y - 0.0001) * GRID_Y
				rep["raised_info"].append("uid %d %s y %.2f -> %.2f (Schnittwand %.2f m)" % [int(p["uid"]), str(p["id"]), p["pos"].y, p["pos"].y + up, float(g["tmax"]) - float(g["top"])])
				p["pos"] = Vector3(p["pos"].x, p["pos"].y + up, p["pos"].z)
				rep["raised"] += 1
				continue
			if float(g["top"]) - float(g["tmax"]) <= HEAL_M:
				continue
			var c := Vector2(p["pos"].x, p["pos"].z)
			var h := terrain.plan_height_at(c.x, c.y)
			for o in [Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2)]:
				h += terrain.plan_height_at(c.x + o.x, c.y + o.y)
			rep["lowered_info"].append("uid %d %s y %.2f -> %.2f (%.2f m ueber dem Gelaende)" % [int(p["uid"]), str(p["id"]), p["pos"].y, snappedf(h / 5.0, GRID_Y), float(g["top"]) - float(g["tmax"])])
			p["pos"] = Vector3(p["pos"].x, snappedf(h / 5.0, GRID_Y), p["pos"].z)   # wie _snap_floor am Gelaende
			rep["lowered"] += 1
	last_heal = rep
	var removed: int = rep["unknown"] + rep["dup"] + rep["buried"]
	var misfiled: int = (rep["misfiled"] as Array).size()
	if removed + int(rep["lowered"]) + int(rep["raised"]) + misfiled > 0:
		var parts := []
		if misfiled > 0:
			parts.append("%d Bauteil%s in %s Segment zurueckgelegt" % [misfiled, "" if misfiled == 1 else "e", "sein" if misfiled == 1 else "ihr"])
		if removed > 0:
			parts.append("%d alte%s Bauteil%s entfernt" % [removed, "s" if removed == 1 else "", "" if removed == 1 else "e"])
		if int(rep["lowered"]) > 0:
			parts.append("%d Bodenplatte%s aufs Gelaende gesetzt" % [rep["lowered"], "" if int(rep["lowered"]) == 1 else "n"])
		if int(rep["raised"]) > 0:
			parts.append("%d Bodenplatte%s angehoben (Schnittwand)" % [rep["raised"], "" if int(rep["raised"]) == 1 else "n"])
		var text := "Spielstand bereinigt: " + ", ".join(parts)
		rep["text"] = text
		print("HEAL T209: %s (unbekannt %d, doppelt %d, vergraben %d, abgesenkt %d, angehoben %d, falsch einsortiert %d; entfernt uids %s; abgesenkt %s; angehoben %s)" % [text, rep["unknown"], rep["dup"], rep["buried"], rep["lowered"], rep["raised"], misfiled, str(rep["uids"]), "; ".join(rep["lowered_info"]), "; ".join(rep["raised_info"])])
		healed.emit(text)
	return out

## Hoehe, auf die b.place eine einzelne Bodenplatte an (x, z) am Gelaende setzt (Mittel aus Mitte und Ecken, 0,25-m-Raster; wie _snap_floor).
func _floor_height_at(x: float, z: float) -> float:
	var h := terrain.plan_height_at(x, z)
	for o in [Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2)]:
		h += terrain.plan_height_at(x + o.x, z + o.y)
	return snappedf(h / 5.0, GRID_Y)

## Oberkante und niedrigster/hoechster Gelaendepunkt unter der Grundflaeche (5 x 5 Proben wie support_of). Ohne `any` nur Bodenplatten (nicht Decken),
## dann zaehlt die Platte (erste Box); mit `any` jedes Modul (alle Boxen zusammen). Sonst {}.
func _heal_ground(p: Dictionary, any := false) -> Dictionary:
	var r := Recipes.find(p["id"])
	if r.is_empty():
		return {}
	var is_plate: bool = Recipes.is_floor(r) and not r.get("elevated", false)
	if not any and not is_plate:
		return {}
	var bxs: Array = _world_boxes(r if any else {"boxes": [r["boxes"][0]]}, p["pos"], p["rot"])
	var b: Array = [bxs[0][0], bxs[0][1]]
	for q in bxs:
		b[0] = (b[0] as Vector3).min(q[0])
		b[1] = (b[1] as Vector3).max(q[1])
	var top: float = b[1].y
	var tmin := 1e9
	var tmax := -1e9
	for iz in 5:
		for ix in 5:
			var h := terrain.plan_height_at(lerpf(b[0].x, b[1].x, ix / 4.0), lerpf(b[0].z, b[1].z, iz / 4.0))
			tmin = minf(tmin, h)
			tmax = maxf(tmax, h)
	return {"top": top, "tmin": tmin, "tmax": tmax}

## T209: Gehoert die Platte zu einem Bau? Ein Modul gleicher Oberkante beruehrt sie (Nachbarplatte, Treppe) (waagerechte Reihe am Hang: der Sockel nach T82 ist gewollt)
## oder ein Modul steht auf ihr (Unterkante auf ihrer Oberkante, Flaechen ueberlappen). Dann bleibt sie, wie hoch sie auch ueber dem Gelaende liegt.
func _part_of_building(p: Dictionary, all: Array[Dictionary]) -> bool:
	var mine: Array = _world_boxes(Recipes.find(p["id"]), p["pos"], p["rot"])[0]
	for q in all:
		if q == p:
			continue
		var qbs: Array = _world_boxes(Recipes.find(q["id"]), q["pos"], q["rot"])
		for qb in qbs:   # buendig gleich hoch und beruehrend: Nachbarplatte, Treppe, Steg
			if absf(float(qb[1].y) - float(mine[1].y)) <= 0.05:
				var gx := maxf(qb[0].x - mine[1].x, mine[0].x - qb[1].x)
				var gz := maxf(qb[0].z - mine[1].z, mine[0].z - qb[1].z)
				if gx <= 0.05 and gz <= 0.05:
					return true
		for qb in qbs:
			if absf(float(qb[0].y) - float(mine[1].y)) <= 0.05 and qb[0].x < mine[1].x - 0.01 and qb[1].x > mine[0].x + 0.01 and qb[0].z < mine[1].z - 0.01 and qb[1].z > mine[0].z + 0.01:
				return true
	return false

## Liegt die Platte auf einem anderen Modul auf (dessen Oberkante auf ihrer Unterkante, Flaechen ueberlappen)? Dann ist sie gewollt hoch (z. B. auf Waenden).
func _rests_on_other(p: Dictionary, all: Array[Dictionary]) -> bool:
	var mine: Array = _world_boxes(Recipes.find(p["id"]), p["pos"], p["rot"])[0]
	for q in all:
		if q == p:
			continue
		for qb in _world_boxes(Recipes.find(q["id"]), q["pos"], q["rot"]):
			if absf(float(qb[1].y) - float(mine[0].y)) <= 0.05 and qb[0].x < mine[1].x - 0.01 and qb[1].x > mine[0].x + 0.01 and qb[0].z < mine[1].z - 0.01 and qb[1].z > mine[0].z + 0.01:
				return true
	return false

## T110: Mehrspieler. Mit `net_active` schickt das Bauen Anfragen an den Hub (Callables, von der Welt gesetzt) statt lokal zu aendern;
## der Hub bestaetigt an alle, die Bestaetigungen laufen durch apply_net_*. Offline (net_active = false) wird lokal gebaut.
var net_active := false
var net_place := Callable()      ## (id, pos, rot, replace_uid) -> rid der Anfrage (T124: dafuer wird das Material reserviert)
var net_remove := Callable()     ## (uid)
var net_set_open := Callable()   ## (uid, open)
var net_move := Callable()       ## T141: (uid, pos, rot): EINE Hub-Operation op=move
var my_by := ""                  ## T141: eigene Erbauer-Kennung (aus dem welcome), "" ohne Hub

## T121: Offline-Journal. In einer Hub-Welt (`journaling`) werden Bauten, die ohne Verbindung lokal entstehen, vermerkt, damit sie beim
## Wiederverbinden nachgespielt werden statt still zu verfallen. Eintraege (in Reihenfolge): {op: place, local_uid, id, pos, rot, cell},
## {op: replace, local_uid, rep (Hub-uid), id, pos, rot, cell}, {op: remove, uid (Hub-uid)}. Modul, das offline gesetzt und offline wieder
## abgerissen wird, hebt sich auf. `journal_delta` ist die Summe aller lokalen Bestandsaenderungen (Material -> Menge, vorzeichenbehaftet).
## T213: JEDER Eintrag traegt sein Segment ("seg": "i_j", wo er entstand); Eintraege werden ueber (seg, uid) gefunden und beim Nachspielen in IHREM
## Segment angewandt, nicht im gerade geladenen (Bauen und Reissen waehrend des Archipelwechsels).
signal journal_changed
signal local_removed(uid: int)   ## T513: lokal behaltenes (vom Hub abgelehntes) Modul abgerissen: aus der Merkliste streichen
const LOCAL_FIRST := "Dieses Modul gibt es nur bei dir\n(vom Hub abgelehnt) - erst abreissen"
signal piece_moved(uid: int)   ## T141: Modul verschoben (gleiche uid)
var journaling := false
var journal: Array[Dictionary] = []
var journal_delta := {}

func _journal_entry_of(local_uid: int, in_seg: String) -> int:
	for i in journal.size():
		if journal[i].get("local_uid", -1) == local_uid and journal[i]["op"] != "remove" and journal_seg(journal[i]) == in_seg:
			return i
	return -1

## T213: Segment eines Journal-Eintrags (Eintraege vor T213 ohne Feld: Heimat, so wie sie der Hub damals meist bekam).
static func journal_seg(e: Dictionary) -> String:
	return str(e.get("seg", "0_0"))

func _journal_add_delta(before: Dictionary) -> void:
	var keys := {}
	for k in before:
		keys[k] = true
	for k in inventory.items:
		keys[k] = true
	for k in keys:
		var d := int(inventory.items.get(k, 0)) - int(before.get(k, 0))
		if d != 0:
			journal_delta[k] = int(journal_delta.get(k, 0)) + d
			if journal_delta[k] == 0:
				journal_delta.erase(k)

## T124: Material-Reservierung. Im Mehrspielerbetrieb wird erst bei der Bestaetigung bezahlt; schnelle Bauauftraege vor der Antwort duerfen dasselbe
## Material nicht doppelt verplanen. rid -> {Material: Menge, "_t": Ticks}; die Antwort des Hubs (ok oder abgelehnt) gibt frei, nach RESERVE_MS auch ohne Antwort.
const RESERVE_MS := 10000
var _reserved := {}

func reserve(rid: int, cost: Dictionary) -> void:
	var e := {"_t": Time.get_ticks_msec()}
	for m in cost:
		e[m] = int(cost[m])
	_reserved[rid] = e

func release_reservation(rid: int) -> void:
	_reserved.erase(rid)

func clear_reservations() -> void:
	_reserved.clear()

func reserved(m: StringName) -> int:
	var n := 0
	for rid in _reserved:
		n += int(_reserved[rid].get(m, 0))
	return n

func _expire_reservations() -> void:
	var now := Time.get_ticks_msec()
	for rid in _reserved.keys():
		if now - int(_reserved[rid]["_t"]) > RESERVE_MS:
			_reserved.erase(rid)

## T141: Offline verschoben: ein offline gesetztes Modul behaelt seinen Eintrag (neue Stelle), ein Hub-Modul bekommt einen move-Eintrag (mehrere Zuege des
## selben Moduls zaehlen als einer). Kein Materialdelta: es bleibt dasselbe Modul.
func _journal_move(uid: int, pos: Vector3, rot_k: int) -> void:
	var cell := cell_key(piece_by_uid(uid)["id"], pos, rot_k)
	var k := _journal_entry_of(uid, seg)
	if k >= 0:
		journal[k]["pos"] = [pos.x, pos.y, pos.z]
		journal[k]["rot"] = rot_k
		journal[k]["cell"] = cell
	else:
		for i in journal.size():
			if journal[i]["op"] == "move" and int(journal[i]["uid"]) == uid and journal_seg(journal[i]) == seg:
				journal.remove_at(i)
				break
		journal.append({"op": "move", "seg": seg, "uid": uid, "pos": [pos.x, pos.y, pos.z], "rot": rot_k, "cell": cell})
	journal_changed.emit()

func journal_clear() -> void:
	journal.clear()
	journal_delta.clear()
	journal_changed.emit()

## T117: Zellschluessel fuer den Hub: Art (place) + gerundete Gitterzelle (x, z in 0,5 m, y in 0,25 m) + Drehung modulo 2 (nur Waende: rot 0 und 2 teilen
## sich dieselbe Kante). Zwei Module mit gleichem Schluessel passen nicht an dieselbe Stelle; der Hub lehnt den zweiten ab.
static func cell_key(id: StringName, pos: Vector3, rot: int) -> String:
	var kind := str(Recipes.find(id).get("place", &"free"))
	return "%s:%d:%d:%d:%d" % [kind, roundi(pos.x * 2.0), roundi(pos.y * 4.0), roundi(pos.z * 2.0), (rot % 2) if kind == "wall" else 0]

## Bestaetigtes Setzen (`mine`: eigenes, dann werden die Kosten abgezogen). piece: {uid, id, pos: Vector3, rot, by?, open?, wax?, honey?}.
## T408: Vom Hub abgelehntes Offline-Modul bleibt lokal sichtbar (nur hier, nie wieder an den Hub; negative uid). Gibt die uid zurueck, -1 wenn unbekannte id.
func add_local_only(id: StringName, pos: Vector3, rot_k: int, local_uid: int) -> int:
	var r := Recipes.find(id)
	if r.is_empty():
		return -1
	var np := {"uid": local_uid, "seg": seg, "id": id, "pos": pos, "rot": rot_k, "supported": true, "by": "", "local_only": true}
	if Recipes.has_leaf(r):
		np["open"] = false
	revision += 1
	_reg_add(np)
	_spawn_node(np)
	_refresh_support()
	return local_uid

func apply_net_place(piece: Dictionary, mine: bool) -> void:
	var r := Recipes.find(piece["id"])
	if r.is_empty() or not piece_by_uid(piece["uid"]).is_empty():
		return
	if mine:
		for m: StringName in r["cost"]:
			inventory.items[m] = maxi(0, inventory.count(m) - int(r["cost"][m]))
	var np := {"uid": int(piece["uid"]), "seg": seg, "id": StringName(piece["id"]), "pos": piece["pos"], "rot": int(piece["rot"]), "supported": true, "by": str(piece.get("by", ""))}
	if str(piece.get("frame", "")) != "":
		np["frame"] = StringName(piece["frame"])   # T179: Wandart vom Hub
	if Recipes.has_leaf(r):
		np["open"] = bool(piece.get("open", false))
	if r.has("produces"):
		np["wax"] = float(piece.get("wax", 0.0))
		np["honey"] = float(piece.get("honey", 0.0))
	if r.has("burns"):   # T353: Restbrennzeit aus dem Hub-Feld burn_end (Unix-Zeit); der Hub loescht es selbst ("burnt")
		np["burn"] = burn_left_of(piece, r)
		_burn_any = true
	_next_uid = maxi(_next_uid, np["uid"] + 1)
	revision += 1
	_reg_add(np)
	_spawn_node(np)
	_refresh_support()
	_refresh_storage()
	_emit_footprint(np)
	last_place_mine = mine   # T353: der Topf bekommt nur beim eigenen Abstellen den mitgetragenen Inhalt
	piece_placed.emit(np["id"], np["uid"])

## Bestaetigter Abriss; `mine`: Material zurueck (wie remove()). Ohne `mine` kein Erstatten (der Erbauer hat es zurueckbekommen).
func apply_net_remove(uid: int, mine: bool) -> void:
	var gone := piece_by_uid(uid)
	if gone.is_empty():
		return
	if uid == moving_uid:
		cancel_move()   # T141: der getragene Bau wurde von jemandem abgerissen
	var saved_items := inventory.items.duplicate()
	if not _erase(uid):
		return
	if not mine or str(gone.get("by", "")) == "":   # T124: Gemeinschaftsbau (ohne Erbauer) erstattet nichts, sonst lassen sich Altbauten "ernten"
		inventory.items = saved_items
	_refresh_support()
	_refresh_storage()
	_emit_footprint(gone)
	if mine and str(gone.get("by", "")) != "":
		piece_taken.emit(gone)

## T213: Bestaetigung einer EIGENEN Operation in einem anderen Segment (Offline-Journal nach dem Wechsel, Antwort unterwegs beim Gruppenwechsel). Die
## Module jenes Segments sind hier nicht geladen und bleiben unberuehrt; nur der Bestand aendert sich wie bei apply_net_place/apply_net_remove(mine).
func apply_cost_elsewhere(d: Dictionary) -> void:
	var gain := {}
	match str(d.get("op", "")):
		"place", "replace":
			var r := Recipes.find(StringName((d.get("piece", {}) as Dictionary).get("id", "")))
			for m: StringName in r.get("cost", {}):
				gain[m] = int(gain.get(m, 0)) - int(r["cost"][m])
			if str(d["op"]) == "replace" and not d.get("old_community", true):
				var ro := Recipes.find(StringName(str(d.get("old_id", ""))))
				for m: StringName in ro.get("cost", {}):
					gain[m] = int(gain.get(m, 0)) + int(ro["cost"][m])
		"remove":
			if not d.get("community", true):
				var rr := Recipes.find(StringName(str(d.get("id", ""))))
				for m: StringName in rr.get("cost", {}):
					gain[m] = int(gain.get(m, 0)) + int(rr["cost"][m])
	for m: StringName in gain:
		if gain[m] > 0:
			inventory.add(m, gain[m])
		else:
			inventory.items[m] = maxi(0, inventory.count(m) + gain[m])

func apply_net_set(uid: int, changes: Dictionary) -> void:
	for pc in pieces:
		if pc["uid"] == uid:
			if changes.has("open") and Recipes.has_leaf(Recipes.find(pc["id"])):
				pc["open"] = bool(changes["open"])
				_cr_doors += 1   # T223
				door_toggled.emit(uid, pc["open"])
			for k in ["wax", "honey"]:
				if changes.has(k):
					pc[k] = float(changes[k])
			return

const SIT_MSG := "Im Sitzen wird nicht gebaut"

func toggle_build() -> void:
	if player != null and player.get("riding_pony") != null and player.riding_pony >= 0 and not active:
		return   # T132: im Sattel wird nicht gebaut
	if player != null and player.get("sitting_on") != null and int(player.sitting_on) >= 0 and not active:
		message = SIT_MSG   # T203
		notice.emit(SIT_MSG)
		return
	if moving_uid >= 0:
		cancel_move()
	active = not active
	message = ""
	_clear_ghost()

func rotate_piece() -> void:
	rot = (rot + 1) % 4
	rot_manual = true   # T55: R uebersteuert die automatische Dachausrichtung (bis ein anderes Modul gewaehlt wird)

func select(id: StringName) -> void:
	if not Recipes.find(id).is_empty():
		selected = id
		rot_manual = false

## T55: Drehung, mit der `id` bei Zielpunkt `aim` gesetzt wird. Daecher (Schraege auf Flaeche) richten sich selbst aus, wenn sie auf einer
## Wand aufliegen: Traufe (niedrige Kante) zur Wand = nach aussen, First innen. Nach R (`rot_manual`) und ohne Wandauflage gilt `rot`.
func effective_rot(id: StringName, aim: Vector3) -> int:
	var r := Recipes.find(id)
	if rot_manual or r.is_empty() or r["shape"] != &"slope" or r["place"] != &"floor":
		return rot
	var sup := _support_piece(aim)
	if sup.is_empty() or Recipes.find(sup["id"])["place"] != &"wall":
		return rot
	var c: Vector3 = snap(id, aim, rot)["pos"]
	var to_wall := Vector2(sup["pos"].x - c.x, sup["pos"].z - c.z)
	if to_wall.length() < 0.1:
		return rot
	var best := rot
	var best_dot := -2.0
	for k in 4:
		var d := roof_outward_dir(k)
		var dp := d.dot(to_wall.normalized())
		if dp > best_dot + 1e-6:
			best_dot = dp
			best = k
	return best

## Waagerechte Richtung, in die die Dachschraege faellt (Traufe, Aussennormale), bei Drehung k. Das Prisma steigt zur lokalen +x-Kante.
static func roof_outward_dir(k: int) -> Vector2:
	var v := Basis(Vector3.UP, k * PI * 0.5) * Vector3(-1, 0, 0)
	return Vector2(snappedf(v.x, 0.001), snappedf(v.z, 0.001))

## Linksklick: setzt das gewählte Modul an `aim` (nur im Baumodus). Gibt die uid oder -1.
func primary_click(aim: Vector3) -> int:
	if not active:
		return -1
	if player != null and player.get("sitting_on") != null and int(player.sitting_on) >= 0:
		message = SIT_MSG   # T203
		return -1
	if moving_uid >= 0:
		return confirm_move(aim)
	return place(selected, aim, effective_rot(selected, aim))

## Rechtsklick: entfernt das Modul mit der uid (nur im Baumodus).
func secondary_click(uid: int) -> bool:
	if not active:
		return false
	return remove(uid)

## T179: Tuer-Rahmen und Tuerblatt nehmen die Wandart an, in die sie gesetzt wurden (Feld "frame": stonewall, timberwall; leer = Holz wie bisher).
## Das Tuerblatt erbt die Art vom Rahmen, den es ersetzt. Nur die Rahmenboxen aendern sich (Farbe, Material, beim Fachwerk das Gefuege); der Fluegel
## (`leaf`) und die Kollision (Rezept-Boxen) bleiben in allen Faellen gleich.
const FRAMED := [&"door", &"doorleaf", &"archwindow", &"window"]   ## T194: das einfache Fenster nimmt die Wandart ebenfalls an
const FRAME_WALLS := [&"stonewall", &"timberwall", &"towerwall"]
const STONE_WALLS := [&"stonewall", &"towerwall", &"archwindow"]   ## T180: tragen Zinnen

static func frame_kind_from(old: Dictionary) -> StringName:
	if old.is_empty():
		return &""
	if FRAME_WALLS.has(old["id"]):
		return old["id"]
	if FRAMED.has(old["id"]):
		return StringName(old.get("frame", &""))
	return &""

## Rezept zum Zeichnen eines Rahmens in der Art `frame` (Kopie; das Rezept selbst bleibt).
static func framed_recipe(r: Dictionary, frame: StringName) -> Dictionary:
	var out := r.duplicate(true)
	if r["id"] == &"archwindow":   # T180: in der Turmwand reicht das Fenster bis zu deren Oberkante (5 m), Turmstein
		if frame == &"towerwall":
			var tw: Dictionary = Recipes.find(&"towerwall")
			out["color"] = tw["color"]
			(out["boxes"] as Array).append({"c": Vector3(0, 4.0, 0), "s": Vector3(4.0, 2.0, 0.5)})
		return out
	if r["id"] == &"window":   # T194: Rahmen in der Art der Wand; die Scheibe (glass) behaelt ihr eigenes Material, Masse und Lage; Boxen = Kollision unveraendert
		match frame:
			&"stonewall":
				out["color"] = Recipes.find(&"stonewall")["color"]
				out["material"] = PieceMaterial.STONE
			&"towerwall":
				out["color"] = Recipes.find(&"towerwall")["color"]
				out["material"] = PieceMaterial.STONE
				(out["boxes"] as Array).append({"c": Vector3(0, 4.0, 0), "s": Vector3(4.0, 2.0, 0.25)})   # Turmwand ist 5 m hoch: Stein ueber dem Fenster
			&"timberwall":
				var tw: Dictionary = Recipes.find(&"timberwall")
				var plaster: Color = tw["boxes"][0]["color"]
				out["color"] = tw["color"]   # Pfosten als dunkle Balken
				for b: Dictionary in out["boxes"]:
					if not b.get("glass", false) and b["s"].x > 1.0:
						b["color"] = plaster   # Bruestung und Sturz im hellen Gefach
		return out
	out["leaf_material"] = PieceMaterial.kind_of(r)   # der Fluegel bleibt in Farbe und Material wie im Holzrahmen
	if frame == &"stonewall":
		out["color"] = Recipes.find(&"stonewall")["color"]
		out["material"] = PieceMaterial.STONE
	elif frame == &"timberwall":
		var tw: Dictionary = Recipes.find(&"timberwall")
		var plaster: Color = tw["boxes"][0]["color"]
		out["color"] = tw["color"]   # Balken dunkel, Gefach hell wie in der Fachwerkwand
		out["boxes"] = [
			{"c": Vector3(-1.75, 1.45, 0), "s": Vector3(0.3, 2.7, 0.16), "color": plaster},
			{"c": Vector3(-1.9, 1.5, 0), "s": Vector3(0.2, 3.0, 0.28)},
			{"c": Vector3(-1.55, 1.5, 0), "s": Vector3(0.1, 3.0, 0.28)},
			{"c": Vector3(1.75, 1.45, 0), "s": Vector3(0.3, 2.7, 0.16), "color": plaster},
			{"c": Vector3(1.9, 1.5, 0), "s": Vector3(0.2, 3.0, 0.28)},
			{"c": Vector3(1.55, 1.5, 0), "s": Vector3(0.1, 3.0, 0.28)},
			{"c": Vector3(0, 2.5, 0), "s": Vector3(3.0, 0.8, 0.16), "color": plaster},
			{"c": Vector3(0, 2.9, 0), "s": Vector3(4.0, 0.2, 0.28)},
			{"c": Vector3(0, 2.05, 0), "s": Vector3(3.0, 0.1, 0.28)},
		]
	return out

## T202: Kamin durch Decke und Dach. Schacht (letzte Steinbox) und Rauchmuendung reichen bis `flue` (lokal, m ueber dem Fuss), wenn ueber dem Kamin
## Decke/Dach liegen: FLUE_ABOVE ueber der hoechsten Flaeche ueber dem Schacht (Dachfirst zaehlt). Ohne Abdeckung bleibt er wie bisher (3,4 m).
const FLUE_ID := &"fireplace"
const FLUE_BASE := 2.4          ## Unterkante des Schachts (lokal)
const FLUE_TOP := 3.4           ## Oberkante ohne Abdeckung
const FLUE_ABOVE := 0.9         ## Muendung ueber der hoechsten Flaeche (0,6 .. 1,2 m verlangt)
const FLUE_SHAFT := Vector3(0, 0, -0.35)   ## Schachtmitte (lokal, xz)
static var flue_through := true   ## false: Verhalten vor T202 (Decke/Dach ueber dem Kamin = "Platz belegt"), nur fuer den Vorher-Vergleich

static func flue_recipe(r: Dictionary, flue: float) -> Dictionary:
	var out := r.duplicate(true)
	for b: Dictionary in out["boxes"]:
		if is_equal_approx(float(b["c"].z), FLUE_SHAFT.z) and float(b["c"].y) - float(b["s"].y) * 0.5 >= FLUE_BASE - 0.01 and not b.get("emit", false):
			b["c"] = Vector3(b["c"].x, (FLUE_BASE + flue) * 0.5, b["c"].z)
			b["s"] = Vector3(b["s"].x, flue - FLUE_BASE, b["s"].z)
	out["smoke"] = {"c": Vector3(0, flue + 0.05, FLUE_SHAFT.z)}
	return out

## Hoechste Oberkante von Decke/Boden/Dach (place floor oder seals, Schraegen interpoliert) ueber der Grundflaeche xz-Rechteck [lo, hi] oberhalb von `above`; -INF = keine.
func cover_top_over(lo: Vector2, hi: Vector2, above: float, skip_uid: int = -1) -> float:
	var best := -INF
	for p in pieces:
		if int(p["uid"]) == skip_uid:
			continue
		var pr := recipe_of(p)
		if pr["place"] != &"floor" and not pr.get("seals", false) and not pr.get("ridge", false):
			continue
		var wbs := _world_boxes(pr, p["pos"], p["rot"])
		var inv := Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse()
		for k in pr["boxes"].size():
			var wb: Array = wbs[k]
			if wb[1].y <= above or wb[0].x > hi.x or wb[1].x < lo.x or wb[0].z > hi.y or wb[1].z < lo.y:
				continue
			var top: float = wb[1].y
			if pr["shape"] == &"slope":   # Schraege: Hoehe an der hoechsten Ecke der Schachtflaeche
				var b: Dictionary = pr["boxes"][k]
				top = -INF
				for cx in [maxf(lo.x, wb[0].x), minf(hi.x, wb[1].x)]:
					for cz in [maxf(lo.y, wb[0].z), minf(hi.y, wb[1].z)]:
						var q: Vector3 = inv * (Vector3(cx, 0.0, cz) - Vector3(p["pos"].x, 0.0, p["pos"].z))
						var u := clampf((q.x - b["c"].x) / b["s"].x + 0.5, 0.0, 1.0)
						top = maxf(top, wb[0].y + u * (wb[1].y - wb[0].y))
			best = maxf(best, top)
	for g in roof_groups():   # T427: der Schacht muss auch ueber das hoehere Walmdach
		var e := RoofGroups.eaves(g)
		for cx: float in [maxf(lo.x, e.position.x), minf(hi.x, e.end.x)]:
			for cz: float in [maxf(lo.y, e.position.y), minf(hi.y, e.end.y)]:
				var h := RoofGroups.height(g, cx, cz)
				if h > above:
					best = maxf(best, h)
	return best

## Schachthoehe (lokal) des Kamins `p` aus den Flaechen darueber.
func flue_of(p: Dictionary) -> float:
	if not flue_through:
		return FLUE_TOP
	var r := Recipes.find(p["id"])
	var shaft: Dictionary = {}
	for b: Dictionary in r["boxes"]:
		if is_equal_approx(float(b["c"].z), FLUE_SHAFT.z) and float(b["c"].y) - float(b["s"].y) * 0.5 >= FLUE_BASE - 0.01:
			shaft = b
	var basis := Basis(Vector3.UP, int(p["rot"]) * PI * 0.5)
	var c: Vector3 = p["pos"] + basis * (shaft.get("c", FLUE_SHAFT) as Vector3)
	var s: Vector3 = shaft.get("s", Vector3(0.7, 1.0, 0.5))
	if int(p["rot"]) % 2 != 0:
		s = Vector3(s.z, s.y, s.x)
	var top := cover_top_over(Vector2(c.x - s.x * 0.5, c.z - s.z * 0.5), Vector2(c.x + s.x * 0.5, c.z + s.z * 0.5), p["pos"].y + 1.0, int(p["uid"]))
	if top == -INF:
		return FLUE_TOP
	return maxf(FLUE_TOP, top - float(p["pos"].y) + FLUE_ABOVE)

## T202: Schachthoehen aller Kamine nachfuehren (nach jedem Setzen/Entfernen); geaenderte neu zeichnen. Gibt die Zahl der geaenderten.
func _refresh_flues() -> int:
	var n := 0
	for p in pieces:
		if p["id"] != FLUE_ID:
			continue
		var f := snappedf(flue_of(p), 0.01)
		if not is_equal_approx(float(p.get("flue", FLUE_TOP)), f):
			if is_equal_approx(f, FLUE_TOP):
				p.erase("flue")
			else:
				p["flue"] = f
			if _nodes.has(p["uid"]):
				_nodes[p["uid"]].queue_free()
				_nodes.erase(p["uid"])
				_spawn_node(p)
			n += 1
	return n

## Zeichen-Rezept eines gesetzten Moduls (T179: Rahmen in der Art seiner Wand).
func recipe_of(p: Dictionary) -> Dictionary:
	var r := Recipes.find(p["id"])
	if p.has("flue") and p["id"] == FLUE_ID:   # T202
		return flue_recipe(r, float(p["flue"]))
	if FRAMED.has(p["id"]) and FRAME_WALLS.has(StringName(p.get("frame", &""))):
		return framed_recipe(r, StringName(p["frame"]))
	if r.has("rungs"):   # T502
		return _rungs_recipe(p, r)
	return r

func place(id: StringName, aim: Vector3, rotation: int) -> int:
	id = resolve_variant(id, aim)
	var plan := _plan(id, aim, rotation)
	message = plan["message"]
	if not plan["ok"]:
		return -1
	var r := Recipes.find(id)
	if net_active and not r.get("vehicle", false) and net_place.is_valid():
		var req: Variant = net_place.call(id, plan["pos"], plan["rot"], plan["replace_uid"])
		if typeof(req) == TYPE_INT:
			reserve(int(req), r["cost"])   # T124: bis zur Antwort des Hubs ist dieses Material vergeben
		# T110: der Hub entscheidet; gesetzt wird bei seiner Bestaetigung
		message = ""
		return 0
	var rid: int = plan["replace_uid"]
	var inv_before := inventory.items.duplicate()
	var frame := frame_kind_from(piece_by_uid(rid)) if rid >= 0 else &""   # T179: Wandart des ersetzten Moduls
	if rid >= 0:
		# Ersetzen: das alte Modul wird voll erstattet (Wand -> Tür), dann die neuen Kosten bezahlt.
		_erase(rid)
	for m: StringName in r["cost"]:
		inventory.items[m] = inventory.count(m) - r["cost"][m]
	if r.has("carry_item"):
		message = ""
		if plan.has("yaw"):   # T226: sichtbar vor den Spieler legen, NICHT zusaetzlich ins Gepaeck
			carry_built.emit(id, plan["pos"], float(plan["yaw"]))
			return 0
		inventory.items[r["carry_item"]] = 1   # T140 (ohne Welt): ins Gepaeck
		return 0
	if r.get("vehicle", false):
		var vuid := _next_uid   # T74: Boot: uid aus demselben Zaehler, aber kein Modul
		_next_uid += 1
		message = ""
		vehicle_placed.emit(id, vuid, plan["pos"], plan["rot"])
		return vuid
	var piece := {"uid": _next_uid, "seg": seg, "id": id, "pos": plan["pos"], "rot": plan["rot"], "supported": true}
	if FRAMED.has(id) and frame != &"":
		piece["frame"] = frame
	if Recipes.has_leaf(r):
		piece["open"] = false
	if r.has("produces"):
		piece["wax"] = 0.0
	if r.has("burns"):
		piece["burn"] = float(r["burns"])   # T353: Lagerfeuer brennt ab jetzt
		_burn_any = true
	_next_uid += 1
	revision += 1
	_reg_add(piece)
	_spawn_node(piece)
	_refresh_support()
	_refresh_storage()
	message = ""
	if journaling:
		_journal_place(piece, rid, inv_before)
	_emit_footprint(piece)
	last_place_mine = true
	piece_placed.emit(id, piece["uid"])
	return piece["uid"]

## T121: Offline gesetztes Modul vermerken (rid = ersetztes Modul oder -1).
func _journal_place(piece: Dictionary, rid: int, inv_before: Dictionary) -> void:
	_journal_add_delta(inv_before)
	var e := {"op": "place", "seg": seg, "local_uid": int(piece["uid"]), "id": str(piece["id"]), "pos": [piece["pos"].x, piece["pos"].y, piece["pos"].z],
		"rot": int(piece["rot"]), "cell": cell_key(piece["id"], piece["pos"], int(piece["rot"]))}
	if rid >= 0:
		var k := _journal_entry_of(rid, seg)
		if k >= 0:
			if journal[k]["op"] == "replace":   # ersetztes Modul war selbst ein Ersatz: das Original bleibt das Ziel
				e["op"] = "replace"
				e["rep"] = journal[k]["rep"]
			journal.remove_at(k)
		else:
			e["op"] = "replace"
			e["rep"] = rid
	journal.append(e)
	journal_changed.emit()

## T56: Setzart. Rezepte mit `wall_variant` (Fackel) werden zur Variante, wenn der Zielpunkt an einer Wandflaeche liegt.
func resolve_variant(id: StringName, aim: Vector3) -> StringName:
	var r := Recipes.find(id)
	if r.has("wall_variant") and not _wall_mount(aim).is_empty():
		return r["wall_variant"]
	return id

const MOUNT_REACH := 0.4     ## Zielpunkt hoechstens so weit vor der Wandflaeche
const MOUNT_MIN_H := 1.5     ## Wandfackel haengt mindestens so hoch ueber dem Wandfuss ...
const MOUNT_MAX_H := 2.5     ## ... und hoechstens so hoch

## Wandflaeche vor dem Zielpunkt: {pos, rot, wall_uid} der Halterung (auf der Flaeche, 0,5-m-Raster laengs der Wand, Hoehe 1,5 bis 2,5 m
## ueber dem Wandfuss, lokal +z von der Wand weg) oder leer. Tuerblaetter zaehlen nicht als Wand.
func _wall_mount(aim: Vector3) -> Dictionary:
	var best := {}
	var best_d := 1e9
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if pr["place"] != &"wall" or pr["shape"] != &"box" or Recipes.has_leaf(pr) or pr.has("replaces"):
			continue
		var basis := Basis(Vector3.UP, p["rot"] * PI * 0.5)
		var q: Vector3 = basis.inverse() * (aim - p["pos"])
		for b: Dictionary in pr["boxes"]:
			if b["s"].z > 0.6 or b["s"].x < 2.0:
				continue   # nur breite, flache Wandkoerper (nicht Pfosten, Balken)
			var lz: float = q.z - b["c"].z
			var dz: float = absf(lz) - b["s"].z * 0.5
			if dz < -0.05 or dz > MOUNT_REACH:
				continue
			if absf(q.x - b["c"].x) > b["s"].x * 0.5 - 0.2 or q.y < b["c"].y - b["s"].y * 0.5 or q.y > b["c"].y + b["s"].y * 0.5:
				continue
			if dz < best_d:
				best_d = dz
				var side := signf(lz) if lz != 0.0 else 1.0
				var lx := snappedf(q.x, FREE_GRID)
				var ly := clampf(q.y, MOUNT_MIN_H, MOUNT_MAX_H)
				var face := Vector3(lx, ly, b["c"].z + side * b["s"].z * 0.5)
				var out := basis * Vector3(0, 0, side)
				var k := 0
				var kd := -2.0
				for i in 4:
					var dd := (Basis(Vector3.UP, i * PI * 0.5) * Vector3(0, 0, 1)).dot(out)
					if dd > kd:
						kd = dd
						k = i
				best = {"pos": p["pos"] + basis * Vector3(face.x, snappedf(ly, GRID_Y), face.z), "rot": k, "wall_uid": p["uid"]}
	return best

## Liegt hinter dem Modul an `pos` (Drehung `rot`) eine Wandflaeche? Stuetze der Wandfackel.
func _wall_behind(pos: Vector3, rot_k: int) -> bool:
	var back := Basis(Vector3.UP, rot_k * PI * 0.5) * Vector3(0, 0, -0.03)
	return not _wall_mount(pos + back).is_empty()

## Prüft ein Setzen, ohne etwas zu ändern: {ok, message, pos, rot, replace_uid}.
## Rezepte mit `replaces` (Tür) gehen nur auf ein vorhandenes Modul dieser Art und tauschen es aus.
func _plan(id: StringName, aim: Vector3, rotation: int) -> Dictionary:
	var r := Recipes.find(id)
	var plan := {"ok": false, "message": "", "pos": Vector3.ZERO, "rot": 0, "replace_uid": -1}
	if r.is_empty():
		return plan
	# T35: Freischaltung (Unlocks.check); Bezugspunkt = Spieler, ohne Spieler (API/Tests) der Zielpunkt
	var lock := Unlocks.check(r, unlock_ctx(aim))
	if not lock["ok"]:
		plan["message"] = lock["reason"]
		return plan
	if r.has("carry_item"):
		# T140: Gepaeckstueck (Flugdrachen): kein Platz, kein Wasser; nur eines zugleich
		if inventory.count(r["carry_item"]) > 0:
			plan["message"] = "Du hast schon einen %s" % r["name"]
			return plan
		var miss_c := missing_for(r, {})
		if not miss_c.is_empty():
			plan["message"] = "Fehlt: " + CraftHints.text(miss_c, inventory)
			return plan
		plan["pos"] = aim
		if r["carry_item"] == Glider.ITEM and carry_spot.is_valid():   # T226 (T456: nur der Drachen; der Schlitten kommt ins Gepaeck): liegt sichtbar vor dem Spieler; nur einer (auch kein liegender in der Naehe)
			var cs: Dictionary = carry_spot.call()
			if cs.has("msg"):
				plan["message"] = cs["msg"]
				return plan
			plan["pos"] = cs["pos"]
			plan["yaw"] = cs["yaw"]
		plan["ok"] = true
		return plan
	if r.get("on_fire", false):
		# T372: der Topf geht nur auf ein brennendes Feuer in Reichweite des Zielpunkts
		var seat := fire_seat(r, aim)
		if seat.has("msg"):
			plan["message"] = seat["msg"]
			return plan
		plan["pos"] = seat["pos"]
		plan["rot"] = seat["rot"]
		var miss_p := missing_for(r, {})
		if not miss_p.is_empty():
			plan["message"] = "Fehlt: " + CraftHints.text(miss_p, inventory)
			return plan
		plan["ok"] = true
		return plan
	if r.get("vehicle", false):
		# T74: Boot: Wasserpunkt nahe dem Zielpunkt, kein Platz-/Raster-Test
		var bs := boat_spot(aim)
		if bs.is_empty():
			plan["message"] = "%s braucht Wasser am Ufer (bis %d m)" % [r["name"], int(Boats.SHORE_SPOT_R)]
			return plan
		plan["pos"] = bs["pos"]
		plan["rot"] = rotation
		var miss_b := missing_for(r, {})
		if not miss_b.is_empty():
			plan["message"] = "Fehlt: " + CraftHints.text(miss_b, inventory)
			return plan
		plan["ok"] = true
		return plan
	var s := snap(id, aim, rotation)
	if not r.get("bridge", false) and not r.get("jetty", false) and in_river(r, s["pos"], int(s["rot"])):   # T380: kein Bauen im Flussbett (Bruecke und Steg schon)
		plan["message"] = "Im Flussbett kann man nicht bauen"
		plan["pos"] = s["pos"]
		plan["rot"] = s["rot"]
		return plan
	var refund := {}
	var must_replace: Array = r.get("replaces", [])
	if not must_replace.is_empty():
		var old := _find_replaceable(r, aim)
		if old.is_empty():
			plan["message"] = "%s braucht %s an der Stelle" % [r["name"], r.get("needs", "eine Wand")]
			return plan
		plan["replace_uid"] = old["uid"]
		s = {"pos": old["pos"], "rot": old["rot"]}
		refund = Recipes.find(old["id"])["cost"]
	var optional: Array = r.get("replaces_optional", [])   # T458: auf ein Zaunstueck gezielt wird es ersetzt, sonst frei gesetzt
	if not optional.is_empty():
		var seg_old := _find_replaceable(r, aim, optional, 0.2)
		if not seg_old.is_empty():
			plan["replace_uid"] = seg_old["uid"]
			s = {"pos": seg_old["pos"], "rot": seg_old["rot"]}
			refund = Recipes.find(seg_old["id"])["cost"]
	plan["pos"] = s["pos"]
	plan["rot"] = s["rot"]
	if r.has("site"):   # T383: Feld nicht am Steilhang, Muehle nur auf Huegel bzw. am Fluss
		var bad := Farm.site_problem(r["site"], s["pos"], terrain)
		if bad != "":
			plan["message"] = bad
			return plan
		if r["site"] == &"field" and terrain != null:
			s["pos"] = Vector3(s["pos"].x, maxf(s["pos"].y, Farm.field_height(s["pos"], terrain)), s["pos"].z)
			plan["pos"] = s["pos"]
	if s.get("no_wall", false):
		plan["message"] = "%s braucht eine Wand" % r["name"]
		return plan
	if s.get("no_banks", false):
		plan["message"] = "Bruecke: an beiden Enden festes Ufer noetig\n(max. 0,6 m Hoehenunterschied)"   # T190
		return plan
	if s.get("no_shore", false):
		plan["message"] = "Holzsteg: ein Ende ans Ufer, eines uebers Wasser"   # T190
		return plan
	if s.get("no_ridge", false):
		plan["message"] = "Der Grat braucht einen Dachfirst"   # T180
		return plan
	if r.get("needs_stone_below", false):
		var under := piece_by_uid(int(s.get("wall_uid", -1)))
		if under.is_empty() or not STONE_WALLS.has(under["id"]):
			plan["message"] = "Zinnen brauchen eine Steinwand darunter"   # T180
			return plan
	if r.get("needs", &"") == &"wall_below" and not _wall_below(r, s["pos"], s["rot"]):
		plan["message"] = "%s braucht Waende darunter" % r["name"]   # T106 Statik
		return plan
	if _rests_on_floating_only(r, s["pos"], s["rot"]):
		plan["message"] = "Darunter fehlt die Stuetze (Decke ohne Waende)"   # T144 Statik: nicht auf eine nicht tragende Platte bauen
		return plan
	if int(plan["replace_uid"]) != -1 and piece_by_uid(int(plan["replace_uid"])).get("local_only", false):   # T513
		plan["replace_uid"] = -1
		plan["message"] = LOCAL_FIRST
		return plan
	if _occupied(r, s["pos"], s["rot"], plan["replace_uid"]):
		plan["message"] = "Platz belegt"
		return plan
	var missing := missing_for(r, refund)
	if not missing.is_empty():
		plan["message"] = "Fehlt: " + CraftHints.text(missing, inventory)
		return plan
	plan["ok"] = true
	return plan

## T372: Platz auf dem naechsten freien brennenden Feuer hoechstens Cooking.REACH um `aim`: {pos, rot} oder {msg}.
func fire_seat(r: Dictionary, aim: Vector3) -> Dictionary:
	var fires := []
	for p: Dictionary in pieces:
		if not (StringName(p["id"]) in Cooking.FIRE_IDS):
			continue
		var q: Vector3 = p["pos"]
		var d := Vector2(q.x - aim.x, q.z - aim.z).length()
		if d <= Cooking.REACH and absf(q.y - aim.y) < 3.0 and Cooking.is_burning(p, self, weather):
			fires.append([d, p])
	if fires.is_empty():
		return {"msg": "Der Topf braucht ein Feuer"}
	fires.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in fires:
		var f: Dictionary = e[1]
		var seat: Vector3 = Recipes.find(f["id"])["pot_seat"]
		var pos: Vector3 = (f["pos"] as Vector3) + seat.rotated(Vector3.UP, int(f["rot"]) * PI * 0.5)
		if not _occupied(r, pos, int(f["rot"])):
			return {"pos": pos, "rot": int(f["rot"])}
	return {"msg": "Auf dem Feuer ist kein Platz fuer den Topf"}

## T429: das Rad einer Muehle (null: kein Rad).
func rotor_of(uid: int) -> MillRotor:
	return (_nodes[uid] as Node3D).get_node_or_null(MillRotor.NODE) as MillRotor if _nodes.has(uid) else null

## T373: sichtbarer Topf zum Modul `uid` (oder null).
func pot_view(uid: int) -> PotView:
	return (_nodes[uid] as Node3D).get_node_or_null("PotView") as PotView if _nodes.has(uid) else null

## T106: Steht unter der Platte (Rezept r an pos/rot) mindestens eine Wand, deren Oberkante an der Plattenunterseite liegt (+-0,1 m) und deren Grundflaeche die Platte beruehrt?
func _wall_below(r: Dictionary, pos: Vector3, rot_k: int) -> bool:
	var probe := {"pos": pos, "rot": rot_k, "uid": -1}
	for o in pieces:
		var orr := Recipes.find(o["id"])
		if orr["place"] != &"wall":
			continue
		if absf(o["pos"].y + Recipes.height(orr) - pos.y) > 0.1:
			continue
		if _footprints_touch(r, probe, orr, o):
			return true
	return false

## Kontext fuer Unlocks.check: Bezugspunkt (Spieler, sonst `aim`) und alle gesetzten Module.
func unlock_ctx(aim: Vector3 = Vector3.ZERO) -> Dictionary:
	var ppos := aim
	if player != null:
		ppos = player.global_position if player.is_inside_tree() else player.position
	return {"pos": ppos, "pieces": pieces, "funde": funde, "wissen": knowledge.level() if knowledge != null else 0, "materials": inventory.known() if inventory != null else {}}

## Vorhandenes Modul, das `r` ersetzen soll (Art aus `replaces`), unter dem Zielpunkt.
func _find_replaceable(r: Dictionary, aim: Vector3, ids: Array = r.get("replaces", []), margin := 0.4) -> Dictionary:
	var best := {}
	var best_d := 1e9
	for p in pieces:
		if not ids.has(p["id"]) or p["id"] == r["id"]:
			continue
		var pr := Recipes.find(p["id"])
		if aim.y < p["pos"].y - 0.3 or aim.y > p["pos"].y + Recipes.height(pr) + 0.3:
			continue
		if not _inside_footprint(pr, p, aim, margin):
			continue
		var d := Vector2(aim.x - p["pos"].x, aim.z - p["pos"].z).length()
		if d < best_d:
			best = p
			best_d = d
	return best

# ---------------------------------------------------------------- Verschieben (T141)

var moving_uid := -1          ## getragenes Modul (-1 = keins)
var _old_ghost: Node3D        ## Umriss am alten Platz, solange getragen wird

## F im Baumodus: das Modul aufnehmen. Es bleibt in den Daten (alter Platz, gleiche uid) und folgt nur als Geist; erst der Klick aendert etwas.
func begin_move(uid: int) -> bool:
	var p := piece_by_uid(uid)
	if p.is_empty():
		return false
	var r := Recipes.find(p["id"])
	if r.get("vehicle", false):
		message = "Fahrzeuge lassen sich nicht verschieben"
		return false
	if r.get("carried", false):
		message = "Den Topf nimmst Du mit Shift+E auf"
		return false
	if p.get("local_only", false):
		message = LOCAL_FIRST
		return false
	var owner := str(p.get("by", ""))
	if owner != "" and my_by != "" and owner != my_by:
		message = "Fremdes Modul von %s - nur der Erbauer darf es verschieben" % owner.get_slice("#", 0)
		return false
	moving_uid = uid
	rot = int(p["rot"])
	rot_manual = true
	_clear_ghost()
	if _nodes.has(uid):
		(_nodes[uid] as Node3D).visible = false
	_old_ghost = _make_node(r, Color(0.95, 0.85, 0.25), 0.28)
	_old_ghost.position = p["pos"]
	_old_ghost.rotation.y = int(p["rot"]) * PI * 0.5
	add_child(_old_ghost)
	message = "Verschieben: Klick setzt, R dreht, Esc bricht ab"
	return true

## Esc, Baumodus beenden, Verbindungsabbruch: das Modul steht wieder (unveraendert) am alten Platz.
func cancel_move() -> void:
	if moving_uid < 0:
		return
	if _nodes.has(moving_uid):
		(_nodes[moving_uid] as Node3D).visible = true
	if _old_ghost != null:
		_old_ghost.queue_free()
		_old_ghost = null
	moving_uid = -1
	_clear_ghost()
	message = ""

## Pruefung fuer das Absetzen: {ok, message, pos, rot}. Statik danach: die Decke darueber darf ihre Wand nicht verlieren.
func _move_plan(aim: Vector3, rotation: int) -> Dictionary:
	var p := piece_by_uid(moving_uid)
	var r := Recipes.find(p["id"])
	var s := snap(p["id"], aim, rotation)
	var plan := {"ok": false, "message": "", "pos": s["pos"], "rot": s["rot"], "replace_uid": -1, "move": true}
	if s.get("no_wall", false):
		plan["message"] = "%s braucht eine Wand" % r["name"]
		return plan
	if r.get("needs", &"") == &"wall_below" and not _wall_below(r, s["pos"], s["rot"]):
		plan["message"] = "%s braucht Waende darunter" % r["name"]
		return plan
	if _occupied(r, s["pos"], s["rot"], moving_uid):
		plan["message"] = "Platz belegt"
		return plan
	var lost := _ceilings_losing_wall(moving_uid, s["pos"], s["rot"])
	if lost > 0:
		plan["message"] = "Die Decke darueber verliert ihre Wand"
		return plan
	plan["ok"] = true
	return plan

## Zahl der Decken, die DURCH das Verschieben von `uid` nach (pos, rot) ihre Wand verlieren (schon vorher schwebende zaehlen nicht).
func _ceilings_losing_wall(uid: int, pos: Vector3, rot_k: int) -> int:
	var mv := piece_by_uid(uid)
	var before := {}
	for q in pieces:
		var qr := Recipes.find(q["id"])
		if q["uid"] != uid and qr.get("needs", &"") == &"wall_below" and not _wall_below(qr, q["pos"], q["rot"]):
			before[q["uid"]] = true
	var old_pos: Vector3 = mv["pos"]
	var old_rot: int = mv["rot"]
	mv["pos"] = pos
	mv["rot"] = rot_k
	var n := 0
	for q in pieces:
		var qr2 := Recipes.find(q["id"])
		if q["uid"] != uid and qr2.get("needs", &"") == &"wall_below" and not before.has(q["uid"]) and not _wall_below(qr2, q["pos"], q["rot"]):
			n += 1
	mv["pos"] = old_pos
	mv["rot"] = old_rot
	return n

## Klick: Modul absetzen. Mit Hub EINE Anfrage (op=move), gesetzt wird bei der Bestaetigung; ohne Hub lokal (und im Journal). Gibt die uid oder -1.
func confirm_move(aim: Vector3) -> int:
	var plan := _move_plan(aim, rot)
	message = plan["message"]
	if not plan["ok"]:
		return -1
	var uid := moving_uid
	if net_active and net_move.is_valid():
		net_move.call(uid, plan["pos"], plan["rot"])
		cancel_move()
		message = ""
		return uid
	cancel_move()
	_apply_move(uid, plan["pos"], plan["rot"])
	if journaling:
		_journal_move(uid, plan["pos"], plan["rot"])
	message = ""
	return uid

## Bestaetigtes Verschieben (vom Hub): dieselbe uid, Zustand bleibt, kein Material.
func apply_net_move(piece: Dictionary) -> void:
	var uid := int(piece["uid"])
	if piece_by_uid(uid).is_empty():
		return
	if uid == moving_uid:
		cancel_move()
	_apply_move(uid, piece["pos"], int(piece["rot"]))

func _apply_move(uid: int, pos: Vector3, rot_k: int) -> void:
	var p := piece_by_uid(uid)
	if p.is_empty():
		return
	var old := p.duplicate()
	_reg_move(p, pos)
	p["rot"] = rot_k
	revision += 1
	if _nodes.has(uid):
		_nodes[uid].queue_free()
		_nodes.erase(uid)
	_leaves.erase(uid)
	_spawn_node(p)
	_refresh_support()
	_refresh_storage()
	_refresh_seams_near(old["pos"])   # T388
	_emit_footprint(old)
	_emit_footprint(p)
	piece_moved.emit(uid)

## Entfernen gibt das Material voll zurück.
func remove(uid: int) -> bool:
	var own := piece_by_uid(uid)
	if own.get("local_only", false):   # T513: der Hub kennt es nicht: hier entfernen, nichts nachziehen, kein Material (nur der eigene Inhalt)
		_erase(uid)
		_refresh_support()
		_refresh_storage()
		_emit_footprint(own)
		piece_taken.emit(own)
		local_removed.emit(uid)
		return true
	if net_active and net_remove.is_valid():
		var pc := piece_by_uid(uid)
		if pc.is_empty():
			return false
		net_remove.call(uid)   # T110: der Hub prueft den Erbauer und bestaetigt an alle
		return true
	var gone := piece_by_uid(uid)
	var inv_before := inventory.items.duplicate()
	if not _erase(uid):
		return false
	if journaling:
		_journal_remove(uid, inv_before)
	_refresh_support()
	_refresh_storage()
	_emit_footprint(gone)
	piece_taken.emit(gone)
	return true

## T121: Offline abgerissen: ein offline gesetztes Modul hebt seinen Eintrag auf, ein Hub-Modul wird zum remove-Eintrag.
func _journal_remove(uid: int, inv_before: Dictionary) -> void:
	_journal_add_delta(inv_before)
	var k := _journal_entry_of(uid, seg)
	if k >= 0:
		var e := journal[k]
		journal.remove_at(k)
		if e["op"] == "replace":   # das Original, das der Ersatz verdraengt hatte, soll weg
			journal.append({"op": "remove", "seg": seg, "uid": int(e["rep"])})
	else:
		journal.append({"op": "remove", "seg": seg, "uid": uid})
	journal_changed.emit()

## Grundflaechen (xz) aller Boeden, um `margin` vergroessert. Gras und Blumen wachsen dort nicht (T43).
func floor_rects(margin: float = FOOTPRINT_MARGIN) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p in pieces:
		out.append_array(_piece_rects(p, margin))
	return out

## T66: Grundflaeche (xz) und Oberkante (y) aller begehbaren Boeden: [{rect, top}]. Das Gelaende wird darueber ausgeblendet.
func floor_clips() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in pieces:
		var r := Recipes.find(p["id"])
		if r.is_empty() or not Recipes.is_floor(r) or r.get("elevated", false):   # T106: Decken schneiden kein Gelaende aus
			continue
		for b in _world_boxes(r, p["pos"], p["rot"]):
			out.append({"rect": Rect2(b[0].x, b[0].z, b[1].x - b[0].x, b[1].z - b[0].z), "top": b[1].y})
	return out

const CUT_CELL := 8.0
var _cut_cells := {}   ## T538: Zelle -> [[Rechteck, Oberkante]] der Platten, die Gelaende ausschneiden; neu bei jeder Aenderung der Modulmenge
var _cut_rev := -1
var _cut_n := -1

func _index_cuts() -> void:
	_cut_rev = revision
	_cut_n = pieces.size()
	_cut_cells.clear()
	for p in pieces:
		var r := Recipes.find(p["id"])
		if r.is_empty() or not Recipes.is_floor(r) or r.get("elevated", false):
			continue
		for b in _world_boxes(r, p["pos"], p["rot"]):
			var e := [Rect2(b[0].x, b[0].z, b[1].x - b[0].x, b[1].z - b[0].z), b[1].y]
			for i in range(floori(b[0].x / CUT_CELL), floori(b[1].x / CUT_CELL) + 1):
				for j in range(floori(b[0].z / CUT_CELL), floori(b[1].z / CUT_CELL) + 1):
					var c := Vector2i(i, j)
					if not _cut_cells.has(c):
						_cut_cells[c] = []
					_cut_cells[c].append(e)

## T538: Oberkante der Platte, die bei (x, z) das Gelaende ausschneidet (bei mehreren die tiefste, wie im Shader T66); INF = keine.
func cut_top(x: float, z: float) -> float:
	if _cut_rev != revision or _cut_n != pieces.size():
		_index_cuts()
	var best := INF
	for e: Array in _cut_cells.get(Vector2i(floori(x / CUT_CELL), floori(z / CUT_CELL)), []):
		var r: Rect2 = e[0]
		if x >= r.position.x and x <= r.end.x and z >= r.position.y and z <= r.end.y:
			best = minf(best, e[1])
	return best

## T538: Gelaendehoehe, wie man sie sieht und begeht: ueber einer Bodenplatte am Hang ist das Gelaende bis zu deren Oberkante weg, sonst wie die Hoehenkarte.
func ground_at(x: float, z: float) -> float:
	return minf(terrain.height_at(x, z), cut_top(x, z))

## T560: Boden unter einem Bauteil fuer die Frage, ob es auf dem Gelaende steht. Bauteile von vor T560 stehen auf der Rechenhoehe: es gilt die hoehere von beiden.
func _foot_ground(x: float, z: float) -> float:
	return maxf(terrain.height_at(x, z), terrain.plan_height_at(x, z))

func _in_ground(p: Vector3) -> bool:
	return p.y <= terrain.height_at(p.x, p.z) and p.y <= cut_top(p.x, p.z)   # die Platten nur dort fragen, wo das Gelaende ueber dem Punkt liegt

func _piece_rects(p: Dictionary, margin: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var r := Recipes.find(p["id"])
	if r.is_empty() or not Recipes.walkable(r):
		return out
	for b in _world_boxes(r, p["pos"], p["rot"]):
		out.append(Rect2(b[0].x - margin, b[0].z - margin, b[1].x - b[0].x + 2.0 * margin, b[1].z - b[0].z + 2.0 * margin))
	return out

func _emit_footprint(p: Dictionary) -> void:
	if p.is_empty():
		return
	var rs := _piece_rects(p, FOOTPRINT_MARGIN)
	if rs.is_empty():
		return
	var d := rs[0]
	for q in rs:
		d = d.merge(q)
	footprint_changed.emit(d)

static func covered(rects: Array[Rect2], x: float, z: float) -> bool:
	for r in rects:
		if r.has_point(Vector2(x, z)):
			return true
	return false

func _erase(uid: int) -> bool:
	for k in pieces.size():
		if pieces[k]["uid"] == uid:
			var r := Recipes.find(pieces[k]["id"])
			if not pieces[k].get("local_only", false) or r.get("carried", false):   # T513: Tragbares (Topf) wird aufgenommen, nicht abgerissen
				for m: StringName in r["cost"]:
					inventory.add(m, r["cost"][m])
			var gone: Vector3 = pieces[k]["pos"]
			_reg_del(pieces[k])
			revision += 1
			if _nodes.has(uid):
				_nodes[uid].queue_free()
				_nodes.erase(uid)
			_leaves.erase(uid)
			_refresh_seams_near(gone)   # T388
			return true
	return false

## Fehlende Menge je Material für ein Rezept (leer = bezahlbar).
func missing_for(r: Dictionary, refund: Dictionary = {}) -> Dictionary:
	var miss := {}
	_expire_reservations()
	for m: StringName in r["cost"]:
		var lack: int = r["cost"][m] - (inventory.count(m) - reserved(m)) - int(refund.get(m, 0))
		if lack > 0:
			miss[m] = lack
	return miss

## Statik v1: false = Auflage fehlt (Modul bleibt stehen, wird rot markiert).
func is_supported(uid: int) -> bool:
	return piece_by_uid(uid).get("supported", true)

func unsupported_count() -> int:
	var n := 0
	for p in pieces:
		if not p["supported"]:
			n += 1
	return n

## Berechnet die Auflage aller Module neu (nach Setzen und Entfernen) und färbt um.
## T69: Lagerkisten erhoehen das Inventarlimit (Inventory.cap_bonus). Bestand ueber dem Limit bleibt, wenn eine Kiste fehlt.
func _refresh_storage() -> void:
	if inventory == null:
		return
	var bonus := 0
	for p in pieces:
		var r := Recipes.find(p["id"])
		if r.has("storage"):
			bonus += int(r["storage"]["bonus"])
	inventory.cap_bonus = bonus

## T69: Kamin-Waerme (Grad) an Position q: Summe ueber alle Module mit `warms` in Reichweite (waagerecht <= r, Hoehe +-2,5 m),
## voll unter einem Dach (Boden/Dach ueber dem Kopf), sonst halb; nach aussen linear bis 0 am Radius.
# ---------------------------------------------------------------- T353: Lagerfeuer brennt aus

signal burnt_out(uid: int, pos: Vector3)
var smoky := {}   ## T552: uid der Feuer mit Rauchzeichen (SmokeSignal setzt es)
var _burn_any := false   ## gibt es ein Modul mit Restbrennzeit ("burn")? Sonst kostet advance_burn nichts
var ashes: Array[Vector3] = []   ## Aschehaufen dieser Sitzung (nur Anblick, kein Modul, nicht im Spielstand)

## Restbrennzeit eines Hub-Moduls: burn_end (Unix-Zeit) - jetzt, sonst die volle Zeit des Rezepts.
static func burn_left_of(piece: Dictionary, r: Dictionary) -> float:
	if piece.has("burn_end"):
		return clampf(float(piece["burn_end"]) - Time.get_unix_time_from_system(), 0.0, float(r["burns"]))
	return float(piece.get("burn", r["burns"]))

## Brennzeit fortschreiben. Allein: bei 0 verlischt das Feuer (Modul weg, kein Material zurueck, Asche). Am Hub entscheidet der Hub (er schickt
## den Abriss mit "burnt"); hier zaehlt nur die Anzeige herunter.
func advance_burn(dt: float) -> void:
	var out: Array[int] = []
	var any := false
	for p in pieces:
		if not p.has("burn"):
			continue
		any = true
		p["burn"] = maxf(0.0, float(p["burn"]) - dt)
		if float(p["burn"]) <= 0.0 and not net_active:
			out.append(int(p["uid"]))
	_burn_any = any
	for uid in out:
		burn_out(uid)

## Feuer verlischt: Modul entfernen ohne Erstattung, Aschehaufen an seiner Stelle.
func burn_out(uid: int) -> bool:
	var gone := piece_by_uid(uid)
	if gone.is_empty():
		return false
	if uid == moving_uid:
		cancel_move()
	var saved_items := inventory.items.duplicate()
	if not _erase(uid):
		return false
	inventory.items = saved_items   # verbrannt: nichts zurueck
	_refresh_support()
	_refresh_storage()
	_emit_footprint(gone)
	spawn_ash(gone["pos"])
	burnt_out.emit(uid, gone["pos"])
	return true

func spawn_ash(pos: Vector3) -> void:
	ashes.append(pos)
	var m := MeshInstance3D.new()
	m.name = "Asche"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.5
	cm.height = 0.12
	cm.radial_segments = 12
	m.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.26, 0.25, 0.24)
	mat.roughness = 1.0
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.position = pos + Vector3(0, 0.06, 0)

func warmth_at(q: Vector3) -> float:
	var total := 0.0
	for p in pieces:
		var r := Recipes.find(p["id"])
		if not r.has("warms"):
			continue
		var w: Dictionary = r["warms"]
		var d := Vector2(p["pos"].x - q.x, p["pos"].z - q.z).length()
		if d > float(w["r"]) or absf(p["pos"].y - q.y) > 2.5:
			continue
		var k := 1.0 - 0.5 * d / float(w["r"])
		total += float(w["bonus"]) * k * (1.0 if sheltered(q) else 0.5)
	return total

# ---------------------------------------------------------------- Walmdach (T427)

var _roofs: Array[Dictionary] = []
var _roof_key := []
var _roof_root: Node3D

## Abgeleitete Dachgruppen (RoofGroups). Neu gerechnet nur, wenn sich die Module geaendert haben oder eines getragen wird.
func roof_groups() -> Array[Dictionary]:
	var key := [revision, moving_uid]
	if key != _roof_key:
		_roof_key = key
		_roofs = RoofGroups.detect(pieces, moving_uid)
		_draw_roofs()
	return _roofs

## Ein Netz je Gruppe; die Einzelteile der Gruppe werden nur ausgeblendet (sie bleiben Module: Abbauen, Speichern, Hub).
func _draw_roofs() -> void:
	if _roof_root == null:
		_roof_root = Node3D.new()
		_roof_root.name = "Roofs"
		add_child(_roof_root, false, Node.INTERNAL_MODE_BACK)   # kein Modulknoten: get_children() zaehlt ihn nicht mit
	for c in _roof_root.get_children():
		_roof_root.remove_child(c)
		c.queue_free()
	var grouped := {}
	for g in _roofs:
		var r := Recipes.find(g["id"])
		var origin := Vector3((g["rect"] as Rect2).get_center().x, g["y"], (g["rect"] as Rect2).get_center().y)
		var mi := MeshInstance3D.new()
		mi.name = "Roof%d" % _roof_root.get_child_count()
		mi.mesh = RoofGroups.mesh(g, _roofs, origin)
		mi.position = origin
		var mat := StandardMaterial3D.new()
		mat.albedo_color = r["color"]
		mat.roughness = 0.9
		PieceMaterial.apply(mat, PieceMaterial.kind_of(r))
		mi.material_override = mat
		_roof_root.add_child(mi)
		for uid: int in g["uids"]:
			grouped[uid] = true
	for p in pieces:
		var uid := int(p["uid"])
		if uid != moving_uid and _nodes.has(uid) and Recipes.find(p["id"])["shape"] == &"slope" and Recipes.find(p["id"])["place"] == &"floor":
			(_nodes[uid] as Node3D).visible = not grouped.has(uid)

const SHELTER_NEAR := 12.0   ## kein Modul reicht weiter als so von seiner Position
## Liegt ueber dem Kopf (y + 1,8 m) bei q ein Boden oder Dach? (Grundflaeche aller Flaechenmodule)
func sheltered(q: Vector3) -> bool:
	for g in roof_groups():   # T427: das Walmdach deckt auch die Felder ohne eigene Schraege
		if g["y"] >= q.y + 1.8 and (g["rect"] as Rect2).has_point(Vector2(q.x, q.z)):
			return true
	for p in pieces:
		var at: Vector3 = p["pos"]
		if absf(at.x - q.x) > SHELTER_NEAR or absf(at.z - q.z) > SHELTER_NEAR:
			continue   # T401: weit weg - Boxen gar nicht erst rechnen (die Kaelte fragt das viermal je Sekunde)
		var pr := Recipes.find(p["id"])
		if pr["place"] != &"floor" and not pr.get("seals", false):
			continue
		var wbs := _world_boxes(pr, p["pos"], p["rot"])
		for b in wbs:
			if b[0].y >= q.y + 1.8 and q.x >= b[0].x and q.x <= b[1].x and q.z >= b[0].z and q.z <= b[1].z:
				return true
	return false

## T554: Steht hoechstens `reach` m von q (waagerecht, auf gleicher Hoehe) eine Torfsoden-Wand?
func peatwall_near(q: Vector3, reach: float) -> bool:
	for p in pieces:
		if p["id"] != &"peatwall":
			continue
		var at: Vector3 = p["pos"]
		if absf(at.x - q.x) > reach + 2.5 or absf(at.z - q.z) > reach + 2.5:
			continue
		for b in _world_boxes(Recipes.find(&"peatwall"), at, p["rot"]):
			if q.y < b[0].y - 1.0 or q.y > b[1].y:
				continue
			if Vector2(maxf(maxf(b[0].x - q.x, q.x - b[1].x), 0.0), maxf(maxf(b[0].z - q.z, q.z - b[1].z), 0.0)).length() <= reach:
				return true
	return false

func _refresh_support() -> void:
	_refresh_flues()   # T202: Kaminschacht folgt Decke/Dach darueber
	# Statik v1: nur die unmittelbare Auflage zaehlt (ein Modul auf einer Wand, die selbst ihre Auflage verlor, bleibt gestuetzt; tests/run_tests.gd).
	# T144 verhindert stattdessen das NEUE Bauen auf einer nicht tragenden Platte (_rests_on_floating_only).
	for p in pieces:
		var ok := _has_support(p)
		if ok != p["supported"]:
			p["supported"] = ok
		_tint(p)

func _has_support(p: Dictionary) -> bool:
	var pr := Recipes.find(p["id"])
	var mode: StringName = pr.get("support", &"none")
	if mode == &"none" or pr.get("on_fire", false):   # T372: der Topf haengt in seinem Gestell, auch wenn das Feuer verlischt
		return true
	if mode == &"wall_mount":
		return _wall_behind(p["pos"], p["rot"])
	if mode == &"ground_or_stack" or mode == &"ground_or_table":
		if p["pos"].y - _foot_ground(p["pos"].x, p["pos"].z) <= GROUND_TOL:
			return true
	if pr.get("vane", false) and absf(_vane_top_at(p["pos"].x, p["pos"].z, p["pos"].y) - p["pos"].y) <= 0.1:   # T482: Zaun, Pfeiler, Dach
		return true
	if mode == &"ground_or_table":
		var tt := _tabletop_at(p["pos"].x, p["pos"].z, p["pos"].y)
		if not tt.is_empty() and absf(tt["y"] - p["pos"].y) <= 0.05:
			return true
	for o in pieces:
		if o["uid"] == p["uid"]:
			continue
		var orr := recipe_of(o)
		if not orr["stack"] and not (pr.get("walk", false) and orr.get("walk", false)):   # T219: Stufe auf Stufe (begehbar auf begehbar) traegt
			continue
		var top: float = o["pos"].y + Recipes.height(orr)
		if absf(top - p["pos"].y) > 0.1:
			continue
		if _footprints_touch(pr, p, orr, o):
			return true
	return false

## T144: Gibt es unter dem Modul (Rezept r an pos/rot) tragende Kandidaten (Stapelmodule mit passender Oberkante), aber KEINER traegt selbst? (Schwebende Etage.)
func _rests_on_floating_only(r: Dictionary, pos: Vector3, rot_k: int) -> bool:
	var mode: StringName = r.get("support", &"none")
	if mode != &"ground_or_stack" and mode != &"stack" and mode != &"ground_or_table":
		return false
	if mode != &"stack" and pos.y - _foot_ground(pos.x, pos.z) <= GROUND_TOL:
		return false
	var probe := {"pos": pos, "rot": rot_k, "uid": -1}
	var any := false
	for o in pieces:
		var orr := Recipes.find(o["id"])
		if not orr["stack"] or absf(o["pos"].y + Recipes.height(orr) - pos.y) > 0.1:
			continue
		if not _footprints_touch(r, probe, orr, o):
			continue
		if o.get("supported", true):
			return false
		any = true
	return any

## Berührt die Grundfläche von a (5x5 Stichproben) die von b (Rand 0,3 m)?
func _footprints_touch(ar: Dictionary, a: Dictionary, br: Dictionary, bp: Dictionary) -> bool:
	var basis := Basis(Vector3.UP, a["rot"] * PI * 0.5)
	for box: Dictionary in ar["boxes"]:
		for i in 5:
			for j in 5:
				var l := Vector3(box["c"].x + (i / 4.0 - 0.5) * box["s"].x, 0, box["c"].z + (j / 4.0 - 0.5) * box["s"].z)
				var w: Vector3 = a["pos"] + basis * l
				if _inside_footprint(br, bp, Vector3(w.x, 0, w.z) + Vector3(0, bp["pos"].y, 0), 0.3):
					return true
	return false

func _tint(p: Dictionary) -> void:
	if not _nodes.has(p["uid"]):
		return
	var pr := recipe_of(p)   # T179: Rahmenfarbe nach Wandart
	var col: Color = pr["color"] if p["supported"] else Color(0.85, 0.12, 0.10)
	for mi in _nodes[p["uid"]].get_children():
		if not mi is MeshInstance3D or mi.name == &"Snow":
			continue   # Tuerblatt-Drehpunkt (Node3D) behaelt seine eigene Farbe; T210: der Schneebelag (gemeinsames Material) bleibt weiss
		var mat := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if mat != null and not ((mat.emission_enabled or mat.has_meta("keep")) and p["supported"]):
			mat.albedo_color = col

# ---------------------------------------------------------------- Begehbarkeit

## Höchste begehbare Oberkante (Boden) bei (x, z) mit Oberkante <= max_y; -INF wenn keine.
func surface_at(x: float, z: float, max_y: float) -> float:
	var best := -INF
	for p in pieces:
		if absf(p["pos"].x - x) > 4.5 or absf(p["pos"].z - z) > 4.5:
			continue
		var pr := Recipes.find(p["id"])
		if not Recipes.walkable(pr):
			continue
		var local: Vector3 = Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse() * Vector3(x - p["pos"].x, 0, z - p["pos"].z)
		for b: Dictionary in pr["boxes"]:
			var top: float = p["pos"].y + b["c"].y + b["s"].y * 0.5
			if top <= max_y + 0.001 and absf(local.x - b["c"].x) <= b["s"].x * 0.5 and absf(local.z - b["c"].z) <= b["s"].z * 0.5:
				best = maxf(best, top)
	return best

## T184: Liegt unter (x, z) - im Grundriss einer Treppe, um `r` erweitert - eine Treppe, deren Fuss unter `below` liegt?
func stairs_under(x: float, z: float, below: float, r: float = 0.0) -> bool:
	for p in pieces:
		if p["id"] != &"stairs" or absf(p["pos"].x - x) > 3.0 or absf(p["pos"].z - z) > 3.0 or p["pos"].y >= below:
			continue
		var pr := Recipes.find(p["id"])
		var local: Vector3 = Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse() * Vector3(x - p["pos"].x, 0, z - p["pos"].z)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for b: Dictionary in pr["boxes"]:
			lo = Vector2(minf(lo.x, b["c"].x - b["s"].x * 0.5), minf(lo.y, b["c"].z - b["s"].z * 0.5))
			hi = Vector2(maxf(hi.x, b["c"].x + b["s"].x * 0.5), maxf(hi.y, b["c"].z + b["s"].z * 0.5))
		if local.x >= lo.x - r and local.x <= hi.x + r and local.z >= lo.y - r and local.z <= hi.y + r:
			return true
	return false

# ---------------------------------------------------------------- T223: Module als Hindernis fuer Kreaturen
# Kreaturen gehen auf dem Gelaende (y = Bodenhoehe). Ein Quader haelt sie auf, wenn er das Band y + CR_FOOT .. y + CR_HEAD schneidet; begehbare Module
# (Boden, Treppe, Steg) bis CR_STEP ueber dem Boden betreten sie. Tuerblatt zu = fest (Kreaturen oeffnen nicht), offen = Durchgang (boxes_of).
# Gleiche Regel im Hub (procworld-server/creature_walls.py).
const CR_HEAD := 1.0
const CR_STEP := 0.3
const CR_FOOT := 0.1
const CR_CELL := 4.0        ## Rasterzelle des Modul-Index (nach Modulmitte)
const CR_REACH := 5.0       ## Modulmitte bis Rand eines Quaders hoechstens so weit (wie push_out)
var _cr_key := []
var _cr_grid := {}          ## Zelle -> [[Modulmitte xz, Drehung, Quadermitte lokal xz, halbe Ausdehnung xz, Unterkante, Oberkante, begehbar], ...]
var _cr_doors := 0          ## zaehlt Tuerwechsel (das Blatt ist ein eigener Quader)

## Quader aller Module einmal je Aenderung (Modulmenge, Lage, Tueren) vorberechnet, nach Rasterzelle der Modulmitte.
func _cr_index() -> void:
	var key := [revision, pieces.size(), _cr_doors]
	if key == _cr_key:
		return
	_cr_key = key
	_cr_grid.clear()
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if pr.is_empty():
			continue
		var walk := Recipes.walkable(pr)
		var at := Vector2(p["pos"].x, p["pos"].z)
		var rot := float(p["rot"]) * PI * 0.5
		var k := Vector2i(floori(at.x / CR_CELL), floori(at.y / CR_CELL))
		if not _cr_grid.has(k):
			_cr_grid[k] = []
		for bx: Dictionary in boxes_of(p):
			var lo: float = p["pos"].y + bx["c"].y - bx["s"].y * 0.5
			_cr_grid[k].append([at, rot, Vector2(bx["c"].x, bx["c"].z), Vector2(bx["s"].x * 0.5, bx["s"].z * 0.5), lo, lo + bx["s"].y, walk])

## Feste Quader fuer eine Kreatur bei Bodenhoehe y im Rechteck lo..hi (xz). solid_only: begehbare Module (Boden, Treppe) zaehlen nicht.
func _cr_boxes(lo: Vector2, hi: Vector2, y: float, solid_only := false) -> Array:
	_cr_index()
	var out := []
	if _cr_grid.is_empty():
		return out
	for cx in range(floori((lo.x - CR_REACH) / CR_CELL), floori((hi.x + CR_REACH) / CR_CELL) + 1):
		for cz in range(floori((lo.y - CR_REACH) / CR_CELL), floori((hi.y + CR_REACH) / CR_CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _cr_grid.has(k):
				continue
			for e in _cr_grid[k]:
				if e[6] and (solid_only or float(e[5]) <= y + CR_STEP + 0.001):
					continue
				if float(e[4]) >= y + CR_HEAD or float(e[5]) <= y + CR_FOOT:
					continue
				out.append(e)
	return out

## Kreatur mit Koerperradius r an p (Bodenhoehe y) aus den Modulen schieben (wie push_out); zweimal, damit Ecken (zwei Quader) sauber aufgehen.
func creature_push(p: Vector2, y: float, r: float) -> Vector2:
	var near := _cr_boxes(p - Vector2(r, r), p + Vector2(r, r), y)
	for it in 2:
		for e in near:
			var rot: float = e[1]
			var q := (p - (e[0] as Vector2)).rotated(rot) - (e[2] as Vector2)   # Welt -> lokal (Basis(UP, rot) entspricht rotated(-rot))
			var half: Vector2 = e[3]
			var cl := Vector2(clampf(q.x, -half.x, half.x), clampf(q.y, -half.y, half.y))
			var d := q - cl
			if d.length() >= r:
				continue
			var t := Vector2.ZERO
			if d.length() > 1e-5:
				t = cl + d.normalized() * r
			elif half.x - absf(q.x) < half.y - absf(q.y):
				t = Vector2(signf(q.x) * (half.x + r) if q.x != 0.0 else half.x + r, q.y)
			else:
				t = Vector2(q.x, signf(q.y) * (half.y + r) if q.y != 0.0 else half.y + r)
			p = (e[0] as Vector2) + (t + (e[2] as Vector2)).rotated(-rot)
	return p

## Schneidet die Strecke a -> b (xz, Bodenhoehe y) einen festen Quader, um r verbreitert? r = 0: Sichtlinie fuer Schlaege (T223: nicht durch die Wand).
## solid_only: begehbare Module (Boden, Treppe) zaehlen nicht.
func creature_line_blocked(a: Vector2, b: Vector2, y: float, r: float = 0.0, solid_only := false) -> bool:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(r, r)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(r, r)
	for e in _cr_boxes(lo, hi, y, solid_only):
		var rot: float = e[1]
		var c: Vector2 = e[2]
		var pa := (a - (e[0] as Vector2)).rotated(rot) - c
		var pb := (b - (e[0] as Vector2)).rotated(rot) - c
		if seg_hits_rect(pa, pb, (e[3] as Vector2) + Vector2(r, r)):
			return true
	return false

## T223: Weg um Module herum (A* auf einem 0,5-m-Raster, 8 Nachbarn, keine Ecken schneiden) von a nach b fuer eine Kreatur mit Radius r bei Bodenhoehe y.
## Geplant wird mit etwas kleinerem Radius (CR_PLAN_SLACK), beim Gehen schiebt creature_push. Leer = kein Weg (geschlossenes Haus) oder Feld zu gross.
const CR_PLAN_CELL := 0.5
const CR_PLAN_MARGINS := [4.0, 9.0]   ## Feld = Rechteck um a und b plus das (erst klein; kein Weg: groesser, z. B. um eine lange Wand)
const CR_PLAN_MAX := 28.0       ## hoechstens so gross je Achse (sonst kein Plan: weit weg reicht die Wand entlang)
const CR_PLAN_SLACK := 0.1

func creature_grid_path(a: Vector2, b: Vector2, y: float, r: float) -> PackedVector2Array:
	for m: float in CR_PLAN_MARGINS:
		var p := _grid_path_in(a, b, y, r, m)
		if not p.is_empty():
			return p
	return PackedVector2Array()

func _grid_path_in(a: Vector2, b: Vector2, y: float, r: float, margin: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(margin, margin)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(margin, margin)
	if hi.x - lo.x > CR_PLAN_MAX or hi.y - lo.y > CR_PLAN_MAX:
		return out
	var cell := CR_PLAN_CELL
	var nx := ceili((hi.x - lo.x) / cell)
	var nz := ceili((hi.y - lo.y) / cell)
	var n := nx * nz
	var blocked := PackedByteArray()
	blocked.resize(n)
	var rp := maxf(r - CR_PLAN_SLACK, 0.05)
	for e in _cr_boxes(lo, hi, y):
		var rot: float = e[1]
		var at: Vector2 = e[0]
		var c: Vector2 = e[2]
		var half: Vector2 = e[3]
		var ext := half.length() + rp
		var cw := at + c.rotated(-rot)
		for ix in range(maxi(0, floori((cw.x - ext - lo.x) / cell)), mini(nx, ceili((cw.x + ext - lo.x) / cell) + 1)):
			for iz in range(maxi(0, floori((cw.y - ext - lo.y) / cell)), mini(nz, ceili((cw.y + ext - lo.y) / cell) + 1)):
				var q := (lo + Vector2((ix + 0.5) * cell, (iz + 0.5) * cell) - at).rotated(rot) - c
				if (q.abs() - half).max(Vector2.ZERO).length() < rp:
					blocked[iz * nx + ix] = 1
	var sx := clampi(floori((a.x - lo.x) / cell), 0, nx - 1)
	var sz := clampi(floori((a.y - lo.y) / cell), 0, nz - 1)
	var gx := clampi(floori((b.x - lo.x) / cell), 0, nx - 1)
	var gz := clampi(floori((b.y - lo.y) / cell), 0, nz - 1)
	var start := sz * nx + sx
	var goal := gz * nx + gx
	blocked[start] = 0
	blocked[goal] = 0
	var g := PackedFloat32Array()
	g.resize(n)
	g.fill(INF)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	var hf: Array[float] = []   # Binaerheap: Schaetzung, Zelle
	var hi_: Array[int] = []
	g[start] = 0.0
	_heap_push(hf, hi_, _octile(sx, sz, gx, gz), start)
	var found := false
	while not hi_.is_empty():
		var cur := _heap_pop(hf, hi_)
		if done[cur] == 1:
			continue
		done[cur] = 1
		if cur == goal:
			found = true
			break
		var cx := cur % nx
		var cz := cur / nx
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var mx: int = cx + d.x
			var mz: int = cz + d.y
			if mx < 0 or mz < 0 or mx >= nx or mz >= nz:
				continue
			var m := mz * nx + mx
			if blocked[m] == 1 or done[m] == 1:
				continue
			var step := 1.0
			if d.x != 0 and d.y != 0:
				if blocked[cz * nx + mx] == 1 or blocked[mz * nx + cx] == 1:
					continue   # keine Ecke schneiden
				step = 1.41421356
			var ng := g[cur] + step
			if ng < g[m]:
				g[m] = ng
				parent[m] = cur
				_heap_push(hf, hi_, ng + _octile(mx, mz, gx, gz), m)
	if not found:
		return out
	var k := parent[goal]
	var rev := PackedVector2Array([b])
	while k != -1 and k != start:
		rev.append(lo + Vector2((k % nx + 0.5) * cell, (k / nx + 0.5) * cell))
		k = parent[k]
	rev.reverse()
	return rev

static func _octile(ax: int, az: int, bx: int, bz: int) -> float:
	var dx := absi(ax - bx)
	var dz := absi(az - bz)
	return float(maxi(dx, dz)) + 0.41421356 * float(mini(dx, dz))

static func _heap_push(hf: Array[float], hi_: Array[int], f: float, i: int) -> void:
	hf.append(f)
	hi_.append(i)
	var k := hf.size() - 1
	while k > 0:
		var p := (k - 1) / 2
		if hf[p] <= hf[k]:
			break
		var tf := hf[p]
		hf[p] = hf[k]
		hf[k] = tf
		var ti := hi_[p]
		hi_[p] = hi_[k]
		hi_[k] = ti
		k = p

static func _heap_pop(hf: Array[float], hi_: Array[int]) -> int:
	var top := hi_[0]
	var lf: float = hf.pop_back()
	var li: int = hi_.pop_back()
	if hf.is_empty():
		return top
	hf[0] = lf
	hi_[0] = li
	var k := 0
	var n := hf.size()
	while true:
		var l := 2 * k + 1
		if l >= n:
			break
		var m := l
		if l + 1 < n and hf[l + 1] < hf[l]:
			m = l + 1
		if hf[k] <= hf[m]:
			break
		var tf := hf[m]
		hf[m] = hf[k]
		hf[k] = tf
		var ti := hi_[m]
		hi_[m] = hi_[k]
		hi_[k] = ti
		k = m
	return top

## Strecke pa -> pb gegen das offene Rechteck |x| < half.x, |z| < half.y (Plattenverfahren).
static func seg_hits_rect(pa: Vector2, pb: Vector2, half: Vector2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := pb - pa
	for ax in 2:
		var s: float = d[ax]
		var o: float = pa[ax]
		var h: float = half[ax]
		if absf(s) < 1e-9:
			if absf(o) >= h:
				return false
			continue
		var ta := (-h - o) / s
		var tb := (h - o) / s
		if ta > tb:
			var tt := ta
			ta = tb
			tb = tt
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 >= t1:
			return false
	return true
## T216: Leiter in Reichweite: der Koerper (Kreis um q, Radius r) beruehrt die Leiterebene (Breite 0,6 m, Tiefe 0,06 m) und q.y liegt zwischen
## Fuss - 0,3 und Oberkante + 0,3. Liefert {uid, pos, rot, foot, top, normal (Welt xz der lokalen +z-Seite), side (+1/-1: Seite von q)}; leer = keine.
## Bei mehreren die naechste.
const LADDER_HALF_W := 0.3
const LADDER_HALF_D := 0.03
func ladder_at(q: Vector3, r: float) -> Dictionary:
	var best := {}
	var best_d := INF
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if not _climbable(pr) or absf(p["pos"].x - q.x) > 3.0 or absf(p["pos"].z - q.z) > 3.0:
			continue
		var foot: float = p["pos"].y + rung_offset(p, pr, 0.0)
		var top: float = p["pos"].y + _ladder_height(pr)
		if q.y < foot - (RUNG_BELOW if pr.has("rungs") else 0.3) or q.y > top + 0.3:
			continue
		var basis := Basis(Vector3.UP, p["rot"] * PI * 0.5)
		var at := _ladder_origin(p, pr)
		var local: Vector3 = basis.inverse() * Vector3(q.x - at.x, 0, q.z - at.z)
		if absf(local.x) > LADDER_HALF_W + r * 0.5 or absf(local.z) > LADDER_HALF_D + r:
			continue
		if absf(local.z) < best_d:
			best_d = absf(local.z)
			var n: Vector3 = basis * Vector3(0, 0, 1)
			best = {"uid": p["uid"], "pos": at, "rot": p["rot"], "foot": foot, "top": top, "normal": Vector2(n.x, n.z), "side": 1.0 if local.z >= 0.0 else -1.0}
	return best

## T216: Leiter mit dieser uid (leer, wenn entfernt).
func ladder_by_uid(uid: int) -> Dictionary:
	var p := piece_by_uid(uid)
	if p.is_empty() or not _climbable(Recipes.find(p["id"])):
		return {}
	var pr := Recipes.find(p["id"])
	var n: Vector3 = Basis(Vector3.UP, p["rot"] * PI * 0.5) * Vector3(0, 0, 1)
	return {"uid": uid, "pos": _ladder_origin(p, pr), "rot": p["rot"], "foot": p["pos"].y + rung_offset(p, pr, 0.0), "top": p["pos"].y + _ladder_height(pr), "normal": Vector2(n.x, n.z)}

## T216/T323: Leiter-Modul oder Bauwerk mit eingebauter Leiter (`rungs`).
static func _climbable(pr: Dictionary) -> bool:
	return pr.get("ladder", false) or pr.has("rungs")

static func _ladder_height(pr: Dictionary) -> float:
	return float(pr["rungs"]["h"]) if pr.has("rungs") else Recipes.height(pr)

## T502: Eingebaute Leiter am Hang. Der Fuss folgt dem Gelaende an der Leiterbasis (nicht der Mitte des Bauwerks).
const RUNG_DOWN := 1.2     ## so weit reicht die Leiter unter pos.y
const RUNG_UP := 0.6       ## so weit wird sie unten abgeschnitten, wenn der Boden davor hoeher liegt
const RUNG_BELOW := 0.6    ## so tief unter dem Leiterfuss darf man beim Einsteigen stehen (am Hang steht man vor der Leiter noch tiefer als ihr Fuss)
const RUNG_STEP := 0.3
const POST_DOWN := 2.5     ## so weit reichen die Eckpfosten hoechstens unter pos.y
var _rungs_cache := {}     ## Schluessel wie _support_cache: das Gelaende aendert sich zur Laufzeit nicht

## Gelaende an der Leiterbasis (lokal x) relativ zu pos.y. Steht das Bauwerk auf einem gebauten Boden, endet die Leiter dort (0).
func rung_offset(p: Dictionary, pr: Dictionary, x: float) -> float:
	return clampf(_ground_rel(p, x, float(pr["rungs"]["z"])), -RUNG_DOWN, RUNG_UP) if pr.has("rungs") else 0.0

## Gelaende am lokalen Punkt (x, z) relativ zu pos.y; 0, wenn das Bauwerk auf einem gebauten Boden steht.
func _ground_rel(p: Dictionary, x: float, z: float) -> float:
	var pos: Vector3 = p["pos"]
	if terrain == null or pos.y - _foot_ground(pos.x, pos.z) > 0.1:
		return 0.0
	var q: Vector3 = pos + Basis(Vector3.UP, p["rot"] * PI * 0.5) * Vector3(x, 0, z)
	return terrain.height_at(q.x, q.z) - pos.y

## Unterkante eines Eckpfostens: tiefste Stelle unter seinen vier Ecken (kein Spalt an der Talseite); bergauf bleibt er wie im Rezept im Boden.
func _post_low(p: Dictionary, b: Dictionary) -> float:
	var low := 0.0
	for cx in [-0.5, 0.5]:
		for cz in [-0.5, 0.5]:
			low = minf(low, _ground_rel(p, b["c"].x + b["s"].x * cx, b["c"].z + b["s"].z * cz))
	return maxf(low, -POST_DOWN)

## Rezept mit Eckpfosten, Holmen (je Seite bis an den Boden) und Sprossen (die unterste liegt auf dem Boden) fuer diesen Standort; Bild und Kollision.
func _rungs_recipe(p: Dictionary, r: Dictionary) -> Dictionary:
	if terrain == null:
		return r
	var key := [terrain.get_instance_id(), p["id"], p["pos"], p["rot"]]
	if _rungs_cache.has(key):
		return _rungs_cache[key]
	var out := r
	var mid := rung_offset(p, r, 0.0)
	var off := maxf(absf(mid), maxf(absf(rung_offset(p, r, -0.3)), absf(rung_offset(p, r, 0.3))))
	for b: Dictionary in r["boxes"]:
		if b.get("post", false):
			off = maxf(off, -_post_low(p, b))
	if off > 0.05:
		out = r.duplicate()
		var boxes := []
		var rung := {}
		for b: Dictionary in r["boxes"]:
			if b.get("stile", false) or b.get("post", false):
				var low := rung_offset(p, r, b["c"].x) if b.get("stile", false) else _post_low(p, b)
				var top: float = b["c"].y + b["s"].y * 0.5
				b = b.duplicate()
				b["c"].y = (top + low) * 0.5
				b["s"].y = top - low
			elif b.get("rung", false):
				rung = b
				if b["c"].y < mid + RUNG_STEP * 0.5:
					continue
			boxes.append(b)
		var ys := [mid + rung["s"].y * 0.5]   # die unterste liegt auf dem Boden, darueber geht das Raster des Rezepts nach unten weiter
		for k in range(ceili(mid / RUNG_STEP + 0.5), 1):
			ys.append(k * RUNG_STEP)
		for y: float in ys:
			var add := rung.duplicate()
			add["c"].y = y
			boxes.append(add)
		out["boxes"] = boxes
	if _rungs_cache.size() >= 256:
		_rungs_cache.clear()
	_rungs_cache[key] = out
	return out

static func _ladder_origin(p: Dictionary, pr: Dictionary) -> Vector3:
	if not pr.has("rungs"):
		return p["pos"]
	return p["pos"] + Basis(Vector3.UP, p["rot"] * PI * 0.5) * Vector3(0, 0, float(pr["rungs"]["z"]))

## Schiebt einen Kreis (Mittelpunkt p, Radius r) aus Hindernissen heraus. Hindernis =
## Quader, der den Körper (y+0,1 .. y+head) schneidet und nicht begehbar ist
## (Boden, dessen Oberkante höchstens step über y liegt, ist Standfläche).
func push_out(p: Vector2, y: float, r: float, head: float, step: float) -> Vector2:
	for piece in pieces:
		if Vector2(piece["pos"].x, piece["pos"].z).distance_to(p) > 5.0:
			continue
		var pr := Recipes.find(piece["id"])
		if pr.get("ladder", false):
			continue   # T216: durch die Leiter geht man hindurch (Klettern statt Hindernis)
		var basis := Basis(Vector3.UP, piece["rot"] * PI * 0.5)
		var walk := Recipes.walkable(pr)
		for b: Dictionary in boxes_of(piece):
			var lo: float = piece["pos"].y + b["c"].y - b["s"].y * 0.5
			var hi: float = lo + b["s"].y
			if walk and hi <= y + step + 0.001:
				continue
			if lo >= y + head or hi <= y + 0.1:
				continue
			var rel := basis.inverse() * Vector3(p.x - piece["pos"].x, 0, p.y - piece["pos"].z)
			var q := Vector2(rel.x - b["c"].x, rel.z - b["c"].z)
			var half := Vector2(b["s"].x * 0.5, b["s"].z * 0.5)
			var cl := Vector2(clampf(q.x, -half.x, half.x), clampf(q.y, -half.y, half.y))
			var d := q - cl
			var t := Vector2.ZERO
			if d.length() >= r:
				continue
			if d.length() > 1e-5:
				t = cl + d.normalized() * r
			else:
				var ex := half.x - absf(q.x)
				var ez := half.y - absf(q.y)
				if ex < ez:
					t = Vector2(signf(q.x) * (half.x + r) if q.x != 0.0 else half.x + r, q.y)
				else:
					t = Vector2(q.x, signf(q.y) * (half.y + r) if q.y != 0.0 else half.y + r)
			var back: Vector3 = basis * Vector3(t.x + b["c"].x, 0, t.y + b["c"].z)
			p = Vector2(piece["pos"].x + back.x, piece["pos"].z + back.z)
	return p

## Kollisions-/Trefferboxen eines Moduls: Rezeptboxen plus Tuerblatt im aktuellen Zustand (offen/zu).
func boxes_of(piece: Dictionary) -> Array:
	var r := recipe_of(piece)   # T179/T180: Rahmen nach Wandart (hohes Rundbogen-Fenster in der Turmwand)
	var sup := support_of(piece)
	if not Recipes.has_leaf(r) and sup.is_empty():
		return r["boxes"]
	var out: Array = (r["boxes"] as Array).duplicate()
	if Recipes.has_leaf(r) and not (piece.get("open", false) and r["leaf"].get("open_free", false)):   # T458: offenes Gatter ist frei
		out.append(r["leaf"]["open"] if piece.get("open", false) else r["leaf"]["closed"])
	if not sup.is_empty():
		out.append(sup)   # T82: Unterbau ist massiv (Kollision, Zielstrahl)
	return out

## T82: Schnittwand: wo das Gelaende am Rand der Plattengrundflaeche ueber der Plattenoberseite liegt, blendet der Gelaende-Shader (T66) es innerhalb der Flaeche aus;
## damit man dort nicht durch den Hang in den Himmel sieht, schliesst ein zweiseitiger Erdstreifen den Schnitt (von der Plattenoberseite bis zur Gelaendehoehe am Rand).
## Gibt ein Mesh in lokalen Koordinaten oder null (nirgends ueber der Platte).
## T538: Schneidet jenseits der Kante eine Nachbarplatte das Gelaende ebenfalls aus, reicht der Streifen nur bis unter deren Platte - bei gleicher Hoehe
## entfaellt er (sonst stuende er mitten im Raum).
const CUT_PLATE := 0.26   ## Plattendicke + 1 cm
const CUT_STEP := 2.6   ## bis hierhin ist die Nachbarplatte eine Stufe am Hang, darueber ein Stockwerk (3,25 m)
func cut_mesh_of(piece: Dictionary) -> ArrayMesh:
	var r := Recipes.find(piece["id"])
	if r.is_empty() or not Recipes.is_floor(r) or terrain == null or r.get("elevated", false):
		return null
	var fb: Dictionary = r["boxes"][0]
	var top_y: float = piece["pos"].y + float(fb["c"].y) + float(fb["s"].y) * 0.5
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var basis := Basis(Vector3.UP, piece["rot"] * PI * 0.5)
	var half := Vector2(fb["s"].x, fb["s"].z) * 0.5
	var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]
	var any := false
	var steps := 16
	for e in 4:
		var a: Vector2 = corners[e]
		var b: Vector2 = corners[(e + 1) % 4]
		var out_n := basis * Vector3((b - a).y, 0.0, -(b - a).x).normalized()   # nach aussen
		var prev_h := -INF
		var inset := Vector3.ZERO
		var prev_l := Vector3.ZERO
		for i in steps + 1:
			var l := a.lerp(b, float(i) / float(steps))
			var wl: Vector3 = piece["pos"] + basis * Vector3(l.x + float(fb["c"].x), 0.0, l.y + float(fb["c"].z))
			var th := terrain.height_at(wl.x, wl.z)
			var tt := maxf(th, top_y)
			var prev_top := maxf(prev_h, top_y)
			var local_l := Vector3(l.x + float(fb["c"].x), 0.0, l.y + float(fb["c"].z))
			if i > 0 and (tt > top_y + 0.02 or prev_top > top_y + 0.02):
				inset = Vector3.ZERO
				var m: Vector3 = piece["pos"] + basis * ((prev_l + local_l) * 0.5) + out_n * 0.02
				var nb := cut_top(m.x, m.z)
				if nb > top_y + CUT_PLATE and nb < top_y + CUT_STEP:   # Stufe zur hoeheren Platte: bis an deren Unterseite zu, sonst schaut darunter das Gelaende heraus
					tt = nb - CUT_PLATE + 0.01
					prev_top = tt
					inset = out_n * -0.01   # knapp vor der Schnittkante des Gelaendes, deren Rand sonst als Haarlinie durchscheint
				else:
					var beyond := maxf(nb - CUT_PLATE, top_y)
					tt = minf(tt, beyond)
					prev_top = minf(prev_top, beyond)
			if i > 0 and (tt > top_y + 0.02 or prev_top > top_y + 0.02):
				any = true
				var shift := basis.inverse() * inset
				var v0 := prev_l + shift + Vector3(0, top_y - piece["pos"].y, 0)
				var v1 := local_l + shift + Vector3(0, top_y - piece["pos"].y, 0)
				var base := verts.size()
				verts.append_array([v0, v1, local_l + shift + Vector3(0, tt - piece["pos"].y, 0), prev_l + shift + Vector3(0, prev_top - piece["pos"].y, 0)])
				for k in 4:
					norms.append(out_n)
				idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
			prev_h = th
			prev_l = local_l
	if not any:
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## T82: Unterbau unter einer Bodenplatte, die ueber dem Gelaende steht: massiver Holzsockel (lokal) von der Plattenunterseite bis 0,3 m unter den tiefsten
## Gelaendepunkt der Grundflaeche, rundum 0,1 m eingerueckt. {c, s} oder leer (Platte liegt auf, Luecke <= SUPPORT_MIN_GAP). Gratis (siehe docs/TICKETS.md T82).
const SUPPORT_MIN_GAP := 0.05
const SUPPORT_DEPTH := 0.3

## T476: support_of tastete bei JEDEM Aufruf 25 Geländepunkte je Quader ab, und boxes_of ruft es für jedes Bodenteil in jedem Strahl, im Fadenkreuz und bei
## Interact (je Bild, alle Bauteile). Das Ergebnis haengt nur an Gelaende, Kennung, Lage und Drehung - das Gelaende aendert sich zur Laufzeit nicht -, also
## wird es je (Gelaende, Kennung, Lage, Drehung) einmal gerechnet. Eine verschobene/gedrehte Platte bekommt einen neuen Schluessel; die Rueckgabe ist eine Kopie.
var _support_cache := {}

func support_of(piece: Dictionary) -> Dictionary:
	var r := Recipes.find(piece["id"])
	if r.is_empty() or not Recipes.is_floor(r) or terrain == null or r.get("elevated", false):   # T106: Decke ohne Sockel
		return {}
	var key := [terrain.get_instance_id(), piece["id"], piece["pos"], piece["rot"]]
	var hit: Variant = _support_cache.get(key)
	if hit != null:
		return (hit as Dictionary).duplicate()
	var res := support_of_slow(piece)
	if _support_cache.size() >= 4096:
		_support_cache.clear()
	_support_cache[key] = res
	return res.duplicate()

## Referenz (so war support_of bis T475): nur fuer die Pruefung und als Rechenweg des Zwischenspeichers.
func support_of_slow(piece: Dictionary) -> Dictionary:
	var r := Recipes.find(piece["id"])
	if r.is_empty() or not Recipes.is_floor(r) or terrain == null or r.get("elevated", false):   # T106: Decke ohne Sockel
		return {}
	var tmin := 1e9
	for b in _world_boxes(r, piece["pos"], piece["rot"]):
		for iz in 5:
			for ix in 5:
				var x: float = lerpf(b[0].x, b[1].x, float(ix) / 4.0)
				var z: float = lerpf(b[0].z, b[1].z, float(iz) / 4.0)
				tmin = minf(tmin, terrain.height_at(x, z))
	var gap: float = piece["pos"].y - tmin
	if gap <= SUPPORT_MIN_GAP:
		return {}
	var fb: Dictionary = r["boxes"][0]
	var h := gap + SUPPORT_DEPTH
	return {"c": Vector3(fb["c"].x, -h * 0.5, fb["c"].z), "s": Vector3(fb["s"].x - 0.2, h, fb["s"].z - 0.2), "support": true}

func piece_by_uid(uid: int) -> Dictionary:
	_reg_check()
	return objects.get_obj(_oid(uid)).get("state", {})

# ---------------------------------------------------------------- T434: Register als Ort der Module

func _oid(uid: int, seg_key := "") -> StringName:
	return StringName("module:%s:%d" % [seg_key if seg_key != "" else seg, uid])

func _seg_of(p: Dictionary) -> String:
	return str(p.get("seg", seg))

func _reg_add(p: Dictionary) -> void:
	pieces.append(p)
	objects.spawn_ref(&"module", _seg_of(p), p["pos"], p, str(p["uid"]))

func _reg_del(p: Dictionary) -> void:
	objects.remove(_oid(int(p["uid"]), _seg_of(p)))
	var k := pieces.find(p)
	if k >= 0:
		pieces.remove_at(k)

## Ersetzt alle Module dieses Segments (Spielstand, Segmentwechsel, Hub): Register leeren, neu eintragen; `pieces` ist danach dieselbe Reihenfolge.
func _reg_set(list: Array[Dictionary]) -> void:
	objects.clear(&"module")
	pieces = list
	for p in pieces:
		objects.spawn_ref(&"module", _seg_of(p), p["pos"], p, str(p["uid"]))

func _reg_move(p: Dictionary, pos: Vector3) -> void:
	p["pos"] = pos
	objects.move(_oid(int(p["uid"]), _seg_of(p)), pos)

## Pruefungen und Werkzeuge haengen Module noch direkt an `pieces`: stimmt die Zahl nicht mit dem Register, wird nachgetragen (Register ist danach wieder gleich der Sicht).
func _reg_check() -> void:
	if objects.count(&"module") != pieces.size():
		objects.clear(&"module")
		for p in pieces:
			objects.spawn_ref(&"module", _seg_of(p), p["pos"], p, str(p["uid"]))

## Alle Module als Datensaetze fuer den Spielstand - aus dem Register gelesen, in Setzreihenfolge.
func module_records() -> Array:
	_reg_check()
	var out := []
	for o in objects.query(seg, &"module"):
		out.append(Savegame.record_of(o["state"], seg))
	return out

# ---------------------------------------------------------------- Raster und Snap

static func snap_grid(v: float) -> float:
	return snappedf(v, GRID)

static func _up_to_grid_y(v: float) -> float:
	return ceilf(v / GRID_Y - 0.0001) * GRID_Y

## Ergebnis: {pos: Vector3 (Fußpunkt-Mitte), rot: int 0..3}.
func snap(id: StringName, aim: Vector3, rotation: int) -> Dictionary:
	var r := Recipes.find(id)
	if r.get("ridge", false):
		return _snap_ridge(aim, rotation)   # T180
	if r.get("crown", false):
		return _snap_crown(aim, rotation)   # T180
	if r.get("wall_mount", false):
		var wm := _wall_mount(aim)
		return wm if not wm.is_empty() else {"pos": aim, "rot": rotation, "no_wall": true}
	if r.get("bridge", false):
		return _snap_bridge(aim, rotation)   # T190
	if r.get("jetty", false):
		return _snap_jetty(aim, rotation)   # T190
	if r["place"] == &"free":
		if r.get("on_table", false):
			var tt := _tabletop_at(aim.x, aim.z, aim.y)
			if not tt.is_empty():
				return {"pos": Vector3(snappedf(tt["x"], 0.05), tt["y"], snappedf(tt["z"], 0.05)), "rot": rotation}
		return _snap_free(aim, rotation, r)
	if r["place"] == &"wall":
		return _snap_wall(r, aim, rotation)
	return _snap_floor(r, aim, rotation)

const FREE_GRID := 0.5

## T190: Bruecke (6 m lokal entlang z): beide Enden auf trockenem Ufer, Hoehenunterschied hoechstens BRIDGE_MAX_DY; die Fahrbahn (Oberkante pos.y + 0,3)
## liegt 5 cm ueber dem hoeheren Ende. {pos, rot} oder mit "no_banks".
## T380: Ragt die Grundflaeche des Moduls (alle Boxen, 3 x 3 Punkte) ins fliessende Wasser?
func in_river(r: Dictionary, pos: Vector3, rot: int) -> bool:
	if terrain == null or terrain.rivers == null:
		return false
	var turn := Basis(Vector3.UP, rot * PI * 0.5)
	for b: Dictionary in r["boxes"]:
		var c: Vector3 = b["c"]
		var h: Vector3 = b["s"] * 0.5
		for dx: float in [-1.0, 0.0, 1.0]:
			for dz: float in [-1.0, 0.0, 1.0]:
				var q := pos + turn * (c + Vector3(h.x * dx, 0.0, h.z * dz))
				if terrain.rivers.wet(q.x, q.z):
					return true
	return false

const BRIDGE_HALF := 3.0
const BRIDGE_MAX_DY := 0.6
func _snap_bridge(aim: Vector3, rotation: int) -> Dictionary:
	var x := snappedf(aim.x, FREE_GRID)
	var z := snappedf(aim.z, FREE_GRID)
	var axis := Basis(Vector3.UP, rotation * PI * 0.5) * Vector3(0, 0, BRIDGE_HALF)
	var ends := [Vector2(x + axis.x, z + axis.z), Vector2(x - axis.x, z - axis.z)]
	var hs := []
	var dry := true
	for e: Vector2 in ends:
		var h := terrain.height_at(e.x, e.y)
		hs.append(h)
		dry = dry and h >= terrain.water_surface_at(e.x, e.y)
	var top: float = maxf(hs[0], hs[1])
	var out := {"pos": Vector3(x, top + 0.05 - 0.3, z), "rot": rotation}
	if not dry or absf(float(hs[0]) - float(hs[1])) > BRIDGE_MAX_DY:
		out["no_banks"] = true
	return out

## T190: Holzsteg (4 m lokal entlang z): ein Ende ueber Wasser (mindestens 0,3 m tief), das andere am Ufer, das hoechstens STEP_UP ueber den Bohlen liegt.
## Bohlen-Oberkante 0,45 m ueber dem Wasserspiegel. {pos, rot} oder mit "no_shore".
const JETTY_HALF := 2.0
const JETTY_DECK := 0.25   ## Mitte der Bohlen ueber dem Wasserspiegel (Bohlen 0,2 m dick): T210 Oberkante 0,35 m
func _snap_jetty(aim: Vector3, rotation: int) -> Dictionary:
	var x := snappedf(aim.x, FREE_GRID)
	var z := snappedf(aim.z, FREE_GRID)
	var axis := Basis(Vector3.UP, rotation * PI * 0.5) * Vector3(0, 0, JETTY_HALF)
	var a := Vector2(x + axis.x, z + axis.z)
	var b := Vector2(x - axis.x, z - axis.z)
	var wet := Vector2.INF
	var land := Vector2.INF
	for pair in [[a, b], [b, a]]:
		var w: Vector2 = pair[0]
		if terrain.water_surface_at(w.x, w.y) > terrain.height_at(w.x, w.y) + 0.3:
			wet = w
			land = pair[1]
			break
	var level := terrain.water_level if wet == Vector2.INF else terrain.water_surface_at(wet.x, wet.y)
	var out := {"pos": Vector3(x, level + JETTY_DECK, z), "rot": rotation}
	if wet == Vector2.INF:
		out["no_shore"] = true
		return out
	var hl := terrain.height_at(land.x, land.y)
	if hl < terrain.water_surface_at(land.x, land.y) or hl > level + JETTY_DECK + 0.1 + 0.6:
		out["no_shore"] = true
	return out

var weather: Weather   ## T181: Windrichtung fuer die Rauchsaeule des Raeucherwerks (null: Vorgabe)

## T180: Dachgrat: Firstkante (lokal +x-Kante oben, PrismMesh left_to_right = 1) der naechsten Dachschraege unter dem Zielpunkt. {pos, rot} oder {no_ridge}.
func _snap_ridge(aim: Vector3, rotation: int) -> Dictionary:
	var best := {}
	var bd := 2.5
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if pr["shape"] != &"slope" or pr["place"] != &"floor":
			continue
		var basis := Basis(Vector3.UP, p["rot"] * PI * 0.5)
		var b: Dictionary = pr["boxes"][0]
		var edge: Vector3 = p["pos"] + basis * Vector3(b["c"].x + b["s"].x * 0.5, b["c"].y + b["s"].y * 0.5, b["c"].z)
		var d := Vector2(aim.x - edge.x, aim.z - edge.z).length() + absf(aim.y - edge.y) * 0.5
		if d < bd:
			bd = d
			best = {"pos": edge - Vector3(0, 0.1, 0), "rot": int(p["rot"]) % 2}
	return best if not best.is_empty() else {"pos": aim, "rot": rotation, "no_ridge": true}

## T180: Zinnenaufsatz: Oberkante der naechsten Wand (gleiche Kante, gleiche Drehung). {pos, rot, wall_uid} oder {no_wall}.
func _snap_crown(aim: Vector3, rotation: int) -> Dictionary:
	var best := {}
	var bd := 2.5
	for p in pieces:
		var pr := recipe_of(p)
		if pr["place"] != &"wall" or pr["shape"] != &"box" or Recipes.has_leaf(pr) or pr.get("crown", false):
			continue
		var top: float = p["pos"].y + Recipes.height(pr)
		var basis := Basis(Vector3.UP, p["rot"] * PI * 0.5)
		var q: Vector3 = basis.inverse() * (aim - p["pos"])
		if absf(q.x) > 2.2 or absf(q.z) > 1.2 or aim.y < top - 1.5 or aim.y > top + 1.5:
			continue
		var d := absf(q.z) + absf(aim.y - top) * 0.5
		if d < bd:
			bd = d
			best = {"pos": Vector3(p["pos"].x, top, p["pos"].z), "rot": int(p["rot"]), "wall_uid": int(p["uid"])}
	return best if not best.is_empty() else {"pos": aim, "rot": rotation, "no_wall": true}

## Freistehendes Modul (T35): 0,5-m-Raster in XZ, Fusspunkt auf Gelaende oder auf dem begehbaren Boden unter dem Zielpunkt.
func _snap_free(aim: Vector3, rotation: int, r: Dictionary = {}) -> Dictionary:
	var x := snappedf(aim.x, FREE_GRID)
	var z := snappedf(aim.z, FREE_GRID)
	var y := ground_at(x, z)   # T538
	var surf := surface_at(x, z, aim.y + 0.4)
	if surf > -INF:
		y = maxf(y, surf)
	if r.get("stack", false):
		# T219: Stapelbares freies Modul (Steinpfeiler) steht auf der Oberkante eines anderen stapelbaren freien Moduls, auf dessen Oberkante der Zielpunkt zeigt
		var st := _free_stack_top_at(x, z, aim.y)
		if st > -INF:
			y = maxf(y, st)
	if r.get("walk", false):
		# T142: Treppen stehen auf der Ebene, auf die der Zielpunkt zeigt, auch mitten im Treppenloch (dort hat die Decke keine Box, surface_at fiele eine Ebene tiefer).
		var storey := _storey_top_at(x, z, aim.y)
		if not is_nan(storey):
			y = maxf(y, storey)
	if r.get("vane", false):
		y = maxf(y, _vane_top_at(x, z, aim.y))
	return {"pos": Vector3(x, y, z), "rot": rotation}

## T482: Die Wetterfahne sitzt auch oben auf Zaun, Gatter, Pfeiler und Dachschraege: hoechste Box-Oberkante bzw. Dachflaeche unter (x, z) (0,15 m Spiel fuer duenne Latten), die
## hoechstens 0,6 m um die Zielhoehe liegt. Platten liefert schon surface_at. -INF = keine.
func _vane_top_at(x: float, z: float, aim_y: float) -> float:
	var best := -INF
	for p in pieces:
		var pr := Recipes.find(p["id"])
		var slope: bool = pr["shape"] == &"slope"
		if (pr["place"] != &"free" and not slope) or pr.get("vane", false) or absf(p["pos"].x - x) > 2.0 or absf(p["pos"].z - z) > 2.0:
			continue
		var boxes := _world_boxes(pr, p["pos"], p["rot"])
		for k in boxes.size():
			var wb: Array = boxes[k]
			if x < wb[0].x - 0.15 or x > wb[1].x + 0.15 or z < wb[0].z - 0.15 or z > wb[1].z + 0.15:
				continue
			var top: float = wb[1].y
			if slope:   # wie rain_cover_into: Grat an der +x-Kante des Prismas
				var b: Dictionary = pr["boxes"][k]
				var q: Vector3 = Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse() * Vector3(x - p["pos"].x, 0, z - p["pos"].z)
				top = wb[0].y + clampf((q.x - b["c"].x) / b["s"].x + 0.5, 0.0, 1.0) * (wb[1].y - wb[0].y)
			if absf(top - aim_y) <= 0.6:
				best = maxf(best, top)
	return best

## T219: Oberkante der obersten Box eines stapelbaren FREIEN Moduls (Steinpfeiler), die (x, z) im Grundriss enthaelt und hoechstens 0,3 m um `aim_y` liegt
## (der Zielpunkt zeigt auf diese Flaeche, nicht auf den Schaft darunter). -INF = keins.
func _free_stack_top_at(x: float, z: float, aim_y: float) -> float:
	var best := -INF
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if pr["place"] != &"free" or not pr["stack"] or absf(p["pos"].x - x) > 2.0 or absf(p["pos"].z - z) > 2.0:
			continue
		var local: Vector3 = Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse() * Vector3(x - p["pos"].x, 0, z - p["pos"].z)
		for b: Dictionary in pr["boxes"]:
			var top: float = p["pos"].y + b["c"].y + b["s"].y * 0.5
			if absf(top - aim_y) <= 0.3 and absf(local.x - b["c"].x) <= b["s"].x * 0.5 and absf(local.z - b["c"].z) <= b["s"].z * 0.5:
				best = maxf(best, top)
	return best

## T142: Oberkante der Deckenplatte (Flaechenmodul, 4 x 4 m inkl. Loch), deren Grundflaeche (x, z) enthaelt und die hoechstens 0,4 m ueber dem Zielpunkt liegt, aber nicht
## weiter als 0,6 m darunter (sonst ist die Ebene darunter gemeint). NAN = keine.
func _storey_top_at(x: float, z: float, aim_y: float) -> float:
	var best := NAN
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if pr["place"] != &"floor" or not pr["stack"] or absf(p["pos"].x - x) > 2.0 or absf(p["pos"].z - z) > 2.0:
			continue
		var top: float = p["pos"].y + Recipes.height(pr)
		if top > aim_y + 0.4 or top < aim_y - 0.6:
			continue
		if is_nan(best) or top > best:
			best = top
	return best

## T45: Oberkante einer Tischplatte unter (x, z) bei Zielhoehe aim_y (-INF = keine). Liefert {y, x, z} mit auf die Platte geklemmten Koordinaten.
func _tabletop_at(x: float, z: float, aim_y: float) -> Dictionary:
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if not pr.get("tabletop", false):
			continue
		var box: Array = _world_boxes(pr, p["pos"], p["rot"])[0]
		var top: float = box[1].y
		if absf(aim_y - top) > 0.5:
			continue
		var m := 0.12
		if x >= box[0].x - 0.1 and x <= box[1].x + 0.1 and z >= box[0].z - 0.1 and z <= box[1].z + 0.1:
			return {"y": top, "x": clampf(x, box[0].x + m, box[1].x - m), "z": clampf(z, box[0].z + m, box[1].z - m)}
	return {}

func _snap_wall(r: Dictionary, aim: Vector3, rotation: int) -> Dictionary:
	var a := Vector2(aim.x, aim.z)
	var best_score := 1e9
	var best := {}
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if pr["place"] != &"floor" or pr["shape"] != &"box":
			continue
		if aim.y < p["pos"].y - 0.5 or aim.y > p["pos"].y + 3.5:
			continue
		var c := Vector2(p["pos"].x, p["pos"].z)
		for e in [
			[c + Vector2(0, 2), c + Vector2(-2, 2), c + Vector2(2, 2), 0],
			[c + Vector2(0, -2), c + Vector2(-2, -2), c + Vector2(2, -2), 0],
			[c + Vector2(2, 0), c + Vector2(2, -2), c + Vector2(2, 2), 1],
			[c + Vector2(-2, 0), c + Vector2(-2, -2), c + Vector2(-2, 2), 1]]:
			var cp := Geometry2D.get_closest_point_to_segment(a, e[1], e[2])
			var d := a.distance_to(cp)
			# Mehrere Böden übereinander: die Ebene, auf die der Zielpunkt zeigt, gewinnt.
			var score := d + absf(aim.y - (p["pos"].y + 0.25))
			if d < SNAP_DIST and score < best_score:
				best_score = score
				best = {"pos": Vector3(e[0].x, p["pos"].y + 0.25, e[0].y), "rot": e[3]}
	if not best.is_empty():
		return best
	var x := snap_grid(aim.x)
	var z := snap_grid(aim.z)
	# Erdboden: Fußpunkt auf Geländehöhe in der Wandmitte (Auflage), 0,25-m-Raster.
	return {"pos": Vector3(x, snappedf(terrain.height_at(x, z), GRID_Y), z), "rot": rotation}

func _snap_floor(r: Dictionary, aim: Vector3, rotation: int) -> Dictionary:
	var c := Vector2(snap_grid(aim.x), snap_grid(aim.z))
	var sup := _support_piece(aim)
	var y := NAN
	if not sup.is_empty():
		y = sup["pos"].y + Recipes.height(Recipes.find(sup["id"]))
		var sr := Recipes.find(sup["id"])
		if sr["place"] == &"wall":
			# Auf einer Wand liegt das Modul bündig an der Wandkante, auf der Seite des Zielpunkts.
			var along := Basis(Vector3.UP, sup["rot"] * PI * 0.5) * Vector3(0, 0, 1)
			var side := signf((aim - sup["pos"]).dot(along))
			var off := along * 2.0 * (side if side != 0.0 else 1.0)
			c = Vector2(snap_grid(sup["pos"].x + off.x), snap_grid(sup["pos"].z + off.z))
	if is_nan(y):
		# Mittel aus Mitte und Ecken: am Hang halb eingegraben statt halb schwebend.
		var h := terrain.height_at(c.x, c.y)
		for o in [Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2)]:
			h += terrain.height_at(c.x + o.x, c.y + o.y)
		y = snappedf(h / 5.0, GRID_Y)
	# Überlappung mit Modulen gleicher Art und Höhe: bündig an die Kante rücken.
	for pass_i in 3:
		var moved := false
		for p in pieces:
			var pr := Recipes.find(p["id"])
			if pr["id"] != r["id"]:
				continue
			# Gleiche Ebene: Höhe passt, oder am Gelände zielt der Spieler auf Höhe des Nachbarn.
			var level_ok := absf(p["pos"].y - y) <= 0.2 or (sup.is_empty() and absf(aim.y - p["pos"].y) <= 3.0)
			if not level_ok:
				continue
			var dx: float = c.x - p["pos"].x
			var dz: float = c.y - p["pos"].z
			if absf(dx) < FLUSH - 0.01 and absf(dz) < FLUSH - 0.01:
				var ax: float = aim.x - p["pos"].x
				var az: float = aim.z - p["pos"].z
				if absf(ax) >= absf(az):
					c.x = p["pos"].x + FLUSH * (1.0 if ax >= 0.0 else -1.0)
				else:
					c.y = p["pos"].z + FLUSH * (1.0 if az >= 0.0 else -1.0)
				moved = true
		if not moved:
			break
	# T388: Eine Ebene je Deck. Beruehrt die neue Platte (Kante an Kante) Platten gleicher Art, deren Hoehe nicht mehr als DECK_TOL vom
	# Gelaendewert abweicht, uebernimmt sie die Hoehe des Decks, dessen AELTESTE Platte die kleinste uid hat (kein Wegdriften in einer
	# Kette: das Deck hat genau eine Hoehe, die der ersten Platte). Ueber DECK_TOL bleibt die Stufe (Klippe). Nicht auf einer Auflage.
	if sup.is_empty():
		var ref := deck_level_for(r["id"], c, y)
		if not is_nan(ref):
			y = ref
	return {"pos": Vector3(c.x, y, c.y), "rot": rotation}

var seam_cull := true   ## T388: false = alte Netze (Vergleichsbilder der Pruefung)

## T388: Naehte zwischen Platten derselben Ebene: Stirnflaeche und Kantenrundung entfallen (kein heller/dunkler Steg an der Stosslinie).
func seam_mask(p: Dictionary) -> int:
	var inv := Basis(Vector3.UP, int(p["rot"]) * PI * 0.5).inverse()
	var mask := 0
	for q in pieces:
		if q["id"] != p["id"] or q["uid"] == p["uid"] or absf(q["pos"].y - p["pos"].y) > 0.01:
			continue
		var d: Vector3 = q["pos"] - p["pos"]
		if absf(d.x) > FLUSH + 0.01 or absf(d.z) > FLUSH + 0.01 or absf(d.length() - FLUSH) > 0.01:
			continue
		var l: Vector3 = inv * d
		if l.x > FLUSH - 0.01:
			mask |= 1
		elif l.x < -FLUSH + 0.01:
			mask |= 2
		elif l.z > FLUSH - 0.01:
			mask |= 4
		elif l.z < -FLUSH + 0.01:
			mask |= 8
	return mask

func _refresh_seam(p: Dictionary) -> void:
	var r := recipe_of(p)
	if not Recipes.is_floor(r) or not _nodes.has(p["uid"]) or r["boxes"].size() != 1:
		return
	var n: Node3D = _nodes[p["uid"]]
	var mi := n.get_child(0) as MeshInstance3D
	if mi == null:
		return
	var joined := seam_mask(p)
	_fit_support(p, joined)
	var mask := joined if seam_cull else 0
	if int(mi.get_meta("seam", 0)) == mask and mi.has_meta("seam"):
		return
	mi.set_meta("seam", mask)
	if mask == 0 and not bevel:
		mi.mesh = _plain_box(r["boxes"][0]["s"])
	else:
		mi.mesh = bevel_box(r["boxes"][0]["s"], BEVEL_K if bevel else 0.0, mask)

## T538: Der Sockel (T82) ist rundum 0,1 m eingerueckt; am Stoss zweier Platten einer Ebene reicht er bis an die Kante, sonst klafft dort ein 0,2 m breiter Schlitz.
func _fit_support(p: Dictionary, joined: int) -> void:
	var sm := (_nodes[p["uid"]] as Node3D).get_node_or_null("Support") as MeshInstance3D
	if sm == null:
		return
	var sup := support_of(p)
	var size: Vector3 = sup["s"]
	var c: Vector3 = sup["c"]
	for k in 4:
		if joined & (1 << k):
			var d: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][k]
			size += d.abs() * 0.1
			c += d * 0.05
	(sm.mesh as BoxMesh).size = size
	sm.position = c

## Naehte der Platte bei `pos` und ihrer vier Nachbarn neu bestimmen (nach Setzen, Entfernen, Verschieben, Laden).
func _refresh_seams_near(pos: Vector3) -> void:
	for p in pieces:
		var dx := absf(p["pos"].x - pos.x)
		var dz := absf(p["pos"].z - pos.z)
		if dx <= FLUSH + 0.01 and dz <= FLUSH + 0.01:
			_refresh_seam(p)
			if not _filling:
				_refresh_cut(p)   # T538: am Stoss zweier Platten steht kein Erdstreifen

const DECK_TOL := 1.25   ## T388: halbe Wandhoehe; bis hierhin wird nie gestuft

## T388: Beruehrt die Platte bei (cx, cz) die Platte `a` Kante an Kante (auch versetzt um bis zu 2 m, wie im Ziegelmuster)?
static func _touches(a: Vector3, cx: float, cz: float) -> bool:
	var dx := absf(cx - a.x)
	var dz := absf(cz - a.z)
	# Kante an Kante, auch versetzt (Ziegelmuster): ein Stueck der Kante gemeinsam
	return (absf(dx - FLUSH) < 0.01 and dz < FLUSH - 0.01) or (absf(dz - FLUSH) < 0.01 and dx < FLUSH - 0.01)

## T388: uids des Decks von `start` (verbundene Platten gleicher Art und gleicher Hoehe, Kante an Kante).
func deck_of(start: Dictionary) -> Array:
	var members := [start]
	var seen := {int(start["uid"]): true}
	var i := 0
	while i < members.size():
		var a: Dictionary = members[i]
		i += 1
		for p in pieces:
			if seen.has(int(p["uid"])) or p["id"] != start["id"]:
				continue
			if absf(p["pos"].y - start["pos"].y) > 0.01 or not _touches(a["pos"], p["pos"].x, p["pos"].z):
				continue
			seen[int(p["uid"])] = true
			members.append(p)
	return members

## T388: Hoehe, die eine neue Platte `id` bei Mitte `c` und Gelaendehoehe `y_terrain` uebernimmt (NAN = keine: eigene Hoehe).
func deck_level_for(id: StringName, c: Vector2, y_terrain: float) -> float:
	var best_uid := 1 << 60
	var best_y := NAN
	for p in pieces:
		if p["id"] != id or not _touches(p["pos"], c.x, c.y) or absf(p["pos"].y - y_terrain) > DECK_TOL:
			continue
		for m in deck_of(p):
			if int(m["uid"]) < best_uid:
				best_uid = int(m["uid"])
				best_y = m["pos"].y
	return best_y

## Stapelbares Modul, auf dessen Oberkante `aim` liegt (Höhe auf 0,3 m genau); leer = keins.
func _support_piece(aim: Vector3) -> Dictionary:
	var best := {}
	var best_top := -1e9
	for p in pieces:
		var pr := Recipes.find(p["id"])
		if not pr["stack"]:
			continue
		var top: float = p["pos"].y + Recipes.height(pr)
		if absf(aim.y - top) > 0.3:
			continue
		if _inside_footprint(pr, p, aim, 0.3) and top > best_top:
			best = p
			best_top = top
	return best

func _inside_footprint(pr: Dictionary, p: Dictionary, q: Vector3, margin: float) -> bool:
	var local: Vector3 = Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse() * (q - p["pos"])
	for b: Dictionary in pr["boxes"]:
		if absf(local.x - b["c"].x) <= b["s"].x * 0.5 + margin and absf(local.z - b["c"].z) <= b["s"].z * 0.5 + margin:
			return true
	return false

## Belegt: Flächenmodule (Boden, Dach) dürfen sich nicht im Raum überschneiden, egal welcher
## Art (Grundfläche und Höhenbereich überlappen); Wände nur nicht doppelt auf derselben Kante.
func _occupied(r: Dictionary, pos: Vector3, rotation: int, ignore_uid: int = -1) -> bool:
	var h := Recipes.height(r)
	for p in pieces:
		if p["uid"] == ignore_uid:
			continue
		var pr := Recipes.find(p["id"])
		if (r.get("ridge", false) or r.get("vane", false)) and pr["shape"] == &"slope":
			continue   # T180: der Grat liegt auf den Schraegen
		if r["place"] == &"free" or pr["place"] == &"free":
			if flue_through and ((r["id"] == FLUE_ID and (pr["place"] == &"floor" or pr.get("ridge", false))) or (pr["id"] == FLUE_ID and (r["place"] == &"floor" or r.get("ridge", false)))):
				if not _boxes_overlap(_flue_body(), pos if r["id"] == FLUE_ID else p["pos"], rotation if r["id"] == FLUE_ID else p["rot"], pr if r["id"] == FLUE_ID else r, p["pos"] if r["id"] == FLUE_ID else pos, p["rot"] if r["id"] == FLUE_ID else rotation):
					continue   # T202: der Schacht geht durch Decke und Dach; nur der Kaminkoerper unter dem Schacht belegt Platz
				return true
			# T35: freistehende Module belegen ihren Raum: jede Box-Ueberschneidung (nicht blosses Beruehren) zaehlt
			if _boxes_overlap(r, pos, rotation, pr, p["pos"], p["rot"]):
				return true
			continue
		if pr["place"] != r["place"]:
			continue
		var dx: float = absf(pos.x - p["pos"].x)
		var dz: float = absf(pos.z - p["pos"].z)
		if r["place"] == &"floor":
			var lo := maxf(pos.y, p["pos"].y)
			var hi := minf(pos.y + h, p["pos"].y + Recipes.height(pr))
			if dx < FLUSH - 0.01 and dz < FLUSH - 0.01 and hi - lo > 0.01:
				return true
		elif absf(p["pos"].y - pos.y) <= 0.2 and dx < 0.01 and dz < 0.01 and (p["rot"] - rotation) % 2 == 0:
			return true
	return false

## T53: Regen-/Schneeabdeckung. Traegt die Oberflaeche aller abdeckenden Module (Flaechenmodule: Boeden, Daecher;
## Module mit "seals": Fenster) in eine Hoehenkarte ein: Zelle (i, j) deckt xz = origin + (i + 0.5, j + 0.5) * cell.
## Wert = Oberflaechenhoehe (Schraegen folgen der Dachflaeche), Maximum ueber alle Module; leer = -1000.
func rain_cover_into(img: Image, origin: Vector2, cell: float) -> void:
	var n := img.get_width()
	var ext := float(n) * cell
	for p in pieces:
		var pr := recipe_of(p)
		if pr["place"] != &"floor" and not pr.get("seals", false):
			continue
		var pp: Vector3 = p["pos"]
		if pp.x < origin.x - 6.0 or pp.x > origin.x + ext + 6.0 or pp.z < origin.y - 6.0 or pp.z > origin.y + ext + 6.0:
			continue
		var inv := Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse()
		var wbs := _world_boxes(pr, pp, p["rot"])
		for k in pr["boxes"].size():
			var b: Dictionary = pr["boxes"][k]
			var wb: Array = wbs[k]
			var i0 := clampi(int(floor((wb[0].x - origin.x) / cell)), 0, n - 1)
			var i1 := clampi(int(floor((wb[1].x - origin.x) / cell)), 0, n - 1)
			var j0 := clampi(int(floor((wb[0].z - origin.y) / cell)), 0, n - 1)
			var j1 := clampi(int(floor((wb[1].z - origin.y) / cell)), 0, n - 1)
			var sl: bool = pr["shape"] == &"slope"
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					var wx := origin.x + (float(i) + 0.5) * cell
					var wz := origin.y + (float(j) + 0.5) * cell
					if pr.get("seals", false):
						# duenne Module (Fenster 0,25 m) decken jede Zelle, die sie beruehren, nicht nur Zellmitten
						if origin.x + float(i) * cell >= wb[1].x or origin.x + float(i + 1) * cell <= wb[0].x or origin.y + float(j) * cell >= wb[1].z or origin.y + float(j + 1) * cell <= wb[0].z:
							continue
					elif wx < wb[0].x or wx > wb[1].x or wz < wb[0].z or wz > wb[1].z:
						continue
					var y: float = wb[1].y
					if sl:
						var q: Vector3 = inv * (Vector3(wx, 0.0, wz) - Vector3(pp.x, 0.0, pp.z))
						var u := clampf((q.x - b["c"].x) / b["s"].x + 0.5, 0.0, 1.0)   # PrismMesh left_to_right = 1: Grat an der +x-Kante
						y = wb[0].y + u * (wb[1].y - wb[0].y)
					if y > img.get_pixel(i, j).r:
						img.set_pixel(i, j, Color(y, 0, 0))
	for g in roof_groups():   # T427
		var e := RoofGroups.eaves(g)
		for j in range(clampi(int(floor((e.position.y - origin.y) / cell)), 0, n - 1), clampi(int(floor((e.end.y - origin.y) / cell)), 0, n - 1) + 1):
			for i in range(clampi(int(floor((e.position.x - origin.x) / cell)), 0, n - 1), clampi(int(floor((e.end.x - origin.x) / cell)), 0, n - 1) + 1):
				var y := RoofGroups.height(g, origin.x + (float(i) + 0.5) * cell, origin.y + (float(j) + 0.5) * cell)
				if y > img.get_pixel(i, j).r:
					img.set_pixel(i, j, Color(y, 0, 0))

## T202: Kaminkoerper ohne Schacht (Boxen unterhalb FLUE_BASE) - darf nicht in Decke/Dach stecken.
static func _flue_body() -> Dictionary:
	var r := Recipes.find(FLUE_ID).duplicate(true)
	r["boxes"] = (r["boxes"] as Array).filter(func(b): return float(b["c"].y) + float(b["s"].y) * 0.5 <= FLUE_BASE + 0.01)
	return r

## Welt-AABBs der Rezeptboxen bei Position/Viertelturn (Boxen bleiben achsparallel).
static func _world_boxes(r: Dictionary, pos: Vector3, rotation: int) -> Array:
	var basis := Basis(Vector3.UP, rotation * PI * 0.5)
	var out := []
	for b: Dictionary in r["boxes"]:
		var c: Vector3 = pos + basis * (b["c"] as Vector3)
		var s: Vector3 = b["s"]
		if rotation % 2 != 0:
			s = Vector3(s.z, s.y, s.x)
		out.append([c - s * 0.5, c + s * 0.5])
	return out

static func _boxes_overlap(ar: Dictionary, apos: Vector3, arot: int, br: Dictionary, bpos: Vector3, brot: int) -> bool:
	var eps := 0.01
	for a in _world_boxes(ar, apos, arot):
		for b in _world_boxes(br, bpos, brot):
			if a[0].x < b[1].x - eps and a[1].x > b[0].x + eps and a[0].y < b[1].y - eps and a[1].y > b[0].y + eps and a[0].z < b[1].z - eps and a[1].z > b[0].z + eps:
				return true
	return false

# ---------------------------------------------------------------- Strahl

## Marschiert einen Strahl bis Gelände oder Modul. {hit, point, uid (-1 = Gelände)}.
func raycast(origin: Vector3, dir: Vector3) -> Dictionary:
	return _raycast_in(origin, dir, _pieces_near_ray(origin, dir, REACH + 0.2))

## T476: Referenz (alle Bauteile je Schritt, so war raycast bis T475). Nur fuer die Pruefung: sie vergleicht beide Wege Strahl fuer Strahl.
func raycast_slow(origin: Vector3, dir: Vector3) -> Dictionary:
	return _raycast_in(origin, dir, pieces)

## T476: Bauteile, deren Huellkugel (Mittelpunkt p["pos"], Radius = groesster Abstand einer Quaderecke) die Strecke origin -> origin + dir * len beruehrt.
## Verlustfrei: ein Punkt der Strecke liegt nur in einem Bauteil, dessen Kugel die Strecke schneidet; die Reihenfolge der Liste bleibt, es gewinnt wie bisher
## das erste. Messung (Strahl nach oben ins Freie, 80 Bauteile, kopflos): 220 ms -> 2,2 ms; im Hub bei 72 Bauteilen 468 ms (T476). Jeder Schritt prueft nur noch die Naehe.
func _pieces_near_ray(origin: Vector3, dir: Vector3, len: float) -> Array:
	var seg := dir * len
	var seg2 := seg.length_squared()
	var out: Array = []
	for p in pieces:
		var c: Vector3 = p["pos"]
		var u := 0.0 if seg2 <= 0.0 else clampf((c - origin).dot(seg) / seg2, 0.0, 1.0)
		var r := _bound_of(p) + 1.0e-3
		if (origin + seg * u).distance_squared_to(c) <= r * r:
			out.append(p)
	return out

## Hoechster Abstand vom Bauteil-Ursprung zu einem Punkt seiner Quader (Drehung um die Hochachse aendert ihn nicht).
func _bound_of(p: Dictionary) -> float:
	var rad := 0.0
	for b: Dictionary in boxes_of(p):
		rad = maxf(rad, (b["c"] as Vector3).length() + (b["s"] as Vector3).length() * 0.5)
	return rad

func _raycast_in(origin: Vector3, dir: Vector3, plist: Array) -> Dictionary:
	var step := 0.1
	var prev := origin
	var t := 0.0
	while t < REACH:
		t += step
		var p := origin + dir * t
		var uid := _piece_at_point_in(plist, p)
		var ground := _in_ground(p)
		if uid >= 0 or ground:
			var lo := prev
			var hi := p
			for i in 6:
				var mid := lo.lerp(hi, 0.5)
				var inside := _piece_at_point_in(plist, mid) >= 0 or _in_ground(mid)
				if inside:
					hi = mid
				else:
					lo = mid
			return {"hit": true, "point": lo, "uid": uid}
		prev = p
	return {"hit": false, "point": origin + dir * REACH, "uid": -1}

## Auswahl zum Entfernen: das Modul unter dem Fadenkreuz. Anders als raycast() zählt ein Modul
## auch dann, wenn das Gelände den Strahl zuerst trifft, solange der Strahl das Modul höchstens
## PICK_SLACK (Strahllänge) hinter dem Geländetreffer schneidet. Sonst wären Böden, die am Hang
## halb eingegraben liegen (Geländehöhe über ihrer Oberkante), nicht anwählbar.
const PICK_SLACK := 1.5

func pick(origin: Vector3, dir: Vector3) -> int:
	var hit := raycast(origin, dir)
	if hit["uid"] >= 0:
		return hit["uid"]
	var t_ground := origin.distance_to(hit["point"]) if hit["hit"] else REACH
	var best := -1
	var best_t := minf(t_ground + PICK_SLACK, REACH)
	for p in pieces:
		var pr := Recipes.find(p["id"])
		var inv := Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse()
		var o: Vector3 = inv * (origin - p["pos"])
		var d: Vector3 = inv * dir
		for b: Dictionary in boxes_of(p):
			var t := _ray_box(o - b["c"], d, b["s"] * 0.5)
			if t >= 0.0 and t <= best_t:
				best = p["uid"]
				best_t = t
	return best

## T457: Sieht das Auge bei `eye` den Punkt `at`? Verdeckt wird von jedem Modulquader (Scheibe, Wand, Tuerblatt in seiner Stellung, Boden) und vom
## Gelaende. Ueber einem Boden zaehlt das Gelaende nicht: in einer Platte am Hang ist es ausgeschnitten (T66).
func sees(eye: Vector3, at: Vector3) -> bool:
	var dist := eye.distance_to(at)
	if dist < 0.05:
		return true
	var dir := (at - eye) / dist
	for p in pieces:
		if (p["pos"] as Vector3).distance_to(eye) > dist + SHELTER_NEAR:
			continue
		var inv := Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse()
		var o: Vector3 = inv * (eye - p["pos"])
		var d: Vector3 = inv * dir
		for b: Dictionary in boxes_of(p):
			var t := _ray_box(o - b["c"], d, b["s"] * 0.5)
			if t > 0.001 and t < dist:   # t = 0: das Auge steckt selbst im Quader
				return false
	if terrain == null:
		return true
	var s := 0.2
	while s < dist - 0.1:
		var q := eye + dir * s
		if q.y < terrain.height_at(q.x, q.z) - 0.02 and surface_at(q.x, q.z, q.y) == -INF:
			return false
		s += 0.2
	return true

## T457: Ein Ziel mit Fusspunkt `feet` und Treffhoehe `mid` ist zu sehen, wenn Mitte, oberer oder unterer Teil frei liegen.
func sees_body(eye: Vector3, feet: Vector3, mid: float) -> bool:
	for h: float in [mid, mid * 1.5, minf(0.25, mid)]:
		if sees(eye, feet + Vector3(0, h, 0)):
			return true
	return false

## Eintrittsabstand t >= 0 eines Strahls in einen Quader um den Ursprung, oder -1.
static func _ray_box(o: Vector3, d: Vector3, half: Vector3) -> float:
	var t0 := 0.0
	var t1 := 1e9
	for a in 3:
		if absf(d[a]) < 1e-9:
			if absf(o[a]) > half[a]:
				return -1.0
			continue
		var ta := (-half[a] - o[a]) / d[a]
		var tb := (half[a] - o[a]) / d[a]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return -1.0
	return t0

func _piece_at_point(q: Vector3) -> int:
	return _piece_at_point_in(pieces, q)

func _piece_at_point_in(plist: Array, q: Vector3) -> int:
	for p in plist:
		var local: Vector3 = Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse() * (q - p["pos"])
		for b: Dictionary in boxes_of(p):
			var d: Vector3 = (local - b["c"]).abs()
			if d.x <= b["s"].x * 0.5 and d.y <= b["s"].y * 0.5 and d.z <= b["s"].z * 0.5:
				return p["uid"]
	return -1

# ---------------------------------------------------------------- Darstellung / Eingabe

func hud_text() -> String:
	var t := ""
	if active:
		t = "[BAUEN] %s%s (R dreht, 1-%d waehlt, LMB setzt, RMB entfernt)\nKosten: %s" % [Recipes.find(selected)["name"], (" (Schraege nach aussen)" if Recipes.find(selected)["shape"] == &"slope" and Recipes.find(selected)["place"] == &"floor" and not rot_manual else (" (an Wand zielen: haengt)" if Recipes.find(selected).has("wall_variant") else "")), mini(Recipes.menu().size(), 9), _cost_text(Recipes.find(selected)["cost"])]
		if message != "":
			t += "\n" + message
		if unsupported_count() > 0:
			t += "\n%d Modul(e) ohne Auflage (rot)" % unsupported_count()
	else:
		t = "[B] bauen"
	return t

func _cost_text(miss: Dictionary) -> String:
	var names := {&"wood": "Holz", &"stone": "Stein", &"fiber": "Faser", &"wax": "Wachs"}
	names.merge(Seasons.SEASONAL_NAMES)   # T76
	names.merge(GameUi.MAT_NAMES)   # T187: auch die Beute (Wolfsfell, Schattenzahn, Steinsplitter ...) - seit T166 stand dort der Bezeichner (wolf_pelt)
	var parts: Array[String] = []
	for m: StringName in miss:
		parts.append("%s %d%s" % [names.get(m, str(m)), miss[m], Seasons.season_note(m)])
	return ", ".join(parts)

## T85/Fase: Box mit "angefasten" Kanten im Licht, ohne Polygone: gleiche 24 Vertices und 12 Dreiecke wie BoxMesh, aber die Vertexnormalen sind an den Ecken
## um BEVEL_K zur Ecke hin geneigt; ueber die Flaeche interpoliert hellt/dunkelt das die Randzonen wie eine kleine Rundung. Silhouette und Kollision bleiben exakt kantig.
## `bevel` schaltet den Vergleichsrender (vor der Fase).
static var bevel := true
const BEVEL_K := 0.45

static func _plain_box(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm

## T388: `hidden` (Bits 1 = +x, 2 = -x, 4 = +z, 8 = -z): diese Seitenflaechen entfallen (Stoss an eine Platte derselben Ebene), die Kantenneigung dorthin auch.
static func bevel_box(size: Vector3, k: float = BEVEL_K, hidden: int = 0) -> ArrayMesh:
	var h := size * 0.5
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var faces := [
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK],
		[Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
		[Vector3.RIGHT, Vector3.BACK, Vector3.UP],
		[Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
		[Vector3.BACK, Vector3.LEFT, Vector3.UP],
		[Vector3.FORWARD, Vector3.RIGHT, Vector3.UP],
	]
	var hid := []
	for bit in [[1, Vector3.RIGHT], [2, Vector3.LEFT], [4, Vector3.BACK], [8, Vector3.FORWARD]]:
		if hidden & int(bit[0]) != 0:
			hid.append(bit[1])
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		if hid.has(n):
			continue
		var base := verts.size()
		for su in [-1.0, 1.0]:
			for sv in [-1.0, 1.0]:
				var corner_dir: Vector3 = u * su + v * sv   # Richtung zur Ecke in der Flaechenebene
				for hd: Vector3 in hid:
					if corner_dir.dot(hd) > 0.0:
						corner_dir -= hd * corner_dir.dot(hd)   # T388: zur Naht hin keine Kantenrundung
				var p: Vector3 = n * (h * n.abs()).length() + u * (h * u.abs()).length() * su + v * (h * v.abs()).length() * sv
				verts.append(p)
				norms.append((n + corner_dir * k).normalized())
				uvs.append(Vector2(su * 0.5 + 0.5, sv * 0.5 + 0.5))
		# Reihenfolge der vier Ecken (su,sv): (-,-) (-,+) (+,-) (+,+); Dreiecke im Uhrzeigersinn von aussen
		var flip := (u.cross(v)).dot(n) > 0.0
		if flip:
			idx.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
		else:
			idx.append_array([base, base + 2, base + 1, base + 1, base + 2, base + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _make_node(r: Dictionary, color: Color, alpha: float) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.roughness = 0.9
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var kind := PieceMaterial.kind_of(r)   # T52: eine Materiallogik fuer Module, Moebel, Tuerblatt, Werkbank
	if alpha >= 1.0:
		PieceMaterial.apply(mat, kind)
	if r.get("on_fire", false):   # T372: statt der Quader der sichtbare Topf
		var pv := PotView.new()
		pv.build(color, alpha)
		root.add_child(pv)
		return root
	for b: Dictionary in r["boxes"]:
		if b.get("rotor", false):   # T429: das Rad ersetzt diese Quader im Bild (die Kollision bleibt)
			continue
		var mi := MeshInstance3D.new()
		if r["shape"] == &"slope":
			var pm := PrismMesh.new()
			pm.size = b["s"]
			pm.left_to_right = 1.0
			mi.mesh = pm
		else:
			mi.mesh = bevel_box(b["s"]) if bevel else _plain_box(b["s"])
		mi.position = b["c"]
		mi.material_override = mat
		if b.get("glass", false):
			# T57: Glasscheibe: durchsichtig, leicht bläulich, ohne Maserung, wird von _tint nicht umgefaerbt (keep)
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(0.62, 0.80, 0.90, 0.22 * alpha)
			gm.roughness = 0.05
			gm.metallic_specular = 0.8
			gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gm.cull_mode = BaseMaterial3D.CULL_DISABLED
			gm.set_meta("keep", true)
			gm.set_meta("glass", true)
			mi.material_override = gm
		elif b.has("color"):
			# Box mit eigener Farbe (z. B. Fachwerk: Gefach hell, Balken dunkel); _tint laesst sie in Ruhe, solange gestuetzt
			var cm := StandardMaterial3D.new()
			var bc: Color = b["color"]
			cm.albedo_color = Color(bc.r, bc.g, bc.b, alpha)
			cm.roughness = 0.9
			cm.set_meta("keep", true)
			if alpha < 1.0:
				cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			else:
				PieceMaterial.apply(cm, b.get("material", kind))   # T406: Einfassung aus Holz, Flaeche aus Erde
			mi.material_override = cm
		if b.get("emit", false):
			var em := StandardMaterial3D.new()
			em.albedo_color = Color(1.0, 0.75, 0.35, alpha)
			em.emission_enabled = true
			em.emission = Color(1.0, 0.6, 0.2)
			em.emission_energy_multiplier = 2.0
			if b.get("ember", false):
				# T396: Glutbett statt leuchtendem gelbem Wuerfel - dunkles Rot, die Flamme sitzt darueber
				em.albedo_color = Color(0.45, 0.10, 0.04, alpha)
				em.emission = Color(1.0, 0.22, 0.05)
				em.emission_energy_multiplier = 0.9
			if alpha < 1.0:
				em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mi.material_override = em
			if alpha >= 1.0:
				mi.set_meta("emit", true)
		root.add_child(mi)
	var rotor := MillRotor.make(r.get("id", &""), alpha)   # T429: Fluegelrad bzw. Wasserrad
	if rotor != null:
		root.add_child(rotor)
	if r.get("vane", false):   # T482: drehbarer Pfeil auf dem Mast
		root.add_child(WeatherVane.make(alpha))
	if r.has("light") and alpha >= 1.0:
		var lt: Dictionary = r["light"]
		var ol := OmniLight3D.new()
		ol.name = "Light"
		ol.position = lt["c"]
		ol.light_energy = lt["energy"]
		ol.omni_range = lt["range"]
		ol.light_color = lt["color"]
		ol.shadow_enabled = false
		root.add_child(ol)
	if Recipes.has_leaf(r):
		# Tuerblatt: Drehpunkt an der Angel, Mesh daran (T38). Zustand/Winkel setzt _spawn_node.
		var leaf: Dictionary = r["leaf"]
		var pivot := Node3D.new()
		pivot.name = "Leaf"
		pivot.position = leaf["hinge"]
		var lm := StandardMaterial3D.new()
		var lc: Color = leaf["color"]
		lm.albedo_color = Color(lc.r, lc.g, lc.b, alpha)
		lm.roughness = 0.9
		if alpha < 1.0:
			lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		else:
			PieceMaterial.apply(lm, r.get("leaf_material", kind))   # T179: Tuerblatt identisch in jedem Rahmen
		if leaf.has("parts"):   # T458: Gatterfluegel aus Riegeln, Latten und Baendern (ohne Knauf)
			for part: Dictionary in leaf["parts"]:
				var pm := lm
				if part.has("color"):
					pm = lm.duplicate()
					var pc: Color = part["color"]
					pm.albedo_color = Color(pc.r, pc.g, pc.b, alpha)
					pm.albedo_texture = null
				var mp := MeshInstance3D.new()
				var bmp := BoxMesh.new()
				bmp.size = part["s"]
				mp.mesh = bmp
				mp.position = part["c"] - leaf["hinge"]
				mp.material_override = pm
				pivot.add_child(mp)
			root.add_child(pivot)
			return root
		var mi2 := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = leaf["closed"]["s"]
		mi2.mesh = bm2
		mi2.position = leaf["closed"]["c"] - leaf["hinge"]
		mi2.material_override = lm
		pivot.add_child(mi2)
		# T89: Knauf: ein Messingstab quer durch das Blatt, ragt auf beiden Seiten heraus (ein zusaetzliches Mesh je Tuer)
		var knob := MeshInstance3D.new()
		knob.name = "Knob"
		var kb := BoxMesh.new()
		var ls: Vector3 = leaf["closed"]["s"]
		kb.size = Vector3(0.14, 0.14, ls.z + 0.24)
		knob.mesh = kb
		knob.position = leaf["closed"]["c"] - leaf["hinge"] + Vector3(ls.x * 0.5 - 0.3, -0.1, 0.0)
		var km := StandardMaterial3D.new()
		km.albedo_color = Color(0.78, 0.60, 0.22, alpha)
		km.metallic = 0.6
		km.roughness = 0.35
		km.set_meta("keep", true)
		if alpha < 1.0:
			km.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		knob.material_override = km
		pivot.add_child(knob)
		root.add_child(pivot)
	return root

## T52: Maserung aller gebauten Teile ein-/ausschalten (Vergleichsrender, Tests). Neue Teile folgen `PieceMaterial.enabled`.
func set_piece_texture(on: bool) -> void:
	PieceMaterial.enabled = on
	for uid in _nodes:
		for c in (_nodes[uid] as Node3D).get_children():
			var nodes: Array = [c]
			if c is Node3D and not c is MeshInstance3D:
				nodes = c.get_children()   # Tuerblatt-Drehpunkt
			for mi in nodes:
				if mi is MeshInstance3D and (mi as MeshInstance3D).material_override is StandardMaterial3D:
					PieceMaterial.set_textured((mi as MeshInstance3D).material_override as StandardMaterial3D, on)

func _spawn_node(piece: Dictionary) -> void:
	var r := recipe_of(piece)   # T179
	var n := _make_node(r, r["color"], 1.0)
	add_child(n)
	n.position = piece["pos"]
	n.rotation.y = piece["rot"] * PI * 0.5
	_nodes[piece["uid"]] = n
	if r.get("on_fire", false):   # T372: Gestell nur, wenn der Topf erhoeht haengt (alte Toepfe am Boden: ohne)
		(n.get_node("PotView") as PotView).crane.visible = (piece["pos"] as Vector3).y - terrain.height_at(piece["pos"].x, piece["pos"].z) > 0.25
	if r.has("light"):
		_apply_lamp(n, r)
	if r.get("material", &"") == PieceMaterial.SOIL:   # T406: Schollen auf der Beetflaeche (ohne Kollision)
		n.add_child(BedLook.clods(int(piece["uid"])))
	if r.has("snow"):   # T210: Schneebelag (ohne Kollision), sichtbar nach der Schneeregel aus T200
		var sm := MeshInstance3D.new()
		sm.name = "Snow"
		var bm := BoxMesh.new()
		bm.size = r["snow"]["s"]
		sm.mesh = bm
		sm.position = r["snow"]["c"]
		sm.material_override = _snow_material()
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(sm)
		sm.visible = deck_snow(piece["pos"].y + float(r["snow"]["c"].y)) > 0.5
	if r.has("smoke"):   # T197: duenne Kamin-Fahne (SmokePlume) statt der dichten CPU-Partikel
		var cs := SmokePlume.chimney()
		cs.weather = weather
		cs.position = r["smoke"]["c"]
		n.add_child(cs)
	if r.get("vane", false):
		(n.get_node(WeatherVane.NODE) as WeatherVane).weather = weather
	if r.has("light") and FireAnim.has_flame(piece["id"]):   # T385: bewegte Flamme, flackerndes Licht
		var fa := FireAnim.new()
		fa.setup(self, piece, r)
		n.add_child(fa)
	if r.get("incense", false):   # T181: winzige Rauchsaeule ueber der Glutspitze (Box mit "emit"), Wind aus weather
		var sp := SmokePlume.incense()
		sp.weather = weather
		for b: Dictionary in r["boxes"]:
			if b.get("emit", false):
				sp.position = b["c"] + Vector3(0, b["s"].y * 0.5, 0)
		n.add_child(sp)
	_spawn_cut(n, piece)
	_refresh_seams_near(piece["pos"])   # T388
	var sup := support_of(piece)
	if not sup.is_empty():
		var sm := MeshInstance3D.new()   # T82: Unterbau (Holzsockel) bis zum Gelaende
		sm.name = "Support"
		var sb := BoxMesh.new()
		sb.size = sup["s"]
		sm.mesh = sb
		sm.position = sup["c"]
		var smat := StandardMaterial3D.new()
		var sc: Color = r["color"]
		smat.albedo_color = Color(sc.r * 0.78, sc.g * 0.78, sc.b * 0.78)
		smat.roughness = 0.95
		smat.set_meta("keep", true)
		PieceMaterial.apply(smat, PieceMaterial.WOOD)
		sm.material_override = smat
		n.add_child(sm)
		if _nodes.has(piece["uid"]):
			_fit_support(piece, seam_mask(piece))   # T538
	if Recipes.has_leaf(r):
		var target := _leaf_target(piece)
		_leaves[piece["uid"]] = {"pivot": n.get_node("Leaf"), "angle": target}  # beim Setzen/Laden ohne Animation im Zielzustand
		(n.get_node("Leaf") as Node3D).rotation.y = target

var _filling := false   ## T538: beim Laden stehen alle Platten schon in der Liste, die Streifen der Nachbarn stimmen sofort

func _spawn_cut(n: Node3D, piece: Dictionary) -> void:
	var cut := cut_mesh_of(piece)
	if cut == null:
		return
	var cm := MeshInstance3D.new()   # T82: Schnittwand: Erdstreifen zwischen Plattenoberseite und Hang (siehe cut_mesh_of)
	cm.name = "Cut"
	cm.mesh = cut
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.36, 0.29, 0.19)
	cmat.roughness = 1.0
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cmat.set_meta("keep", true)
	cm.material_override = cmat
	n.add_child(cm)

## T538: Streifen einer Platte neu, wenn sich ihre Nachbarn geaendert haben.
func _refresh_cut(p: Dictionary) -> void:
	if not _nodes.has(p["uid"]):
		return
	var r := Recipes.find(p["id"])
	if r.is_empty() or not Recipes.is_floor(r) or r.get("elevated", false):
		return
	var n: Node3D = _nodes[p["uid"]]
	var old := n.get_node_or_null("Cut")
	if old != null:
		n.remove_child(old)
		old.queue_free()
	_spawn_cut(n, p)

# ---------------------------------------------------------------- Tuerblatt (T38)

var _leaves := {}   ## uid -> {pivot: Node3D, angle: aktueller Winkel (rad)}

func _leaf_target(piece: Dictionary) -> float:
	return float(Recipes.find(piece["id"])["leaf"]["angle"]) if piece.get("open", false) else 0.0

## Aktueller sichtbarer Drehwinkel des Blattes (rad); 0 = geschlossen. NAN ohne Tuerblatt.
func door_angle(uid: int) -> float:
	return float(_leaves[uid]["angle"]) if _leaves.has(uid) else NAN

## Dreht alle Blaetter um dt Sekunden auf ihren Zielwinkel (gleichmaessig, DOOR_SWING_S fuer den vollen Weg).
func advance_doors(dt: float) -> void:
	_door_clock += dt
	for uid in _leaves:
		var p := piece_by_uid(uid)
		if p.is_empty():
			continue
		var st: Dictionary = _leaves[uid]
		var full := absf(float(Recipes.find(p["id"])["leaf"]["angle"]))
		var step := full / DOOR_SWING_S * dt
		st["angle"] = move_toward(float(st["angle"]), _leaf_target(p), step)
		if is_instance_valid(st["pivot"]):
			(st["pivot"] as Node3D).rotation.y = st["angle"]

## T54-Nachtrag: Modul unter dem Kreuz. Erstes Modul, das der Strahl innerhalb Aim.REACH trifft; zaehlt nur, wenn es ein Tuerblatt
## ist (Rahmen samt Oeffnung als ein Quader) oder ein Bienenkorb mit mindestens einem Wachs. {uid, kind (door/hive), t}, uid = -1 sonst.
## Ein Modul davor (Wand, Tisch) verdeckt das Ziel dahinter.
func aimed_piece(origin: Vector3, dir: Vector3) -> Dictionary:
	var best := {"uid": -1, "kind": &"none", "t": 1e9}
	var best_t := Aim.REACH
	for p in pieces:
		var pr := Recipes.find(p["id"])
		var inv := Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse()
		var o: Vector3 = inv * (origin - p["pos"])
		var d: Vector3 = inv * dir
		var boxes: Array = [pr["leaf"].get("aim_box", Aim.DOOR_BOX)] if Recipes.has_leaf(pr) else boxes_of(p)
		for b: Dictionary in boxes:
			var t := _ray_box(o - b["c"], d, b["s"] * 0.5)
			if t >= 0.0 and t <= best_t:
				best_t = t
				if Recipes.has_leaf(pr):
					best = {"uid": p["uid"], "kind": &"door", "t": t}
				elif p.has("wax") and (hive_stock(p["uid"]) >= 1 or hive_honey(p["uid"]) >= 1):
					best = {"uid": p["uid"], "kind": &"hive", "t": t}
				elif pr.get("bed", false):
					best = {"uid": p["uid"], "kind": &"bed", "t": t}
				else:
					best = {"uid": -1, "kind": &"none", "t": 1e9}   # verdeckt, aber kein Ziel
	return best

## T89: Grosszuegiges Zielen auf Tueren: Tuer im Kegel um den Blick (DOOR_AIM_ANGLE Grad) und bis DOOR_AIM_REACH m (Kamera bis Tuermitte), von beiden Seiten.
## Eine Wand/ein Modul, das der Strahl vorher trifft, verdeckt die Tuer. {uid, t} (t = Abstand zur Tuermitte) oder uid -1.
const DOOR_AIM_REACH := 5.0
const DOOR_AIM_ANGLE := 25.0
const DOOR_LOCK_S := 0.4   ## Sperrzeit nach dem Umschalten per Eingabe (kein Hin-und-Her bei Doppeldruck)

func door_in_view(origin: Vector3, dir: Vector3) -> Dictionary:
	var best := {"uid": -1, "t": 1e9}
	var cos_lim := cos(deg_to_rad(DOOR_AIM_ANGLE))
	for p in pieces:
		if not Recipes.has_leaf(Recipes.find(p["id"])):
			continue
		var center: Vector3 = p["pos"] + Vector3(0, float(Recipes.find(p["id"])["leaf"].get("aim_y", 1.5)), 0)
		var to: Vector3 = center - origin
		var dist := to.length()
		if dist > DOOR_AIM_REACH or dist < 0.05:
			continue
		if dir.dot(to / dist) < cos_lim:
			continue
		if dist < best["t"] and not _occluded_to(origin, to / dist, dist, p["uid"]):
			best = {"uid": p["uid"], "t": dist}
	return best

## Trifft der Strahl vor `dist` ein anderes Modul (nicht das Tuer-Stueck `except_uid`)?
func _occluded_to(origin: Vector3, dir: Vector3, dist: float, except_uid: int) -> bool:
	for p in pieces:
		if p["uid"] == except_uid:
			continue
		var pr := Recipes.find(p["id"])
		var inv := Basis(Vector3.UP, p["rot"] * PI * 0.5).inverse()
		var o: Vector3 = inv * (origin - p["pos"])
		var d: Vector3 = inv * dir
		for b: Dictionary in boxes_of(p):
			if b.get("glass", false):
				continue
			var t := _ray_box(o - b["c"], d, b["s"] * 0.5)
			if t >= 0.0 and t < dist - 0.6:
				return true
	return false

var _door_clock := 0.0
var _door_last := {}   ## uid -> Zeitpunkt (_door_clock) des letzten Umschaltens per Eingabe

## T89: Umschalten per Taste: wirkt im selben Aufruf (Zustand `open` und damit Kollision sofort; die Drehung ist nur Optik) und sperrt DOOR_LOCK_S lang gegen Doppeldruck.
## Gibt true, wenn umgeschaltet wurde (nicht bei Sperrzeit / Klemmen).
func press_door(uid: int, body: Vector3 = Vector3(INF, INF, INF)) -> bool:
	if _door_last.has(uid) and _door_clock - float(_door_last[uid]) < DOOR_LOCK_S:
		return false
	var before := bool(piece_by_uid(uid).get("open", false))
	toggle_door(uid, body)
	var changed := bool(piece_by_uid(uid).get("open", false)) != before
	if changed:
		_door_last[uid] = _door_clock
	return changed

## T458: Anzeigename des Blattes ("Tuer", "Gatter").
func leaf_label(uid: int) -> String:
	var p := piece_by_uid(uid)
	return "Tuer" if p.is_empty() else str(Recipes.find(p["id"]).get("leaf", {}).get("label", "Tuer"))

## Naechstes Tuerblatt in DOOR_REACH (waagerecht zur Rahmenmitte, hoechstens 2,5 m Hoehenunterschied) oder -1.
func nearest_door(p: Vector3) -> int:
	var best := -1
	var best_d := DOOR_REACH * DOOR_REACH
	for pc in pieces:
		if not Recipes.has_leaf(Recipes.find(pc["id"])):
			continue
		var d := Vector2(pc["pos"].x - p.x, pc["pos"].z - p.z).length_squared()
		if d <= best_d and absf(pc["pos"].y + 1.0 - p.y) <= 2.5:
			best_d = d
			best = pc["uid"]
	return best

## Ueberschneidet ein Koerper (Kreis r, Hoehe 1,5 m ab p.y) das GESCHLOSSENE Blatt? Dann darf nicht zugemacht werden.
func leaf_blocked_by(piece: Dictionary, p: Vector3, r: float = BODY_RADIUS) -> bool:
	var leaf: Dictionary = Recipes.find(piece["id"])["leaf"]["closed"]
	var local: Vector3 = Basis(Vector3.UP, piece["rot"] * PI * 0.5).inverse() * (p - piece["pos"])
	var q := Vector2(local.x - leaf["c"].x, local.z - leaf["c"].z)
	var half := Vector2(leaf["s"].x * 0.5, leaf["s"].z * 0.5)
	var cl := Vector2(clampf(q.x, -half.x, half.x), clampf(q.y, -half.y, half.y))
	if (q - cl).length() >= r:
		return false
	var lo: float = leaf["c"].y - leaf["s"].y * 0.5
	var hi: float = lo + leaf["s"].y
	return local.y < hi and local.y + 1.5 > lo

## Schaltet das Blatt um. Zumachen wird abgelehnt, solange `body` (optional) im Durchgang steht.
## Gibt den neuen Zustand zurueck (true = offen); bei Ablehnung/ohne Blatt den unveraenderten bzw. false.
func toggle_door(uid: int, body: Vector3 = Vector3(INF, INF, INF), r: float = BODY_RADIUS) -> bool:
	for pc in pieces:
		if pc["uid"] != uid:
			continue
		if not Recipes.has_leaf(Recipes.find(pc["id"])):
			return false
		if pc.get("open", false) and body.x != INF and leaf_blocked_by(pc, body, r):
			message = "%s klemmt: erst aus dem Durchgang treten" % leaf_label(uid)
			notice.emit(message)
			return true
		if net_active and net_set_open.is_valid():
			net_set_open.call(uid, not pc.get("open", false))   # T110: Zustand kommt mit der Hub-Bestaetigung zurueck
			return pc.get("open", false)
		pc["open"] = not pc.get("open", false)
		_cr_doors += 1   # T223
		message = ""
		door_toggled.emit(uid, pc["open"])
		return pc["open"]
	return false

func _clear_ghost() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
		_ghost_key = ""

## T388: Oberkante (Ebene) der Bodenplatte, die der Geist gerade zeigt; NAN = kein Boden im Ziel. Die Bauhilfe zeigt "Ebene 12,25 m".
var ghost_level := NAN

func _process(delta: float) -> void:
	roof_groups()   # T427: nach jeder Aenderung nachziehen (sonst nur ein Vergleich)
	if auto_animate:
		advance_doors(delta)
	if _burn_any:
		advance_burn(delta)
	_snow_t += delta
	if _snow_t >= 1.0:   # T210: Schnee auf Bruecke und Steg (einmal je Sekunde reicht, er waechst langsam)
		_snow_t = 0.0
		update_snow()
	if not active or camera == null:
		ghost_level = NAN
		_clear_ghost()
		return
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var hit := raycast(origin, dir)
	if not hit["hit"]:
		ghost_level = NAN
		if _ghost != null:
			_ghost.visible = false
		return
	var target := ghost_target(hit["point"])
	var plan: Dictionary = target["plan"]
	var s: Dictionary = target["snap"]
	var r := Recipes.find(target["id"])
	var ok: bool = plan["ok"]
	ghost_level = (s["pos"] as Vector3).y + Recipes.height(r) if Recipes.is_floor(r) else NAN   # T388: Deckhoehe fuer die Bauhilfe
	var key := "%s%s" % [target["id"], ok]
	if _ghost == null or _ghost_key != key:
		_clear_ghost()
		var gc := Color(0.3, 0.9, 0.3) if ok else Color(0.95, 0.2, 0.2)
		if r.get("carry_item", &"") == Glider.ITEM:   # T226: der echte Deltafluegel wie liegend, nicht die Rezept-Quader
			_ghost = Glider.drop_node(Color(gc.r, gc.g, gc.b, 0.45))
		else:
			_ghost = _make_node(r, gc, 0.45)
		_ghost_key = key
		add_child(_ghost)
	_ghost.visible = true
	_ghost.position = s["pos"]
	_ghost.rotation.y = float(s["yaw"]) if s.has("yaw") else (float(player.get("yaw")) if r.get("carry_item", &"") == Glider.ITEM and player != null else s["rot"] * PI * 0.5)

## Was der Geist bei Zielpunkt `aim` zeigt: {plan, snap}. Gesetzt wird genau `plan`
## (bzw. `snap`, wenn nicht setzbar) — Geist und gesetztes Modul teilen sich diese Quelle.
func ghost_target(aim: Vector3) -> Dictionary:
	if moving_uid >= 0:   # T141: der getragene Bau
		var mp := piece_by_uid(moving_uid)
		var mplan := _move_plan(aim, rot)
		return {"plan": mplan, "snap": {"pos": mplan["pos"], "rot": mplan["rot"]}, "id": mp["id"]}
	var vid := resolve_variant(selected, aim)
	var rr := effective_rot(selected, aim)
	var plan := _plan(vid, aim, rr)
	var s := plan if plan["ok"] or plan["replace_uid"] >= 0 else snap(vid, aim, rr)
	return {"plan": plan, "snap": s, "id": vid}

## Headless meldet der Display-Server nie "gefangen"; Tests setzen das Flag.
var force_captured := false

func _captured() -> bool:
	return force_captured or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		# T171: mit Vermittler vergibt E (Bienenkorb, Tuer, Bett) World._aim_offers; eigenstaendig wie bisher
		if event.physical_keycode == KEY_E and player != null and not blocked and not mediated:
			if camera != null:
				# Ziel per Blickstrahl (T54-Nachtrag): Tuer/Korb nur, wenn sie unter dem Kreuz liegen und das naechste Ziel sind
				var tgt := Aim.resolve(camera.global_position, -camera.global_transform.basis.z, gathering, self)
				if tgt["kind"] == &"hive":
					var got := collect_hive(tgt["id"])
					notice.emit("+%d Wachs" % got)
					get_viewport().set_input_as_handled()
					return
				if tgt["kind"] == &"door":
					press_door(tgt["id"], player.global_position)
					get_viewport().set_input_as_handled()
					return
				if tgt["kind"] == &"bed":
					sleep_in(tgt["id"])
					get_viewport().set_input_as_handled()
					return
			else:
				var hive := nearest_hive(player.global_position)
				if hive >= 0 and (hive_stock(hive) >= 1 or hive_honey(hive) >= 1):
					var got2 := collect_hive(hive)
					notice.emit("+%d Wachs" % got2)
					get_viewport().set_input_as_handled()
					return
				var door := nearest_door(player.global_position)
				if door >= 0:
					press_door(door, player.global_position)
					get_viewport().set_input_as_handled()  # E gehoert der Tuer: kein Ernten daneben
					return
		match event.physical_keycode:
			KEY_B:
				toggle_build()
			KEY_R:
				if active:
					rotate_piece()
			KEY_F:   # T141: Modul unter dem Fadenkreuz aufnehmen, zum Verschieben
				if active and moving_uid < 0 and camera != null and not blocked:
					var fuid := pick(camera.global_position, -camera.global_transform.basis.z)
					if fuid != -1:   # T513: lokal behaltene haben negative Kennungen
						begin_move(fuid)
			KEY_ESCAPE:
				if moving_uid >= 0:
					cancel_move()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				var all := Recipes.menu()
				var idx: int = event.physical_keycode - KEY_1
				if active and idx < all.size() and not Modals.any_open():   # T155
					select(all[idx]["id"])
	elif event is InputEventMouseButton and event.pressed and active \
			and _captured() and camera != null and not Modals.any_open():   # T192: Dialog offen (Heimstein-Menue u. a.) - nicht bauen
		var origin := camera.global_position
		var dir := -camera.global_transform.basis.z
		if event.button_index == MOUSE_BUTTON_LEFT:
			var hit := raycast(origin, dir)
			if hit["hit"]:
				primary_click(hit["point"])
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			secondary_click(pick(origin, dir))


# ---------------------------------------------------------------- Licht und Bienenkoerbe (T45)

const HIVE_REACH := 2.2
var _night := 1.0   ## 0 = Tag (Lichter aus) .. 1 = Nacht (voll an)

## Nachtanteil der Lichter (0 = Tag, 1 = Nacht), fuer das Flackern der Feuer (T385).
func night() -> float:
	return _night

## Tageslichtanteil 0..1 (TimeOfDay.daylight): nachts leuchten Fackel und Kerze, tagsueber sind sie aus.
func set_daylight(daylight: float) -> void:
	var n := 1.0 - smoothstep(0.05, 0.55, daylight)
	if is_equal_approx(n, _night):
		return
	_night = n
	for uid in _nodes:
		var r := Recipes.find(piece_by_uid(uid).get("id", &""))
		if r.has("light"):
			_apply_lamp(_nodes[uid], r)

func _apply_lamp(node: Node3D, r: Dictionary) -> void:
	var ol := node.get_node_or_null("Light") as OmniLight3D
	if ol != null:
		ol.light_energy = float(r["light"]["energy"]) * _night
		ol.visible = _night > 0.01
	for c in node.get_children():
		if c is MeshInstance3D and c.has_meta("emit"):
			((c as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = 2.0 * _night

## Aktuelle Lichtstaerke eines Moduls (0 = aus, NAN = hat kein Licht).
func light_energy(uid: int) -> float:
	if not _nodes.has(uid):
		return NAN
	var ol := (_nodes[uid] as Node3D).get_node_or_null("Light") as OmniLight3D
	return ol.light_energy if ol != null else NAN

## T74: Wasser am Ufer fuer ein Boot nahe `aim` (Boats.spot_near); ohne Boats-Verwaltung (Tests ohne Szene) direkt aus dem Gelaende.
var boats: Boats

func boat_spot(aim: Vector3) -> Dictionary:
	var helper := boats if boats != null else Boats.new()
	if helper.terrain == null:
		helper.terrain = terrain
	var out := helper.spot_near(aim)
	if boats == null:
		helper.free()
	return out

## T70: Bett. Zuletzt benutztes Bett = Aufwachpunkt nach einer Ohnmacht; die Welt legt beim Schlafen die Zeit auf den Morgen.
signal slept(uid: int)
const WAKE_OFFSET := 1.3   ## Aufwachpunkt neben dem Bett (lokal +x)
const MORNING_H := 6.0
var spawn_bed := -1

## Schlaeft im Bett `uid`: merkt es als Aufwachpunkt und meldet `slept`. false, wenn es kein Bett ist.
func sleep_in(uid: int) -> bool:
	var p := piece_by_uid(uid)
	if p.is_empty() or not Recipes.find(p["id"]).get("bed", false):
		return false
	spawn_bed = uid
	slept.emit(uid)
	return true

## Aufwachpunkt nach einer Ohnmacht: neben dem zuletzt benutzten Bett (falls es noch steht), sonst `fallback` (Startpunkt).
func wake_point(fallback: Vector3) -> Vector3:
	var p := piece_by_uid(spawn_bed) if spawn_bed >= 0 else {}
	if p.is_empty() or not Recipes.find(p["id"]).get("bed", false):
		return fallback
	var off := Basis(Vector3.UP, p["rot"] * PI * 0.5) * Vector3(WAKE_OFFSET, 0, 0)
	var q: Vector3 = p["pos"] + off
	q.y = maxf(ground_at(q.x, q.z), surface_at(q.x, q.z, p["pos"].y + 0.6))
	return q

## Uhrzeit nach dem Schlafen: naechster 06:00-Morgen (vor 06:00 noch am selben Tag). {day, hour}
static func morning_after(day: int, hour: float) -> Dictionary:
	return {"day": day + (1 if hour >= MORNING_H else 0), "hour": MORNING_H}

## Bienenkoerbe sammeln `per_hour` Wachs je Spielstunde bis `cap`. `rate` = Jahreszeitfaktor (T65, Seasons.wax_factor).
## `hive_rate` haelt den letzten Faktor fuer das HUD.
var hive_rate := 1.0

func tick_hives(hours: float, rate: float = 1.0, honey_season: bool = false) -> void:
	hive_rate = rate
	if honey_season:
		# T76/T387: im Fruehling und Sommer sammelt der Korb zusaetzlich Honig (unabhaengig von der Wachsrate)
		for p in pieces:
			if p.has("wax"):
				p["honey"] = minf(HONEY_CAP, float(p.get("honey", 0.0)) + HONEY_PER_HOUR * hours)
	if rate <= 0.0:
		return
	hours *= rate
	for p in pieces:
		if p.has("wax"):
			var pr: Dictionary = Recipes.find(p["id"])["produces"]
			p["wax"] = minf(float(pr["cap"]), float(p["wax"]) + float(pr["per_hour"]) * hours)

const HONEY_PER_HOUR := 0.25   ## T76/T539: Honig je Spielstunde in der Honigzeit (1 je 4 Spielstunden = 10 Echtminuten; bis T539 die Haelfte)
const HONEY_CAP := 3.0

func hive_honey(uid: int) -> int:
	return int(floor(float(piece_by_uid(uid).get("honey", 0.0)) + 1e-6))

func hive_stock(uid: int) -> int:
	return int(floor(float(piece_by_uid(uid).get("wax", 0.0)) + 1e-6))

## Nimmt das gesammelte Wachs mit (ganze Stuecke); Rest bleibt im Korb. Gibt die Menge zurueck.
func collect_hive(uid: int) -> int:
	var n := hive_stock(uid)
	var hn := hive_honey(uid)
	if n <= 0 and hn <= 0:
		return 0
	for p in pieces:
		if p["uid"] == uid:
			p["wax"] = float(p["wax"]) - n
			if hn > 0:
				p["honey"] = float(p["honey"]) - hn
	inventory.add(&"wax", n)
	if hn > 0:
		inventory.add(&"honey", hn)   # T76
		notice.emit("+%d Honig" % hn)
	return n

func nearest_hive(p: Vector3) -> int:
	var best := -1
	var best_d := HIVE_REACH * HIVE_REACH
	for pc in pieces:
		if not pc.has("wax"):
			continue
		var d := Vector2(pc["pos"].x - p.x, pc["pos"].z - p.z).length_squared()
		if d <= best_d and absf(pc["pos"].y - p.y) <= 2.5:
			best_d = d
			best = pc["uid"]
	return best
