class_name Funde
extends RefCounted

## Fundstuecke als reine Daten (docs/tech-tree.md). Sie sind KEIN Material und zaehlen nicht ins Inventar; der Spielstand
## fuehrt sie unter `funde`. Ruine Nr. i traegt das i-te Fundstueck dieser Liste (jedes ist einmalig); Ruinen jenseits
## der Liste haben keins. Das Einsammeln schaltet in T33 nichts frei (die Freischaltlogik folgt in T36).
const ALL := [
	{"id": &"verwitterter_plan", "name": "Verwitterter Plan", "stage": 2},
	{"id": &"alte_werkzeugkiste", "name": "Alte Werkzeugkiste", "stage": 3},
	## T68: Zweig-Fundstuecke; sie liegen nicht in Ruinen, sondern im eigenen POI-Typ (`poi`).
	{"id": &"zimmermannsplan", "name": "Zimmermannsplan", "stage": 4, "branch": &"bauen", "poi": &"workshop"},
	{"id": &"verwitterte_karte", "name": "Verwitterte Karte", "stage": 5, "branch": &"erkundung", "poi": &"tower"},
	## T159: Bernsteinherz - keine Stufe, sondern ein viertes Herz (dauerhaft). Liegt auf einem Felsplateau im aeussersten Ring (POI-Typ `plateau`).
	{"id": &"bernsteinherz", "name": "Bernsteinherz", "stage": 0, "poi": &"plateau", "heart": true},
	## T190: zwei Plaene der dritten Insel (Funde.SEGMENT). `slot` = Nummer der Ruine in ihrem Segment (nicht der Reihe nach wie die ersten beiden).
	{"id": &"steinmetzplan", "name": "Steinmetz-Plan", "stage": 6, "branch": &"mauerwerk", "slot": 0},
	{"id": &"brunnenbauerplan", "name": "Brunnenbauer-Plan", "stage": 7, "branch": &"wasser", "slot": 1},
]

## Fundstueck der Ruine Nr. `idx`: Ruinen tragen der Reihe nach die Eintraege ohne `poi`; weitere Ruinen keins.
static func ruin_fund(idx: int) -> StringName:
	var k := 0
	for f: Dictionary in ALL:
		if f.has("poi") or f.has("slot"):
			continue
		if k == idx:
			return f["id"]
		k += 1
	return &""

## Fundstueck des POI-Typs `poi` (&"workshop", &"tower") oder &"".
static func poi_fund(poi: StringName) -> StringName:
	for f: Dictionary in ALL:
		if f.get("poi", &"") == poi:
			return f["id"]
	return &""

## T198: In welchem Archipel liegt die Fundstelle (einmal pro Welt)? Nicht genannte: Heimat (0,0). Die Verwitterte Karte (Ruderboot) bleibt
## zu Hause - sonst kaeme man ohne Boot nicht zur Insel und ohne die Karte nicht zum Boot.
## T190: Steinmetz und Brunnenbauer liegen auf der dritten Insel (2,0) - der naechsten in Fahrtrichtung hinter (1,0); fest, damit jeder Plan
## einmal pro Welt an einer Stelle aus dem Segment-Seed liegt (eine "zuerst betretene" Insel waere je Spieler verschieden).
const SEGMENT := {&"zimmermannsplan": "1_0", &"steinmetzplan": "2_0", &"brunnenbauerplan": "2_0"}

static func segment_of(id: StringName) -> String:
	return str(SEGMENT.get(id, "0_0"))

## T198: Segmente, in denen ueberhaupt Fundstellen liegen.
static func segments() -> Array:
	var out := ["0_0"]
	for id in SEGMENT:
		if not out.has(SEGMENT[id]):
			out.append(SEGMENT[id])
	return out

static func find(id: StringName) -> Dictionary:
	for f: Dictionary in ALL:
		if f["id"] == id:
			return f
	return {}

static func name_of(id: StringName) -> String:
	return find(id).get("name", str(id))
