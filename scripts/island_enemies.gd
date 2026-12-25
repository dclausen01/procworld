class_name IslandEnemies
extends RefCounted

## T306: Praegung der Gegner je Inseltyp (gleiche Tabelle wie procworld-server/island_enemies.py; docs/plan-zukunft.md 5.1b). Jeder Inseltyp praegt
## alle Gegner dort: Farbe (Koerper/Akzent), Leben, Tempo, Schaden (Faktoren mal T154-Variante, gedeckelt) und eine Spezialisierung. Die Praegung geht
## nicht uebers Netz: Hub und Client rechnen sie aus dem Inseltyp (IslandTypes / island_types.py).

const HP_CAP := 2.5    ## Leben-Faktor gesamt (Variante x Insel) hoechstens
const DMG_CAP := 2.0   ## Schaden-Faktor gesamt hoechstens
const ORDER := [&"heimat", &"mischwald", &"nord", &"tropen", &"fels", &"moor", &"vulkan"]   ## Index im Koerper-Shader (INSTANCE_CUSTOM.z)
## Typ: [Leben, Tempo, Schaden, Spezialisierung]
const TYPES := {
	&"heimat": [1.0, 1.0, 1.0, &""],
	&"mischwald": [1.0, 1.0, 1.0, &"lauern"],
	&"nord": [1.2, 0.9, 1.0, &"frost"],
	&"tropen": [0.85, 1.15, 1.0, &"gift"],
	&"fels": [1.3, 0.85, 1.0, &"stein"],
	&"moor": [1.0, 1.0, 1.0, &"nebel"],
	&"vulkan": [1.4, 1.0, 1.3, &"glut"],
}
## Farben (Koerper, Akzent); Heimat: wie heute (keine Mischung). Der Koerper wird zu BODY_MIX auf die Inselfarbe gezogen, die Augen nehmen den Akzent,
## der Vulkan leuchtet im Akzent (GLOW). Gleiche Werte im Koerper-Shader (Creatures._body_shader).
const BODY_MIX := 0.8
const GLOW := 0.1          ## Vulkan: Grundgluehen ...
const CRACK_GAIN := 1.4    ## ... plus gluehende Risse (crack(), gleiche Formel im Shader)
const COLORS := {
	&"mischwald": [Color(0.30, 0.42, 0.16), Color(0.45, 0.30, 0.16)],   # Moosgruen / Rindenbraun
	&"nord": [Color(0.86, 0.89, 0.92), Color(0.55, 0.76, 0.98)],        # Reifweiss / Eisblau
	&"tropen": [Color(0.16, 0.58, 0.14), Color(0.95, 0.82, 0.18)],      # Blattgruen / Gelb
	&"fels": [Color(0.28, 0.31, 0.38), Color(0.93, 0.91, 0.86)],        # Schiefergrau / Quarzweiss
	&"moor": [Color(0.30, 0.20, 0.11), Color(0.44, 0.46, 0.18)],        # Torfbraun / Olivgruen
	&"vulkan": [Color(0.07, 0.06, 0.06), Color(1.00, 0.45, 0.08)],      # Russschwarz / Glutorange
}
## Wie viele je Segment (plan-zukunft.md 5.1b "Welche Arten wo leben"): Nachtkreatur und Steinlaeufer als Faktor auf die heutige Zahl, Wolf/Riese absolut.
## Die eigenen Arten (T330-T335) kommen mit ihren Tickets; bis dahin bleibt ihr Platz leer (Nord: Frostwolf statt Schattenwolf -> 0 Woelfe).
const COUNTS := {   # T549: ueberall doppelt (Wunsch Dennis); der Drache steht nicht hier und bleibt einer je Vulkaninsel
	&"heimat": {"night": 2.0, "runner": 2.0, "wolf": 8, "giant": 4},
	&"mischwald": {"night": 2.0, "runner": 2.0, "wolf": 8, "giant": 4},
	&"nord": {"night": 1.0, "runner": 2.0, "wolf": 0, "giant": 4, "frost": 4},   # T331: "frost" = Frostwolf-Rudel
	&"tropen": {"night": 2.0, "runner": 1.0, "wolf": 0, "giant": 2, "crab": 8, "lizard": 6},   # T330: "crab" = Gruppen zu 2-3 am Strand
	&"fels": {"night": 1.0, "runner": 4.0, "wolf": 4, "giant": 6, "eagle": 8},
	&"moor": {"night": 3.0, "runner": 1.0, "wolf": 8, "giant": 2, "lizard": 8},   # T332: "lizard" = Sumpfechsen im Flachwasser
	&"vulkan": {"night": 1.0, "runner": 2.0, "wolf": 0, "giant": 4, "ember": 14},
}
const LAUERN_SIGHT_DAY := 8.0   ## Mischwald: Sicht tags 8 m statt 5
const FROST_X := 0.7            ## Nord: Treffer bremst den Spieler auf 70 % ...
const FROST_S := 2.0            ## ... fuer 2 s
const POISON_S := 3.0           ## Tropen: 3 s nach dem Treffer 1 Viertel extra (einmal)
const STONE_ARROW := 0.5        ## Fels: Pfeile halber Schaden, Axt voll
const MIST_R := 8.0             ## Moor: nachts erst ab 8 m sichtbar
const MIST_DODGE := 0.1         ## Moor: Pfeil-Ausweichen +0,1
const EMBER_S := 2.0            ## Vulkan: 1 Viertel nach 2 s ...
const EMBER_DEEP := 0.6         ## ... ausser der Spieler steht dann in mindestens 0,6 m tiefem Wasser

static func p(isle: StringName) -> Array:
	return TYPES.get(isle, TYPES[&"heimat"])

static func spec(isle: StringName) -> StringName:
	return p(isle)[3]

static func hp_factor(isle: StringName, var_hp: float) -> float:
	return minf(var_hp * float(p(isle)[0]), HP_CAP)

static func dmg_factor(isle: StringName, var_dmg: float) -> float:
	return minf(var_dmg * float(p(isle)[2]), DMG_CAP)

static func speed_factor(isle: StringName) -> float:
	return float(p(isle)[1])

static func index(isle: StringName) -> int:
	return maxi(ORDER.find(isle), 0)

static func counts(isle: StringName) -> Dictionary:
	return COUNTS.get(isle, COUNTS[&"heimat"])

## Koerperfarbe c (Art/Variante) auf der Insel: Heimat unveraendert, sonst zu BODY_MIX auf die Inselfarbe.
static func tint(c: Color, isle: StringName) -> Color:
	if not COLORS.has(isle):
		return c
	return c.lerp(COLORS[isle][0], BODY_MIX)

## T306: Riss-Muster des Vulkans an der Koerperstelle lp (Modellraum), 0..1 - gleiche Formel wie im Koerper-Shader.
static func crack(lp: Vector3) -> float:
	var v := 0.5 + 0.5 * sin(lp.x * 17.0 + lp.y * 23.0) * sin(lp.z * 19.0 - lp.y * 13.0 + 1.3)
	return smoothstep(0.78, 0.92, v)
