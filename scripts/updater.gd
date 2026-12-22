class_name Updater
extends Node

## T252 Stufe 1+2: Update-Hinweis und Download. Das Spiel fragt EINMAL beim Start (und auf Knopfdruck) nach latest.json,
## nie im Hintergrund danach. Netzaufruf nur mit TIMEOUT_S; offline bleibt still (Zustand "offline", kein Fehlertext im HUD).
## T445: Geladen wird IMMER nach user://updates/ (beschreibbar auf jeder Plattform, auch auf dem Mac, wo das Programm in /Applications liegt).
## Erst nach der SHA-256-Pruefung wird installiert: Windows/Linux legen <Programm>.new (+ .new.sha256) neben das Programm, ersetzt wird dann vom
## Starter (start.sh / ProcWorld-Start.bat) beim naechsten Start; der Mac behaelt die ZIP in user://updates/ (nur Download, kein Schreiben ins Programm).
## Nichts am Spielstand (user://) wird angefasst.

const PROTOCOL := 1   ## Hub-Protokoll dieses Spiels (hub_link.gd sendet es beim Anmelden)
const DEFAULT_URL := "https://github.com/dclausen01/procworld/releases/latest/download/latest.json"
const ALLOWED_PREFIX := "https://github.com/dclausen01/procworld/releases/"
const TIMEOUT_S := 2.0
const CHECK_FRAME_MS := 250   ## T460: so viel zaehlt ein Bild hoechstens zur Zeitgrenze (ab 4 Bildern/s ist das die volle Bildzeit)
const STALL_S := 15.0   ## T445: Download ohne ein einziges neues Byte so lange = abbrechen ("Download haengt")
const FIRST_BYTE_S := 10.0   ## T445: nach so langer Zeit noch 0 Bytes = abbrechen
const DIR := "user://updates"
const LOG_PATH := "user://updater.log"   ## T453: Protokoll jeder Update-Aktion (rollierend)
const LOG_MAX := 64 * 1024
const CURL_STALL_S := 10.0               ## T453: curl-Weg: so lange ohne Dateiwachstum = abbrechen
const CURL_POLL_S := 0.25

signal changed

var state := "idle"   ## idle | checking | offline | current | available | downloading | ready | error
var info := {}
var message := ""
var progress := 0.0   ## 0..1 beim Download (0, solange die Gesamtgroesse unbekannt ist: dann zeigt dl_total == 0 "geladene MB" statt Prozent)
var dl_got := 0       ## T445: bisher geladene Bytes
var dl_total := 0     ## T445: erwartete Bytes (size aus latest.json, sonst Content-Length, sonst 0 = unbekannt)
var _t_start := 0.0
var calls := 0   ## Zahl der Netzaufrufe (Pruefstand)
var _http: HTTPRequest
var _dl_path := ""
var _last_bytes := 0
var _last_move := 0.0
var _check_last := 0   ## Echtzeit (ms) des letzten Bildes der laufenden Abfrage
var _check_ran := 0    ## T460: angerechnete Wartezeit (ms): je Bild hoechstens CHECK_FRAME_MS, Stocker (Weltaufbau) zaehlen nicht mit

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

## "12,4 MB" (eine Nachkommastelle, Komma).
static func mb_text(bytes: int) -> String:
	return ("%.1f MB" % (float(bytes) / 1048576.0)).replace(".", ",")

## T445: Zeile fuer den Download: mit bekannter Gesamtgroesse "37 % - 12,4 MB von 62,1 MB", sonst nur "12,4 MB geladen" - nie 0 % bei fliessenden Bytes.
func progress_text() -> String:
	if dl_total > 0:
		return "%d %% - %s von %s" % [int(progress * 100.0), mb_text(dl_got), mb_text(dl_total)]
	return "%s geladen" % mb_text(dl_got)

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
	process_mode = Node.PROCESS_MODE_ALWAYS   # T455: auch im Pausenmenue ticken - 2-s-Grenze, Download-Fortschritt, curl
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
		log_line("check", "Adresse nicht erlaubt: %s" % url)
		_st("offline", "keine Update-Pruefung moeglich")
		return
	_http = HTTPRequest.new()
	_http.timeout = 0.0   # die Zeitgrenze zaehlt _process selbst (HTTPRequest.timeout lief gemessen nach 1,0 s statt 2,0 s ab)
	add_child(_http)
	_http.request_completed.connect(_on_checked)
	calls += 1
	_check_last = Time.get_ticks_msec()
	_check_ran = 0
	_st("checking", "Suche nach Update ...")
	var rr := _http.request(url)
	log_line("check", "%s request() = %d" % [url, rr])
	if rr != OK:
		_http.queue_free()
		_st("offline", "keine Update-Pruefung moeglich")

func _on_checked(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if _http != null:
		_http.queue_free()
		_http = null
	log_line("check", "Ergebnis %s, HTTP %d, %d Bytes" % [result_name(result), code, body.size()])
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_st("offline", "keine Update-Pruefung moeglich")
		return
	info = parse(body.get_string_from_utf8())
	if info.is_empty():
		log_line("check", "latest.json unlesbar")
		_st("offline", "keine Update-Pruefung moeglich")
		return
	if not is_newer(info):
		_st("current", "Aktuell (Build %d)" % build())
		return
	if file_for(info).is_empty():
		log_line("check", "Build %d ohne Datei fuer diese Plattform" % int(info["build"]))
		_st("current", "Update %d hat keine Datei fuer diese Plattform" % int(info["build"]))
		return
	var extra := " - Koop danach nur mit Hub ab Protokoll %d" % int(info["min_protocol"]) if int(info["min_protocol"]) > proto() else ""
	_st("available", "Update verfuegbar: %d -> %d%s" % [build(), int(info["build"]), extra])

# ---------------------------------------------------------------- T453: Protokoll und curl-Weg

## Eine Zeile an user://updater.log; bleibt unter LOG_MAX (aeltere Haelfte faellt weg). Nie Passwoerter: es gibt keine, URLs haben keinen Token.
static func log_line(action: String, text: String) -> void:
	var line := "%s %s [%s] %s\n" % [Time.get_datetime_string_from_system(false, true), action, platform_key(), text]
	var old := ""
	if FileAccess.file_exists(LOG_PATH):
		old = FileAccess.get_file_as_string(LOG_PATH)
	var all := old + line
	if all.length() > LOG_MAX:
		all = all.substr(all.length() - LOG_MAX / 2)
		all = all.substr(all.find("\n") + 1)   # keine halbe erste Zeile
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(all)
		f.close()

## HTTPRequest.RESULT_* als Text (RESULT_SUCCESS, RESULT_CANT_CONNECT, RESULT_TLS_HANDSHAKE_ERROR, ...)
static func result_name(r: int) -> String:
	var names := {HTTPRequest.RESULT_SUCCESS: "RESULT_SUCCESS", HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH: "RESULT_CHUNKED_BODY_SIZE_MISMATCH",
		HTTPRequest.RESULT_CANT_CONNECT: "RESULT_CANT_CONNECT", HTTPRequest.RESULT_CANT_RESOLVE: "RESULT_CANT_RESOLVE", HTTPRequest.RESULT_CONNECTION_ERROR: "RESULT_CONNECTION_ERROR",
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: "RESULT_TLS_HANDSHAKE_ERROR", HTTPRequest.RESULT_NO_RESPONSE: "RESULT_NO_RESPONSE", HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED: "RESULT_BODY_SIZE_LIMIT_EXCEEDED",
		HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED: "RESULT_BODY_DECOMPRESS_FAILED", HTTPRequest.RESULT_REQUEST_FAILED: "RESULT_REQUEST_FAILED", HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN: "RESULT_DOWNLOAD_FILE_CANT_OPEN",
		HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR: "RESULT_DOWNLOAD_FILE_WRITE_ERROR", HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED: "RESULT_REDIRECT_LIMIT_REACHED", HTTPRequest.RESULT_TIMEOUT: "RESULT_TIMEOUT"}
	return str(names.get(r, "RESULT_%d" % r))

## curl-Weg: auf dem Mac (HTTPRequest lieferte dort 0 Bytes) und mit PW_PLATFORM=mac (Pruefstand, auch auf Linux). PW_UPDATE_PLATFORM aendert den Weg NICHT
## (die Pruefungen des HTTPRequest-Wegs laufen damit weiter).
static func use_curl() -> bool:
	return OS.get_name() == "macOS" or OS.get_environment("PW_PLATFORM") == "mac"

static func curl_path() -> String:
	var o := OS.get_environment("PW_CURL")
	return o if o != "" else "/usr/bin/curl"

var _curl_pid := -1
var _curl_err: FileAccess   ## stderr-Pipe von curl
var _curl_size := 0
var _curl_poll := 0.0

## curl starten (Argumentliste, keine Shell): -L folgt der GitHub-Weiterleitung, --fail macht HTTP-Fehler zu Rueckgabecode != 0.
func _download_curl(url: String, f: Dictionary) -> void:
	var out := ProjectSettings.globalize_path(_dl_path)
	var args := ["-L", "--fail", "--silent", "--show-error", "-o", out, url]
	var r := OS.execute_with_pipe(curl_path(), args, false)
	if r.is_empty():
		log_line("download result", "curl nicht gestartet: %s" % curl_path())
		_st("error", "Download nicht gestartet (curl fehlt: %s)" % curl_path())
		return
	_curl_pid = int(r["pid"])
	_curl_err = r["stderr"]
	_curl_size = 0
	_curl_poll = 0.0
	log_line("download start", "curl %s -> %s, pid %d, Groesse laut latest.json %d" % [url, _dl_path.get_file(), _curl_pid, int(f.get("size", 0))])
	_st("downloading", "Lade %s ..." % url.get_file())

func _curl_stop() -> void:
	if _curl_pid > 0 and OS.is_process_running(_curl_pid):
		OS.kill(_curl_pid)
	_curl_pid = -1
	_curl_err = null

func _curl_tick(now: float) -> void:
	var sz := 0
	var fa := FileAccess.open(_dl_path, FileAccess.READ)
	if fa != null:
		sz = fa.get_length()
		fa.close()
	var total := dl_total
	dl_got = sz
	progress = clampf(float(sz) / float(total), 0.0, 1.0) if total > 0 else 0.0
	if sz != _last_bytes:
		_last_bytes = sz
		_last_move = now
		changed.emit()
	if _curl_pid > 0 and not OS.is_process_running(_curl_pid):
		var code := OS.get_process_exit_code(_curl_pid)
		var err_line := ""
		if _curl_err != null:
			err_line = _curl_err.get_line().strip_edges()
		_curl_pid = -1
		_curl_err = null
		if code != 0:
			log_line("download result", "curl Code %d, stderr '%s', Bytes %d" % [code, err_line, sz])
			_remove_new()
			_st("error", "Download fehlgeschlagen (curl %d): %s" % [code, err_line if err_line != "" else "keine Meldung"])
			return
		log_line("download result", "curl Code 0, Bytes %d von %d" % [sz, total])
		_finish_download()
		return
	if now - _last_move > CURL_STALL_S:
		var why := "Download haengt - seit %d s keine neuen Daten (%s geladen)" % [int(CURL_STALL_S), mb_text(sz)] if sz > 0 else "Download haengt - nach %d s ist noch nichts angekommen" % int(CURL_STALL_S)
		log_line("download result", "Abbruch: %s" % why)
		cancel(why, false)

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

## Laedt die Datei nach user://updates/<Name>.part (T445), prueft SHA-256 und installiert danach (siehe _install). Ein Paket (T253) wird danach ausgepackt.
func download() -> void:
	if state != "available":
		return
	var f := file_for(info)
	var url := str(f["url"])
	if not url_ok(url):
		log_line("download result", "abgelehnt, fremde Adresse: %s" % url)
		_st("error", "Download abgelehnt: Adresse nicht vom eigenen Repo")
		return
	var why := writable_problem(DIR)
	if why != "":
		log_line("download result", "Ziel nicht beschreibbar: %s" % why)
		_st("error", "Ziel nicht beschreibbar: %s" % why)
		return
	if platform_key() != "mac":   # Windows/Linux legen das Ergebnis neben das Programm: lieber gleich melden als nach dem Download
		var tdir := target_path().get_base_dir()
		why = writable_problem(tdir)
		if why != "":
			log_line("download result", "Ziel nicht beschreibbar: %s" % why)
			_st("error", "Ziel nicht beschreibbar: %s" % why)
			return
	_dl_path = DIR.path_join(url.get_file()) + ".part"
	if platform_key() == "mac" and use_curl():   # T453
		calls += 1
		progress = 0.0
		dl_got = 0
		dl_total = maxi(int(f.get("size", 0)), 0)
		_last_bytes = 0
		_t_start = Time.get_ticks_msec() / 1000.0
		_last_move = _t_start
		if FileAccess.file_exists(_dl_path):
			DirAccess.remove_absolute(_dl_path)
		_download_curl(url, f)
		return
	_http = HTTPRequest.new()
	_http.download_file = _dl_path
	_http.body_size_limit = int(f.get("size", 0)) + 1024 if int(f.get("size", 0)) > 0 else -1
	add_child(_http)
	_http.request_completed.connect(_on_downloaded)
	calls += 1
	progress = 0.0
	dl_got = 0
	dl_total = maxi(int(f.get("size", 0)), 0)
	_last_bytes = 0
	_t_start = Time.get_ticks_msec() / 1000.0
	_last_move = _t_start
	var dr := _http.request(url)
	log_line("download start", "HTTPRequest %s -> %s, request() = %d, Groesse laut latest.json %d" % [url, _dl_path.get_file(), dr, dl_total])
	if dr != OK:
		_http.queue_free()
		_http = null
		_st("error", "Download nicht gestartet")
		return
	_st("downloading", "Lade %s ..." % url.get_file())

## "" = in `dir` darf geschrieben werden (Ordner wird bei Bedarf angelegt), sonst der Grund. Probedatei wird sofort wieder geloescht.
static func writable_problem(dir: String) -> String:
	if not DirAccess.dir_exists_absolute(dir):
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			return "%s (Ordner nicht anlegbar)" % dir
	var probe := dir.path_join(".pw_write_probe")
	var fa := FileAccess.open(probe, FileAccess.WRITE)
	if fa == null:
		return "%s (kein Schreibrecht)" % dir
	fa.close()
	DirAccess.remove_absolute(probe)
	return ""

func _process(_d: float) -> void:
	if state == "checking" and _http != null:
		var t := Time.get_ticks_msec()
		_check_ran += mini(t - _check_last, CHECK_FRAME_MS)   # nicht _d: das haengt an Engine.time_scale
		_check_last = t
		if _check_ran <= int(TIMEOUT_S * 1000.0):
			return
		_http.cancel_request()
		_http.queue_free()
		_http = null
		log_line("check", "Abbruch: nach %d s keine Antwort" % int(TIMEOUT_S))   # T462
		_st("offline", "keine Update-Pruefung moeglich")
		return
	if state == "downloading" and _curl_pid > 0:   # T453: curl-Weg, Fortschritt aus der Dateigroesse
		_curl_poll += _d
		if _curl_poll >= CURL_POLL_S:
			_curl_poll = 0.0
			_curl_tick(Time.get_ticks_msec() / 1000.0)
		return
	if state != "downloading" or _http == null:
		return
	var got := _http.get_downloaded_bytes()
	var total := dl_total if dl_total > 0 else maxi(_http.get_body_size(), 0)   # T445: Groesse aus latest.json; die Weiterleitung von GitHub liefert keine Content-Length
	dl_got = got
	progress = clampf(float(got) / float(total), 0.0, 1.0) if total > 0 else 0.0
	var now := Time.get_ticks_msec() / 1000.0
	if got != _last_bytes:
		_last_bytes = got
		_last_move = now
		changed.emit()
		return
	if got == 0 and now - _t_start > FIRST_BYTE_S:
		cancel("Download haengt - nach %d s ist noch nichts angekommen" % int(FIRST_BYTE_S))
	elif got > 0 and now - _last_move > STALL_S:
		cancel("Download haengt - seit %d s keine neuen Daten (%s geladen)" % [int(STALL_S), mb_text(got)])
	else:
		return
	changed.emit()

## Abbruch: laufenden Transfer beenden und die halbe Datei loeschen (0 Bytes Rest).
func cancel(why := "Download abgebrochen", log_it := true) -> void:
	if state != "downloading":
		return
	if log_it:
		log_line("download result", "Abbruch: %s" % why)
	_curl_stop()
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
	log_line("download result", "%s, HTTP %d, Bytes %d von %d" % [result_name(result), code, dl_got, dl_total])
	if result == HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN or result == HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
		_remove_new()
		_st("error", "Ziel nicht beschreibbar: %s" % ProjectSettings.globalize_path(DIR))
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_remove_new()
		_st("error", "Download fehlgeschlagen (%s)" % (str(code) if code != 0 else "Verbindung"))
		return
	_finish_download()

## Datei ist vollstaendig geladen (HTTPRequest oder curl): Groesse und SHA-256 gegen latest.json, dann installieren.
func _finish_download() -> void:
	var f := file_for(info)
	var got := 0
	var fa := FileAccess.open(_dl_path, FileAccess.READ)
	if fa != null:
		got = fa.get_length()
		fa.close()
	dl_got = got
	if int(f.get("size", 0)) > 0 and got != int(f["size"]):
		log_line("download result", "Groesse stimmt nicht: %d statt %d" % [got, int(f["size"])])
		_remove_new()
		_st("error", "Groesse stimmt nicht (%d statt %d Bytes) - Datei geloescht, nichts wird ersetzt" % [got, int(f["size"])])
		return
	var have := sha256_of(_dl_path)
	if have != str(f["sha256"]).to_lower():
		log_line("download result", "Pruefsumme falsch: %s statt %s" % [have, str(f["sha256"])])
		_remove_new()
		_st("error", "Pruefsumme falsch - Datei geloescht, nichts wird ersetzt")
		return
	progress = 1.0
	log_line("download result", "geprueft: %d Bytes, SHA-256 stimmt" % got)
	_install(f, have)

## T430: Meldung nach dem Laden - ehrlich je Plattform. "beim naechsten Start ersetzen" steht NUR dort, wo ein Starter (Windows/Linux) wirklich ersetzt;
## der Mac ersetzt ueber ProcWorld-Update.command ("Beenden und ersetzen"), alles andere sagt "bitte entpacken und ersetzen".
static func ready_text(plat: String, path: String, self_replace: bool) -> String:
	match plat:
		"windows":
			return "Geladen - beim naechsten Start ersetzen (ueber ProcWorld-Start.bat)"
		"linux":
			return "Geladen - beim naechsten Start ersetzen (ueber start.sh)"
		"mac":
			if self_replace:
				return "Update geladen und geprueft - bitte ersetzen: Knopf \"Beenden und ersetzen\" (das Spiel beendet sich und startet neu)"
	return "Update geladen: %s - bitte entpacken und ersetzen" % path

## ---- T430: macOS ersetzt ueber ProcWorld-Update.command ----
var mac_zip := ""      ## geladene, gepruefte Paket-ZIP
var mac_sha := ""
var mac_script := ""   ## ausgepacktes Skript in user://updates/ ("" = nicht im Paket)

const MAC_SCRIPT := "ProcWorld-Update.command"

## Ziel-App: aus .../ProcWorld.app/Contents/MacOS/ProcWorld (oder PW_UPDATE_TARGET) das .app-Verzeichnis, sonst "".
static func mac_app() -> String:
	var t := target_path()
	var i := t.find(".app/")
	return t.substr(0, i + 4) if i > 0 else ""

## T462: macOS startet eine noch nicht verschobene, heruntergeladene App aus einem gesperrten Schattenordner (App Translocation).
## Dort laesst sich nichts ersetzen; das Skript wuerde erst nach dem Beenden scheitern.
static func translocated(app: String) -> bool:
	return app.contains("/AppTranslocation/")

## Skript aus der Paket-ZIP neben die ZIP legen (ausfuehrbar). Pfad oder "" (nicht im Paket / nicht schreibbar).
static func extract_mac_script(zip_path: String) -> String:
	var z := ZIPReader.new()
	if z.open(zip_path) != OK:
		log_line("replace", "Skript: ZIP nicht lesbar: %s" % zip_path)
		return ""
	var data := PackedByteArray()
	if z.get_files().has(MAC_SCRIPT):
		data = z.read_file(MAC_SCRIPT)
	z.close()
	if data.is_empty():
		log_line("replace", "Skript: %s fehlt im Paket" % MAC_SCRIPT)
		return ""
	var out := zip_path.get_base_dir().path_join(MAC_SCRIPT)
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		log_line("replace", "Skript: nicht schreibbar: %s" % out)
		return ""
	f.store_buffer(data)
	f.close()
	var rc := OS.execute("chmod", ["755", out])
	if rc != 0:
		log_line("replace", "Skript: chmod Code %d (%s)" % [rc, out])
		return ""
	return out

## Kann der Knopf "Beenden und ersetzen" etwas tun? (Mac, Paket geladen, Skript ausgepackt, Ziel ist eine .app)
func prepare_ready() -> bool:
	return mac_script != "" and mac_zip != "" and mac_app() != "" and not translocated(mac_app())

## Auftrag fuer das Skript schreiben (zip, sha256, app, pid) und den Pfad des Skripts liefern; "" = nicht moeglich.
func prepare_replace() -> String:
	if not prepare_ready():
		return ""
	var f := FileAccess.open(mac_script.get_base_dir().path_join("ProcWorld-Update.conf"), FileAccess.WRITE)
	if f == null:
		log_line("replace", "Auftrag nicht schreibbar in %s" % mac_script.get_base_dir())
		return ""
	f.store_string("zip=%s\nsha256=%s\napp=%s\npid=%d\n" % [mac_zip, mac_sha, mac_app(), OS.get_process_id()])
	f.close()
	return mac_script

## Knopf "Beenden und ersetzen": Skript starten (Terminal zeigt den Ablauf), dann beenden. Nur auf dem Mac nach einem geprueften Download.
func replace_and_quit() -> bool:
	if state != "ready":
		return false
	var sc := prepare_replace()
	if sc == "":
		log_line("replace", "nicht moeglich: Skript '%s', Paket '%s', App '%s'" % [mac_script, mac_zip, mac_app()])
		_st("error", "Ersetzen nicht moeglich - bitte von Hand entpacken und ersetzen: %s" % mac_zip)
		return false
	var rc := OS.shell_open(sc)
	log_line("replace", "Skript gestartet: shell_open = %d, App %s" % [rc, mac_app()])
	if rc != OK:
		_st("error", "Skript konnte nicht gestartet werden - bitte von Hand entpacken und ersetzen: %s" % mac_zip)
		return false
	# T521: derselbe Weg wie beim Schliessen des Fensters: die Welt speichert, trennt den Hub und beendet selbst. Ohne Welt beendet der Baum wie beim Fenster.
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	if get_tree().auto_accept_quit:
		get_tree().quit()
	return true

## Datei ist geladen und geprueft (SHA-256 gleich latest.json): installieren. Mac: ZIP bleibt in user://updates/. Sonst neben das Programm (<Name>.new + .sha256).
func _install(f: Dictionary, have: String) -> void:
	var url := str(f["url"])
	var done := ProjectSettings.globalize_path(_dl_path.trim_suffix(".part"))
	var part := ProjectSettings.globalize_path(_dl_path)
	if platform_key() == "mac":
		if FileAccess.file_exists(done):
			DirAccess.remove_absolute(done)
		var mv := DirAccess.rename_absolute(part, done)
		if mv != OK:
			log_line("download result", "Umbenennen fehlgeschlagen (%d): %s" % [mv, done])
			_remove_new()
			_st("error", "Geladene Datei laesst sich nicht ablegen: %s" % done)
			return
		mac_zip = done
		mac_sha = have
		mac_script = extract_mac_script(done)   # T430: ProcWorld-Update.command aus dem geladenen (geprueften) Paket
		log_line("replace", "bereit: Paket %s, Skript %s, App '%s'" % [done, "ja" if mac_script != "" else "nein", mac_app()])
		if translocated(mac_app()):
			log_line("replace", "App laeuft aus dem gesperrten Ordner (AppTranslocation): kein Ersetzen")
			_st("ready", "Update geladen - macOS startet ProcWorld aus einem gesperrten Ordner. Spiel beenden, App nach Programme ziehen, neu starten und noch einmal laden.")
			return
		_st("ready", ready_text(platform_key(), done, mac_script != "" and mac_app() != ""))
		return
	var dir := target_path().get_base_dir()
	if is_pack(url):
		var why := unpack(part, dir, url.ends_with(".zip"))
		_remove_new()
		if why != "":
			_st("error", "Update-Paket: %s - wird nicht ersetzt" % why)
			return
		_st("ready", ready_text(platform_key(), target_path() + ".new", true))
		return
	var dest := target_path() + ".new"
	if DirAccess.copy_absolute(part, dest) != OK:
		_remove_new()
		_st("error", "Ziel nicht beschreibbar: %s" % dir)
		return
	_remove_new()
	var sc := FileAccess.open(dest + ".sha256", FileAccess.WRITE)
	if sc != null:
		sc.store_string(have + "\n")
		sc.close()
	_st("ready", ready_text(platform_key(), target_path() + ".new", true))
