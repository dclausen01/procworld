class_name IslandShapes
extends RefCounted

## T547/T548: Gelaendeform, Tuempel und Walddichte je Inseltyp. Nur neue Welten; ohne Eintrag (Heimat, Vulkan) bleibt der Typ wie vorher.
##   since    ab dieser Fassung (gen.shapes): 1 = b3046 (nur Moor), 2 = T548. Welten behalten ihre Fassung und damit ihr Gelaende.
##   top      flache Inseln: hoechste Erhebung ueber dem Meer (m), das Land wird darunter weich zusammengedrueckt
##   peak     bergige Inseln: der hoechste Punkt der Karte liegt so hoch ueber dem Meer (m), dazwischen steigt das Land immer steiler an
##   gain     Steilheit am Ufer gegen vorher (1 = gleich); Meer und Kuestenlinie bleiben in jedem Fall
##   cliff    Anteil der Felsstufen (0..1): flache Absaetze und dazwischen steile Waende, alle CLIFF_STEP m
##   ponds    Tuempel je Segment (von, bis); water: ihr Wasser (Ponds.WATERS)
##   clump    Schwellen des Gruppenrauschens fuer Baeume (Standard 0,50/0,62)
##   moist    Schwellen der Feuchte fuer Baeume (Standard 0,42/0,60)
const VERSION := 2
const TABLE := {
	&"mischwald": {"since": 2, "peak": 155.0, "gain": 0.85, "clump": Vector2(0.53, 0.65)},
	&"nord": {"since": 2, "peak": 274.0, "gain": 0.6, "ponds": Vector2i(4, 10), "water": &"klar", "clump": Vector2(0.504, 0.644)},
	&"tropen": {"since": 2, "top": 60.0, "gain": 0.6, "ponds": Vector2i(6, 16), "water": &"lagune", "clump": Vector2(0.57, 0.73)},
	&"fels": {"since": 2, "peak": 292.0, "gain": 1.1, "cliff": 0.65},
	&"moor": {"since": 1, "top": 66.0, "gain": 0.75, "ponds": Vector2i(6, 16), "water": &"moor", "clump": Vector2(0.54, 0.68)},
}
const CLUMP := Vector2(0.50, 0.62)
const MOIST := Vector2(0.42, 0.60)
const CLIFF_STEP := 26.0   ## Hoehe einer Felsstufe samt Absatz (m)
const CLIFF_FROM := 10.0   ## darunter keine Stufen: Strand und Ufer bleiben begehbar

static func of(config: WorldConfig) -> Dictionary:
	if config == null:
		return {}
	var form: Dictionary = TABLE.get(config.island_type, {})
	return form if not form.is_empty() and config.shapes >= int(form["since"]) else {}

## Hoehe h (m) in der Form `form`; `sea` = Meeresspiegel, `high` = hoechster Punkt der unveraenderten Karte. Steigt ueberall mit h, Meer unveraendert.
static func shape(h: float, sea: float, high: float, form: Dictionary) -> float:
	if h <= sea:
		return h
	var gain: float = form["gain"]
	if form.has("top"):
		return press(h, sea, form["top"], gain)
	var peak: float = form["peak"]
	var span := maxf(high - sea, 1.0)
	var u := (h - sea) / span
	var a := minf(gain * span / peak, 1.0)
	var v := peak * (a * u + (1.0 - a) * u * u)
	var cliff := float(form.get("cliff", 0.0))
	if cliff > 0.0 and v > CLIFF_FROM:
		var k := (v - CLIFF_FROM) / CLIFF_STEP
		var f := k - floorf(k)
		v += (smoothstep(0.3, 0.7, f) - f) * cliff * CLIFF_STEP
	return sea + v

## Hoehe h (m) zusammengedrueckt: ab dem Meeresspiegel `sea` steigt sie mit `gain` und naehert sich sea + top.
static func press(h: float, sea: float, top: float, gain: float) -> float:
	return h if h <= sea else sea + top * (1.0 - exp(-(h - sea) * gain / top))
