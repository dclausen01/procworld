class_name Updater
extends Node

## T252 Stufe 1+2: Update-Hinweis und Download. Das Spiel fragt EINMAL beim Start (und auf Knopfdruck) nach latest.json,
## nie im Hintergrund danach. Netzaufruf nur mit TIMEOUT_S; offline bleibt still (Zustand "offline", kein Fehlertext im HUD).
## Geladen wird nur nach <Programm>.new, ersetzt wird erst vom Starter (start.sh / ProcWorld-Start.bat) beim naechsten Start.
## Nichts am Spielstand (user://) wird angefasst.

const PROTOCOL := 1   ## Hub-Protokoll dieses Spiels (hub_link.gd sendet es beim Anmelden)
const DEFAULT_URL := "https://github.com/dclausen01/procworld/releases/latest/download/latest.json"
const ALLOWED_PREFIX := "https://github.com/dclausen01/procworld/releases/"
const TIMEOUT_S := 2.0
const STALL_S := 20.0   ## Download ohne ein einziges neues Byte so lange = abbrechen

signal changed

var state := "idle"   ## idle | checking | offline | current | available | downloading | ready | error
var info := {}
var message := ""
var progress := 0.0   ## 0..1 beim Download
var calls := 0   ## Zahl der Netzaufrufe (Pruefstand)
var _http: HTTPRequest
var _dl_path := ""
var _last_bytes := 0
var _last_move := 0.0
var _check_t0 := 0   ## Echtzeit-Start der Abfrage (ms): die Zeitgrenze zaehlt hier selbst, nicht nur ueber HTTPRequest.timeout

## Protokoll, das das Spiel dem Hub meldet. PW_PROTOCOL nur fuer den Pruefstand (zu neues / zu altes Spiel).
static func proto() -> int:
	var e := OS.get_environment("PW_PROTOCOL")
	return int(e) if e != "" else PROTOCOL

static func build() -> int:
	return int(ProjectSettings.get_setting("application/config/build", 0))

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))

## Pruefstand/Entwicklung: PW_UPDATE_URL ersetzt die Adresse (dann sind http://127.0.0.1 und Dateien unterhalb davon erlaubt).
static func base_url() -> String:
	var e := OS.get_environment("PW_UPDATE_URL")
	return e if e != "" else DEFAULT_URL

## Von selbst fragt nur ein exportiertes Spiel (oder ein Lauf mit PW_UPDATE_URL); der Editor und alle Pruefungen bleiben still.
static func auto_enabled() -> bool:
	if OS.get_environment("PW_NO_UPDATE") != "":
		return false
	return OS.has_feature("template") or OS.get_environment("PW_UPDATE_URL") != ""

static func platform_key() -> String:
	var o := OS.get_environment("PW_UPDATE_PLATFORM")
	if o != "":
		return o
	match OS.get_name():
		"Windows":
			return "windows"
		"macOS":
			return "mac"
	return "linux"

static func target_path() -> String:
	var o := OS.get_environment("PW_UPDATE_TARGET")
	return o if o != "" else OS.get_executable_path()

## Adresse erlaubt? https von der Release-Adresse des eigenen Repos; nur bei gesetztem PW_UPDATE_URL zusaetzlich http://127.0.0.1 unterhalb dieser Basis.
static func url_ok(url: String, base := "") -> bool:
	if url.begins_with(ALLOWED_PREFIX):
		return true
	if base == "":
		base = base_url()
	if OS.get_environment("PW_UPDATE_URL") != "" and base.begins_with("http://127.0.0.1"):
		var root := base.get_base_dir()
		return url.begins_with(root + "/")
	return false

static func parse(text: String) -> Dictionary:
	var d: Variant = JSON.parse_string(text)
	if typeof(d) != TYPE_DICTIONARY or not (d as Dictionary).has("build") or typeof(d.get("files")) != TYPE_DICTIONARY:
		return {}
	var out := (d as Dictionary).duplicate(true)
	out["build"] = int(out["build"])
	out["min_protocol"] = int(out.get("min_protocol", 1))
	return out

static func is_newer(inf: Dictionary) -> bool:
	return not inf.is_empty() and int(inf["build"]) > build()

## Datei dieser Plattform aus latest.json: {url, sha256, size} oder {}.
static func file_for(inf: Dictionary) -> Dictionary:
	var f: Variant = (inf.get("files", {}) as Dictionary).get(platform_key())
	if typeof(f) != TYPE_DICTIONARY or not f.has("url") or not f.has("sha256"):
		return {}
	return f

static func sha256_of(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""

## Meldung des Hubs "Protokollversion passt nicht (Hub N)" in einen lesbaren Satz; "" wenn es keine Protokollmeldung ist.
static func protocol_hint(reason: String) -> String:
	if not reason.begins_with("Protokollversion passt nicht"):
		return ""
	var rx := RegEx.create_from_string("\\(Hub (\\d+)\\)")
	var m := rx.search(reason)
	if m == null:
		return "Dieses Spiel passt nicht zum Hub - bitte Update holen (F1 > Update)"
	var hub := int(m.get_string(1))
	if proto() > hub:
		return "Spiel zu neu fuer diesen Hub (Spiel Protokoll %d, Hub %d) - keine Anmeldung. Der Hub-Betreiber muss ihn aktualisieren." % [proto(), hub]
	return "Spiel zu alt fuer diesen Hub (Spiel Protokoll %d, Hub %d) - bitte Update holen (F1 > Update)" % [proto(), hub]

func _ready() -> void:
	name = "Updater"
	add_to_group("pw_updater")
	if auto_enabled():
		check()

func _st(st: String, msg := "") -> void:
	state = st
	message = msg
	changed.emit()

## Fragt latest.json ab. Kein Netz / Zeitueberschreitung / Fehler: Zustand "offline", ohne Fehlerton.
func check() -> void:
	if state == "checking" or state == "downloading":
		return
	var url := base_url()
	if not url_ok(url, url):
		_st("offline", "keine Update-Pruefung moeglich")
		return
	_http = HTTPRequest.new()
	_http.timeout = 0.0   # die Zeitgrenze zaehlt _process in Echtzeit (HTTPRequest.timeout lief gemessen nach 1,0 s statt 2,0 s ab)
	add_child(_http)
	_http.request_completed.connect(_on_checked)
	calls += 1
	_check_t0 = Time.get_ticks_msec()
	_st("checking", "Suche nach Update ...")
	if _http.request(url) != OK:
		_http.queue_free()
		_st("offline", "keine Update-Pruefung moeglich")

func _on_checked(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if _http != null:
		_http.queue_free()
		_http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_st("offline", "keine Update-Pruefung moeglich")
		return
	info = parse(body.get_string_from_utf8())
	if info.is_empty():
		_st("offline", "keine Update-Pruefung moeglich")
		return
	if not is_newer(info):
		_st("current", "Aktuell (Build %d)" % build())
		return
	if file_for(info).is_empty():
		_st("current", "Update %d hat keine Datei fuer diese Plattform" % int(info["build"]))
		return
	var extra := " - Koop danach nur mit Hub ab Protokoll %d" % int(info["min_protocol"]) if int(info["min_protocol"]) > proto() else ""
	_st("available", "Update verfuegbar: %d -> %d%s" % [build(), int(info["build"]), extra])

## T253: Pakete je Plattform (latest.json zeigt auf sie). Windows: ZIP mit Programm und zwei Startern, Linux: tar.gz mit Programm und start.sh.
## Nach der Pruefsumme des PAKETS (aus latest.json) packt das Spiel aus: jede Datei als <Name>.new mit <Name>.new.sha256 neben das Programm;
## der Starter ersetzt Programm und Starter dann gemeinsam. Passt die Paket-Pruefsumme nicht, wird nichts ausgepackt.
const PACK_MEMBERS := {"windows": ["ProcWorld.exe", "ProcWorld-Start.bat", "ProcWorld-OpenGL.bat"], "linux": ["ProcWorld.x86_64", "start.sh"]}

## Ist die Datei dieser Plattform ein Paket (ZIP/tar.gz mit Programm und Startern)? macOS bleibt die ZIP aus dem Export (nur Download).
static func is_pack(url: String) -> bool:
	return PACK_MEMBERS.has(platform_key()) and (url.ends_with(".zip") or url.ends_with(".tar.gz"))

## Paket `pack` nach <Ordner>/<Name>.new auspacken (nur die erwarteten Namen, flach). "" = gut, sonst der Grund; bei Fehler bleibt nichts Ausgepacktes liegen.
static func unpack(pack: String, dir: String, zip: bool) -> String:
	var want: Array = PACK_MEMBERS.get(platform_key(), [])
	var got := {}
	if zip:   # Art aus der Adresse: die geladene Datei heisst <Paket>.new
		var z := ZIPReader.new()
		if z.open(pack) != OK:
			return "Paket nicht lesbar"
		for n in z.get_files():
			if not want.has(n):
				z.close()
				return "Paket enthaelt Fremdes: %s" % n
			got[n] = z.read_file(n)
		z.close()
	else:
		var stage := dir.path_join(".update_unpack")
		DirAccess.make_dir_recursive_absolute(stage)
		var listing := []
		if OS.execute("tar", ["-tzf", pack], listing) != 0:
			return "Paket nicht lesbar"
		for n in str(listing[0] if listing.size() > 0 else "").split("\n", false):
			if not want.has(n.strip_edges()):
				return "Paket enthaelt Fremdes: %s" % n
		if OS.execute("tar", ["-xzf", pack, "-C", stage]) != 0:
			return "Paket nicht entpackbar"
		for n in want:
			var fp := stage.path_join(n)
			if FileAccess.file_exists(fp):
				got[n] = FileAccess.get_file_as_bytes(fp)
				DirAccess.remove_absolute(fp)
		DirAccess.remove_absolute(stage)
	for n in want:
		if not got.has(n):
			return "Paket unvollstaendig: %s fehlt" % n
	for n in want:
		var out := dir.path_join(n + ".new")
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f == null:
			for m in want:
				for q in [dir.path_join(m + ".new"), dir.path_join(m + ".new.sha256")]:
					if FileAccess.file_exists(q):
						DirAccess.remove_absolute(q)
			return "kann %s nicht schreiben" % out.get_file()
		f.store_buffer(got[n])
		f.close()
		var sc := FileAccess.open(out + ".sha256", FileAccess.WRITE)
		sc.store_string(sha256_of(out) + "\n")
		sc.close()
	return ""

## Laedt die Datei nach <Programm>.new (+ .new.sha256 fuer den Starter); ein Paket (T253) nach <Ordner>/<Paketname>.new, danach ausgepackt.
func download() -> void:
	if state != "available":
		return
	var f := file_for(info)
	var url := str(f["url"])
	if not url_ok(url):
		_st("error", "Download abgelehnt: Adresse nicht vom eigenen Repo")
		return
	_dl_path = (target_path().get_base_dir().path_join(url.get_file()) if is_pack(url) else target_path()) + ".new"
	_http = HTTPRequest.new()
	_http.download_file = _dl_path
	_http.body_size_limit = int(f.get("size", 0)) + 1024 if int(f.get("size", 0)) > 0 else -1
	add_child(_http)
	_http.request_completed.connect(_on_downloaded)
	calls += 1
	progress = 0.0
	_last_bytes = 0
	_last_move = Time.get_ticks_msec() / 1000.0
	if _http.request(url) != OK:
		_http.queue_free()
		_st("error", "Download nicht gestartet")
		return
	_st("downloading", "Lade %s ..." % _dl_path.get_file())

func _process(_d: float) -> void:
	if state == "checking" and _http != null and Time.get_ticks_msec() - _check_t0 > int(TIMEOUT_S * 1000.0):
		_http.cancel_request()
		_http.queue_free()
		_http = null
		_st("offline", "keine Update-Pruefung moeglich")
		return
	if state != "downloading" or _http == null:
		return
	var total := _http.get_body_size()
	var got := _http.get_downloaded_bytes()
	progress = float(got) / float(total) if total > 0 else 0.0
	var now := Time.get_ticks_msec() / 1000.0
	if got != _last_bytes:
		_last_bytes = got
		_last_move = now
	elif now - _last_move > STALL_S:
		cancel("Download haengt - abgebrochen")
	else:
		return
	changed.emit()

## Abbruch: laufenden Transfer beenden und die halbe Datei loeschen (0 Bytes Rest).
func cancel(why := "Download abgebrochen") -> void:
	if state != "downloading":
		return
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
		_http = null
	_remove_new()
	_st("available", why)

func _remove_new() -> void:
	for p in [_dl_path, _dl_path + ".sha256"]:
		if p != "" and FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

func _on_downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	if _http != null:
		_http.queue_free()
		_http = null
	if state != "downloading":
		return
	var f := file_for(info)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_remove_new()
		_st("error", "Download fehlgeschlagen (%s)" % (str(code) if code != 0 else "Verbindung"))
		return
	var got := 0
	var fa := FileAccess.open(_dl_path, FileAccess.READ)
	if fa != null:
		got = fa.get_length()
		fa.close()
	if int(f.get("size", 0)) > 0 and got != int(f["size"]):
		_st("error", "Pruefsumme/Groesse stimmt nicht (%d statt %d Bytes) - wird nicht ersetzt" % [got, int(f["size"])])
		return
	var have := sha256_of(_dl_path)
	if have != str(f["sha256"]).to_lower():
		_st("error", "Pruefsumme stimmt nicht - wird nicht ersetzt (.new bleibt liegen)")
		return
	if is_pack(str(f["url"])):
		var why := unpack(_dl_path, target_path().get_base_dir(), str(f["url"]).ends_with(".zip"))
		if why != "":
			_st("error", "Update-Paket: %s - wird nicht ersetzt" % why)
			return
		DirAccess.remove_absolute(_dl_path)   # Paket geprueft und ausgepackt: die Einzeldateien .new tragen das Update
		progress = 1.0
		_st("ready", "Geladen - beim naechsten Start ersetzen (ueber %s)" % ("ProcWorld-Start.bat" if platform_key() == "windows" else "start.sh"))
		return
	var sc := FileAccess.open(_dl_path + ".sha256", FileAccess.WRITE)
	if sc != null:
		sc.store_string(have + "\n")
		sc.close()
	progress = 1.0
	_st("ready", "Geladen - beim naechsten Start ersetzen (ueber %s)" % ("ProcWorld-Start.bat" if platform_key() == "windows" else "start.sh"))
