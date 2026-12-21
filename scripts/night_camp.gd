class_name NightCamp
extends Node

## T368: Nachtlager. Nachts (21 bis 5 Uhr) an einem brennenden Kamin oder Lagerfeuer in 2,6 m: E schlaeft bis 06:00.
## Wirkung: ein Viertel Herz wie eine Mahlzeit und volle Ausdauer. Bei Regen ohne Dach wacht man nass auf und erholt sich nicht.
## Im Kampf (Gegner in 20 m oder eine Kreatur auf der Jagd) wird abgelehnt. Das Bett (T70) bleibt unveraendert.
## Die Zeit springt nur fuer diesen Spieler; die Welt (world.skip_to_morning) merkt sich im Koop den Vorsprung vor der Hub-Uhr.

signal notice(text: String)

const REACH := 2.6
const FROM_H := 21.0
const TO_H := 5.0
const ENEMY_R := 20.0

var world: Node

func _init() -> void:
	name = "NightCamp"

static func is_night(hour: float) -> bool:
	return hour >= FROM_H or hour < TO_H

## Brennendes Feuer in Reichweite (das naechste), sonst {}.
func fire_near(p: Vector3) -> Dictionary:
	var best := {}
	var bd := REACH
	for pc: Dictionary in world.builder.pieces:
		if not (StringName(pc["id"]) in Cooking.FIRE_IDS):
			continue
		var q: Vector3 = pc["pos"]
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d <= bd and absf(q.y - p.y) < 3.0 and Cooking.is_burning(pc, world.builder, world.weather):
			bd = d
			best = pc
	return best

## Gegner in 20 m oder irgendeine Kreatur auf der Jagd.
func in_combat(p: Vector3) -> bool:
	if world.creatures == null:
		return false
	for cr: Dictionary in world.creatures.list:
		if cr["state"] in [&"dead", &"hidden", &"dormant"]:
			continue
		if cr["state"] == &"chase" or cr.get("atk", &"") != &"":
			return true
		var q: Vector3 = cr["pos"]
		if Vector2(q.x - p.x, q.z - p.z).length() <= ENEMY_R:
			return true
	return false

func _on_foot() -> bool:
	var pl: PlayerController = world.player
	return pl.riding < 0 and pl.riding_pony < 0 and not pl.gliding and not pl.swimming and pl.on_ladder < 0

func offers() -> Array:
	if world == null or world.player == null or world.builder == null or world.time_of_day == null:
		return []
	if not is_night(world.time_of_day.hour) or not _on_foot():
		return []
	var pp: Vector3 = world.player.global_position
	var fire := fire_near(pp)
	if fire.is_empty():
		return []
	var at: Vector3 = fire["pos"] + Vector3(0, 0.3, 0)
	var target := "camp%d" % int(fire["uid"])
	# Steht ein Topf am Feuer, gilt dasselbe Ziel: E schlaeft, Shift+E nimmt den Topf, beides in einer Zeile. Eintopf im Topf geht vor.
	for pc: Dictionary in world.builder.pieces:
		if StringName(pc["id"]) == Cooking.POT_ID and (pc["pos"] as Vector3).distance_to(fire["pos"]) <= Cooking.REACH:
			target = "pot%d" % int(pc["uid"])
			at = (pc["pos"] as Vector3) + Vector3(0, 0.3, 0)
			break
	return [{"id": "camp", "text": "Bis zum Morgen schlafen", "key": &"e", "pos": at, "reach": REACH, "target": target, "act": sleep}]

func sleep() -> void:
	var pp: Vector3 = world.player.global_position
	if not is_night(world.time_of_day.hour) or fire_near(pp).is_empty():
		return
	if in_combat(pp):
		notice.emit("Kein Schlaf im Kampf - erst muss es ruhig sein")
		return
	var rained: bool = world.weather != null and world.weather.rain >= WaterSkin.RAIN_MIN and not world.builder.sheltered(world.player.position)
	world.skip_to_morning()
	if rained:
		if world.frost != null:
			world.frost.soak()
		notice.emit("Du schlaefst bis zum Morgen - nass geworden (Regen ohne Dach): keine Erholung")
		return
	if world.vitals != null:
		world.vitals.give(1)
	if world.player.stamina != null:
		world.player.stamina.fill()
	notice.emit("Du schlaefst bis zum Morgen")
