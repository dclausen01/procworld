class_name Clothing
extends RefCounted

## T411: Kleidung. Drei Stuecke fuer die drei Koerperplaetze (BodyWindow, T412), herstellbar an der Werkbank, mit Waermewert in Kelvin.
## Angezogen zaehlt die Waerme SOFORT in die gefuehlte Temperatur (Frost.measure, T401): alle drei = +6 K, also beginnt "beissend" erst bei -11 Grad Luft statt -5.
## Stoffe: Faser (Wolle gibt es im Spiel nicht), Wolfsfell (`wolf_pelt`, das "Fell" des Tickets) und Leder (Gerben: Wolfsfell + Wasser, Verarbeiten).
## Ort: Besitz (`owned`) und Anziehen (`worn`: Platz -> Stueck) gehoeren dem Spieler und werden im Spielstand gespeichert. Im Koop geht NUR die Kennung der
## getragenen Stuecke ueber das Register (pos-Nachricht, Feld `wr`), damit Mitspieler es sehen; die Waerme rechnet jeder lokal (T422).

signal changed

const PIECES := {
	&"wool_coat": {"name": "Wollmantel", "slot": &"koerper", "warm": 3.0, "cost": {&"fiber": 4, &"leather": 2}, "color": Color(0.42, 0.20, 0.18), "unlock": {"art": &"werkbank"}},
	&"fur_cap": {"name": "Fellmuetze", "slot": &"kopf", "warm": 2.0, "cost": {&"wolf_pelt": 2, &"fiber": 1}, "color": Color(0.30, 0.22, 0.16), "unlock": {"art": &"werkbank"}},
	&"wool_gloves": {"name": "Wollhandschuhe", "slot": &"haende", "warm": 1.0, "cost": {&"fiber": 2, &"wolf_pelt": 1}, "color": Color(0.80, 0.78, 0.70), "unlock": {"art": &"werkbank"}},
}
const ORDER: Array[StringName] = [&"wool_coat", &"fur_cap", &"wool_gloves"]
const SLOTS: Array[StringName] = [&"kopf", &"koerper", &"haende"]

var inventory: Inventory
var builder: Builder
var owned := {}   ## Stueck-id -> true (hergestellt)
var worn := {&"kopf": &"", &"koerper": &"", &"haende": &""}   ## Platz -> Stueck-id (&"" = leer)
var message := ""

static func name_of(id: StringName) -> String:
	return str(PIECES[id]["name"]) if PIECES.has(id) else str(id)

static func recipe(id: StringName) -> Dictionary:
	return {"id": id, "name": PIECES[id]["name"], "cost": PIECES[id]["cost"], "unlock": PIECES[id]["unlock"]}

## Waerme aller angezogenen Stuecke (K).
func warmth() -> float:
	var w := 0.0
	for s: StringName in worn:
		var id: StringName = worn[s]
		if id != &"" and PIECES.has(id):
			w += float(PIECES[id]["warm"])
	return w

## {ok, reason}: reason "" / "Werkbank noetig" / "Fehlt: Leder 2" / "Schon hergestellt".
func craft_state(id: StringName) -> Dictionary:
	if not PIECES.has(id):
		return {"ok": false, "reason": "unbekannt"}
	if owned.has(id):
		return {"ok": false, "reason": "Schon hergestellt"}
	var ctx: Dictionary = builder.unlock_ctx() if builder != null else {}
	var lock := Unlocks.check(recipe(id), ctx)
	if not lock["ok"]:
		return {"ok": false, "reason": lock["reason"]}
	var miss := {}
	var cost: Dictionary = PIECES[id]["cost"]
	for m: StringName in cost:
		var lack: int = int(cost[m]) - inventory.count(m)
		if lack > 0:
			miss[m] = lack
	if not miss.is_empty():
		return {"ok": false, "reason": "Fehlt: " + CraftHints.text(miss, inventory)}
	return {"ok": true, "reason": ""}

## Stellt das Stueck her (zieht die Kosten ab, nie teilweise). Es liegt dann im Koerperfenster bereit, ist aber noch nicht angezogen.
func craft(id: StringName) -> bool:
	var st := craft_state(id)
	message = st["reason"]
	if not st["ok"]:
		return false
	var cost: Dictionary = PIECES[id]["cost"]
	for m: StringName in cost:
		inventory.items[m] = inventory.count(m) - int(cost[m])
	owned[id] = true
	message = "%s hergestellt - K oeffnet das Koerperfenster" % PIECES[id]["name"]
	changed.emit()
	return true

func is_worn(id: StringName) -> bool:
	return PIECES.has(id) and worn[PIECES[id]["slot"]] == id

## Anziehen (E im Koerperfenster). Ein anderes Stueck auf demselben Platz gibt es nicht (ein Stueck je Platz).
func put_on(id: StringName) -> bool:
	if not PIECES.has(id) or not owned.has(id):
		return false
	worn[PIECES[id]["slot"]] = id
	changed.emit()
	return true

func take_off(id: StringName) -> bool:
	if not is_worn(id):
		return false
	worn[PIECES[id]["slot"]] = &""
	changed.emit()
	return true

func toggle(id: StringName) -> bool:
	return take_off(id) if is_worn(id) else put_on(id)

## Kennung der getragenen Stuecke fuers Register (pos-Nachricht): "mantel,muetze" -> hier die ids, durch Komma getrennt, in fester Reihenfolge ("" = nackt).
func wear_code() -> String:
	var out: Array[String] = []
	for id in ORDER:
		if is_worn(id):
			out.append(str(id))
	return ",".join(out)

## Aus einem Register-Code nur bekannte Stuecke (der Hub prueft ebenfalls; der Client traut nichts).
static func parse_code(code: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for s in code.split(",", false):
		var id := StringName(s)
		if PIECES.has(id) and not out.has(id):
			out.append(id)
	return out

# ---------------------------------------------------------------- Spielstand

func to_dict() -> Dictionary:
	var w := {}
	for s: StringName in worn:
		w[str(s)] = str(worn[s])
	return {"owned": owned.keys().map(func(k): return str(k)), "worn": w}

## Aeltere Spielstaende ohne Feld: nichts besessen, nichts angezogen.
func restore(d: Dictionary) -> void:
	owned.clear()
	for s: StringName in SLOTS:
		worn[s] = &""
	for id in d.get("owned", []):
		if PIECES.has(StringName(id)):
			owned[StringName(id)] = true
	var w: Dictionary = d.get("worn", {})
	for s: StringName in SLOTS:
		var id := StringName(str(w.get(str(s), "")))
		if id != &"" and owned.has(id) and PIECES.has(id) and PIECES[id]["slot"] == s:
			worn[s] = id
	changed.emit()

# ---------------------------------------------------------------- Darstellung (Mitspieler)

## Teile der Figur im Ruheraum der Figur (BodyFigure: Fusssohlen bei y 0, Rumpf 0,90-1,48, Kopf bis 1,80), je mit dem Knochen, an dem sie haengen:
## Mantel (Rumpf und Oberarme verdickt), Muetze auf dem Kopf, Handschuhe an den Haenden. [Mitte, Groesse, Knochen, nur_mit_Armen]
const LOOK := {
	# Mantel offen (Mitte frei): Platten links/rechts und Ruecken, Oberkante 1,34 - Hemd in der Spielerfarbe bleibt an Schultern und im Spalt sichtbar
	&"wool_coat": [[Vector3(-0.125, 1.12, -0.02), Vector3(0.15, 0.44, 0.28), BodyFigure.SPINE, false], [Vector3(0.125, 1.12, -0.02), Vector3(0.15, 0.44, 0.28), BodyFigure.SPINE, false],
		[Vector3(0, 1.12, 0.075), Vector3(0.40, 0.44, 0.10), BodyFigure.SPINE, false],
		[Vector3(-0.18, 1.29, 0), Vector3(0.12, 0.34, 0.12), BodyFigure.UARM_L, true], [Vector3(0.18, 1.29, 0), Vector3(0.12, 0.34, 0.12), BodyFigure.UARM_R, true]],
	&"fur_cap": [[Vector3(0, 1.78, 0), Vector3(0.28, 0.12, 0.28), BodyFigure.HEAD, true]],
	&"wool_gloves": [[Vector3(-0.18, 0.82, 0), Vector3(0.11, 0.13, 0.11), BodyFigure.LARM_L, true], [Vector3(0.18, 0.82, 0), Vector3(0.11, 0.13, 0.11), BodyFigure.LARM_R, true]],
}

## EIN Mesh (an das Skelett der Figur geskinnt) mit allen getragenen Teilen (Vertexfarben); leer, wenn nichts getragen wird. `ego`: nur der Rumpf (der eigene Koerper hat
## in der Ego-Sicht weder Kopf noch Arme).
static func look_mesh(worn_ids: Array[StringName], ego := false) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var bones := PackedInt32Array()
	for id in ORDER:
		if not worn_ids.has(id):
			continue
		var col: Color = (PIECES[id]["color"] as Color).srgb_to_linear()
		for part in LOOK[id]:
			if ego and bool(part[3]):
				continue
			var before := v.size()
			_box(v, n, c, ix, part[0], part[1], col)
			for i in v.size() - before:
				bones.append(int(part[2]))
				bones.append(0)
				bones.append(0)
				bones.append(0)
	var m := ArrayMesh.new()
	if v.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	arr[Mesh.ARRAY_BONES] = bones
	var w := PackedFloat32Array()
	w.resize(v.size() * 4)
	for i in v.size():
		w[i * 4] = 1.0
	arr[Mesh.ARRAY_WEIGHTS] = w
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Einfacher Quader (12 Dreiecke, flach schattiert): die Kleidung braucht keine Feinunterteilung wie die Figur.
static func _box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, ctr: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var nrm := Vector3.ZERO
			nrm[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var w := Vector3.ZERO
			w[(ax + 2) % 3] = h[(ax + 2) % 3]
			var base := v.size()
			var f := ctr + nrm * h[ax]
			for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				v.append(f + u * q[0] + w * q[1])
				n.append(nrm)
				c.append(col)
			var order := [0, 2, 1, 0, 3, 2]   # Godot: im Uhrzeigersinn von aussen gesehen = Vorderseite
			if u.cross(w).dot(nrm) < 0.0:
				order = [0, 1, 2, 0, 2, 3]
			for o in order:
				ix.append(base + o)
