#!/usr/bin/env python3
"""T455: Updater im pausierten Baum. Lokaler Server (127.0.0.1); die Godot-Seite schaltet ihn ueber eine Datei auf "ok" (latest.json kommt)
oder "silent" (Verbindung angenommen, keine Antwort). Aufruf: tools/updater_pause_check.py [--tree PFAD]  (--tree = anderer Stand, Gegenprobe)."""
import fcntl, hashlib, json, os, re, shutil, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TREE = sys.argv[sys.argv.index("--tree") + 1] if "--tree" in sys.argv else ROOT
fails = 0
def check(name, ok, val=""):
    global fails
    print(("CHECK %s OK %s" if ok else "CHECK %s FAIL %s") % (name, val))
    fails += 0 if ok else 1

tmp = tempfile.mkdtemp(prefix="pw455_")
MODE_FILE = os.path.join(tmp, "mode")
PKG = os.urandom(20 * 1024 * 1024)
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_GET(self):
        try:
            if self.path == "/latest.json":
                if open(MODE_FILE).read().strip() == "silent":
                    time.sleep(40); return
                self.send_response(200); self.send_header("Content-Length", str(len(LATEST))); self.end_headers(); self.wfile.write(LATEST); return
            self.send_response(200); self.send_header("Content-Length", str(len(PKG))); self.end_headers()
            for i in range(0, len(PKG), 256 * 1024):
                self.wfile.write(PKG[i:i + 256 * 1024]); self.wfile.flush(); time.sleep(0.08)
        except Exception: pass
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); srv.daemon_threads = True
BASE = "http://127.0.0.1:%d" % srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
cur = int(re.search(r"^config/build=(\d+)", open(os.path.join(TREE, "project.godot")).read(), re.M).group(1))
LATEST = json.dumps({"build": cur + 1, "version": "9.9.9", "notes": "Probe", "min_protocol": 1,
    "files": {"mac": {"url": BASE + "/pkg.bin", "sha256": hashlib.sha256(PKG).hexdigest(), "size": len(PKG)}}}).encode()

def run(scenario, curl=False, render=False, timeout=150):
    xdg = tempfile.mkdtemp(prefix="pw455_xdg_")
    open(MODE_FILE, "w").write("ok")
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", XDG_DATA_HOME=xdg, PW_UPDATE_URL=BASE + "/latest.json", PW_UPDATE_PLATFORM="mac", PW455_MODE_FILE=MODE_FILE)
    env.pop("PW_NO_UPDATE", None)
    if curl: env["PW_PLATFORM"] = "mac"
    cmd = ["godot", "--path", TREE, "--audio-driver", "Dummy"]
    if render:
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 1280x720x24"] + cmd + ["--rendering-driver", "vulkan", "--resolution", "1280x720"]
    else:
        cmd.insert(1, "--headless")
    cmd += ["--script", "res://tools/updater_pause_check.gd", "--", scenario]
    lock = None
    if render:
        lock = open(os.environ.get("PW_RENDER_LOCK", os.path.join(os.environ.get("TMPDIR", "/tmp"), "procworld-render.lock")), "w"); fcntl.flock(lock, fcntl.LOCK_EX)
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", timeout=timeout, env=env)
        out = p.stdout
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"").decode(errors="replace") + "\nTIMEOUT"
    finally:
        if lock: fcntl.flock(lock, fcntl.LOCK_UN); lock.close()
    shutil.rmtree(xdg, ignore_errors=True)
    res = {m.group(1): m.group(2) for m in re.finditer(r"^R (\w+)=(.*)$", out, re.M)}
    open(os.path.join(os.environ.get("TMPDIR", "/tmp"), "pw455_%s_%d.log" % (scenario, curl)), "w").write(out)
    check("%s: Lauf ohne Skriptfehler und zu Ende gekommen" % scenario, res.get("done") == "true" and "SCRIPT ERROR" not in out and "Parse Error" not in out,
        "" if res.get("done") == "true" else out[-600:])
    return res

subprocess.run(["godot", "--headless", "--path", TREE, "--import"], capture_output=True, env=dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1"), timeout=300)

r = run("suche")
check("Pausenmenue > Optionen: Baum ist pausiert", r.get("paused") == "true", r.get("paused"))
check("(1) keine Antwort, pausiert: nach 3 s Zustand offline", r.get("p_state3") == "offline", "Zustand %s nach 3 s, %s nach 4 s, offline nach %s s" % (r.get("p_state3"), r.get("p_state4"), r.get("p_off_s")))
check("(1) Text nicht 'Suche nach Update', Knopf bedienbar", "Suche nach Update" not in r.get("p_text3", "Suche nach Update") and "keine Update-Pruefung moeglich" in r.get("p_text3", "") and r.get("p_disabled3") == "false", "%s / ausgegraut %s" % (r.get("p_text3"), r.get("p_disabled3")))
check("(1) pausiert mit erreichbarem latest.json: available innerhalb 3 s", r.get("p_ok_state") == "available", "%s nach %s s" % (r.get("p_ok_state"), r.get("p_ok_s")))
check("(2) derselbe Weg unpausiert (F1 im Spiel): offline nach <= 3 s", r.get("u_paused") == "false" and r.get("u_state3") == "offline", "pausiert %s, Zustand %s, offline nach %s s" % (r.get("u_paused"), r.get("u_state3"), r.get("u_off_s")))

for curl in (False, True):
    weg = "curl (Mac)" if curl else "HTTPRequest"
    r = run("laden", curl=curl)
    steps = [float(x) for x in r.get("steps", "0").split(",") if x]
    check("(3) %s, pausiert: Fortschritt steigt" % weg, r.get("paused") == "true" and r.get("start_state") == "downloading" and len(steps) >= 3 and steps[0] < steps[-1] and steps == sorted(steps), "nach dem Klick %s, Werte %s" % (r.get("start_state"), r.get("steps")))
    check("(3) %s, pausiert: Abbruch per Knopf, nichts bleibt liegen" % weg, r.get("cancel_state") == "available" and r.get("cancel_left") == "0", "Zustand %s, Dateien %s" % (r.get("cancel_state"), r.get("cancel_left")))
    check("(3) %s, pausiert: Download endet bereit (nicht ewig 'downloading')" % weg, r.get("end_state") == "ready", "%s nach %s s: %s" % (r.get("end_state"), r.get("end_s"), r.get("end_msg")))

r = run("stall")
check("(4) Startabfrage waehrend des Weltaufbaus: antwortendes latest.json wird erkannt", r.get("state0") == "available", r.get("state0"))
check("(4) 3 s Stocker direkt nach check(): available", r.get("s_one") == "available", r.get("s_one"))
check("(4) vier Stocker zu 0,9 s: available", r.get("s_many") == "available", r.get("s_many"))
check("(4) stumme Adresse: der Stocker allein beendet die Abfrage nicht", r.get("s_silent_after") == "checking", r.get("s_silent_after"))
check("(4) stumme Adresse: offline nach rund 2 s frei laufender Zeit (1,3 bis 2,5 s nach dem Stocker)", r.get("s_silent_end") == "offline" and 1.3 <= float(r.get("s_silent_free", "0")) <= 2.5, "%s nach %s s" % (r.get("s_silent_end"), r.get("s_silent_free")))

r = run("bild", render=True)
check("Bild: waehrend der Suche steht die Zeile im Fenster (>= 60 Schriftpixel)", "Suche nach Update" in r.get("before_text", "") and int(r.get("px_checking", "0")) >= 60, "%s Pixel, Text '%s'" % (r.get("px_checking"), r.get("before_text")))
check("Bild: nach 3 s Pause hat sich die Zeile sichtbar geaendert und ist noch da", int(r.get("px_changed", "0")) >= 60 and int(r.get("px_after", "0")) >= 60, "geaendert %s, Schrift %s, Text '%s'" % (r.get("px_changed"), r.get("px_after"), r.get("after_text")))
shutil.rmtree(tmp, ignore_errors=True)
print("UPDATER-PAUSE %s (%d FAIL)" % ("OK" if fails == 0 else "ROT", fails))
sys.exit(1 if fails else 0)
