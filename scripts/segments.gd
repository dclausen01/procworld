class_name Segments
extends Node

## T174 Etappe 1: Archipel-Segmente. Segmente liegen im Gitter (i, j), Mittelpunktabstand `spacing` = Landbreite + 2 x SEA_M (10 km Land -> 13 km).
## Dieser Knoten haelt genau EIN geladenes Segment: das aktuelle (`cur`). Es liegt immer um den Ursprung (die Welt rueckt beim Wechsel, nicht die Zahlen):
## lokale Koordinate = global - cur * spacing. Seeds werden nur berechnet (segment_seed), nie gespeichert; (0, 0) ist der Grund-Seed selbst, damit die
## Heimatwelt und alle Spielstaende unveraendert bleiben.
## Wechsel: steht der Spieler mehr als HYST_M jenseits der Mitte zwischen zwei Segmenten (im Meer), wird das alte entladen und das neue aufgebaut.
## Zurueck geht es erst wieder HYST_M jenseits derselben Mitte von der anderen Seite: 2 x HYST_M Band, kein Hin und Her an der Grenze.
## Zustand je Segment (Module, Fundstellen, Aufdeckung, Ernte, Boote, liegende Drachen, entdeckte Ruinen) liegt in `store` unter dem Segmentschluessel
## "i_j". Den Auf- und Abbau macht die Welt (World.segment_stash / segment_unload / segment_load / segment_restore); dieser Knoten entscheidet und zaehlt.
## Etappe 1: kein Uebergang (Silhouette, Bau waehrend der Fahrt: Etappe 2), keine Gruppe und kein Spielstand-Anteil (Etappe 3).

const SEA_M := 1500.0
const HYST_M := 400.0
const MAX_IJ := 2               ## -2 .. +2 reichen fuer den Anfang

signal switched(from: Vector2i, to: Vector2i)

## Shader der Segmentinhalte bleiben ueber den Wechsel geladen: sonst gibt das Entladen die letzte Referenz frei, das naechste load() legt einen neuen Shader an und der
## Treiber uebersetzt ihn erneut (gemessen: RSS wuchs je Wechsel um 100-500 MB, Godots eigene Zaehler blieben flach).
const _KEEP := [preload("res://shaders/terrain.gdshader"), preload("res://shaders/grass.gdshader"), preload("res://shaders/tree.gdshader"),
	preload("res://shaders/flower.gdshader"), preload("res://shaders/water.gdshader")]

var base_seed := 0
var spacing := 13000.0
var cur := Vector2i.ZERO
var store := {}                 ## "i_j" -> {pieces, regrow, taken, discovered, map, boats, gliders}
var world: Node                 ## World (segment_stash/unload/load/restore)
var enabled := true
var switches := 0               ## Zahl der Wechsel (Pruefstand)
var last_switch_ms := 0         ## Dauer des letzten Wechsels (ms)
var blocked_reason := ""        ## warum gerade nicht gewechselt wird (Hub, Pony) - fuer Hinweis und Pruefstand

func setup(seed_v: int, land_m: float) -> void:
	base_seed = seed_v
	spacing = land_m + 2.0 * SEA_M

# ---------------------------------------------------------------- Seeds (rein rechnerisch)

## splitmix64 (Steele/Lea/Flood), ein Schritt: x + Goldener Schnitt, dann zweimal xor-shift-multiply. 64-Bit-Ganzzahlen laufen in GDScript modulo 2^64 um;
## die Konstanten stehen als vorzeichenbehaftete Werte da (0x9E3779B97F4A7C15, 0xBF58476D1CE4E5B9, 0x94D049BB133111EB).
static func splitmix64(x: int) -> int:
	var z := x + -7046029254386353131
	z = (z ^ _lsr(z, 30)) * -4658895280553007687
	z = (z ^ _lsr(z, 27)) * -7723592293110705685
	return z ^ _lsr(z, 31)

## Logischer Rechtsshift (>> ist in GDScript arithmetisch).
static func _lsr(x: int, n: int) -> int:
	return (x >> n) & ((1 << (64 - n)) - 1)

## Seed des Segments (i, j) aus dem Grund-Seed: splitmix64 ueber (base, i, j), auf 31 Bit wie alle Welt-Seeds. (0, 0) = Grund-Seed.
static func segment_seed(base: int, i: int, j: int) -> int:
	if i == 0 and j == 0:
		return base
	var h := splitmix64(base)
	h = splitmix64(h + i)
	h = splitmix64(h + j)
	return h & 0x7fffffff

static func key_of(ij: Vector2i) -> String:
	return "%d_%d" % [ij.x, ij.y]

func cur_key() -> String:
	return key_of(cur)

func cur_seed() -> int:
	return segment_seed(base_seed, cur.x, cur.y)

## Globale Lage einer lokalen Position (Bericht, Etappe 3).
func to_global(local: Vector2) -> Vector2:
	return local + Vector2(cur) * spacing

# ---------------------------------------------------------------- Wechsel

## Schritt in das Nachbarsegment fuer die lokale Position `p` (x, z), oder (0, 0): nur jenseits Mitte + HYST_M, nur bis MAX_IJ.
func step_for(p: Vector2) -> Vector2i:
	var lim := spacing * 0.5 + HYST_M
	var d := Vector2i(1 if p.x > lim else (-1 if p.x < -lim else 0), 1 if p.y > lim else (-1 if p.y < -lim else 0))
	if absi(cur.x + d.x) > MAX_IJ:
		d.x = 0
	if absi(cur.y + d.y) > MAX_IJ:
		d.y = 0
	return d

## Jedes Bild von der Welt: wechselt, wenn noetig. Gibt true bei einem Wechsel.
func poll(p: Vector2) -> bool:
	if not enabled or world == null:
		return false
	var d := step_for(p)
	if d == Vector2i.ZERO:
		blocked_reason = ""
		return false
	blocked_reason = world.segment_block_reason()
	if blocked_reason != "":
		return false
	switch_to(cur + d)
	return true

## Wechsel in Segment `to` (Nachbar oder weiter). Reihenfolge: Zustand ablegen, ALTES Segment entladen (Speicher frei), dann das neue aufbauen,
## dann dessen abgelegten Zustand einsetzen. So liegt nie ein zweites Segment im Speicher.
func switch_to(to: Vector2i) -> void:
	var t0 := Time.get_ticks_msec()
	var from := cur
	store[key_of(from)] = world.segment_stash()
	var shift := Vector2(to - from) * spacing
	world.segment_unload()
	cur = to
	world.segment_load(cur_seed(), shift)
	world.segment_restore(store.get(key_of(to), {}))
	switches += 1
	last_switch_ms = Time.get_ticks_msec() - t0
	switched.emit(from, to)
