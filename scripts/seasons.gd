class_name Seasons
extends RefCounted

## T47: Jahreszeiten, reine Funktionen der Spielzeit. T147: Ein Jahr = 12 Spieltage (4 x 3) = 12 h Realzeit. Neues Spiel = Tag 0 = Jahrestag 1,5
## (Mitte Fruehling, alle Effekte neutral). Jahreskurve s = sin(2 pi (Jahrestag - 1,5) / 12): 0 Fruehling/Herbst, +1 Sommer, -1 Winter.

const YEAR_DAYS := 12.0
const SEASON_DAYS := 3.0
const START_OFFSET := 1.5           ## Jahrestag bei Spielzeit 0 (Mitte Fruehling)
const T_MEAN := 10.0                ## Grad auf Meereshoehe im Mittel
const T_AMP := 14.0                 ## Jahresamplitude (Grad)
const LAPSE := 0.65                 ## Grad je 100 m Hoehe
const SNOW_LINE_BASE := 165.0       ## feste Schneegrenze des Gelaendes (height_field)
const SNOW_LINE_DROP := 100.0       ## Absenkung im Winter (m)
const MOIST_AMP := 0.12
const DAY_AMP_H := 3.5              ## Tageslaenge 12 +- 3,5 h
const NAMES := ["Fruehling", "Sommer", "Herbst", "Winter"]
## Toenung der gruenen Flaechen in den Jahreszeitmitten (Fruehling, Sommer, Herbst, Winter)
const TINTS: Array[Color] = [Color(1.0, 1.0, 1.0), Color(1.0, 0.97, 0.80), Color(1.85, 0.55, 0.36), Color(0.88, 0.86, 0.84)]
const BLOOM := [1.0, 1.0, 0.35, 0.0]

## T76: Saisonale Rohstoffe (Zusatzstoffe, zaehlen nicht ins Grundlimit): Stoff -> Jahreszeiten (Index 0 Fruehling .. 3 Winter), in denen er erntbar ist.
## T387: Honig in Fruehling und Sommer, Pilz in Sommer und Herbst.
const SEASONAL := {&"resin": [0], &"honey": [0, 1], &"mushroom": [1, 2], &"ice": [3]}
const SEASONAL_NAMES := {&"resin": "Harz", &"honey": "Honig", &"mushroom": "Pilz", &"ice": "Eiskristall"}

static func is_seasonal(material: StringName) -> bool:
	return SEASONAL.has(material)

## Ist der Stoff am Jahrestag-Zaehler `sd` (season_day) erntbar? Nicht saisonale Stoffe: immer.
static func available(material: StringName, sd: float) -> bool:
	return not SEASONAL.has(material) or (SEASONAL[material] as Array).has(index(sd))

## "(nur Winter)" bzw. "(Fruehling und Sommer)" fuer saisonale Stoffe, sonst "".
static func season_note(material: StringName) -> String:
	if not SEASONAL.has(material):
		return ""
	var names := (SEASONAL[material] as Array).map(func(i): return NAMES[i])
	return " (nur %s)" % names[0] if names.size() == 1 else " (%s)" % " und ".join(PackedStringArray(names))

## T65: Wachsrate der Bienenkoerbe je Jahreszeit (Fruehling, Sommer, Herbst, Winter): Winter ruht, Sommer doppelt.
const WAX_RATE := [1.0, 2.0, 1.0, 0.0]

static func wax_factor(sd: float) -> float:
	return WAX_RATE[index(sd)]

## Jahrestag der Mitte der Jahreszeit i (0 Fruehling .. 3 Winter).
static func mid(i: int) -> float:
	return (float(i) + 0.5) * SEASON_DAYS

static func season_day(total_hours: float) -> float:
	return total_hours / 24.0 + START_OFFSET

static func year_day(sd: float) -> float:
	return fposmod(sd, YEAR_DAYS)

## T175: Binnenseen frieren im tiefsten Winter zu: ab Jahrestag ICE_FROM, auftauen bei ICE_TO (= Jahresende) - 1,5 Tage.
const ICE_FROM := 10.5
const ICE_TO := 12.0

static func lakes_frozen(sd: float) -> bool:
	var yd := year_day(sd)
	return yd >= ICE_FROM and yd < ICE_TO

## Jahreskurve -1 (Wintermitte) .. +1 (Sommermitte)
static func curve(sd: float) -> float:
	return sin(TAU * (sd - START_OFFSET) / YEAR_DAYS)

static func index(sd: float) -> int:
	return int(floor(year_day(sd) / SEASON_DAYS)) % 4

static func season_name(sd: float) -> String:
	return NAMES[index(sd)]

static func temperature(sd: float, height_m: float = 0.0) -> float:
	return T_MEAN + T_AMP * curve(sd) - LAPSE * height_m / 100.0

static func snow_line(sd: float) -> float:
	return SNOW_LINE_BASE - SNOW_LINE_DROP * maxf(0.0, -curve(sd))

## Verschiebung der Feuchte (+ nass): Fruehling und Herbst nass, Sommer und Winter trocken.
static func moisture_shift(sd: float) -> float:
	return MOIST_AMP * cos(TAU * (sd - START_OFFSET) / (YEAR_DAYS * 0.5))

## Verschiebung der Sonnenbahn k (TimeOfDay.day_shift): Tageslaenge = 12 + 24/pi * asin(k)
static func day_shift(sd: float) -> float:
	return sin(PI * DAY_AMP_H * curve(sd) / 24.0)

static func day_length_h(sd: float) -> float:
	return 12.0 + 24.0 / PI * asin(day_shift(sd))

## Anteil Schnee am Niederschlag bei Temperatur t (Schneeregen 0..2 Grad).
static func snow_fraction(temp_c: float) -> float:
	return 1.0 - smoothstep(0.0, 2.0, temp_c)

## Zwischen den Jahreszeitmitten (Jahrestag 1,5 / 4,5 / 7,5 / 10,5) linear verlaufender Wert aus einer Viererliste.
static func _blend_idx(sd: float) -> Array:
	var y := year_day(sd - START_OFFSET)             # 0 = Fruehlingsmitte
	var i := int(floor(y / SEASON_DAYS)) % 4
	return [i, (i + 1) % 4, (y - float(i) * SEASON_DAYS) / SEASON_DAYS]

static func veg_tint(sd: float) -> Color:
	var b := _blend_idx(sd)
	return TINTS[b[0]].lerp(TINTS[b[1]], b[2])

static func bloom(sd: float) -> float:
	var b := _blend_idx(sd)
	return lerpf(BLOOM[b[0]], BLOOM[b[1]], b[2])
