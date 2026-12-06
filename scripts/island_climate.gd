class_name IslandClimate
extends RefCounted

## T301: Klima-Parameter je Inseltyp (T300): Farben, Sand, Schneegrenze, Temperatur, Niederschlag, Silhouette.
## Zahlen aus docs/plan-zukunft.md 3.3. Heimat und Mischwald sind die Welt wie vor T301 (alle Werte neutral).
##   tint      Faktor auf die Gruentoene (Gelaende und Gras, multipliziert mit der Jahreszeit-Toenung)
##   hue       Farbton-Versatz je Segment erlaubt (+-8 Grad, Saettigung +-6 %), aus dem Segment-Seed
##   sand      Sandfarbe (sRGB), sand_h mittlere Sandobergrenze ueber dem Wasser (m), rock Felsfarbe
##   snow_base / snow_drop  Schneegrenze Sommer und Absenkung im Winter (m); snow_base < 0 = kein Schnee
##   cap       Gipfelschnee in der Gelaendefarbe (ueber 165 m); false = Fels/Asche statt Weiss
##   temp      Temperatur-Versatz (Grad C): entscheidet Regen oder Schnee (Weather.at)
##   wet       Verschiebung des Niederschlagsanteils (wie Seasons.moisture_shift; + = feuchter)
##   sil       Grundton der Silhouette aus der Ferne (sRGB)
const NEUTRAL := {"tint": Color(1, 1, 1), "hue": false, "sand": Color(0.74, 0.68, 0.50), "sand_h": 2.4, "rock": Color(0.40, 0.37, 0.34),
		"snow_base": 165.0, "snow_drop": 100.0, "cap": true, "temp": 0.0, "wet": 0.0, "sil": Color(0.40, 0.46, 0.55)}
const PARAMS := {
	&"nord": {"tint": Color(0.78, 0.92, 1.08), "hue": true, "sand": Color(0.50, 0.50, 0.49), "sand_h": 1.4, "rock": Color(0.42, 0.42, 0.43),
		"snow_base": 120.0, "snow_drop": 100.0, "cap": true, "temp": -11.0, "wet": 0.0, "sil": Color(0.56, 0.62, 0.70)},
	&"tropen": {"tint": Color(0.85, 1.18, 0.70), "hue": true, "sand": Color(0.93, 0.90, 0.79), "sand_h": 4.8, "rock": Color(0.47, 0.40, 0.33),
		"snow_base": -1.0, "snow_drop": 0.0, "cap": false, "temp": 10.0, "wet": 0.12, "sil": Color(0.36, 0.52, 0.42)},
	&"fels": {"tint": Color(0.92, 0.95, 0.96), "hue": true, "sand": Color(0.64, 0.61, 0.55), "sand_h": 1.4, "rock": Color(0.43, 0.42, 0.41),
		"snow_base": 140.0, "snow_drop": 100.0, "cap": true, "temp": -3.0, "wet": 0.0, "sil": Color(0.46, 0.49, 0.55)},
	&"moor": {"tint": Color(1.02, 0.92, 0.72), "hue": true, "sand": Color(0.50, 0.44, 0.33), "sand_h": 1.2, "rock": Color(0.36, 0.34, 0.30),
		"snow_base": 165.0, "snow_drop": 100.0, "cap": true, "temp": 0.0, "wet": 0.10, "sil": Color(0.38, 0.44, 0.40)},
	&"vulkan": {"tint": Color(1.05, 0.76, 0.66), "hue": true, "sand": Color(0.26, 0.24, 0.23), "sand_h": 3.0, "rock": Color(0.23, 0.21, 0.20),
		"snow_base": -1.0, "snow_drop": 0.0, "cap": false, "temp": 6.0, "wet": -0.25, "sil": Color(0.30, 0.28, 0.29)},
}
const HUE_DEG := 8.0
const SAT_FRAC := 0.06
const BASE_GREEN := Color(0.20, 0.38, 0.16)   ## feuchtes Gras (height_field.gd _biome_color)
const NO_SNOW := 1000.0                        ## Schneegrenze "nie" (Shader: >= 164 = kein Jahreszeitschnee)

static func params(t: StringName) -> Dictionary:
	return PARAMS.get(t, NEUTRAL)

## Gruen-Faktor des Segments: Typ-Toenung, bei `hue` zusaetzlich Farbton +-8 Grad und Saettigung +-6 % aus dem Segment-Seed.
static func veg_tint(t: StringName, seg_seed: int) -> Color:
	var p := params(t)
	var tint: Color = p["tint"]
	if not p["hue"]:
		return tint
	var h := Segments.splitmix64(seg_seed + 0x7C1)
	var u1 := float(h & 0xFFFF) / 65535.0 * 2.0 - 1.0
	var u2 := float((h >> 16) & 0xFFFF) / 65535.0 * 2.0 - 1.0
	var g := BASE_GREEN
	var shifted := Color.from_hsv(fposmod(g.h + u1 * HUE_DEG / 360.0, 1.0), clampf(g.s * (1.0 + u2 * SAT_FRAC), 0.0, 1.0), g.v)
	return Color(tint.r * shifted.r / g.r, tint.g * shifted.g / g.g, tint.b * shifted.b / g.b)

## Schneegrenze der Jahreszeit (wie Seasons.snow_line, Werte je Typ; nie unter 10 m). Kein Schnee: NO_SNOW.
static func snow_line(t: StringName, sd: float) -> float:
	var p := params(t)
	if float(p["snow_base"]) < 0.0:
		return NO_SNOW
	if t not in PARAMS:
		return Seasons.snow_line(sd)   # Heimat/Mischwald: genau die Formel von vorher
	return maxf(10.0, float(p["snow_base"]) - float(p["snow_drop"]) * maxf(0.0, -Seasons.curve(sd)))
