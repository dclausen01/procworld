class_name FormStyle
extends RefCounted

## T341: Formstufe der Welt (Mittelweg zwischen T255 "glatt" und den alten Kloetzchen). Stufe 0 = Kloetzchen (Stand b2922: Quader, Kegel),
## 1 = Mittel (Standard: gerundeter Umriss, aber flache Normalen je Dreieck, weniger Segmente, +-6 % Helligkeit je Flaeche),
## 2 = glatt (Stand b2923, T255). Die Stufe steht in der Spieler-Datei (PlayerSettings "form_style") und gilt fuer Pflanzen, Tiere und Gegner.
const BLOCKS := 0
const MID := 1
const SMOOTH := 2
const KEY := "form_style"
const NAMES := ["Kloetzchen", "Mittel", "Glatt"]
const JITTER := 0.06     ## Helligkeitsstreuung je Flaeche: Faktor 1 +- JITTER (aus der Position abgeleitet)
static var jitter_amp := JITTER   ## nur fuer Pruefungen auf 0 stellbar (Gegenprobe: ohne Streuung gibt es keine unterscheidbaren Flaechen)
const FLAT_NY := 1.0     ## Stufe 1: Hoehenanteil der flachen Normalen (1 = echte Flaechennormale; Helligkeitsausgleich ueber `dim`, nicht ueber die Normale)

const DIM_TREE := 0.42   ## Stufe 1: Helligkeitsausgleich (Farbe x Faktor) je Art, damit die flachen Normalen die Szene nicht aufhellen (gemessen im Waldblick, TICKETS T341)
const SAT_TREE := 1.45   ## Stufe 1: Saettigung der Vegetationsfarben x Faktor (Abdunkeln allein macht grau: Umgebungslicht und Glanz bleiben)
const DIM_BUSH := 0.7
const DIM_ROCK := 0.7

## T346: Stufe je Objektart. `level` ist nur noch die Vorgabe ("Alle auf ..."), die Netze fragen `of(kind)`.
const TREES := &"trees"
const CREATURES := &"creatures"
const ROCKS := &"rocks"
const BUSHES := &"bushes"
const KINDS := [&"trees", &"creatures", &"rocks", &"bushes"]
const DEFAULTS := {&"trees": 2, &"creatures": 1, &"rocks": 2, &"bushes": 0}   ## Dennis' Wahl am Stand 2924 (T346)
const KIND_KEYS := {&"trees": "form_trees", &"creatures": "form_creatures", &"rocks": "form_rocks", &"bushes": "form_bushes"}
const KIND_NAMES := {&"trees": "Baeume", &"creatures": "Tiere und Gegner", &"rocks": "Steine", &"bushes": "Faser-Buesche"}

static var level := MID   ## Vorgabe/Schnellumschalter (Schluessel form_style); gilt fuer jede Art ohne eigenen Wert
static var _lv := PackedInt32Array([2, 1, 2, 0])   ## je Art (Reihenfolge KINDS); kein Dictionary: Segment-Threads lesen waehrend der Hauptprozess umstellt

static func of(kind: StringName) -> int:
	var i := KINDS.find(kind)
	return _lv[i] if i >= 0 else level

static func put(kind: StringName, lv: int) -> void:
	var i := KINDS.find(kind)
	if i >= 0:
		_lv[i] = clampi(lv, BLOCKS, SMOOTH)

static func snapshot() -> Array:
	return [level, _lv.duplicate()]

static func restore(s: Array) -> void:
	level = s[0]
	_lv = (s[1] as PackedInt32Array).duplicate()

## Alle vier auf eine Stufe (Schnellumschalter und Pruefhaken); `level` zieht mit.
static func set_all(lv: int) -> void:
	lv = clampi(lv, BLOCKS, SMOOTH)
	level = lv
	for k in KINDS:
		put(k, lv)

## Zahl 0..2 aus einem Rohwert der Spieler-Datei, sonst -1 (fehlt, kein Zahlenwert, ausserhalb, nicht ganzzahlig).
static func parse_level(v: Variant) -> int:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return -1
	var f := float(v)
	if is_nan(f) or f != floorf(f) or f < BLOCKS or f > SMOOTH:
		return -1
	return int(f)

## Stufe einer Art aus einer Spieler-Datei (Woerterbuch): eigener Wert, sonst alte Gesamtzahl form_style, sonst Standard; kaputter eigener Wert = Standard.
static func resolve(data: Dictionary, kind: StringName) -> int:
	var key: String = KIND_KEYS[kind]
	if data.has(key):
		var own := parse_level(data[key])
		return own if own >= 0 else int(DEFAULTS[kind])
	var glob := parse_level(data.get(KEY, null))
	return glob if glob >= 0 else int(DEFAULTS[kind])

static func load_from_settings() -> void:
	var data := PlayerSettings.raw()
	for k in KINDS:
		put(k, resolve(data, k))
	var g := parse_level(data.get(KEY, null))
	level = g if g >= 0 else MID
	CreatureSurface.sync()   # T342: Staerke der Kreaturen-Oberflaeche folgt der Stufe

## Eine Art umstellen und sichern.
static func save_kind(kind: StringName, lv: int) -> void:
	lv = clampi(lv, BLOCKS, SMOOTH)
	put(kind, lv)
	PlayerSettings.set_int(KIND_KEYS[kind], of(kind))

## Alle vier umstellen und sichern (Gesamtzeile).
static func save_all(lv: int) -> void:
	set_all(lv)
	PlayerSettings.set_int(KEY, level)
	for k in KINDS:
		PlayerSettings.set_int(KIND_KEYS[k], of(k))

## Deterministische Zahl 0..1 aus drei ganzen Zahlen (Position in mm).
static func h01(x: int, y: int, z: int) -> float:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (z * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0

## Helligkeitsfaktor 1 +- JITTER fuer die Flaeche mit Mittelpunkt p.
static func face_jitter(p: Vector3) -> float:
	var h := h01(roundi(p.x * 100.0), roundi(p.y * 100.0), roundi(p.z * 100.0))
	return 1.0 + jitter_amp * (2.0 * h - 1.0)

## Aussennormale eines Dreiecks mit Wicklung wie in diesem Spiel (von aussen im Uhrzeigersinn: Kreuzprodukt zeigt nach innen).
static func face_normal(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var n := -(b - a).cross(c - a)
	return n.normalized() if n.length() > 1e-12 else Vector3.ZERO

## Mesh-Daten {v, n, c, i} auf flache Normalen umstellen: jedes Dreieck bekommt eigene Ecken, die Normale ist die Flaechennormale (Hoehenanteil
## x ny_k), die Farbe (Alpha bleibt: Schneegewicht) wird mit der Flaechenstreuung und `dim` multipliziert. Entartete Dreiecke entfallen.
static func flatten(d: Dictionary, ny_k := FLAT_NY, dim := 1.0, sat := 1.0) -> void:
	var v: PackedVector3Array = d["v"]
	var c: PackedColorArray = d["c"]
	var ix: PackedInt32Array = d["i"]
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var nc := PackedColorArray()
	var ni := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		var a := v[ix[t]]
		var b := v[ix[t + 1]]
		var e := v[ix[t + 2]]
		var fn := face_normal(a, b, e)
		if fn == Vector3.ZERO:
			continue
		var n := Vector3(fn.x, fn.y * ny_k, fn.z).normalized()
		var f := face_jitter((a + b + e) / 3.0) * dim
		var base := nv.size()
		for q in 3:
			var col: Color = c[ix[t + q]]
			nv.append(v[ix[t + q]])
			nn.append(n)
			var lum := 0.3 * col.r + 0.59 * col.g + 0.11 * col.b
			nc.append(Color(maxf(lum + (col.r - lum) * sat, 0.0) * f, maxf(lum + (col.g - lum) * sat, 0.0) * f, maxf(lum + (col.b - lum) * sat, 0.0) * f, col.a))
		ni.append_array([base, base + 1, base + 2])
	d["v"] = nv
	d["n"] = nn
	d["c"] = nc
	d["i"] = ni
