class_name ColdWater
extends Node

## T160: Kaltes Wasser. Im Winter (Seasons.index == 3) kostet Schwimmen (Spieler im Schwimmzustand) ein Viertel je EVERY_S, das erste schon nach FIRST_S
## nach dem Eintauchen (in 30 s also 6 Viertel). Laeuft an der Schonzeit vorbei (Vitals.drain) und setzt das Nachwachsen zurueck. Beim ersten Eintauchen im
## Winter einmal je Sitzung: Band "Eiskaltes Wasser!" und kurzes rotes Pulsieren der Herzen. An Land (auch auf Eis) und ausserhalb des Winters: nichts.
## Wer auftaucht und wieder eintaucht, beginnt die Frist neu (erstes Viertel nach FIRST_S).

const FIRST_S := 1.0
const EVERY_S := 5.0
const WINTER := 3
const TEXT := "Eiskaltes Wasser!"

var vitals: Vitals
var player: Node3D
var weather: Weather
var banner: FindsBanner
var hearts_bar: Control
var announced := false   ## je Sitzung (nicht im Spielstand)
var announce_count := 0
var dealt := 0           ## abgezogene Viertel (Pruefstand)
var _t := -1.0           ## Zeit im kalten Wasser seit dem Eintauchen (-1 = nicht drin)
var _next := FIRST_S

func _init() -> void:
	name = "ColdWater"

func is_winter() -> bool:
	return weather != null and Seasons.index(weather.season_day) == WINTER

func in_cold_water() -> bool:
	return player != null and bool(player.get("swimming")) and is_winter()

## T321: Salbei - halb so viel Kaelteschaden (Takt doppelt so lang).
func _slow() -> float:
	return 2.0 if vitals != null and vitals.buff == &"sage" else 1.0

func advance(dt: float) -> void:
	if not in_cold_water():
		_t = -1.0
		return
	if _t < 0.0:
		_t = 0.0
		_next = FIRST_S * _slow()
		if not announced:
			announced = true
			announce_count += 1
			if banner != null:
				banner.notify(TEXT)
			if hearts_bar != null:
				hearts_bar.set("pulse", 0.6)
	_t += dt
	while _t >= _next - 1e-6 and vitals != null:
		_next += EVERY_S * _slow()
		var last := vitals.quarters <= 1   # dieses Viertel fuehrt zur Ohnmacht (die Welt fuellt danach sofort wieder auf)
		if vitals.drain(1):
			dealt += 1
		if last:
			_t = -1.0   # Ohnmacht: die Welt setzt den Spieler an Land; die Frist beginnt beim naechsten Eintauchen neu
			return

func _process(delta: float) -> void:
	advance(delta)
