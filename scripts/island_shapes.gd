class_name IslandShapes
extends RefCounted

## T547: Gelaendeform, Tuempel und Walddichte je Inseltyp. Nur neue Welten (gen.shapes >= 1); ohne Eintrag bleibt der Typ wie vorher.
##   top      hoechste Erhebung ueber dem Meer (m): das Land wird darunter weich zusammengedrueckt, Meer und Kuestenlinie bleiben
##   gain     Steilheit am Ufer gegen vorher (1 = gleich)
##   ponds    Tuempel je Segment (von, bis)
##   clump    Schwellen des Gruppenrauschens fuer Baeume (Standard 0,50/0,62; auf flachem Land faellt kaum ein Standort wegen Steilheit weg)
##   moist    Schwellen der Feuchte fuer Baeume (Standard 0,42/0,60)
const VERSION := 1
const TABLE := {
	&"moor": {"top": 66.0, "gain": 0.75, "ponds": Vector2i(6, 16), "clump": Vector2(0.54, 0.68)},
}
const CLUMP := Vector2(0.50, 0.62)
const MOIST := Vector2(0.42, 0.60)

static func of(config: WorldConfig) -> Dictionary:
	return TABLE.get(config.island_type, {}) if config != null and config.shapes > 0 else {}

## Hoehe h (m) zusammengedrueckt: ab dem Meeresspiegel `sea` steigt sie mit `gain` und naehert sich sea + top.
static func press(h: float, sea: float, top: float, gain: float) -> float:
	return h if h <= sea else sea + top * (1.0 - exp(-(h - sea) * gain / top))
