class_name Unlocks
extends RefCounted

## Freischaltung (T35, docs/tech-tree.md): wertet das Feld `unlock` eines Rezepts aus. Rein, ohne Szene.
##   {"art": &"start"}                       immer frei (leeres {} gilt ebenso)
##   {"art": &"werkbank"}                    frei, solange eine Werkbank im Umkreis WORKBENCH_R steht
##   {"art": &"fundstueck", "id": ...}       T36: frei, wenn ctx["funde"] die ID enthaelt (dauerhaft, ortsunabhaengig); ohne `funde` im Kontext gesperrt
##   {"art": &"wissen", "stufe": n}          T382: frei ab Erkenntnisstufe n (ctx["wissen"]; ohne Angabe 0)
##   {"art": &"material", "id": ...}         T320: frei, sobald ctx["materials"] die ID enthaelt (einmal im Gepaeck gehabt, dauerhaft)
##   {"art": &"trophaee"}                    T166: immer frei (es kostet nur Beute); eigene Gruppe "Trophaeen" im Baumodus
##   alles andere / unbekannte Art           gesperrt (Grund = die Bedingung als Text)
## Kontext: {"pos": Vector3 (Bezugspunkt, i. d. R. der Spieler), "pieces": Array (Builder.pieces), "funde": Dictionary (optional)}

const WORKBENCH_R := 8.0
const WORKBENCH_DY := 4.0   ## Hoehenunterschied, bis zu dem eine Werkbank "in der Naehe" zaehlt (Etagen)
const WORKBENCH_ID := &"workbench"

## {ok: bool, reason: String} (reason leer, wenn ok).
static func check(r: Dictionary, ctx: Dictionary) -> Dictionary:
	if r.has("islands") and not (r["islands"] as Array).has(Recipes.island):   # T323: nur auf bestimmten Inseln
		return {"ok": false, "reason": str(r.get("island_reason", "nicht auf dieser Insel"))}
	var u: Variant = r.get("unlock", {})
	if typeof(u) != TYPE_DICTIONARY:
		return {"ok": false, "reason": describe(u)}   # kaputte Daten sperren, sie schalten nichts frei
	if (u as Dictionary).is_empty():
		return {"ok": true, "reason": ""}
	match StringName(u.get("art", &"")):
		&"start", &"trophaee":
			return {"ok": true, "reason": ""}
		&"werkbank":
			if workbench_near(ctx):
				return {"ok": true, "reason": ""}
			return {"ok": false, "reason": "Werkbank noetig"}
		&"material":
			var mid := StringName(u.get("id", &""))
			if (ctx.get("materials", {}) as Dictionary).has(mid):
				return {"ok": true, "reason": ""}
			return {"ok": false, "reason": "Material fehlt: %s" % GameUi.MAT_NAMES.get(mid, str(mid))}
		&"wissen":
			var need := int(u.get("stufe", 1))
			if int(ctx.get("wissen", 0)) >= need:
				return {"ok": true, "reason": ""}
			return {"ok": false, "reason": "fehlt: Stufe %d (Wissen)" % need}
		&"fundstueck":
			var funde: Dictionary = ctx.get("funde", {})
			var fid := StringName(u.get("id", &""))
			if funde.has(fid):
				return {"ok": true, "reason": ""}
			var fname := Funde.name_of(fid) if not Funde.find(fid).is_empty() else ""
			return {"ok": false, "reason": "Fundstueck fehlt" if fname == "" else "Fundstueck fehlt: " + fname}
	return {"ok": false, "reason": describe(u)}

## Stufe eines Rezepts im Tech-Tree (T37): 0 start, 1 Werkbank, 2/3 je Fundstueck (`stage` in data/funde.gd), STAGE_OTHER sonst.
const STAGE_OTHER := 9
const STAGE_TROPHY := 8   ## T166
const STAGE_KNOWLEDGE := 7   ## T382

static func stage(r: Dictionary) -> int:
	var u: Variant = r.get("unlock", {})
	if typeof(u) != TYPE_DICTIONARY:
		return STAGE_OTHER
	if (u as Dictionary).is_empty():
		return 0
	match StringName(u.get("art", &"")):
		&"start", &"material":   # T320: ohne Werkbank baubar, keine eigene Spalte (Untergruppen Bauen/Sonstiges)
			return 0
		&"werkbank":
			return 1
		&"trophaee":
			return STAGE_TROPHY
		&"wissen":
			return STAGE_KNOWLEDGE
		&"fundstueck":
			return int(Funde.find(StringName(u.get("id", &""))).get("stage", STAGE_OTHER))
	return STAGE_OTHER

## Titel einer Stufe: "Stufe 2 - Verwitterter Plan".
static func stage_title(stage_no: int) -> String:
	match stage_no:
		0:
			return "Stufe 0 - Von Anfang an"
		1:
			return "Stufe 1 - Werkbank"
		STAGE_OTHER:
			return "Weitere"
		STAGE_TROPHY:
			return "Trophaeen"
		STAGE_KNOWLEDGE:
			return "Wissen"
	for f: Dictionary in Funde.ALL:
		if int(f.get("stage", -1)) == stage_no:
			return "Stufe %d - %s" % [stage_no, f["name"]]
	return "Stufe %d" % stage_no

## Steht eine Werkbank in WORKBENCH_R (waagerecht) um ctx["pos"]?
static func workbench_near(ctx: Dictionary) -> bool:
	if not ctx.has("pos"):
		return false
	var p: Vector3 = ctx["pos"]
	for pc: Dictionary in ctx.get("pieces", []):
		if pc["id"] != WORKBENCH_ID:
			continue
		var d := Vector2(pc["pos"].x - p.x, pc["pos"].z - p.z).length()
		if d <= WORKBENCH_R and absf(pc["pos"].y - p.y) <= WORKBENCH_DY:
			return true
	return false

## Bedingung als Text (nur Anzeige): "key wert, key wert".
static func describe(u: Variant) -> String:
	if typeof(u) != TYPE_DICTIONARY:
		return str(u)
	var parts: Array[String] = []
	for k in u:
		parts.append("%s %s" % [str(k), str(u[k])] if str(u[k]) != "" else str(k))
	return ", ".join(parts)
