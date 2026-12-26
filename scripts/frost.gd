class_name Frost
extends Node

## T401: Kaeltegrenze. Gefuehlt = Lufttemperatur - 3 * Wind - 2 * nass + Waerme (Feuer 8, Dach 4, Sonne 2, Brot 5, Eintopf 3).
## Im HUD steht die GEFUEHLTE Temperatur (Thermometer + Zahl), sobald sie unter +10 liegt, im Wasser oder bei Regen/Schnee; sonst nichts.
## T411: Kleidung (Mantel +3, Muetze +2, Handschuhe +1 K) zaehlt angezogen dazu; alle drei: "beissend" erst unter -11 Grad Luft statt -5.
## Unter +5: nur die Farbe der Anzeige. Unter 0: Sprint -20 %, Ausdauer erholt sich halb so schnell. Unter -5: dazu ein Viertel Herz je 40 s (T410, vorher 20 s) und alle 2 min ein blauer Rand-Flash,
## aber nie das letzte - man friert, stirbt aber nicht daran. Rein lokal (Wetter und Jahreszeit sind im Koop ohnehin gleich).
## T554: Unter Dach und hoechstens PEAT_R von einer Torfsoden-Wand kostet "beissend" nur halb so oft ein Viertel (alle 80 s); mehr Waende helfen nicht mehr.
## Die Lufttemperatur ist Seasons.temperature plus der Versatz des Inseltyps (Heimat 0), wie beim Regen/Schnee (Weather.at).
## Unabhaengig davon kostet Schwimmen im Winter weiter Herzen (ColdWater, T160).

signal bite_started   ## Eintritt in "beissend" (hoechstens einmal je NOTE_S)
signal flash_due      ## T410: blauer Rand-Flash faellig (beim Eintritt in "beissend", dann alle FLASH_S, nur dort)

enum { WARM, COOL, COLD, BITING }
const BELOW_COOL := 5.0
const BELOW_COLD := 0.0
const BELOW_BITING := -5.0
const WIND_K := 3.0
const WET_K := 2.0
const FIRE_K := 8.0
const FIRE_R := 4.0
const ROOF_K := 4.0
const SUN_K := 2.0
const BREAD_K := 5.0
const STEW_K := 3.0
const SHOW_BELOW := 10.0   ## ab hier zeigt das HUD die Temperatur (nass: immer)
const SPRINT_X := 0.8
const REGEN_X := 0.5
const BITE_S := 40.0       ## T410: war 20 s
const PEAT_R := 3.0        ## T554
const PEAT_X := 0.5
const FLASH_S := 120.0     ## T410: Abstand der Flashes in "beissend"
const EVERY_S := 0.25      ## so oft wird neu gemessen (Dach und Feuer gehen alle Bauteile durch)
const NOTE_S := 60.0
const SOAK_S := 120.0      ## T368: so lange bleibt nass, wer im Regen geschlafen hat

var player: Node          ## PlayerController
var vitals: Vitals
var weather: Weather
var tod: TimeOfDay
var builder: Builder
var satiety: Satiety
var clothing: Clothing   ## T411: angezogene Teile zaehlen sofort (+3/+2/+1 K)

var felt := 20.0          ## zuletzt gemessene gefuehlte Temperatur
var stage := WARM
var shown := false        ## Temperatur im HUD zeigen?
var roofed := false       ## Dach ueber dem Kopf (letzte Messung)
var bite_x := 1.0         ## T554: so schnell laeuft die Uhr bis zum naechsten Viertel
var _wait := 0.0
var _bite := 0.0
var _note := 0.0
var soaked := 0.0         ## Rest (s) der Naesse nach dem Schlaf im Regen
var _flash := 0.0         ## Rest bis zum naechsten Flash (zaehlt nur in "beissend" herunter, bleibt beim Verlassen stehen)

func _init() -> void:
	name = "Frost"

static func stage_of(t: float) -> int:
	if t < BELOW_BITING:
		return BITING
	if t < BELOW_COLD:
		return COLD
	return COOL if t < BELOW_COOL else WARM

## Regnet oder schneit es?
func falling() -> bool:
	return weather.rain >= WaterSkin.RAIN_MIN or weather.snow >= WaterSkin.RAIN_MIN

## Gefuehlte Temperatur jetzt.
func measure() -> float:
	var at: Vector3 = player.position
	var air := Seasons.temperature(weather.season_day, maxf(0.0, at.y)) + float(IslandClimate.params(weather.island_type)["temp"])
	var wet: bool = falling() or bool(player.in_water) or soaked > 0.0
	var t := air - WIND_K * clampf(weather.wind, 0.0, 1.0) - (WET_K if wet else 0.0)
	if tod != null and tod.daylight() > 0.5 and weather.cloud < 0.7 and not falling():
		t += SUN_K
	if satiety != null and satiety.full():
		t += BREAD_K if satiety.food == &"bread" else STEW_K
	if clothing != null:
		t += clothing.warmth()
	if builder != null:
		if _fire_at(at):
			t += FIRE_K
		roofed = builder.sheltered(at)
		if roofed:
			t += ROOF_K
	return t

func _fire_at(at: Vector3) -> bool:
	for pc: Dictionary in builder.pieces:
		if not (StringName(pc["id"]) in Cooking.FIRE_IDS):
			continue
		var q: Vector3 = pc["pos"]
		if Vector2(q.x - at.x, q.z - at.z).length() <= FIRE_R and absf(q.y - at.y) < 3.0 and Cooking.is_burning(pc, builder, weather):
			return true
	return false

## Neu messen und die Wirkung auf Sprint, Ausdauer und Nachwachsen setzen.
func update() -> void:
	if player == null or weather == null:
		return
	felt = measure()
	var was := stage
	stage = stage_of(felt)
	bite_x = PEAT_X if stage == BITING and roofed and builder != null and builder.peatwall_near(player.position, PEAT_R) else 1.0
	shown = felt < SHOW_BELOW or falling() or bool(player.in_water) or soaked > 0.0
	var cold := stage >= COLD
	player.cold_x = SPRINT_X if cold else 1.0
	if player.stamina != null:
		player.stamina.cold_x = REGEN_X if cold else 1.0
	if vitals != null:
		vitals.no_regen = stage == BITING   # sonst wuechse in den 20 s alles nach
	if stage == BITING and was != BITING and _note <= 0.0:
		_note = NOTE_S
		bite_started.emit()

func soak() -> void:
	soaked = SOAK_S
	update()

func advance(dt: float) -> void:
	soaked = maxf(soaked - dt, 0.0)
	_note = maxf(_note - dt, 0.0)
	_wait -= dt
	if stage == BITING:
		_flash -= dt
		if _flash <= 0.0:
			_flash = FLASH_S   # genau einer, auch nach langem Bildschritt
			flash_due.emit()
	if _wait <= 0.0:
		_wait = EVERY_S
		update()
	if stage != BITING:
		_bite = 0.0
		return
	_bite += dt * bite_x
	if _bite >= BITE_S - 1e-6:
		_bite -= BITE_S
		if vitals != null and vitals.quarters > 1:
			vitals.drain(1)

func _process(delta: float) -> void:
	advance(delta)
