class_name WorldLink
extends Node
## T108: Verbindung zum Welt-Server (procworld-server, Stufe 1). Siehe docs/multiplayer-stufe1.md.
## Alle Aufrufe sind awaitbar und liefern {ok, status, data, error}; kein Aufruf wirft.
## Das Spiel spielt bei Fehlern lokal weiter (ok=false, error = Text fuers Menue).

var base_url := ""        # z. B. http://100.73.221.90:8765
var welt := ""
var password := ""
var player_name := "Spieler"
var token := ""           # gesetzt, solange wir die Sperre halten
var rev := 0              # T116: Revision des zuletzt geladenen/hochgeladenen Standes (If-Match beim Hochladen)
var lease_minutes := 30.0

func configure(url: String, world: String, pw: String, who: String) -> void:
	base_url = url.strip_edges().rstrip("/")
	welt = world
	password = pw
	player_name = who

func has_lease() -> bool:
	return token != ""

func _req(method: HTTPClient.Method, path: String, body: String = "", with_token := false, extra: PackedStringArray = PackedStringArray()) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	var headers := PackedStringArray(["Authorization: Bearer " + password, "Content-Type: application/json"])
	if with_token:
		headers.append("X-Lease-Token: " + token)
	headers.append_array(extra)
	var url := "%s%s?welt=%s" % [base_url, path, welt.uri_encode()]
	var err := http.request(url, headers, method, body)
	if err != OK:
		http.queue_free()
		return {"ok": false, "status": 0, "data": null, "error": "Server nicht erreichbar", "raw": PackedByteArray()}
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": 0, "data": null, "error": "Server nicht erreichbar", "raw": PackedByteArray()}
	var raw: PackedByteArray = res[3]
	var resp_rev := -1
	for h: String in res[2]:
		if h.to_lower().begins_with("x-rev:"):
			resp_rev = int(h.get_slice(":", 1).strip_edges())
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	var code := int(res[1])
	var msg := ""
	if code >= 400:
		msg = str(parsed["error"]) if typeof(parsed) == TYPE_DICTIONARY and parsed.has("error") else "HTTP %d" % code
	return {"ok": code >= 200 and code < 300, "status": code, "data": parsed, "error": msg, "raw": raw, "rev": resp_rev}

## Gesperrt? data: gesperrt, gesperrt_von, sperre_rest_s, hat_stand. Fuers Menue (Name, Restzeit).
func meta() -> Dictionary:
	return await _req(HTTPClient.METHOD_GET, "/meta")

## Sperre holen. Bei 409: data["gesperrt_von"], data["sperre_rest_s"] (Menue zeigt "besetzt", lokal weiterspielen).
func acquire() -> Dictionary:
	var r := await _req(HTTPClient.METHOD_POST, "/lease", JSON.stringify({"name": player_name, "minuten": lease_minutes}))
	if r["ok"]:
		token = str(r["data"]["token"])
	return r

## Verlaengern (T116): nur mit gueltigem Token, sonst 410 "Sperre abgelaufen" -- dann ist das Token weg; ein neues gibt es nur ueber den
## vollen Ablauf (meta -> Sperre -> Stand laden).
func renew() -> Dictionary:
	if token == "":
		return {"ok": false, "status": 410, "data": null, "error": "Sperre abgelaufen"}
	var r := await _req(HTTPClient.METHOD_POST, "/lease/renew", JSON.stringify({"name": player_name, "minuten": lease_minutes}), true)
	if int(r["status"]) == 410 or int(r["status"]) == 403:
		token = ""
	return r

## Gibt den Serverstand als {ok, data=Savegame.parse-Ergebnis}. 404 = Welt noch leer (ok=false, status=404).
func download() -> Dictionary:
	var r := await _req(HTTPClient.METHOD_GET, "/save")
	if r["ok"] and int(r["rev"]) >= 0:
		rev = int(r["rev"])
	if r["ok"]:
		var p := Savegame.parse((r["raw"] as PackedByteArray).get_string_from_utf8())
		r["ok"] = p["ok"]
		r["error"] = p["error"]
		r["data"] = p["data"]
	return r

func upload(save: Dictionary) -> Dictionary:
	if token == "":
		return {"ok": false, "status": 403, "data": null, "error": "Keine Sperre gehalten"}
	var r := await _req(HTTPClient.METHOD_PUT, "/save", Savegame.to_text(save), true, PackedStringArray(["If-Match: %d" % rev]))
	if r["ok"] and typeof(r["data"]) == TYPE_DICTIONARY and r["data"].has("rev"):
		rev = int(r["data"]["rev"])
	return r

## Beim Beenden: Sperre freigeben. Fehler sind egal (die Sperre laeuft ohnehin ab).
func release() -> Dictionary:
	if token == "":
		return {"ok": true, "status": 200, "data": null, "error": ""}
	var r := await _req(HTTPClient.METHOD_DELETE, "/lease", "", true)
	token = ""
	return r
