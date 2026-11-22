class_name Aim
extends RefCounted

## T54-Nachtrag: Zielbestimmung per Strahl aus der Bildmitte. Ernten, Tuer und Wachs wirken auf das Objekt UNTER dem Kreuz,
## nicht auf das, was gerade in einem Umkreis liegt. Gemeinsame Quelle fuer Kreuz und E-Tasten (Gathering, Builder).
##
## Treffer: Strahl aus der Kamera gegen
##  - Erntepunkte (Baum, Fels, Busch) als senkrechte Stuetzstrecke mit Radius (AIM_BODY): Abstand Strahl-Strecke <= Radius,
##  - Tuerblaetter (Rahmenquader mit Oeffnung) und Bienenkoerbe mit Wachs (ihre Quader).
## Reichweite: Strahlabstand (Kamera bis zum Treffer) <= REACH; ein Objekt, das der Strahl nicht trifft, zaehlt nicht (seitlich,
## hinter dem Spieler), ebenso keines, das weiter als REACH entfernt ist. Mehrere Treffer: der naechste gewinnt.
## Zielgenauigkeit: halber Oeffnungswinkel = atan(Radius / Abstand), z. B. Busch (0,7 m) bei 2 m ca. 19 Grad, bei 3 m ca. 13 Grad.

const REACH := 3.5   ## Kamera (Augenhoehe) bis zum Ziel in m; der Spieler steht dabei ca. 3 m (Gathering.REACH) davor
## Stuetzstrecke von der Wurzel des Knotens nach oben (h) und Trefferradius (r) je Art
const BODY := {
	&"wood": {"h": 3.0, "r": 0.8},
	&"stone": {"h": 0.8, "r": 0.9},
	&"fiber": {"h": 0.7, "r": 0.7},
}
const DOOR_BOX := {"c": Vector3(0, 1.5, 0), "s": Vector3(4.0, 3.0, 0.7)}   ## Rahmen samt Oeffnung

## Abstand t >= 0 entlang des Strahls (o, d normiert) bis zum Punkt, der der senkrechten Strecke (a .. a + up * h) am naechsten
## kommt, und dieser Abstand selbst: {t, dist}.
static func ray_segment(o: Vector3, d: Vector3, a: Vector3, h: float) -> Dictionary:
	var u := Vector3.UP
	var w := o - a
	var b := d.dot(u)
	var dd := d.dot(w)
	var e := u.dot(w)
	var den := 1.0 - b * b
	var t := 0.0
	var s := 0.0
	if den > 1e-6:
		t = (b * e - dd) / den
		s = (e - b * dd) / den
	if t < 0.0:
		t = 0.0
		s = e
	s = clampf(s, 0.0, h)
	# bei geklemmtem s den Strahlpunkt neu bestimmen
	t = d.dot(a + u * s - o)
	if t < 0.0:
		return {"t": 0.0, "dist": 1e9}   # hinter der Kamera: zaehlt nie
	return {"t": t, "dist": (o + d * t).distance_to(a + u * s)}

## Ziel unter dem Kreuz: {kind: harvest/door/hive/none, id (Knoten-ID oder uid), t}.
static func resolve(origin: Vector3, dir: Vector3, gathering: Gathering, builder: Builder) -> Dictionary:
	var best := {"kind": &"none", "id": -1, "t": 1e9}
	if gathering != null:
		var g := gathering.aimed(origin, dir)
		if g["id"] >= 0 and g["t"] < best["t"]:
			best = {"kind": &"harvest", "id": g["id"], "t": g["t"]}
	if builder != null:
		var p := builder.aimed_piece(origin, dir)
		if p["uid"] >= 0 and p["t"] < best["t"]:
			best = {"kind": p["kind"], "id": p["uid"], "t": p["t"]}
		# T89: Tueren zusaetzlich im Zielkegel (schmal und schwer zu treffen); die naechste Tuer im Kegel gewinnt gegen weiter entfernte Ziele
		var dv := builder.door_in_view(origin, dir)
		if dv["uid"] >= 0 and (best["kind"] != &"door" or dv["t"] < best["t"]) and dv["t"] <= best["t"]:
			best = {"kind": &"door", "id": dv["uid"], "t": dv["t"]}
	return best
