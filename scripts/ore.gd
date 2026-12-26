class_name Ore
extends Node

## T418 Teil B: Erzadern abbauen. Adern entstehen aus dem Seed (Caves._veins, 3-6 je Hoehle, je 3 Ernten); ihr Zustand `left` liegt im Weltobjekt-Register
## (Art `ore`, hub-autoritativ, T422). E an der Ader mit der Spitzhacke in der Hand: ein Hieb (MINE_S), dann 1 Erz ins Gepaeck (Eisen -> Eisenerz, Kohle -> Kohle,
## Kristall -> Kristall). Solo bucht der Client selbst (who = &"solo"), im Koop fragt er den Hub (ore_mine) und bucht erst nach dessen Antwort: zwei Spieler an
## derselben Ader ernten zusammen hoechstens 3 mal. Der Hub kennt keine Hoehlen, er zaehlt nur je (Segment, Hoehle, Ader).

signal mine_request(cave: int, vein: int)   ## Koop: der Welt-Knoten schickt ore_mine an den Hub
signal notice(msg: String)
signal mined(kind: StringName, cave: int, vein: int)

const REACH := 2.6
const ITEM := {&"iron": &"iron_ore", &"coal": &"coal", &"crystal": &"crystal"}
const NAME := {&"iron": "Eisenerz", &"coal": "Kohle", &"crystal": "Kristall"}

var cave_world: CaveWorld
var objects: WorldObjects
var inventory: Inventory
var hand: HandTool
var player: Node3D
var seg := "0_0"
var hub_mode := false          ## Koop: der Hub ist die Wahrheit
var _pending := {}             ## "cave:vein" -> Ticks (Anfrage unterwegs)
const ANSWER_MS := 4000        ## T508: so lange wartet die Ader auf die Antwort des Hubs, danach geht ein neuer Hieb
var _mining := {}              ## {cave, vein, t} laufender Hieb

func _init() -> void:
	name = "Ore"

func oid(cave: int, vein: int) -> StringName:
	return StringName("ore:%s:c%d_v%d" % [seg, cave, vein])

## Adern der Hoehlen als Objekte ins Register (idempotent; ein gespeicherter Zustand wird aufgelegt).
func setup() -> void:
	if cave_world == null or objects == null:
		return
	for ci in cave_world.caves.size():
		var c: Dictionary = cave_world.caves[ci]
		for vd: Dictionary in c["veins"]:
			var key := "c%d_v%d" % [int(c["id"]), int(vd["vein"])]
			objects.ensure(&"ore", seg, vd["pos"], {"cave": int(c["id"]), "vein": int(vd["vein"]), "ore": vd["kind"], "left": Caves.HARVESTS}, key)
			cave_world.set_vein_left(ci, int(vd["vein"]), left_of(int(c["id"]), int(vd["vein"])))

func left_of(cave: int, vein: int) -> int:
	var o := objects.get_obj(oid(cave, vein)) if objects != null else {}
	return int((o.get("state", {}) as Dictionary).get("left", 0))

func kind_of(cave: int, vein: int) -> StringName:
	var o := objects.get_obj(oid(cave, vein)) if objects != null else {}
	return StringName(str((o.get("state", {}) as Dictionary).get("ore", "")))

func _show(cave: int, vein: int) -> void:
	cave_world.set_vein_left(cave, vein, left_of(cave, vein))

func has_pick() -> bool:
	return hand != null and hand.owned.has(&"pickaxe") and hand.current == &"pickaxe"

## Angebote fuer den Vermittler: Adern in Reichweite (nur drinnen, nur nicht leere).
func offers() -> Array:
	var out := []
	if cave_world == null or not cave_world.inside or player == null or cave_world.active < 0:
		return out
	var c: Dictionary = cave_world.caves[cave_world.active]
	for vd: Dictionary in c["veins"]:
		var cave := int(c["id"])
		var vein := int(vd["vein"])
		var left := left_of(cave, vein)
		if left <= 0:
			continue
		var kind: StringName = vd["kind"]
		var txt := "%s abbauen (%d/%d)" % [NAME[kind], left, Caves.HARVESTS] if has_pick() else "%s - Spitzhacke in die Hand (Q)" % NAME[kind]
		out.append({"text": txt, "key": &"e", "pos": vd["pos"], "reach": REACH, "target": "ore%d_%d" % [cave, vein], "act": mine.bind(cave, vein)})
	return out

## Hieb beginnen (E). Ohne Spitzhacke in der Hand nur ein Hinweis.
func mine(cave: int, vein: int) -> void:
	if not has_pick():
		notice.emit("Spitzhacke noetig - herstellen, mit Q in die Hand")
		return
	if left_of(cave, vein) <= 0:
		notice.emit("Die Ader ist erschoepft")
		return
	if not _mining.is_empty() or Time.get_ticks_msec() - int(_pending.get("%d:%d" % [cave, vein], -ANSWER_MS)) < ANSWER_MS:
		return
	_mining = {"cave": cave, "vein": vein, "t": HandTool.MINE_S}
	hand.swing()

func advance(dt: float) -> void:
	if _mining.is_empty():
		return
	_mining["t"] = float(_mining["t"]) - dt
	if float(_mining["t"]) > 0.0:
		return
	var cave: int = _mining["cave"]
	var vein: int = _mining["vein"]
	_mining = {}
	if left_of(cave, vein) <= 0:
		return
	if hub_mode:
		_pending["%d:%d" % [cave, vein]] = Time.get_ticks_msec()
		mine_request.emit(cave, vein)
		return
	_book(cave, vein, left_of(cave, vein) - 1, &"solo")

## T508: Verbindung weg - auf diese Antworten wartet niemand mehr.
func drop_pending() -> void:
	_pending.clear()

## Eine Ernte buchen: Zustand setzen, Erz geben.
func _book(cave: int, vein: int, left: int, who: StringName) -> void:
	var kind := kind_of(cave, vein)
	objects.set_state(oid(cave, vein), {"left": maxi(left, 0)}, who)
	_show(cave, vein)
	if inventory != null and ITEM.has(kind):
		inventory.add(ITEM[kind], 1)
	notice.emit("%s abgebaut (noch %d)" % [NAME.get(kind, "Erz"), maxi(left, 0)])
	mined.emit(kind, cave, vein)

## Antwort des Hubs auf ore_mine: {ok, cave, vein, left, reason}.
func on_hub_ore(d: Dictionary) -> void:
	var cave := int(d.get("cave", -1))
	var vein := int(d.get("vein", -1))
	_pending.erase("%d:%d" % [cave, vein])
	var left := int(d.get("left", 0))
	if bool(d.get("ok", false)):
		_book(cave, vein, left, &"hub")
		return
	objects.set_state(oid(cave, vein), {"left": left}, &"hub")
	_show(cave, vein)
	notice.emit("Die Ader ist erschoepft" if left <= 0 else str(d.get("reason", "Abbau abgelehnt")))

## Ein anderer Spieler hat geerntet (oder Stand beim Betreten des Segments): [{cave, vein, left}].
func on_hub_state(list: Array) -> void:
	for e: Dictionary in list:
		var cave := int(e.get("cave", -1))
		var vein := int(e.get("vein", -1))
		if objects != null and objects.objects.has(oid(cave, vein)):
			objects.set_state(oid(cave, vein), {"left": int(e.get("left", 0))}, &"hub")
			_show(cave, vein)

func _process(delta: float) -> void:
	advance(delta)
