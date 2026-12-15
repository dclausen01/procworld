#!/usr/bin/env python3
"""T453: Abnahme Mac-Download ueber curl + Protokoll user://updater.log. Lokaler HTTP-Server (127.0.0.1), PW_UPDATE_URL, jedes Szenario ein eigener Godot-Lauf
mit eigenem user:// (XDG_DATA_HOME), kopflos. PW_PLATFORM=mac erzwingt den curl-Weg auch auf Linux; PW_UPDATE_PLATFORM=mac allein laesst den HTTPRequest-Weg (T445-Pruefung).
Aufruf: tools/updater_mac_dl_check.py [--tree PFAD]  (Gegenprobe an anderem Stand; Exit 1 bei FAIL)"""
import hashlib, json, os, re, shutil, stat, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TREE = sys.argv[sys.argv.index("--tree") + 1] if "--tree" in sys.argv else ROOT
fails = 0
def check(name, ok, val=""):
    global fails
    print(("CHECK %s OK %s" if ok else "CHECK %s FAIL %s") % (name, val))
    fails += 0 if ok else 1
def sha(b): return hashlib.sha256(b).hexdigest()

MODE = {"m": "chunked"}   # chunked (ohne Content-Length) | stall2 (2 MB, dann Schweigen)
DATA = {"b": b""}
LATEST = {"j": b""}
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path == "/latest.json":
            b = LATEST["j"]; self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b); return
        if self.path != "/pkg.bin":
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers(); return
        b = DATA["b"]
        try:
            self.send_response(200); self.send_header("Transfer-Encoding", "chunked"); self.end_headers()   # wie die GitHub-Weiterleitung: keine Content-Length
            step = 256 * 1024
            limit = 2 * 1024 * 1024 if MODE["m"] == "stall2" else len(b)
            for i in range(0, limit, step):
                part = b[i:min(i + step, limit)]
                self.wfile.write(b"%x\r\n" % len(part) + part + b"\r\n"); self.wfile.flush(); time.sleep(0.03)
            if MODE["m"] == "stall2":
                time.sleep(60); return
            self.wfile.write(b"0\r\n\r\n")
        except Exception: pass
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); PORT = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{PORT}"
tmp = tempfile.mkdtemp(prefix="pw453_")

def release(plat, data, bad_sha=False, url=None):
    cur = int(re.search(r"^config/build=(\d+)", open(os.path.join(TREE, "project.godot")).read(), re.M).group(1))
    f = {"url": url or BASE + "/pkg.bin", "sha256": ("0" * 64) if bad_sha else sha(data), "size": len(data)}
    LATEST["j"] = json.dumps({"build": cur + 1, "version": "9.9.9", "notes": "Probe", "min_protocol": 1, "files": {plat: f}}).encode()
    DATA["b"] = data

def curl_wrapper(name, body):
    p = os.path.join(tmp, name); open(p, "w").write(body); os.chmod(p, 0o755); return p

REAL_CURL = shutil.which("curl") or "/usr/bin/curl"
CALLS = os.path.join(tmp, "curl_calls.txt")
LOGGING_CURL = curl_wrapper("curl_log", '#!/bin/bash\nprintf "%%s\\n" "$*" >> "%s"\nexec "%s" "$@"\n' % (CALLS, REAL_CURL))
FAIL7_CURL = curl_wrapper("curl_fail7", '#!/bin/bash\nprintf "%s\\n" "$*" >> "' + CALLS + '"\necho "curl: (7) Failed to connect to github.com port 443 after 3 ms: Couldn\'t connect to server" >&2\nexit 7\n')

def run(plat, target, extra_env=None, args=(), timeout=90):
    xdg = tempfile.mkdtemp(prefix="pw453_xdg_")
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", XDG_DATA_HOME=xdg, PW_UPDATE_URL=BASE + "/latest.json", PW_UPDATE_PLATFORM=plat)
    if target: env["PW_UPDATE_TARGET"] = target
    env.update(extra_env or {})
    cmd = ["godot", "--headless", "--path", TREE, "--audio-driver", "Dummy", "--script", "res://tools/updater_mac_dl_check.gd", "--"] + list(args)
    t0 = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=env)
    out = p.stdout + p.stderr
    res = {m.group(1): m.group(2) for m in re.finditer(r"^R (\w+)=(.*)$", out, re.M)}
    shutil.rmtree(xdg, ignore_errors=True)
    res["wall"] = "%.1f" % (time.time() - t0)
    return res, out

def calls():
    return [l for l in open(CALLS).read().splitlines() if l] if os.path.exists(CALLS) else []
def reset_calls():
    if os.path.exists(CALLS): os.remove(CALLS)

subprocess.run(["godot", "--headless", "--path", TREE, "--import"], capture_output=True, env=dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1"), timeout=180)
game = os.path.join(tmp, "game"); os.makedirs(game)
target = os.path.join(game, "ProcWorld.app", "Contents", "MacOS", "ProcWorld"); os.makedirs(os.path.dirname(target)); open(target, "wb").write(b"alt")
pkg = os.urandom(20 * 1024 * 1024)
MAC = {"PW_PLATFORM": "mac", "PW_CURL": LOGGING_CURL}

# --- 1. 20 MB ohne Content-Length ueber curl ----------------------------------------------------------------------------------------------
MODE["m"] = "chunked"; release("mac", pkg); reset_calls()
res, out = run("mac", target, MAC)
log = res.get("log", "")
check("curl-Weg, 20 MB ohne Content-Length: Fortschritt erreicht 100 %, Zustand ready (Groesse und SHA-256 geprueft)", res.get("state") == "ready" and float(res.get("progress", "0")) >= 0.999 and float(res.get("max_progress", "0")) >= 0.99, f"Zustand {res.get('state')}, Fortschritt {res.get('progress')}, max {res.get('max_progress')}, {res.get('secs')} s, Text {res.get('text')}")
check("Datei vollstaendig in user://updates/ (20 MB), kein .part", f"pkg.bin:{len(pkg)}" in res.get("updates", "") and ".part" not in res.get("updates", ""), res.get("updates"))
c = calls()
check("Aufruf ueber curl als Argumentliste (-L --fail --silent --show-error -o <Ziel> <URL>), genau 1 Aufruf, keine Shell", len(c) == 1 and c[0].startswith("-L --fail --silent --show-error -o ") and c[0].endswith(BASE + "/pkg.bin") and "sh -c" not in c[0], str(c))
check("Protokoll: Zeilen check, download start, download result (mit RESULT_SUCCESS, Bytes, Pruefsumme)", all(x in log for x in ("check", "download start", "download result", "RESULT_SUCCESS", "request() = 0", "SHA-256 stimmt")) and "curl" in log, log[:600])
check("Protokoll nennt Plattform und URL", "[mac]" in log and BASE + "/pkg.bin" in log, "")
check("kein SCRIPT ERROR im Lauf", "SCRIPT ERROR" not in out and "Parse Error" not in out)

# --- 2. Server schickt 2 MB und schweigt: Abbruch nach 10 s -----------------------------------------------------------------------------------
MODE["m"] = "stall2"; release("mac", pkg); reset_calls()
res, out = run("mac", target, MAC, timeout=90)
stall = float(res.get("stall_s", "99"))
check("ohne Wachstum (2 MB, dann Schweigen): Abbruch nach 10 s Stillstand mit Grund 'Download haengt'", "haengt" in res.get("msg", "") and res.get("state") != "downloading" and 9.5 <= stall <= 11.5, f"{stall:.2f} s Stillstand: {res.get('msg')}")
check("ohne Wachstum: .part weg (0 Bytes Rest), curl-Prozess beendet", res.get("updates") in ("leer", "-") and res.get("curl_alive") == "false", f"updates={res.get('updates')}, curl laeuft noch: {res.get('curl_alive')}")
check("ohne Wachstum: Grund steht im Protokoll", "Abbruch" in res.get("log", "") and "haengt" in res.get("log", ""), res.get("log", "")[-300:])

# --- 3. curl scheitert (Code 7): Meldung mit stderr-Zeile, error, kein Haengen --------------------------------------------------------------
MODE["m"] = "chunked"; release("mac", pkg); reset_calls()
res, out = run("mac", target, {"PW_PLATFORM": "mac", "PW_CURL": FAIL7_CURL})
secs = float(res.get("secs", "99"))
check("curl scheitert (Code 7): Zustand error, Meldung nennt die stderr-Zeile, in <= 3 s", res.get("state") == "error" and "Failed to connect" in res.get("msg", "") and "7" in res.get("msg", "") and secs <= 3.0, f"{secs:.1f} s: {res.get('msg')}")
check("curl scheitert: Protokoll enthaelt Code und stderr, nichts liegt in user://updates/", "Code 7" in res.get("log", "") and "Failed to connect" in res.get("log", "") and res.get("updates") in ("leer", "-"), res.get("log", "")[-250:])
# curl fehlt ganz (Pfad existiert nicht)
res, out = run("mac", target, {"PW_PLATFORM": "mac", "PW_CURL": os.path.join(tmp, "gibt_es_nicht")})
check("curl fehlt: Zustand error mit Pfad, kein Haengen", res.get("state") == "error" and "curl" in res.get("msg", "") and float(res.get("secs", "99")) <= 3.0, f"{res.get('state')}: {res.get('msg')}")

# --- 4. falsche Pruefsumme ueber curl -------------------------------------------------------------------------------------------------------
MODE["m"] = "chunked"; release("mac", pkg[:3 * 1024 * 1024], bad_sha=True)
res, out = run("mac", target, MAC)
check("curl-Weg, falsche SHA-256: Pruefsumme falsch, Datei geloescht, nichts installiert (kein Download ohne Pruefung)", res.get("state") == "error" and "Pruefsumme falsch" in res.get("msg", "") and res.get("updates") in ("leer", "-"), f"{res.get('state')}: {res.get('msg')} / {res.get('updates')}")

# --- 5. Adresspruefung bleibt VOR dem Aufruf --------------------------------------------------------------------------------------------------
MODE["m"] = "chunked"; release("mac", pkg[:1024 * 1024], url="http://127.0.0.2:%d/pkg.bin" % PORT); reset_calls()
res, out = run("mac", target, MAC)
check("fremde Adresse: Download abgelehnt, 0 curl-Aufrufe", res.get("state") == "error" and "abgelehnt" in res.get("msg", "") and len(calls()) == 0, f"{res.get('msg')}, Aufrufe {len(calls())}")

# --- 6. Abbrechen waehrend curl laeuft ------------------------------------------------------------------------------------------------------
MODE["m"] = "chunked"; release("mac", pkg); reset_calls()
res, out = run("mac", target, MAC, args=("cancel",))
check("Abbrechen-Knopf waehrend curl laeuft: Zustand nicht mehr downloading, curl beendet, .part weg", res.get("cancel_state") in ("available",) and res.get("curl_alive") == "false" and res.get("updates") in ("leer", "-"), f"nach Klick {res.get('cancel_state')}, curl laeuft: {res.get('curl_alive')}, updates {res.get('updates')}")

# --- 7. Rotation des Protokolls -------------------------------------------------------------------------------------------------------------------
res, out = run("mac", target, MAC, args=("logroll",))
rs = int(res.get("roll_size", "-1"))
check("Protokoll bleibt unter 64 KB (3000 lange Zeilen geschrieben), juengste Zeile erhalten, erste Zeile ganz", 0 < rs <= 64 * 1024 and "Zeile 2999" in res.get("roll_last", "") and "probe" in res.get("roll_first", ""), f"{rs} Bytes, letzte '{res.get('roll_last')}', erste '{res.get('roll_first')}'")

# --- 8. Windows/Linux und nur PW_UPDATE_PLATFORM=mac: weiter HTTPRequest ---------------------------------------------------------------------------
MODE["m"] = "chunked"; release("windows", pkg[:2 * 1024 * 1024]); reset_calls()
res, out = run("windows", os.path.join(game, "ProcWorld.exe"), {"PW_CURL": LOGGING_CURL})
check("Windows: HTTPRequest-Weg (Protokoll 'HTTPRequest', 0 curl-Aufrufe), Zustand ready", res.get("state") == "ready" and "HTTPRequest" in res.get("log", "") and "curl" not in res.get("log", "").replace("curl-", "") and len(calls()) == 0, f"{res.get('state')}, Aufrufe {len(calls())}")
MODE["m"] = "chunked"; release("mac", pkg[:2 * 1024 * 1024]); reset_calls()
res, out = run("mac", target, {"PW_CURL": LOGGING_CURL})   # PW_UPDATE_PLATFORM=mac allein: auf Linux weiter HTTPRequest (Pruefungen T445/T430)
check("nur PW_UPDATE_PLATFORM=mac: HTTPRequest-Weg bleibt (0 curl-Aufrufe), Zustand ready", res.get("state") == "ready" and "HTTPRequest" in res.get("log", "") and len(calls()) == 0, f"{res.get('state')}, Aufrufe {len(calls())}")

shutil.rmtree(tmp, ignore_errors=True)
print("UPDATER-MAC-DL %s (%d Fehler)" % ("OK" if fails == 0 else "ROT", fails))
sys.exit(1 if fails else 0)
