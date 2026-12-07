class_name WorldJoin
extends RefCounted
## T108: Kleinkram rund ums Verbinden: lokale Ablage, "ungesichert"-Marke, zuletzt benutzte Adresse.

const STATE_PATH := "user://join_state.json"
const CFG_PATH := "user://join.cfg"

## Eigene Datei je Server UND Welt (zwei Server mit gleichem Weltnamen teilen keine Datei, T115).
static func cache_path(url: String, welt: String) -> String:
	var key := url.strip_edges().rstrip("/").to_lower().md5_text().substr(0, 8)
	return "user://welt_%s_%s.json" % [key, welt.validate_filename()]

## T121: Offline-Journal einer Hub-Welt (eigene Datei neben dem Spielerstand).
static func journal_path(url: String, welt: String) -> String:
	return cache_path(url, welt).replace("user://welt_", "user://journal_")

## Weicht die Weltform (Seed, gen) zweier Staende ab? "" = gleich, sonst Text fuers Menue. Felder, die ein Altstand nicht hat, zaehlen nicht.
static func world_differs(local: Dictionary, server: Dictionary) -> String:
	if int(local.get("seed", -1)) != int(server.get("seed", -2)):
		return "Seed %d passt nicht zur Server-Welt (Seed %d)" % [int(local.get("seed", -1)), int(server.get("seed", -2))]
	var lg: Dictionary = local.get("gen", {})
	var sg: Dictionary = server.get("gen", {})
	for k in lg:
		if sg.has(k) and typeof(lg[k]) == TYPE_STRING:   # T300: Versionsschluessel (islands) als Text vergleichen
			if str(lg[k]) != str(sg[k]):
				return "Weltform (%s) passt nicht zur Server-Welt" % k
		elif sg.has(k) and absf(float(lg[k]) - float(sg[k])) > 1e-6:
			return "Weltform (%s) passt nicht zur Server-Welt" % k
	return ""

static func _read_state() -> Dictionary:
	if not FileAccess.file_exists(STATE_PATH):
		return {}
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(STATE_PATH))
	return p if typeof(p) == TYPE_DICTIONARY else {}

## Marke: lokaler Stand ist ungesichert (Upload fehlgeschlagen oder Server war weg). T122: `base_rev` = Server-Revision, auf der der lokale Stand
## aufbaut (-1 = unbekannt, auch bei Marken aus aelteren Versionen: dort steht `true`).
static func mark_dirty(url: String, welt: String, dirty: bool, base_rev := -1) -> void:
	var st := _read_state()
	var key := "%s|%s" % [url.strip_edges().rstrip("/"), welt]
	if dirty:
		st[key] = base_rev
	else:
		st.erase(key)
	var f := FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(st))

## Revision, auf der der ungesicherte lokale Stand aufbaut (-1 = unbekannt).
static func dirty_base(url: String, welt: String) -> int:
	var v: Variant = _read_state().get("%s|%s" % [url.strip_edges().rstrip("/"), welt], -1)
	return int(v) if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT else -1

## T122: Wortlaut und Vorgabe der Nachfrage. {text, load_default}: Ist die Server-Revision hoeher (oder die Basis unbekannt, der Server aber
## schon beschrieben), hat dort jemand gespielt: Hochladen wuerde fremde Arbeit ueberschreiben, "Serverstand laden" ist die Vorgabe.
static func ask_text(base_rev: int, server_rev: int) -> Dictionary:
	if server_rev > base_rev and server_rev > 0:
		return {"text": "Auf dem Server hat inzwischen jemand gespielt (rev %d). Hochladen ueberschreibt das." % server_rev, "load_default": true}
	return {"text": "Lokaler Stand ist neuer als der Server (ungesichert). Hochladen und den Serverstand ersetzen?", "load_default": false}

static func is_dirty(url: String, welt: String) -> bool:
	return _read_state().has("%s|%s" % [url.strip_edges().rstrip("/"), welt])

## T145: Vorschlag im Adressfeld beim ersten Start (verschluesselter Hub-Zugang).
const DEFAULT_HUB_URL := "tls://hermes-server.tail471c97.ts.net"

static func load_cfg() -> Dictionary:
	var c := ConfigFile.new()
	var out := {"url": DEFAULT_HUB_URL, "welt": "hauptwelt", "name": OS.get_environment("USER") if OS.get_environment("USER") != "" else "Spieler"}
	if c.load(CFG_PATH) == OK:
		for k in out:
			out[k] = str(c.get_value("join", k, out[k]))
	return out

## Das Passwort steht hier nicht; T145: nur auf Wunsch ueber save_pw (Klartext in join.cfg).
static func save_cfg(url: String, welt: String, who: String) -> void:
	var c := ConfigFile.new()
	c.load(CFG_PATH)   # vorhandene Werte (z. B. die Spieler-Kennung) behalten
	c.set_value("join", "url", url)
	c.set_value("join", "welt", welt)
	c.set_value("join", "name", who)
	c.save(CFG_PATH)

## T145: Gespeichertes Passwort ("" = keins) und Haekchen "Passwort merken".
static func load_pw() -> Dictionary:
	var c := ConfigFile.new()
	c.load(CFG_PATH)
	var remember := bool(c.get_value("join", "pw_remember", false))
	return {"remember": remember, "pw": str(c.get_value("join", "pw", "")) if remember else ""}

## T145: remember=true schreibt das Passwort im Klartext in join.cfg (kein Schluesselbund); sonst wird ein gespeichertes geloescht.
static func save_pw(remember: bool, pw: String) -> void:
	var c := ConfigFile.new()
	c.load(CFG_PATH)
	c.set_value("join", "pw_remember", remember)
	if remember:
		c.set_value("join", "pw", pw)
	elif c.has_section_key("join", "pw"):
		c.erase_section_key("join", "pw")
	c.save(CFG_PATH)

## T117: Stabile Kurzkennung dieses Spielers (8 Hex-Zeichen), beim ersten Verbinden erzeugt und in join.cfg behalten.
## Zusammen mit dem Namen bildet sie die Erbauer-Kennung name#kurzid im Hub.
static func player_id() -> String:
	var c := ConfigFile.new()
	c.load(CFG_PATH)
	var pid := str(c.get_value("join", "pid", ""))
	if pid.length() < 4:
		pid = Crypto.new().generate_random_bytes(4).hex_encode()
		c.set_value("join", "pid", pid)
		c.save(CFG_PATH)
	return pid

static func fmt_rest(sec: int) -> String:
	return "%d Min." % ceili(sec / 60.0) if sec >= 60 else "%d Sek." % sec

## Menuetext fuer eine abgelehnte oder gescheiterte Verbindung.
static func describe(r: Dictionary) -> String:
	var st := int(r["status"])
	if st == 409 or (st == 200 and typeof(r["data"]) == TYPE_DICTIONARY and r["data"].get("gesperrt", false)):
		var d: Dictionary = r["data"]
		if d.get("hub", false):   # T114/T119: der Hub haelt die Welt (Feld hub aus /meta bzw. der 409-Antwort), keine Minutenzahl
			return "Welt laeuft im Hub - ueber Mitspielen verbinden (Haekchen 'Gleichzeitig spielen')."
		return "Welt ist besetzt: %s spielt (noch %s). Lokal weiterspielen ist moeglich." % [d.get("gesperrt_von", "?"), fmt_rest(int(d.get("sperre_rest_s", 0)))]
	if st == 401:
		return "Passwort falsch."
	if st == 404:
		return "Unbekannte Welt auf dem Server."
	if st == 0:
		return "Server nicht erreichbar. Lokal spielen ist moeglich."
	return "Verbinden fehlgeschlagen: %s" % str(r["error"])

## T129: Port des Tailscale-Funnels (TLS-terminiert); dieser Port und das Schema tls:// bedeuten verschluesselt.
const TLS_PORT := 10000

## Hub-Adresse (T110): "host:port" gilt wie angegeben; eine http(s)-Adresse des Welt-Servers liefert dessen Host mit Port 8766.
## T129: "tls://host[:port]" (Port ohne Angabe 10000) und jede Adresse mit Port 10000 sind verschluesselt. Rueckgabe [host, port, tls].
static func hub_endpoint(text: String) -> Array:
	var t := text.strip_edges()
	var has_scheme := t.contains("://")
	var scheme := ""
	if has_scheme:
		scheme = t.substr(0, t.find("://")).to_lower()
		t = t.substr(t.find("://") + 3)
	t = t.split("/")[0]
	var host := t
	var port := TLS_PORT if scheme == "tls" else 8766
	if t.contains(":"):
		host = t.get_slice(":", 0)
		if not has_scheme or scheme == "tls":
			port = int(t.get_slice(":", 1))
	return [host, port, scheme == "tls" or port == TLS_PORT]

## T350: Zuletzt gespielte Welt fuer "Weiterspielen" (join.cfg, Abschnitt start): {mode: "solo"|"hub"|"", welt, url}. Kein Passwort.
static func save_last(mode: String, welt: String, url := "") -> void:
	var c := ConfigFile.new()
	c.load(CFG_PATH)
	c.set_value("start", "mode", mode)
	c.set_value("start", "welt", welt)
	c.set_value("start", "url", url)
	c.save(CFG_PATH)

static func load_last() -> Dictionary:
	var c := ConfigFile.new()
	c.load(CFG_PATH)
	return {"mode": str(c.get_value("start", "mode", "")), "welt": str(c.get_value("start", "welt", "")), "url": str(c.get_value("start", "url", ""))}
